"""在公开检出目录检查管道边界、公开文档、ADR 和首页插图。"""

import argparse
import re
from pathlib import Path
from urllib.parse import urlsplit


ROOT = Path(__file__).resolve().parents[1]
DOCUMENTS = """
README.md LICENSE NOTICE ATTRIBUTION.md AGENTS.md CONTRIBUTING.md SECURITY.md
SUPPORT.md CODE_OF_CONDUCT.md CHANGELOG.md PRIVACY.md pipeline/README.md
docs/README.md docs/PRODUCT.md docs/ARCHITECTURE.md docs/DATA-CONTRACT.md
docs/ETA.md docs/MAP.md docs/ERRORS.md docs/ROADMAP.md docs/GLOSSARY.md
docs/UI-DESIGN.md docs/RIDER-GUIDE.md docs/RELEASE.md docs/RELEASE_SIGNING.md
docs/WORKFLOWS.md docs/ai/CONVENTIONS.md docs/ai/README.md docs/ai/notes/README.md
.github/PULL_REQUEST_TEMPLATE.md .github/ISSUE_TEMPLATE/config.yml
""".split()


def check_pipeline(root: Path) -> list[str]:
    # 检查实际检出内容，不能拿忽略规则当作发布清单。也不读取多余文件的内容。
    folder = root / "pipeline"
    readme = folder / "README.md"
    if folder.is_symlink() or not folder.is_dir():
        return ["缺少真实的 pipeline 目录"]
    if readme.is_symlink() or not readme.is_file() or not readme.stat().st_size:
        return ["pipeline/README.md 缺失、为空或是符号链接"]
    if {item.name for item in folder.iterdir()} != {"README.md"}:
        return ["公开检出目录的 pipeline/ 只允许 README.md"]
    return []


def check_docs(root: Path) -> list[str]:
    errors = []
    for rel in DOCUMENTS:
        path = root / rel
        if not path.is_file() or path.is_symlink() or not path.stat().st_size:
            errors.append(f"缺少非空文档：{rel}")
    ids = sorted(int(p.name[:4]) for p in (root / "docs/adr").glob("[0-9][0-9][0-9][0-9]-*.md")
                 if p.is_file() and p.stat().st_size)
    if len(ids) < 14 or ids != list(range(1, len(ids) + 1)):
        errors.append("ADR 至少 14 份，编号必须从 0001 起连续且唯一")
    if errors:
        return errors

    home = (root / "README.md").read_text(encoding="utf-8")
    images = set(re.findall(r'<(?:img|source)\b[^>]*?\bsrc(?:set)?="([^"]+)"', home))
    if not any(rel.startswith("docs/images/readme/") for rel in images):
        errors.append("首页缺少图文预览")
    for rel in sorted(images):
        # 外部 HTTPS 徽章不属于检出目录。离线检查不访问外站，也不保证其可用性。
        try:
            url = urlsplit(rel)
            if url.scheme == "https" and url.hostname and not any(c.isspace() for c in url.netloc):
                continue
        except ValueError:
            errors.append(f"首页图片地址无效：{rel}")
            continue
        if url.scheme or url.netloc or rel.startswith(("/", "\\")):
            errors.append(f"首页图片地址无效：{rel}")
            continue
        path = root / rel
        if not path.resolve().is_relative_to(root) or not path.is_file() or not path.stat().st_size:
            errors.append(f"首页图片无效：{rel}")
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pipeline", action="store_true", help="只在公开检出目录执行管道白名单检查")
    parser.add_argument("--docs", action="store_true", help="检查公开文档与首页插图")
    args = parser.parse_args()
    if not (args.pipeline or args.docs):
        parser.error("请指定 --pipeline 或 --docs")
    errors = []
    if args.pipeline:
        errors.extend(check_pipeline(ROOT))
    if args.docs:
        errors.extend(check_docs(ROOT))
    if errors:
        print("\n".join(errors))
        return 1
    print("公开文件检查通过：", "管道目录" if args.pipeline else "", "文档和插图" if args.docs else "")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
