#!/usr/bin/env python3
"""prepare_pack_upload.py 的离线回归测试；不访问网络。"""

from __future__ import annotations

import hashlib
import importlib.util
import json
import tempfile
from pathlib import Path

MODULE_PATH = Path(__file__).with_name("prepare_pack_upload.py").resolve()
SPEC = importlib.util.spec_from_file_location("puretransit_prepare_pack_upload", MODULE_PATH)
if SPEC is None or SPEC.loader is None:
    raise RuntimeError("无法加载离线包上传目录生成器")
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


def write_fixture(src: Path, body: bytes = b'{"lines": []}') -> None:
    (src / "stats").mkdir(parents=True, exist_ok=True)
    (src / "routes.json").write_bytes(body)
    (src / "stats" / "punctuality.json").write_bytes(b"[]")
    manifest = {
        "version": "2026.12.26",
        "files": [
            {
                "path": "routes.json",
                "bytes": len(body),
                "sha256": hashlib.sha256(body).hexdigest(),
            },
            {
                "path": "stats/punctuality.json",
                "bytes": 2,
                "sha256": hashlib.sha256(b"[]").hexdigest(),
            },
        ],
    }
    (src / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")


def main() -> None:
    with tempfile.TemporaryDirectory(prefix="puretransit-pack-upload-") as tmp:
        root = Path(tmp)
        src = root / "src"
        write_fixture(src)

        # 1. 绝对域名模式：manifestUrl 指向自定义域名，含子前缀与非 ASCII 转义
        out1 = root / "out1"
        latest1 = MODULE.prepare_upload(
            src, out1, public_base_url="https://pack.example.com", prefix="bus/离线"
        )
        assert latest1["version"] == "2026.12.26"
        assert latest1["manifestUrl"].startswith("https://pack.example.com/bus/%E7%A6%BB%E7%BA%BF/v1/manifest.json")
        assert (out1 / "latest.json").is_file()
        assert (out1 / "bus" / "离线" / "v1" / "manifest.json").is_file()
        assert (out1 / "bus" / "离线" / "v1" / "stats" / "punctuality.json").is_file()
        plan = json.loads((out1 / "upload_manifest.json").read_text(encoding="utf-8"))
        assert plan["pack_manifest_url_config"].endswith("/bus/%E7%A6%BB%E7%BA%BF/latest.json")
        assert plan["upload_order"][-1]["object_key"] == "bus/离线/latest.json"
        assert plan["upload_order"][-1]["cache_control"] == "no-cache, max-age=0"

        # 2. 不传 public_base_url：生成相对路径，且 upload_manifest 的 config 字段为 None
        latest2 = MODULE.prepare_upload(src, root / "out2")
        assert latest2["manifestUrl"] == "v1/manifest.json"

        # 3. 非空目录拒绝覆盖
        try:
            MODULE.prepare_upload(src, root / "out2")
        except FileExistsError:
            pass
        else:
            raise AssertionError("非空输出目录应当拒绝覆盖")

        # 4. 文件在 manifest 签名生成后被篡改（大小或 SHA-256 不符）时必须拒绝
        bad_src = root / "bad_src"
        write_fixture(bad_src)
        (bad_src / "routes.json").write_bytes(b'{"lines": ["tampered"]}')
        try:
            MODULE.prepare_upload(bad_src, root / "out_bad")
        except ValueError as exc:
            assert "不符" in str(exc)
        else:
            raise AssertionError("SHA-256 不一致的源包不应通过")

        # 5. 非 HTTPS 与越界前缀拒绝
        for bad_url in ("http://pack.example.com", "https://pack.example.com/?x=1"):
            try:
                MODULE.https_base_url(bad_url, "--public-base-url")
            except ValueError:
                pass
            else:
                raise AssertionError(f"非法地址未拒绝：{bad_url}")
        for bad_prefix in ("../escape", "a/../b"):
            try:
                MODULE.normalize_prefix(bad_prefix)
            except ValueError:
                pass
            else:
                raise AssertionError(f"非法前缀未拒绝：{bad_prefix}")


if __name__ == "__main__":
    main()
    print("prepare_pack_upload 离线回归测试通过")
