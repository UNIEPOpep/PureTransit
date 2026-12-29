"""首页图片检查的离线回归：外部徽章不是仓库文件。"""

import tempfile
import unittest
from pathlib import Path

from check_public import DOCUMENTS, check_docs


class HomepageImagesTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        for name in DOCUMENTS + [f"docs/adr/{n:04d}-test.md" for n in range(1, 15)]:
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("说明", encoding="utf-8")
        self.preview = self.root / "docs/images/readme/preview.webp"
        self.preview.parent.mkdir(parents=True)
        self.preview.write_bytes(b"preview")

    def check(self, html):
        (self.root / "README.md").write_text(html, encoding="utf-8")
        return check_docs(self.root)

    def test_external_badges_do_not_require_local_files(self):
        self.assertEqual(self.check(
            '<source srcset="docs/images/readme/preview.webp">'
            '<img src="https://badge.invalid/build.svg?branch=main">'
            '<img src="https://badge.invalid/License 1.0">'
        ), [])

    def test_badges_cannot_replace_local_previews(self):
        self.assertIn("首页缺少图文预览", self.check('<img src="https://badge.invalid/build.svg">'))

    def test_local_and_unsupported_references_still_fail(self):
        preview = '<img src="docs/images/readme/preview.webp">'
        (self.preview.parent / "empty.png").touch()
        for ref in ("docs/images/readme/empty.png", "missing.png", "../outside.png",
                    "http://badge.invalid/x", "https:///no-host", "//badge.invalid/image"):
            with self.subTest(ref=ref):
                self.assertTrue(self.check(preview + f'<source srcset="{ref}">'))


if __name__ == "__main__":
    unittest.main()
