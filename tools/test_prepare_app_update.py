"""只用合成字节验证应用更新元数据，不上传、不需要签名凭据。"""

import unittest
from pathlib import Path
from unittest.mock import patch
import hashlib
import io
import zipfile

from prepare_app_update import build_manifest


class AppReleaseTest(unittest.TestCase):
    @staticmethod
    def apk_bytes(*abis):
        stream = io.BytesIO()
        with zipfile.ZipFile(stream, 'w') as archive:
            for abi in abis:
                for lib in ['libapp.so', 'libflutter.so', 'libsqlite3.so']:
                    archive.writestr(f'lib/{abi}/{lib}', b'example')
            # 部分插件附带额外 ABI 的辅助库；不能把它当作另一套 Flutter 应用。
            archive.writestr('lib/x86_64/libdartjni.so', b'helper')
        return stream.getvalue()

    def test_exact_metadata(self):
        payload = self.apk_bytes('arm64-v8a')
        with patch.object(Path, 'open', side_effect=lambda *_: io.BytesIO(payload)):
            result = build_manifest(Path('puretransit-release-v0.1.1.apk'), '0.1.1', ' 升级说明 ')
        self.assertEqual(result, {
            'version': '0.1.1', 'size': len(payload), 'notes': '升级说明',
            'sha256': hashlib.sha256(payload).hexdigest(),
        })

    def test_wrong_abis_and_non_apk(self):
        for data in (b'not an apk', self.apk_bytes('x86_64'),
                     self.apk_bytes('arm64-v8a', 'x86_64', 'armeabi-v7a')):
            with self.subTest(size=len(data)), patch.object(Path, 'open', side_effect=lambda *_: io.BytesIO(data)):
                with self.assertRaises(ValueError):
                    build_manifest(Path('puretransit-release-v0.1.1.apk'), '0.1.1', '')

    def test_size_budget(self):
        payload = self.apk_bytes('arm64-v8a')
        with patch.object(Path, 'open', side_effect=lambda *_: io.BytesIO(payload)), \
             patch('prepare_app_update.APK_BUDGET', len(payload), create=True):
            with self.assertRaisesRegex(ValueError, '30 MB'):
                build_manifest(Path('puretransit-release-v0.1.1.apk'), '0.1.1', '')

    def test_wrong_version_or_filename(self):
        for version in ['0.1.1+2', 'v0.1.1', '0.1.1-rc', '01.0.0', '0.1', '../1']:
            with self.subTest(version=version), self.assertRaises(ValueError):
                build_manifest(Path(f'puretransit-release-v{version}.apk'), version, '')
        with self.assertRaises(ValueError):
            build_manifest(Path('app-debug.apk'), '0.1.1', '')

    def test_empty_apk(self):
        with patch.object(Path, 'open', return_value=io.BytesIO()), self.assertRaises(ValueError):
            build_manifest(Path('puretransit-release-v0.1.1.apk'), '0.1.1', '')


if __name__ == '__main__':
    unittest.main()
