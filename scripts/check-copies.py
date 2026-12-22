#!/usr/bin/env -S uv run --offline --no-python-downloads --no-config --quiet --no-project --managed-python --python >=3.15 python -S -E
# /// script
# requires-python = ">=3.15"
# dependencies = []
# ///
"""Check the facts this repository must write in more than one place
(.moru/rules/documentation.md#principles, One fact, one place) against each
other (`just check`):

- the Members list of README.md and of llms.txt: the same items in the
  same order, since each file's own shape needs the list in it;
- the Python version: the `requires-python` of
  .moru/scripts/moru_conf.py, which moru-conf.sh's python_missing reads
  (for setup.sh), is the one every
  other Python script's `requires-python` and shebang `--python` give,
  and the one ty.toml (`python-version`) and .moru/scripts/ruff.toml
  (`target-version`) name;
- the length limits `just --list` shows: the numbers the comment of the
  `recipes` recipe gives in .moru/scripts/moru-common.just (a recipe) and
  in moru's justfile (a recipe, then a script), which are
  .moru/scripts/moru_recipes.py's MAX_SHEBANG_LINES and
  .moru/scripts/moru_size.py's MAX_LINES;
- the version of each tool .moru/scripts/tools.txt pins: one on all of
  its lines, since gate-tool.sh reads it from the first.

    scripts/check-copies.py

A version written in another form than these, or a file that cannot be
read, is a finding too. Exit 1 on a finding, naming the file; 2 on an
argument (it takes none).
"""

import re
import sys
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / ".moru" / "scripts"))

import moru_conf
import moru_recipes
import moru_repo
import moru_size

ROOT = Path(__file__).resolve().parent.parent
MEMBER_FILES = ("README.md", "llms.txt")
MEMBERS_HEADING = "## Members"
SCRIPT_DIRS = ("scripts", ".moru/scripts")
VERSION_SOURCE = ".moru/scripts/moru_conf.py"
REQUIRES = re.compile(r'^# requires-python = ">=(\d+\.\d+)"$', re.M)
# The inline script metadata line (PEP 723), in whatever form it is written.
REQUIRES_LINE = re.compile(r"^#\s*requires-python\b")
SHEBANG = re.compile(r"^#!.* --python >=(\d+\.\d+) ")
TY_VERSION = re.compile(r'^python-version = "(\d+\.\d+)"$', re.M)
RUFF_TOML = ".moru/scripts/ruff.toml"
RUFF_TARGET = re.compile(r'^target-version = "py(\d)(\d+)"$', re.M)
# The comment line right above each `recipes:` recipe, and the numbers it
# gives, with the constants they must equal.
LIMITS = (
    (
        ".moru/scripts/moru-common.just",
        re.compile(r"^# Recipes stay short:.* at most (\S+) lines;.*\nrecipes:$", re.M),
        ("moru_recipes.MAX_SHEBANG_LINES",),
    ),
    (
        "justfile",
        re.compile(
            r"^# Recipes and scripts stay short:.* at most (\S+) lines;.* at most (\S+)\nrecipes:$",
            re.M,
        ),
        ("moru_recipes.MAX_SHEBANG_LINES", "moru_size.MAX_LINES"),
    ),
)
TOOLS = ".moru/scripts/tools.txt"
CONSTANTS = {
    "moru_recipes.MAX_SHEBANG_LINES": moru_recipes.MAX_SHEBANG_LINES,
    "moru_size.MAX_LINES": moru_size.MAX_LINES,
}


def read(name: str) -> str:
    """A tracked file's text; OSError or UnicodeDecodeError when unreadable."""
    return (ROOT / name).read_text(encoding="utf-8")


def members(text: str) -> list[str] | None:
    """The `- ` items of the Members section, or None without the heading."""
    lines = text.splitlines()
    if MEMBERS_HEADING not in lines:
        return None
    items = []
    for line in lines[lines.index(MEMBERS_HEADING) + 1 :]:
        if line.startswith("#"):
            break
        if line.startswith("- "):
            items.append(line)
    return items


def member_problems() -> list[str]:
    lists = {}
    for name in MEMBER_FILES:
        try:
            items = members(read(name))
        except (OSError, UnicodeDecodeError) as error:
            return [f"{name}: cannot be read: {error}"]
        if not items:
            return [f"{name}: no items under '{MEMBERS_HEADING}'"]
        lists[name] = items
    readme, llms = (lists[name] for name in MEMBER_FILES)
    if readme == llms:
        return []
    only = list((Counter(readme) - Counter(llms)).elements())
    extra = list((Counter(llms) - Counter(readme)).elements())
    detail = (
        f"missing {only}, extra {extra}"
        if only or extra
        else "the same items in another order"
    )
    return [
        f"{MEMBER_FILES[1]}: the Members list differs from {MEMBER_FILES[0]}'s: "
        f"{detail}"
    ]


def found(pattern: re.Pattern[str], text: str) -> list[str]:
    return [".".join(m.groups()) for m in pattern.finditer(text)]


def script_versions(name: str, text: str) -> tuple[list[str], list[str]]:
    """A script's versions, and the lines that name one in another form."""
    versions, unread = [], []
    lines = text.splitlines()
    for line in lines:
        if REQUIRES_LINE.match(line):
            match = REQUIRES.match(line)
            if match:
                versions.append(match.group(1))
            else:
                unread.append(line)
    if lines and lines[0].startswith("#!") and "--python" in lines[0]:
        match = SHEBANG.match(lines[0])
        if match:
            versions.append(match.group(1))
        else:
            unread.append(lines[0])
    return versions, [
        f"{name}: a Python version in another form: {line}" for line in unread
    ]


def version_problems() -> list[str]:
    try:
        source = found(REQUIRES, read(VERSION_SOURCE))
        names = moru_repo.git_files(ROOT, *SCRIPT_DIRS)
    except (OSError, UnicodeDecodeError) as error:
        return [
            f"{VERSION_SOURCE} or git ls-files failed, so nothing was compared: {error}"
        ]
    if len(source) != 1:
        return [f"{VERSION_SOURCE}: no single requires-python line to compare against"]
    want = source[0]
    copies, problems = [], []
    for name, pattern in (("ty.toml", TY_VERSION), (RUFF_TOML, RUFF_TARGET)):
        try:
            versions = found(pattern, read(name))
        except (OSError, UnicodeDecodeError) as error:
            problems.append(f"{name}: cannot be read: {error}")
            continue
        if len(versions) != 1:
            problems.append(f"{name}: no single Python version to compare")
            continue
        copies.append((name, versions[0]))
    for name in names:
        path = ROOT / name
        if not name.endswith(".py") or path.is_symlink() or not path.is_file():
            continue
        try:
            versions, unread = script_versions(name, read(name))
        except (OSError, UnicodeDecodeError) as error:
            problems.append(f"{name}: cannot be read: {error}")
            continue
        problems += unread
        copies += [(name, version) for version in versions]
    return problems + [
        f"{name}: Python {version} where {VERSION_SOURCE} requires {want}"
        for name, version in copies
        if version != want
    ]


def limit_problems() -> list[str]:
    problems = []
    for name, pattern, constants in LIMITS:
        try:
            match = pattern.search(read(name))
        except (OSError, UnicodeDecodeError) as error:
            problems.append(f"{name}: cannot be read: {error}")
            continue
        if not match:
            problems.append(
                f"{name}: no comment of the recipes recipe giving its limits"
            )
            continue
        for stated, constant in zip(match.groups(), constants, strict=True):
            if stated != str(CONSTANTS[constant]):
                problems.append(
                    f"{name}: the comment of the recipes recipe gives {stated} where "
                    f"{constant} is {CONSTANTS[constant]}: write the number"
                )
    return problems


def tool_problems() -> list[str]:
    try:
        text = read(TOOLS)
    except (OSError, UnicodeDecodeError) as error:
        return [f"{TOOLS}: cannot be read: {error}"]
    versions: dict[str, set[str]] = {}
    for line in text.splitlines():
        name, _, rest = line.partition(" ")
        if rest and not line.startswith("#"):
            versions.setdefault(name, set()).add(rest.split()[0])
    return [
        f"{TOOLS}: {name} is pinned at {', '.join(sorted(pins))}: one version on all its lines"
        for name, pins in versions.items()
        if len(pins) > 1
    ]


def main() -> int:
    moru_conf.no_arguments()
    problems = (
        member_problems() + version_problems() + limit_problems() + tool_problems()
    )
    for problem in problems:
        print(f"check-copies: {problem}", file=sys.stderr)
    if problems:
        return 1
    print(
        "check-copies: ok (the Members lists, the Python version, the length limits, the tool pins)"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
