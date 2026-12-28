#!/usr/bin/env python3
"""从客户端锁文件和 Android 构建声明生成纯本地 CycloneDX JSON SBOM。

脚本只读取显式输入，不联网、不执行构建、不读取系统范围的包。不能证实的
版本、传递关系或许可证写成 UNKNOWN，并在 metadata 中保留缺失输入说明。
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import uuid
from pathlib import Path
from urllib.parse import unquote, urlparse

GENERATOR_VERSION = "0.3.0"
PROJECT_LICENSE = "LicenseRef-BY-NC-SA-NCA-1.0"


def prop(name: str, value: object) -> dict[str, str]:
    return {"name": name, "value": str(value)}


def parse_pub_lock(path: Path) -> tuple[dict[str, dict[str, str]], dict[str, str]]:
    """解析 pubspec.lock 的固定缩进结构，避免引入 YAML 依赖。"""
    if not path.is_file():
        raise ValueError(f"缺少必需的 Dart 锁文件: {path.as_posix()}")
    packages: dict[str, dict[str, str]] = {}
    sdks: dict[str, str] = {}
    current: str | None = None
    in_sdks = False
    for line in path.read_text(encoding="utf-8").splitlines():
        if line == "packages:":
            in_sdks = False
            continue
        if line == "sdks:":
            current = None
            in_sdks = True
            continue
        if in_sdks:
            match = re.match(r'^  ([^:]+):\s*["\']?([^"\']+)["\']?\s*$', line)
            if match:
                sdks[match.group(1)] = match.group(2)
            continue
        match = re.match(r"^  ([^\s][^:]*):\s*$", line)
        if match:
            current = match.group(1)
            if current in packages:
                raise ValueError(f"Dart 锁文件包含重复包条目: {current}")
            packages[current] = {}
            continue
        if current is None:
            continue
        for key, pattern in (
            ("dependency", r"^    dependency:\s*(.+?)\s*$"),
            ("source", r"^    source:\s*(.+?)\s*$"),
            ("version", r'^    version:\s*["\']?([^"\']+?)["\']?\s*$'),
            ("sha256", r'^      sha256:\s*["\']?([^"\']+?)["\']?\s*$'),
        ):
            found = re.match(pattern, line)
            if found:
                packages[current][key] = found.group(1).strip('"\'')
                break
    malformed = [
        name for name, data in packages.items()
        if not data.get("version") or not data.get("source") or not data.get("dependency")
    ]
    if malformed:
        raise ValueError("Dart 锁文件包缺少 dependency/source/version: " + ", ".join(sorted(malformed)))
    if any(p["dependency"] not in {"direct main", "direct dev", "transitive"} for p in packages.values()):
        raise ValueError("Dart 锁文件包含未支持的依赖分类")
    if not packages:
        raise ValueError("Dart 锁文件没有可用 package 条目")
    return packages, sdks


def parse_package_graph(
    path: Path, app_name: str, app_version: str, lock: dict[str, dict[str, str]]
) -> dict[str, set[str]]:
    """只接受与当前应用及锁文件一致、从应用根可达的依赖图。"""
    try:
        document = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        raise ValueError("缺少或无法解析 package_graph.json") from None
    if not isinstance(document, dict) or document.get("roots") != [app_name]:
        raise ValueError("应用根不一致")
    if not isinstance(document.get("packages"), list) or app_name in lock:
        raise ValueError("包集合无效")
    versions = {name: data["version"] for name, data in lock.items()} | {app_name: app_version}
    graph: dict[str, set[str]] = {}
    for package in document["packages"]:
        name = package.get("name") if isinstance(package, dict) else None
        if not isinstance(name, str) or name not in versions or name in graph:
            raise ValueError("包集合与锁文件不符或存在重复包")
        if package.get("version") != versions[name]:
            raise ValueError("包版本不一致")
        if "dependencies" not in package:
            raise ValueError("缺少依赖列表")
        graph[name] = set()
        for field, category in (("dependencies", "direct main"), ("devDependencies", "direct dev")):
            values = package.get(field, [])
            if not isinstance(values, list) or any(
                not isinstance(item, str) or item not in lock or item == name for item in values
            ):
                raise ValueError("依赖列表无效或引用不存在")
            if name == app_name:
                expected = {key for key, data in lock.items() if data["dependency"] == category}
                if set(values) != expected:
                    raise ValueError("直接依赖分类与锁文件不一致")
            graph[name].update(values)
    if graph.keys() != versions.keys():
        raise ValueError("包集合与锁文件不一致")
    seen: set[str] = set()
    pending = [app_name]
    while pending:
        name = pending.pop()
        if name not in seen:
            seen.add(name)
            pending.extend(graph[name] - seen)
    if seen != graph.keys():
        raise ValueError("存在从应用根不可达的包")
    return graph


def parse_gradle_declarations(settings: Path, wrapper: Path) -> list[tuple[str, str, str]]:
    result: list[tuple[str, str, str]] = []
    if settings.is_file():
        text = settings.read_text(encoding="utf-8")
        result.extend(
            (plugin, version, "plugin")
            for plugin, version in re.findall(
                r'id\("([^"]+)"\)\s+version\s+"([^"]+)"', text
            )
        )
    if wrapper.is_file():
        text = wrapper.read_text(encoding="utf-8")
        match = re.search(r"gradle-([0-9][^-/]*)-(?:all|bin)\.zip", text)
        if match:
            result.append(("org.gradle:gradle", match.group(1), "wrapper"))
    return result


def parse_yaml_scalar(path: Path, key: str, default: str) -> str:
    if not path.is_file():
        return default
    match = re.search(rf"(?m)^{re.escape(key)}:[ \t]*([^#\r\n]+?)[ \t]*$", path.read_text(encoding="utf-8"))
    return match.group(1).strip().strip('"\'') if match else default


def license_matches(text: str) -> set[str]:
    """只认独立标题或特征条款组合，正文提到其他包的许可不算声明。"""
    lines = text.lstrip("\ufeff").casefold()
    headings = {
        "MIT": r"(?:the )?mit license(?: \(mit\))?",
        "Apache-2.0": r"apache license,?\s+(?:version\s+)?2\.0(?:, january 2004)?",
        "BSD-3-Clause": r"bsd 3-clause license",
        "BSD-2-Clause": r"bsd 2-clause license",
        "ISC": r"isc license(?: \(isc\))?",
    }
    found = {
        key for key, pattern in headings.items()
        if re.search(rf"(?m)^[ \t#]*{pattern}[ \t\r]*$", lines)
    }
    flat = " ".join(lines.split())
    if all(term in flat for term in (
        "redistribution and use in source and binary forms, with or without modification, are permitted",
        "redistributions of source code must retain the above copyright notice",
        "redistributions in binary form must reproduce the above copyright notice",
        "neither the name of", "may be used to endorse or promote products derived from this software",
        "without specific prior written permission", "this software is provided by", "as is",
        "in no event shall", "be liable for any direct, indirect, incidental, special, exemplary, or consequential damages",
    )) and "advertising materials" not in flat:
        found.add("BSD-3-Clause")
    if all(term in flat for term in (
        "permission is hereby granted, free of charge, to any person obtaining a copy",
        "to use, copy, modify, merge, publish, distribute, sublicense, and/or sell",
        "the above copyright notice and this permission notice shall be included",
        "the software is provided", "without warranty of any kind", "in no event shall",
        "arising from, out of or in connection with the software",
    )):
        found.add("MIT")
    return found


def local_license_evidence(package_config: Path, name: str, version: str) -> tuple[str | None, list[dict[str, str]]]:
    """仅从 package_config 指向的同名版本缓存目录读取许可证证据。"""
    if not package_config.is_file():
        return None, []
    try:
        document = json.loads(package_config.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None, []
    if not isinstance(document, dict) or not isinstance(document.get("packages"), list):
        return None, []
    candidate: Path | None = None
    for package in document["packages"]:
        if not isinstance(package, dict) or package.get("name") != name:
            continue
        if not isinstance(package.get("rootUri"), str):
            return None, []
        try:
            parsed = urlparse(package["rootUri"])
        except ValueError:
            return None, []
        if parsed.scheme not in ("", "file") or parsed.netloc or parsed.query or parsed.fragment:
            continue
        raw_path = unquote(parsed.path)
        if raw_path.startswith("//") or "\\" in raw_path or "\0" in raw_path:
            return None, []
        if os.name == "nt" and re.match(r"^/[A-Za-z]:/", raw_path):
            raw_path = raw_path[1:]
        candidate = package_config.parent / raw_path
        if candidate.name != f"{name}-{version}":
            candidate = None
        break
    if candidate is None:
        return None, []
    evidence: list[dict[str, str]] = []
    matches: set[str] = set()
    pubspec = candidate / "pubspec.yaml"
    if pubspec.is_file():
        for line in pubspec.read_text(encoding="utf-8").splitlines():
            match = re.match(r"^license:\s*([^#]+?)\s*$", line)
            if match:
                candidate_value = match.group(1).strip().strip('"\'')
                if candidate_value in {"MIT", "Apache-2.0", "BSD-2-Clause", "BSD-3-Clause", "ISC"}:
                    matches.add(candidate_value)
                    evidence.append(prop("org.puretransit.license-evidence", "pubspec.yaml:license"))
                break
    for filename in ("LICENSE", "LICENSE.md", "COPYING", "NOTICE"):
        license_file = candidate / filename
        if not license_file.is_file():
            continue
        content = license_file.read_bytes()
        digest = hashlib.sha256(content).hexdigest()
        evidence.extend(
            [
                prop("org.puretransit.license-evidence", f"package-cache:{filename}"),
                prop("org.puretransit.license-evidence-sha256", digest),
            ]
        )
        if filename != "NOTICE":
            matches.update(license_matches(content.decode("utf-8", errors="replace")))
        break
    return (next(iter(matches)) if len(matches) == 1 else None), evidence


def license_object(value: str | None) -> dict[str, object]:
    if not value:
        return {"license": {"name": "UNKNOWN"}}
    # 只有单个常见 SPDX 标识才写 id；自由文本写 name，避免伪造 SPDX。
    known = {"MIT", "Apache-2.0", "BSD-2-Clause", "BSD-3-Clause", "ISC"}
    return {"license": {"id": value}} if value in known else {"license": {"name": value}}


def make_component(ref: str, name: str, version: str, kind: str, source: str, license_value: str | None, properties: list[dict[str, str]]) -> dict[str, object]:
    return {
        "type": kind,
        "bom-ref": ref,
        "name": name,
        "version": version,
        "licenses": [license_object(license_value)],
        "properties": [prop("org.puretransit.evidence.source", source), *properties],
    }


def project_license(root: Path) -> str | None:
    """只认可项目声明和许可文本共同确认的标识，不传递给第三方。"""
    license_file, notice = root / "LICENSE", root / "NOTICE"
    if not license_file.is_file() or not notice.is_file():
        return None
    if PROJECT_LICENSE not in license_file.read_text(encoding="utf-8").splitlines():
        return None
    declaration = rf"(?m)^自定义标识：`?{re.escape(PROJECT_LICENSE)}`?(?:。|$)"
    return PROJECT_LICENSE if re.search(declaration, notice.read_text(encoding="utf-8")) else None


def build_bom(root: Path, *, require_dart_graph: bool = False) -> dict[str, object]:
    root = root.resolve()
    components: dict[str, dict[str, object]] = {}
    edges: dict[str, set[str]] = {}
    missing: list[str] = []

    app_pubspec = root / "app/pubspec.yaml"
    app_name = parse_yaml_scalar(app_pubspec, "name", "puretransit")
    app_version = parse_yaml_scalar(app_pubspec, "version", "UNKNOWN")
    root_ref = f"application:{app_name}@{app_version}"
    declared = project_license(root)
    root_properties = [
        prop("org.puretransit.dependency-kind", "root"),
        prop("org.puretransit.license-status", "project-declared" if declared else "unknown"),
    ]
    if declared:
        root_properties.append(prop("org.puretransit.license-evidence", "LICENSE + NOTICE"))
    components[root_ref] = make_component(
        root_ref, app_name, app_version, "application", "app/pubspec.yaml", declared, root_properties
    )

    lock_path = root / "app/pubspec.lock"
    lock, _sdks = parse_pub_lock(lock_path)
    package_config = root / "app/.dart_tool/package_config.json"
    dart_refs = {app_name: root_ref}
    for name, data in sorted(lock.items()):
        source = data["source"]
        version = data["version"]
        dependency = data["dependency"]
        if source == "sdk":
            dependency_kind, kind = "sdk", "framework"
            license_value, evidence = None, []
        elif dependency == "direct main":
            dependency_kind, kind = "direct-runtime", "library"
            license_value, evidence = local_license_evidence(package_config, name, version)
        elif dependency == "direct dev":
            dependency_kind, kind = "direct-development", "library"
            license_value, evidence = local_license_evidence(package_config, name, version)
        else:
            dependency_kind, kind = "transitive", "library"
            license_value, evidence = local_license_evidence(package_config, name, version)
        ref = f"dart:{name}@{version}"
        properties = [
            prop("org.puretransit.dependency-kind", dependency_kind),
            prop("org.puretransit.lock-dependency-class", dependency),
            prop("org.puretransit.resolution-status", "locked"),
            prop("org.puretransit.package-source", source),
            prop("org.puretransit.license-status", "identified-local" if license_value else "unknown"),
            *evidence,
        ]
        if source == "sdk" and version == "0.0.0":
            properties.append(prop("org.puretransit.version-kind", "sdk-lock-marker"))
        if data.get("sha256"):
            properties.append(prop("org.puretransit.integrity-sha256", data["sha256"]))
        components[ref] = make_component(ref, name, version, kind, "app/pubspec.lock", license_value, properties)
        dart_refs[name] = ref
    try:
        graph = parse_package_graph(
            root / "app/.dart_tool/package_graph.json", app_name, app_version, lock
        )
    except ValueError as error:
        reason = f"Dart 依赖图无效：{error}"
        if require_dart_graph:
            raise ValueError(reason) from None
        missing.append(reason + "，不输出 Dart 依赖关系")
    else:
        # 确认过的叶节点保留空列表，未解析的组件不产生依赖行。
        for name, children in graph.items():
            edges[dart_refs[name]] = {dart_refs[child] for child in children}

    settings = root / "app/android/settings.gradle.kts"
    wrapper = root / "app/android/gradle/wrapper/gradle-wrapper.properties"
    declarations = parse_gradle_declarations(settings, wrapper)
    gradle_ref = "framework:android-build@declared"
    components[gradle_ref] = make_component(gradle_ref, "puretransit-android-build", "UNKNOWN", "framework", "app/android/settings.gradle.kts", None, [prop("org.puretransit.dependency-kind", "build-tooling"), prop("org.puretransit.resolution-status", "declarations-only"), prop("org.puretransit.license-status", "unknown")])
    if not declarations:
        missing.append("Gradle settings/wrapper 声明未发现")
    for name, version, source_kind in declarations:
        source = "app/android/settings.gradle.kts" if source_kind == "plugin" else "app/android/gradle/wrapper/gradle-wrapper.properties"
        ref = f"gradle:{name}@{version}"
        components[ref] = make_component(ref, name, version, "library", source, None, [prop("org.puretransit.dependency-kind", "direct-build-tool"), prop("org.puretransit.resolution-status", "declared"), prop("org.puretransit.license-status", "unknown")])
        edges.setdefault(gradle_ref, set()).add(ref)
    missing.append("Gradle 传递依赖解析清单未提供；仅列明构建工具声明")

    dependency_rows = [
        {"ref": ref, "dependsOn": sorted(children)}
        for ref, children in sorted(edges.items())
    ]
    component_keys = sorted(components)
    missing_text = "; ".join(missing) if missing else "none"
    all_components = [components[key] for key in component_keys]
    license_unknown = sum(
        1
        for item in all_components
        if any(
            license_item.get("license", {}).get("name") == "UNKNOWN"
            for license_item in item.get("licenses", [])
        )
    )
    bom = {
        "bomFormat": "CycloneDX",
        "specVersion": "1.5",
        "version": 1,
        "metadata": {
            "tools": [{"vendor": "PureTransit", "name": "generate_sbom.py", "version": GENERATOR_VERSION}],
            "component": components[root_ref],
            "properties": [
                prop("org.puretransit.generator-version", GENERATOR_VERSION),
                prop("org.puretransit.scope", "client"),
                prop("org.puretransit.network-access", "disabled"),
                prop("org.puretransit.vulnerability-status", "not-assessed"),
                prop("org.puretransit.license-evidence", "项目声明与本地包许可证据；无法确认时标为 UNKNOWN"),
                prop("org.puretransit.license-unknown-count", license_unknown),
                prop("org.puretransit.component-count", len(components)),
                prop("org.puretransit.missing-inputs", missing_text),
            ],
        },
        "components": [components[key] for key in component_keys if key not in (root_ref,)],
        "dependencies": dependency_rows,
    }
    # 组件名不变时，许可或依赖边的变化也应产生不同的清单标识。
    content = json.dumps(bom, sort_keys=True, separators=(",", ":"))
    bom["serialNumber"] = uuid.uuid5(uuid.NAMESPACE_URL, content).urn
    return bom


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="生成纯本地 CycloneDX JSON SBOM")
    parser.add_argument("--root", type=Path, default=Path.cwd(), help="仓库根目录，默认当前目录")
    parser.add_argument("--output", type=Path, required=True, help="输出 JSON 文件")
    parser.add_argument("--require-dart-graph", action="store_true", help="Dart 依赖图缺失或失配时停止生成")
    args = parser.parse_args(argv)
    root = args.root.resolve()
    output = args.output if args.output.is_absolute() else root / args.output
    try:
        bom = build_bom(root, require_dart_graph=args.require_dart_graph)
    except ValueError as error:
        parser.error(str(error))
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(bom, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    print(f"生成 CycloneDX SBOM：含主应用共 {len(bom['components']) + 1} 个节点（仅本地输入）")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
