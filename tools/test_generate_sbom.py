#!/usr/bin/env python3
"""generate_sbom.py 的离线回归测试；不访问网络、不运行工程代码。"""

from __future__ import annotations

import importlib.util
import json
import tempfile
from contextlib import ExitStack
from pathlib import Path


MODULE_PATH = Path(__file__).with_name("generate_sbom.py").resolve()
SPEC = importlib.util.spec_from_file_location("puretransit_generate_sbom", MODULE_PATH)
if SPEC is None or SPEC.loader is None:
    raise RuntimeError("无法加载同目录的 SBOM 生成器")
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


def write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def fixture(stack: ExitStack) -> Path:
    root = Path(stack.enter_context(tempfile.TemporaryDirectory(prefix="puretransit-sbom-test-")))
    write(root / "app/pubspec.yaml", "name: puretransit\nversion: 0.1.0+1\n")
    write(root / "LICENSE", "示例项目许可\nLicenseRef-BY-NC-SA-NCA-1.0\n")
    write(root / "NOTICE", "自定义标识：LicenseRef-BY-NC-SA-NCA-1.0\n")
    write(
        root / "app/pubspec.lock",
        '''packages:
  dio:
    dependency: direct main
    description:
      name: dio
      sha256: abc
    source: hosted
    version: "5.0.0"
  test:
    dependency: direct dev
    description:
      name: test
      sha256: def
    source: hosted
    version: "1.0.0"
  transitive_pkg:
    dependency: transitive
    description:
      name: transitive_pkg
      sha256: ghi
    source: hosted
    version: "2.0.0"
  flutter:
    dependency: direct main
    source: sdk
    version: "0.0.0"
sdks:
  dart: ">=3.0.0 <4.0.0"
''',
    )
    write(
        root / "app/.dart_tool/package_graph.json",
        json.dumps(
            {
                "roots": ["puretransit"],
                "packages": [
                    {"name": "puretransit", "version": "0.1.0+1", "dependencies": ["dio", "flutter"], "devDependencies": ["test"]},
                    {"name": "dio", "version": "5.0.0", "dependencies": ["transitive_pkg"], "devDependencies": []},
                    {"name": "test", "version": "1.0.0", "dependencies": [], "devDependencies": []},
                    {"name": "transitive_pkg", "version": "2.0.0", "dependencies": [], "devDependencies": []},
                    {"name": "flutter", "version": "0.0.0", "dependencies": [], "devDependencies": []},
                ]
            }
        ),
    )
    cache = root / "cache/dio-5.0.0"
    write(cache / "pubspec.yaml", "name: dio\nversion: 5.0.0\nlicense: MIT\n")
    write(root / "cache/dio-5.0.0/LICENSE", "MIT License\n")
    write(root / "app/.dart_tool/package_config.json", json.dumps({"packages": [{"name": "dio", "rootUri": cache.as_uri()}]}))
    write(root / "app/android/settings.gradle.kts", 'plugins { id("com.android.application") version "9.1.0" apply false }\n')
    write(root / "app/android/gradle/wrapper/gradle-wrapper.properties", "distributionUrl=gradle-9.3.1-all.zip\n")
    return root


def properties(component: dict) -> dict[str, str]:
    return {p["name"].removeprefix("org.puretransit."): p["value"] for p in component["properties"]}


def run_tests(stack: ExitStack) -> None:
    root = fixture(stack)
    bom = MODULE.build_bom(root)
    assert bom["bomFormat"] == "CycloneDX"
    assert bom["specVersion"] == "1.5"
    refs = {item["bom-ref"]: item for item in bom["components"]}
    assert {"dart:dio@5.0.0", "dart:test@1.0.0", "dart:transitive_pkg@2.0.0"} <= refs.keys()
    assert refs["dart:dio@5.0.0"]["licenses"] == [{"license": {"id": "MIT"}}]
    assert any(p["value"] == "direct-development" for p in refs["dart:test@1.0.0"]["properties"] if p["name"] == "org.puretransit.dependency-kind")
    assert any(dep["ref"] == "dart:dio@5.0.0" and "dart:transitive_pkg@2.0.0" in dep["dependsOn"] for dep in bom["dependencies"])
    root_ref = "application:puretransit@0.1.0+1"
    root_row = next(dep for dep in bom["dependencies"] if dep["ref"] == root_ref)
    assert set(root_row["dependsOn"]) == {
        "dart:dio@5.0.0",
        "dart:test@1.0.0",
        "dart:flutter@0.0.0",
    }
    assert any(
        p["name"] == "org.puretransit.dependency-kind" and p["value"] == "sdk"
        for p in refs["dart:flutter@0.0.0"]["properties"]
    )
    assert any(
        p["name"] == "org.puretransit.lock-dependency-class" and p["value"] == "direct main"
        for p in refs["dart:flutter@0.0.0"]["properties"]
    )
    project_roots = [bom["metadata"]["component"]] + [
        component for component in bom["components"] if component["type"] == "application"
    ]
    assert [component["name"] for component in project_roots] == ["puretransit"]
    for component in project_roots:
        # 自定义许可不属于 SPDX 标准清单，使用 name 而非 id。
        assert component["licenses"] == [{"license": {"name": "LicenseRef-BY-NC-SA-NCA-1.0"}}]
        assert properties(component)["license-evidence"] == "LICENSE + NOTICE"
        assert any(
            p["name"] == "org.puretransit.license-status" and p["value"] == "project-declared"
            for p in component["properties"]
        )
    assert "gradle:com.android.application@9.1.0" in refs
    assert "gradle:org.gradle:gradle@9.3.1" in refs
    serialized = json.dumps(bom, ensure_ascii=False)
    assert "C:\\Users" not in serialized and "/Users/" not in serialized
    assert "https://" not in serialized and "http://" not in serialized
    metadata = {p["name"]: p["value"] for p in bom["metadata"]["properties"]}
    assert metadata["org.puretransit.network-access"] == "disabled"
    assert metadata["org.puretransit.vulnerability-status"] == "not-assessed"
    assert metadata["org.puretransit.scope"] == "client"
    # 本地恰好有其他项目声明时，公开版清单也只能描述客户端。
    write(root / "pipeline/pyproject.toml", "not-valid-toml")
    write(root / "pipeline/requirements.txt", "demo @ file:private-build-input\n")
    assert MODULE.build_bom(root, require_dart_graph=True) == bom

    mismatch_root = fixture(stack)
    graph_path = mismatch_root / "app/.dart_tool/package_graph.json"
    graph = json.loads(graph_path.read_text(encoding="utf-8"))
    next(package for package in graph["packages"] if package["name"] == "transitive_pkg")["version"] = "9.9.9"
    graph_path.write_text(json.dumps(graph), encoding="utf-8")
    mismatch_bom = MODULE.build_bom(mismatch_root)
    mismatch_dependencies = mismatch_bom["dependencies"]
    assert not any(
        row["ref"].startswith("dart:")
        or any(ref.startswith("dart:") for ref in row["dependsOn"])
        for row in mismatch_dependencies
    )
    mismatch_metadata = {p["name"]: p["value"] for p in mismatch_bom["metadata"]["properties"]}
    assert "版本不一致" in mismatch_metadata["org.puretransit.missing-inputs"]

    invalid_lock = mismatch_root / "invalid.lock"
    write(invalid_lock, "packages:\n  broken:\n    source: hosted\n    version: 1.0.0\n")
    try:
        MODULE.parse_pub_lock(invalid_lock)
    except ValueError as error:
        assert "dependency" in str(error)
    else:
        raise AssertionError("缺失 dependency 的锁文件必须拒绝")

    duplicate_lock = mismatch_root / "duplicate.lock"
    write(
        duplicate_lock,
        "packages:\n"
        "  duplicate:\n    dependency: transitive\n    source: hosted\n    version: 1.0.0\n"
        "  duplicate:\n    dependency: transitive\n    source: hosted\n    version: 2.0.0\n",
    )
    try:
        MODULE.parse_pub_lock(duplicate_lock)
    except ValueError as error:
        assert "重复包" in str(error)
    else:
        raise AssertionError("重复包条目必须拒绝")

    assert all("LicenseRef-" not in str(x) for x in bom["components"] if x["type"] != "application")
    write(root / "NOTICE", "另有许可，不能由单个文件推断。")
    unmarked = MODULE.build_bom(root)
    assert properties(unmarked["metadata"]["component"])["license-status"] == "unknown"
    assert unmarked["serialNumber"] != bom["serialNumber"]
    assert properties(refs["dart:flutter@0.0.0"])["version-kind"] == "sdk-lock-marker"

    # 确认过的叶节点应有空列表，未知的传递关系不生成行。
    rows = {r["ref"]: r["dependsOn"] for r in bom["dependencies"]}
    assert rows.get("dart:transitive_pkg@2.0.0") == [] and "gradle:org.gradle:gradle@9.3.1" not in rows
    graph_path = root / "app/.dart_tool/package_graph.json"
    original = graph_path.read_text(encoding="utf-8")
    for invalid in ("断开", "错根", "分类互换", "错类型", "悬空"):
        graph = json.loads(original)
        app, direct = graph["packages"][:2]
        if invalid == "断开":
            direct["dependencies"] = []
        elif invalid == "错根":
            graph["roots"] = ["dio"]
        elif invalid == "分类互换":
            app["dependencies"], app["devDependencies"] = app["devDependencies"], app["dependencies"]
        elif invalid == "错类型":
            direct["devDependencies"] = None
        else:
            direct["dependencies"].append("missing")
        write(graph_path, json.dumps(graph))
        partial = MODULE.build_bom(root)
        assert not any(r["ref"].startswith("dart:") or r["ref"] == root_ref for r in partial["dependencies"]), invalid
        assert "依赖图" in properties(partial["metadata"])["missing-inputs"]
        try:
            MODULE.build_bom(root, require_dart_graph=True)
        except ValueError as error:
            assert "依赖图" in str(error)
        else:
            raise AssertionError(f"CI 不得上传无效的 Dart 依赖图：{invalid}")
    write(graph_path, original)
    assert MODULE.build_bom(root, require_dart_graph=True) == unmarked

    # 相对地址以配置文件为基准；条款换行或缺标题不等于缺少证据。
    license_path = root / "cache/test-1.0.0/LICENSE"
    config = root / "app/.dart_tool/package_config.json"
    write(config, json.dumps({"packages": [{"name": "test", "rootUri": "../../cache/test-1.0.0/"}]}))
    bsd = (
        "Redistribution and use in source and binary forms, with or without\nmodification, "
        "are permitted provided that the following conditions are met:\n"
        "* Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.\n"
        "* Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation and/or other materials provided with the distribution.\n"
        "* Neither the name of Example nor the names of its contributors may be used to endorse "
        "or promote products derived from this software without specific prior written permission.\n"
        'THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES ARE DISCLAIMED.\n'
        "IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES."
    )
    for text, expected in [(bsd, "BSD-3-Clause"), ("See MIT License in another package", None),
                           ("MIT License\nApache License, Version 2.0", None), (bsd[:300], None)]:
        write(license_path, text)
        value, evidence = MODULE.local_license_evidence(config, "test", "1.0.0")
        assert value == expected and any(p["name"].endswith("sha256") for p in evidence)
    write(config, json.dumps({"packages": [None]}))
    assert MODULE.local_license_evidence(config, "test", "1.0.0") == (None, [])


if __name__ == "__main__":
    with ExitStack() as stack:
        run_tests(stack)
    print("generate_sbom 离线回归测试通过")
