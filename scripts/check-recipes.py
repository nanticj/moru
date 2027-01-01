#!/usr/bin/env -S uv run --offline --no-python-downloads --no-config --quiet --no-project --managed-python --python >=3.15 python -S -E
# /// script
# requires-python = ">=3.15"
# dependencies = []
# ///
"""Check that the recipes of this repository's justfile and of
.moru/scripts/*.just stay short (`just check`), with the check every
repository's `just verify` runs on its own justfile
(.moru/scripts/moru_recipes.py); and that every script in scripts/,
.moru/scripts/ and tests/ (any file but the .md, .txt and .toml ones),
tracked or untracked and not ignored, holds at most moru_size.MAX_LINES
lines, counted as a member's check-size.py counts its files
(.moru/rules/code.md#code).

    scripts/check-recipes.py

Exit 1 on a finding, naming the file and recipe, or the file; 2 on an
argument (it takes none).
"""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / ".moru" / "scripts"))

import moru_conf
import moru_recipes
import moru_repo
import moru_size

ROOT = Path(__file__).resolve().parent.parent
SCRIPT_DIRS = ("scripts", ".moru/scripts", "tests")
NOT_SCRIPTS = (".md", ".txt", ".toml")


def recipe_files() -> list[Path]:
    """This repository's justfile and the shared recipe files."""
    return [ROOT / "justfile", *sorted((ROOT / ".moru" / "scripts").glob("*.just"))]


def long_scripts() -> list[str]:
    """The scripts over moru_size.MAX_LINES lines."""
    try:
        names = moru_repo.git_files(ROOT, *SCRIPT_DIRS)
    except OSError as error:
        return [f"git ls-files failed, so no script was counted: {error}"]
    problems = []
    for name in names:
        path = ROOT / name
        if name.endswith(NOT_SCRIPTS) or path.is_symlink() or not path.is_file():
            continue
        lines = moru_size.line_count(path)
        if lines > moru_size.MAX_LINES:
            problems.append(moru_size.too_long(name, lines))
    return problems


def main() -> int:
    moru_conf.no_arguments()
    problems = sorted(
        {
            problem
            for path in recipe_files()
            for problem in moru_recipes.findings(path, ROOT)
        }
    )
    problems += long_scripts()
    for problem in problems:
        print(f"check-recipes: {problem}", file=sys.stderr)
    if problems:
        return 1
    print(
        f"check-recipes: ok (shebang and [script] recipes within {moru_recipes.MAX_SHEBANG_LINES} lines, scripts within {moru_size.MAX_LINES})"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
