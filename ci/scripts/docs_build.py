#!/usr/bin/env python
# Copyright lowRISC and contributors (COSMIC project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

"""Build the documentation as an mdBook at book/.

Links to files outside doc/ are rewritten to SHA-pinned GitHub URLs on a
temporary copy of the sources; the source files are never modified.

    ci/scripts/docs_build.py          build to book/
    ci/scripts/docs_build.py -n       print what would run, run nothing
"""

import os
import os.path
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import lib

GITHUB_BLOB = "https://github.com/lowRISC/mocha/blob"

# Inline link: [text](url) or ![alt](url).
INLINE_LINK_RE = re.compile(r'(!?\[[^\]]*\])\(([^)]*)\)')
# Reference-style link definition: [ref]: url  (at start of line).
REF_DEF_RE = re.compile(r'^(\[[^\]]+\]:\s+)(\S+)', re.MULTILINE)


def git_sha() -> str:
    return subprocess.check_output(
        ["git", "rev-parse", "HEAD"],
        cwd=lib.REPO_TOP,
        text=True,
    ).strip()


def _repo_rel(url_path: str, file_in_doc: Path) -> str:
    """Repo-root-relative path for url_path.

    url_path is either a root-absolute path (/hw/...) or a relative path
    resolved from file_in_doc's location within the repo (doc/<file_in_doc>).
    Returns a normalised repo-root-relative path string.
    """
    if url_path.startswith("/"):
        return url_path.lstrip("/")
    # Relative: resolve from the file's directory within the repo.
    # file_in_doc is relative to doc/ root (e.g. ref/arch.md).
    file_repo_rel = Path("doc") / file_in_doc
    return os.path.normpath(str(file_repo_rel.parent / url_path))


def _outside_doc(repo_rel: str) -> bool:
    normalised = os.path.normpath(repo_rel)
    return not (normalised == "doc" or normalised.startswith("doc" + os.sep))


def rewrite_url(url: str, file_in_doc: Path, sha: str) -> str:
    """Return url rewritten to a GitHub blob URL if it exits doc/, else url."""
    if not url or url.startswith(("#", "http://", "https://", "mailto:")):
        return url

    path_part, _, anchor = url.partition("#")
    anchor_suffix = f"#{anchor}" if anchor else ""

    repo_rel = _repo_rel(path_part, file_in_doc)
    if not _outside_doc(repo_rel):
        return url

    return f"{GITHUB_BLOB}/{sha}/{repo_rel}{anchor_suffix}"


def rewrite_file(md_path: Path, tmp_root: Path, sha: str) -> None:
    """Rewrite out-of-doc links in one Markdown file, in place."""
    file_in_doc = md_path.relative_to(tmp_root)
    text = md_path.read_text(encoding="utf-8")

    def fix_inline(m: re.Match) -> str:
        return f"{m.group(1)}({rewrite_url(m.group(2), file_in_doc, sha)})"

    def fix_ref(m: re.Match) -> str:
        return f"{m.group(1)}{rewrite_url(m.group(2), file_in_doc, sha)}"

    new_text = INLINE_LINK_RE.sub(fix_inline, text)
    new_text = REF_DEF_RE.sub(fix_ref, new_text)
    if new_text != text:
        md_path.write_text(new_text, encoding="utf-8")


def inject_root_readme(repo_top: Path, tmp_doc: Path, sha: str) -> None:
    """Copy the repo root README.md into the temp doc dir with links rewritten.

    The root README uses doc/-prefixed paths (e.g. doc/img/mocha.svg) which
    resolve correctly on GitHub but need the doc/ prefix stripped for mdBook,
    since tmp_doc IS the doc/ source root.  Any other relative paths (hw/, sw/,
    etc.) are rewritten to SHA-pinned GitHub URLs as usual.
    """
    src = repo_top / "README.md"
    if not src.exists():
        return
    text = src.read_text(encoding="utf-8")

    def fix_url(url: str) -> str:
        if not url or url.startswith(("#", "http://", "https://", "mailto:")):
            return url
        path_part, _, anchor = url.partition("#")
        anchor_suffix = f"#{anchor}" if anchor else ""
        if path_part.startswith("doc/"):
            return path_part[len("doc/"):] + anchor_suffix
        return f"{GITHUB_BLOB}/{sha}/{path_part}{anchor_suffix}"

    def fix_inline(m: re.Match) -> str:
        return f"{m.group(1)}({fix_url(m.group(2))})"

    def fix_ref(m: re.Match) -> str:
        return f"{m.group(1)}{fix_url(m.group(2))}"

    text = INLINE_LINK_RE.sub(fix_inline, text)
    text = REF_DEF_RE.sub(fix_ref, text)
    (tmp_doc / "README.md").write_text(text, encoding="utf-8")


def inject_hw_file(repo_rel: Path, dest_in_doc: Path, repo_top: Path,
                   tmp_doc: Path, sha: str) -> None:
    """Copy a file from hw/ into the temp doc dir, rewriting relative links.

    All relative links in the source file point into hw/ (outside the book
    source), so they are all rewritten to SHA-pinned GitHub URLs.
    """
    src = repo_top / repo_rel
    if not src.exists():
        return
    text = src.read_text(encoding="utf-8")

    def fix_url(url: str) -> str:
        if not url or url.startswith(("#", "http://", "https://", "mailto:")):
            return url
        path_part, _, anchor = url.partition("#")
        anchor_suffix = f"#{anchor}" if anchor else ""
        resolved = os.path.normpath(str(repo_rel.parent / path_part))
        return f"{GITHUB_BLOB}/{sha}/{resolved}{anchor_suffix}"

    def fix_inline(m: re.Match) -> str:
        return f"{m.group(1)}({fix_url(m.group(2))})"

    def fix_ref(m: re.Match) -> str:
        return f"{m.group(1)}{fix_url(m.group(2))}"

    text = INLINE_LINK_RE.sub(fix_inline, text)
    text = REF_DEF_RE.sub(fix_ref, text)
    dest = tmp_doc / dest_in_doc
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(text, encoding="utf-8")


def main() -> None:
    args = lib.parser(__doc__).parse_args()

    sha = git_sha()
    doc_dir = lib.REPO_TOP / "doc"
    book_dir = lib.REPO_TOP / "book"

    if args.dry_run:
        print(f"# SHA: {sha}")
        print(f"# copy {doc_dir} → temp dir, rewrite links outside doc/")
        lib.run("mdbook", "build", "--dest-dir", str(book_dir),
                env={"MDBOOK_BOOK__SRC": "<tmp-doc>"}, dry_run=True)
        return

    with tempfile.TemporaryDirectory(prefix="mocha-docs-") as tmp:
        tmp_doc = Path(tmp) / "doc"
        shutil.copytree(doc_dir, tmp_doc)

        inject_root_readme(lib.REPO_TOP, tmp_doc, sha)
        inject_hw_file(
            Path("hw/top_chip/dv/README.md"), Path("dv/README.md"),
            lib.REPO_TOP, tmp_doc, sha,
        )

        for md_path in sorted(tmp_doc.rglob("*.md")):
            rewrite_file(md_path, tmp_doc, sha)

        lib.run(
            "mdbook", "build", "--dest-dir", str(book_dir),
            env={"MDBOOK_BOOK__SRC": str(tmp_doc)},
        )


if __name__ == "__main__":
    main()
