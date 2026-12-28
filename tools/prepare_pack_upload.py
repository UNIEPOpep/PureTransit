#!/usr/bin/env python3
"""把本地离线静态包整理成可直接上传对象存储的目录，并生成 latest.json 与上传清单。

只做本地文件处理，不联网、不调用任何对象存储 API、不需要访问密钥：
- 默认读取 ``app/assets/staticpack/v1/``，保持 ``<prefix>/v1/...`` 相对结构复制到输出目录；
- 生成 ``latest.json``（客户端 ``PACK_MANIFEST_URL`` 指向的索引）和逐文件
  Content-Type / Cache-Control 上传参数表 ``upload_manifest.json``；
- 复制前先校验源包文件大小与 SHA-256，防止把残缺或手工改坏但签名未重打的目录传上去。
"""

from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import sys
from pathlib import Path, PurePosixPath
from urllib.parse import quote, urlparse

REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_SOURCE = REPO_ROOT / "app" / "assets" / "staticpack" / "v1"
DEFAULT_OUTPUT = REPO_ROOT / ".dsh-tmp" / "pack-upload"

CONTENT_TYPES = {
    ".json": "application/json; charset=utf-8",
}


def normalize_prefix(raw: str) -> str:
    """清理桶内前缀，例如 'packs/' → 'packs'；拒绝 .. 与反斜杠。"""
    cleaned = raw.strip().strip("/").replace("\\", "/")
    parts = [part for part in cleaned.split("/") if part]
    if any(part in (".", "..") for part in parts):
        raise ValueError(f"非法对象前缀：{raw!r}")
    return "/".join(parts)


def https_base_url(raw: str, option_name: str) -> str:
    """校验公开分发地址必须是合法 HTTPS 且不含查询串或片段。"""
    trimmed = raw.strip().rstrip("/")
    parsed = urlparse(trimmed)
    if parsed.scheme != "https" or not parsed.netloc or parsed.query or parsed.fragment:
        raise ValueError(f"{option_name} 必须是合法 https:// 地址且不带查询串：{raw!r}")
    return trimmed


def build_manifest_url(public_base_url: str, manifest_object_key: str) -> str:
    """按 URL 路径规则转义前缀中的非 ASCII 字符，生成 manifestUrl。"""
    quoted_key = "/".join(quote(part, safe="") for part in manifest_object_key.split("/"))
    return f"{public_base_url}/{quoted_key}"


def prepare_upload(
    source_dir: Path,
    output_dir: Path,
    *,
    public_base_url: str | None = None,
    prefix: str = "",
) -> dict[str, object]:
    """复制离线包并写出 latest.json 与 upload_manifest.json，返回 latest.json 内容。

    public_base_url 为空时 latest.json 的 manifestUrl 写成 ``v1/manifest.json`` 相对路径：
    客户端 ``_httpsUri(url, base: indexUri)`` 会按 latest.json 自身 URL 解析相对路径，
    前提是两者位于同一 HTTPS 域名下（见 remote_pack_updater.dart:140,275）。
    """
    src = source_dir.resolve()
    out = output_dir.resolve()
    manifest_path = src / "manifest.json"
    if not manifest_path.is_file():
        raise FileNotFoundError(f"源目录缺少 manifest.json：{src}")

    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    version = manifest.get("version")
    if not isinstance(version, str) or not version.strip():
        raise ValueError("manifest.json 缺少非空 version 字段")
    entries = manifest.get("files")
    if not isinstance(entries, list) or not entries:
        raise ValueError("manifest.json 的 files 为空或格式错误")

    clean_prefix = normalize_prefix(prefix)
    pack_prefix = f"{clean_prefix}/v1" if clean_prefix else "v1"

    # 先整体校验源包，再落盘，避免半途中止留下残缺目录。
    checked_files: list[dict[str, object]] = []
    for entry in entries:
        rel_raw = entry.get("path")
        if not isinstance(rel_raw, str) or not rel_raw:
            raise ValueError(f"manifest 中存在非法文件路径：{rel_raw!r}")
        rel = PurePosixPath(rel_raw)
        if rel.is_absolute() or ".." in rel.parts:
            raise ValueError(f"manifest 中存在越界路径：{rel_raw!r}")
        local_file = src.joinpath(*rel.parts)
        if not local_file.is_file():
            raise FileNotFoundError(f"manifest 声明的文件不存在：{rel.as_posix()}")
        data = local_file.read_bytes()
        if len(data) != entry.get("bytes"):
            raise ValueError(f"文件大小与 manifest 不符：{rel.as_posix()}")
        digest = hashlib.sha256(data).hexdigest()
        if digest != entry.get("sha256"):
            raise ValueError(f"文件 SHA-256 与 manifest 不符：{rel.as_posix()}")
        checked_files.append(
            {
                "local_path": rel.as_posix(),
                "object_key": f"{pack_prefix}/{rel.as_posix()}",
                "bytes": len(data),
                "sha256": digest,
                "content_type": CONTENT_TYPES.get(rel.suffix.lower(), "application/octet-stream"),
                # 包文件按内容寻址（文件名固定但每版全量覆盖或分版本目录），索引可短缓存
                "cache_control": "public, max-age=3600",
            }
        )

    # 包内文件本身不跨版本改名，若覆盖同一目录可缩短缓存；索引必须近乎不缓存以保证新版本及时下发。
    index_object_key = f"{clean_prefix}/latest.json" if clean_prefix else "latest.json"
    if public_base_url is not None:
        manifest_url = build_manifest_url(public_base_url, f"{pack_prefix}/manifest.json")
        index_url = build_manifest_url(public_base_url, index_object_key)
    else:
        manifest_url = f"{pack_prefix}/manifest.json"
        index_url = None

    latest = {"version": version, "manifestUrl": manifest_url}

    if out.exists() and any(out.iterdir()):
        raise FileExistsError(
            f"输出目录非空，为避免混入旧文件已拒绝写入：{out}\n"
            "请换一个 --output 目录，或手动清空该目录后重跑。"
        )
    pack_dest = out.joinpath(*PurePosixPath(pack_prefix).parts)
    for item in checked_files:
        rel = PurePosixPath(str(item["local_path"]))
        target = pack_dest.joinpath(*rel.parts)
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src.joinpath(*rel.parts), target)

    # 附带 manifest.json 本体（客户端先拉它再按 files[] 拉数据文件）。
    manifest_bytes = manifest_path.read_bytes()
    shutil.copy2(manifest_path, pack_dest / "manifest.json")
    upload_files = [
        {
            "local_file": (pack_dest / "manifest.json").relative_to(out).as_posix(),
            "object_key": f"{pack_prefix}/manifest.json",
            "bytes": len(manifest_bytes),
            "sha256": hashlib.sha256(manifest_bytes).hexdigest(),
            "content_type": "application/json; charset=utf-8",
            "cache_control": "public, max-age=300",
        },
    ]
    for item in checked_files:
        upload_files.append(
            {
                "local_file": f"{pack_prefix}/{item['local_path']}",
                **{k: item[k] for k in ("object_key", "bytes", "sha256", "content_type", "cache_control")},
            }
        )

    # latest.json 放在最后上传（先传完数据文件再切索引，避免客户端拉到新索引却 404 数据文件）。
    latest_bytes = (json.dumps(latest, ensure_ascii=False, indent=2) + "\n").encode("utf-8")
    (out / "latest.json").write_bytes(latest_bytes)
    upload_order = upload_files + [
        {
            "local_file": "latest.json",
            "object_key": index_object_key,
            "bytes": len(latest_bytes),
            "sha256": hashlib.sha256(latest_bytes).hexdigest(),
            "content_type": "application/json; charset=utf-8",
            "cache_control": "no-cache, max-age=0",
        }
    ]
    (out / "upload_manifest.json").write_text(
        json.dumps(
            {
                "version": version,
                "index_url": index_url,
                "pack_manifest_url_config": index_url,
                "note": "按 upload_order 顺序上传（latest.json 最后传）；无需上传 upload_manifest.json 本身。",
                "upload_order": upload_order,
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    return latest


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="生成离线数据包对象存储上传目录与 latest.json（纯本地）")
    parser.add_argument("--source", type=Path, default=DEFAULT_SOURCE, help="本地静态包目录（含 manifest.json）")
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT, help="输出目录（必须不存在或为空）")
    parser.add_argument(
        "--public-base-url",
        default=None,
        help="自定义域名或桶外网 HTTPS 根地址（如 https://pack.example.com 或 https://桶.cos...myqcloud.com）；"
        "不传则生成相对 manifestUrl，适合 latest.json 与 v1/ 同域名同前缀部署",
    )
    parser.add_argument(
        "--prefix",
        default="",
        help="对象存储桶内路径前缀（默认空，即桶根下放 latest.json 与 v1/）",
    )
    args = parser.parse_args(argv)
    try:
        base = https_base_url(args.public_base_url, "--public-base-url") if args.public_base_url else None
        latest = prepare_upload(
            args.source,
            args.output,
            public_base_url=base,
            prefix=args.prefix,
        )
    except (OSError, ValueError, json.JSONDecodeError) as exc:
        print(f"生成失败：{exc}", file=sys.stderr)
        return 1

    print(f"已生成上传目录：{args.output.resolve()}")
    print("latest.json 内容：")
    print(json.dumps(latest, ensure_ascii=False, indent=2))
    if args.public_base_url is None:
        print("提示：当前 manifestUrl 为相对路径，请把 latest.json 放在 v1/ 同级目录的 HTTPS 根下。")
    print(f"打包/上传顺序见：{args.output.resolve() / 'upload_manifest.json'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
