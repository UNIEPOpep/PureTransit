"""从已由发布者核验的正式 APK 生成应用更新清单，不联网、不签名。"""

import argparse
import hashlib
import json
import re
import zipfile
from pathlib import Path


# 发布预算和客户端接收不可信响应的内存/磁盘上限是两种不同约束。
APK_BUDGET = 30_000_000


def build_manifest(apk: Path, version: str, notes: str) -> dict:
    if not re.fullmatch(r'(?:0|[1-9][0-9]{0,8})(?:\.(?:0|[1-9][0-9]{0,8})){2}', version):
        raise ValueError('版本名必须是三段数字，不带 v 前缀或构建号')
    if apk.name != f'puretransit-release-v{version}.apk':
        raise ValueError('文件名与正式版下载路径不一致')
    digest = hashlib.sha256()
    size = 0
    with apk.open('rb') as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b''):
            size += len(chunk)
            if size >= APK_BUDGET:
                raise ValueError('正式 APK 须小于 30 MB，请使用 --target-platform android-arm64')
            digest.update(chunk)
        if not size:
            raise ValueError('APK 不能为空')
        try:
            with zipfile.ZipFile(source) as archive:
                # 插件可能自带其它 ABI 的辅助库，检查真正承载应用的库。
                for library in ('libapp.so', 'libflutter.so', 'libsqlite3.so'):
                    paths = [p for p in archive.namelist() if p.startswith('lib/') and p.endswith('/' + library)]
                    if paths != [f'lib/arm64-v8a/{library}']:
                        raise ValueError('发布包架构不符，请使用 --target-platform android-arm64')
        except zipfile.BadZipFile as error:
            raise ValueError('无法读取 APK 文件目录') from error
    result = {'version': version, 'size': size, 'sha256': digest.hexdigest()}
    if notes.strip():
        if len(notes.strip()) > 600:
            raise ValueError('更新说明不能超过 600 个字符')
        result['notes'] = notes.strip()
    return result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('apk', type=Path, help='正式签名、校验后的 ARM64 APK')
    parser.add_argument('--version', required=True, help='应用版本名，如 0.1.1')
    parser.add_argument('--notes', default='', help='可选纯文本更新说明')
    parser.add_argument('--output', type=Path, required=True, help='新建清单的路径，不覆盖已有文件')
    args = parser.parse_args()
    try:
        result = build_manifest(args.apk, args.version, args.notes)
        with args.output.open('x', encoding='utf-8', newline='\n') as out:
            json.dump(result, out, ensure_ascii=False, indent=2)
            out.write('\n')
    except (OSError, ValueError) as error:
        parser.error(str(error))


if __name__ == '__main__':
    main()
