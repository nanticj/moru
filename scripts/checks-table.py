#!/usr/bin/env -S uv run --offline --no-python-downloads --no-config --quiet --no-project --managed-python --python >=3.15 python -S -E
# /// script
# requires-python = ">=3.15"
# dependencies = []
# ///
"""Check tests/checks.md, the table from each rule a script enforces to the
check and the moru test that shows it, and the tests tests/scenarios.md
cites (`just check`).

    scripts/checks-table.py

Each row of the table is `| Rule | Check | Test |`:
- Rule: a code span `.moru/rules/<file>.md#<section>`, whose heading must exist
  (GitHub's anchor of a heading outside fenced code), then a few words;
- Check: code spans, each a path that must exist in this repository (not
  outside it, by `..` or an absolute path) or
  `just <recipe>`, a recipe of this repository's justfile or of a
  .moru/scripts/*.just file, as scripts/check-recipes.py lists them and
  .moru/scripts/moru_recipes.py reads their headers;
- Test: a code span `tests/<file>.sh` that must exist, then a case name in
  double quotes that the file must hold; or `none: <reason>`, for a check
  no test shows.

A case is found on a line that is not a comment: as the first argument of
a function the test file, tests/lib.sh or tests/shared/*.sh defines
(`expect "<name>" …`, `pass "<name>"`, a helper such as `finds "<name>"`;
not `echo`), whole or as the literal start of a name a variable ends
(`expect "<name>${x:+ …}"`), or as the first field of a line of a
table-driven case list (`<name>|…`).

Every script that .moru/rules/ names as `.moru/scripts/<name>`, and every hook of
.moru/scripts/hooks/ that it names (`pre-push`, `hooks/pre-push`), must
be cited in the Check column of some row (`.moru/scripts/<name>`,
`.moru/scripts/hooks/<hook>`), so a check a rule adds cannot go
unlisted.

In tests/scenarios.md and the prose of tests/checks.md, the lines of a
paragraph or list item are read joined, table rows one by one. A citation
`<file>.sh`: "<case>"[, "<case>"…] names a file under tests/ that must hold
each case; a `.sh` span followed by a quote, straight or curly, after a
colon, a dash or nothing, that cannot be read as a citation is a finding.
Every `<file>.sh` span in the Tests column of a scenarios.md table (one
that does not start `not covered`) names a file under tests/, or a glob
matching one; any other `.sh` span names a file under tests/,
.moru/scripts/ or scripts/ (a path with `/`: from the root or tests/).
Exit 1 on a finding, naming its line; 2 on an argument (it takes none).

Choices, each for a case no row needs: anchors are those of .moru/rules/ alone (a
row cites a rule, not another document); a case name is matched as
written, so one with a variable other than at its end cannot be cited; a
`|` inside a code span splits the row; a line break right after the
opening quote of a citation drops the spaces that begin a name, which is
then reported as not found; a case call that never runs (in a heredoc, a
`bash -c` string or a trailing comment) still counts, as only a deliberate
one is written so; outside a Tests cell, a `.sh` span with an absolute or
`..` path is resolved where it points.
"""

import bisect
import functools
import importlib
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / ".moru" / "scripts"))

import moru_conf
import moru_markdown
import moru_recipes

# scripts/check-recipes.py, whose name no `import` statement can write.
check_recipes = importlib.import_module("check-recipes")

ROOT = Path(__file__).resolve().parent.parent
TESTS = ROOT / "tests"
TABLE = TESTS / "checks.md"
SCENARIOS = TESTS / "scenarios.md"
RULES = ROOT / ".moru" / "rules"
HOOKS = ROOT / ".moru" / "scripts" / "hooks"
SCRIPT_DIRS = (TESTS, ROOT / ".moru" / "scripts", ROOT / "scripts")
COLUMNS = 3
SPAN = re.compile(r"`([^`]+)`")
SH_SPAN = re.compile(r"`([^`\s]+\.sh)`")
NAMED = re.compile(r"\.moru/scripts/([A-Za-z0-9_.-]*[A-Za-z0-9_])")
SEPARATOR = re.compile(r"\|[ \t:|-]*")
FUNCTION = re.compile(
    r"^[ \t]*(?:function[ \t]+)?([A-Za-z_][\w-]*)[ \t]*\(\)", re.MULTILINE
)
CITATION = re.compile(r'`([\w./-]+\.sh)`: ("[^"]*"(?:, "[^"]*")*)')
# What a citation looks like to a reader: a `.sh` span, then a quote, with
# a colon, a dash or nothing between, and straight or curly quotes; any such
# span that CITATION does not read is a finding, not plain text.
CITATION_LIKE = re.compile(r'`[^`]*\.sh`\s*(?:[:\-\u2013\u2014]\s*)?["\u201c\u201d]')


def anchors() -> set[str]:
    """`.moru/rules/<file>.md#<anchor>` of every heading under .moru/rules/."""
    return {
        f".moru/rules/{path.name}#{anchor}"
        for path in sorted(RULES.glob("*.md"))
        for anchor in moru_markdown.anchors(
            path.read_text(encoding="utf-8").splitlines()
        )
    }


def recipes() -> set[str]:
    """The recipe names of this repository's justfile and of the shared
    recipe files, as the recipe checks read them."""
    return {
        name
        for path in check_recipes.recipe_files()
        for name in moru_recipes.headers(path.read_text(encoding="utf-8"))
    }


@functools.cache
def helpers(test: Path) -> tuple[str, ...]:
    """The functions a test file can call: its own and the shared ones."""
    names: set[str] = set()
    for path in [test, TESTS / "lib.sh", *sorted((TESTS / "shared").glob("*.sh"))]:
        names.update(FUNCTION.findall(path.read_text(encoding="utf-8")))
    return tuple(sorted(names))


def case_found(test: Path, name: str) -> bool:
    """Whether the test file holds a case of that name, on a line that is
    not a comment: a helper's first argument or a case list line's first
    field."""
    calls = "|".join(re.escape(helper) for helper in helpers(test))
    quoted = re.escape(f'"{name}')
    command = rf'(?:^|[ \t;])(?:{calls}) {quoted}(?:"(?:[ \t;]|$)|\$)'
    pattern = re.compile(rf"{command}|^{re.escape(name)}\|")
    lines = test.read_text(encoding="utf-8").splitlines()
    return any(
        pattern.search(line) for line in lines if not line.lstrip().startswith("#")
    )


class Joined:
    """A Markdown file's text with the lines of each paragraph or list item
    joined by one space (their indentation dropped), table rows and blank
    lines kept apart, and the line each offset comes from."""

    def __init__(self, path: Path) -> None:
        self.text = ""
        self.offsets: list[int] = []
        self.numbers: list[int] = []
        joinable = False
        for number, line in enumerate(
            path.read_text(encoding="utf-8").splitlines(), start=1
        ):
            stripped = line.strip()
            row = stripped.startswith("|")
            separator, content = (
                (" ", stripped) if stripped and not row and joinable else ("\n", line)
            )
            self.offsets.append(len(self.text) + len(separator))
            self.numbers.append(number)
            self.text += separator + content
            joinable = bool(stripped) and not row

    def line(self, offset: int) -> int:
        """The line number of an offset in the text."""
        return self.numbers[bisect.bisect_right(self.offsets, offset) - 1]


def resolve(span: str) -> bool:
    """Whether a `.sh` span names a file: a path from the root or tests/,
    else a name under tests/, .moru/scripts/ or scripts/."""
    if "/" in span:
        return (ROOT / span).is_file() or (TESTS / span).is_file()
    return any((directory / span).is_file() for directory in SCRIPT_DIRS)


def tests_cells(doc: Joined) -> list[tuple[int, int]]:
    """The (start, end) offsets of the Tests cell of each row of a table
    whose header names a Tests column."""
    cells = []
    column = None
    end = -1
    for match in re.finditer(r"^[ \t]*\|.*$", doc.text, re.MULTILINE):
        if match.start() != end + 1:
            column = None  # a new table: its own header says where Tests is
        end = match.end()
        row = match[0].strip().strip("|").split("|")
        if SEPARATOR.fullmatch(match[0].strip()):
            continue
        headers = [cell.strip() for cell in row]
        if "Tests" in headers:
            column = headers.index("Tests")
            continue
        if (
            column is None
            or column >= len(row)
            or row[column].strip().startswith("not covered")
        ):
            continue
        start = (
            match.start()
            + match[0].index("|")
            + 1
            + sum(len(cell) + 1 for cell in row[:column])
        )
        cells.append((start, start + len(row[column])))
    return cells


def check_doc(path: Path, *, prose_only: bool) -> int:
    """The citations and `.sh` spans of a document; the number of findings.
    With prose_only, table rows are left to the row checks."""
    doc = Joined(path)
    name = path.relative_to(ROOT)
    problems: list[tuple[int, str]] = []
    rows = (
        [m.span() for m in re.finditer(r"^[ \t]*\|.*$", doc.text, re.MULTILINE)]
        if prose_only
        else []
    )

    def in_rows(offset: int) -> bool:
        return any(start <= offset < end for start, end in rows)

    cited = set()
    for match in CITATION.finditer(doc.text):
        if in_rows(match.start()):
            continue
        cited.add(match.start())
        test = TESTS / match[1]
        if not test.is_file():
            problems.append((match.start(), f"no test file tests/{match[1]}"))
            continue
        problems.extend(
            (match.start(), f'no case "{case}" in tests/{match[1]}')
            for case in re.findall(r'"([^"]*)"', match[2])
            if not case_found(test, case)
        )
    problems.extend(
        (match.start(), 'a citation that is not `<file>.sh`: "<case>"[, "<case>"…]')
        for match in CITATION_LIKE.finditer(doc.text)
        if match.start() not in cited and not in_rows(match.start())
    )
    cells = [] if prose_only else tests_cells(doc)
    for match in SH_SPAN.finditer(doc.text):
        if in_rows(match.start()) or match.start() in cited:
            continue
        if any(start <= match.start() < end for start, end in cells):
            leaves = Path(match[1]).is_absolute() or ".." in Path(match[1]).parts
            if leaves:
                problems.append(
                    (
                        match.start(),
                        f"{match[1]} is not a plain path under tests/ (a Tests cell names a file under tests/)",
                    )
                )
            elif not any(path.is_file() for path in TESTS.glob(match[1])):
                problems.append(
                    (match.start(), f"no test file tests/{match[1]} (a Tests cell)")
                )
        elif not resolve(match[1]):
            problems.append(
                (
                    match.start(),
                    f"no file {match[1]} under tests/, .moru/scripts/ or scripts/",
                )
            )
    for offset, problem in sorted(problems):
        print(f"checks-table: {name}:{doc.line(offset)}: {problem}", file=sys.stderr)
    return len(problems)


def inside(path: str) -> bool:
    """Whether a path the Check column names exists in this repository, not
    above it (`../x`) or at an absolute path."""
    resolved = (ROOT / path).resolve()
    return resolved.is_relative_to(ROOT.resolve()) and resolved.exists()


def check_row(cells: list[str], known: set[str], just: set[str]) -> list[str]:
    """The findings of one row."""
    problems = []
    rule = SPAN.match(cells[0].strip())
    if not rule or not rule[1].startswith(".moru/rules/"):
        problems.append(
            "the Rule cell must start with `.moru/rules/<file>.md#<section>`"
        )
    elif rule[1] not in known:
        problems.append(f"no heading for the anchor {rule[1]}")
    checks = SPAN.findall(cells[1])
    if not checks:
        problems.append("the Check cell names no script, recipe or hook")
    for check in checks:
        recipe = re.fullmatch(r"just(?:\s+(\S*)(.*))?", check.strip())
        if recipe:
            if not recipe[1] or recipe[2]:
                problems.append(f"'{check}' must be `just <recipe>`")
            elif recipe[1] not in just:
                problems.append(
                    f"no recipe '{recipe[1]}' in justfile or .moru/scripts/*.just"
                )
        elif not inside(check):
            problems.append(f"no file {check} in this repository")
    test = cells[2].strip()
    if not re.fullmatch(r"none: \S.*", test):
        match = re.fullmatch(r'`(tests/[^`]+\.sh)`: "(.+)"', test)
        if not match:
            problems.append(
                'the Test cell must be `tests/<file>.sh`: "<case name>" or none: <reason>'
            )
        elif not (ROOT / match[1]).is_file():
            problems.append(f"no test file {match[1]}")
        elif not case_found(ROOT / match[1], match[2]):
            problems.append(f'no case "{match[2]}" in {match[1]}')
    return problems


def uncited(cited: set[str]) -> list[str]:
    """The checks .moru/rules/ names that no row cites."""
    text = "\n".join(
        path.read_text(encoding="utf-8") for path in sorted(RULES.glob("*.md"))
    )
    named = [
        (f".moru/scripts/{name}", f".moru/scripts/{name}")
        for name in sorted(set(NAMED.findall(text)))
        # hooks/: each hook is named below
        if not (ROOT / ".moru" / "scripts" / name).is_dir()
    ]
    named += [
        (f"the hook {hook}", f".moru/scripts/hooks/{hook}")
        for hook in sorted(path.name for path in HOOKS.iterdir())
        if re.search(rf"`(?:[\w./]*hooks/)?{re.escape(hook)}`", text)
    ]
    return [
        f".moru/rules/ names {what}, which no row of tests/checks.md cites as {path}; add the rule it enforces"
        for what, path in named
        if path not in cited
    ]


def main() -> int:
    """Check every row, that every named check has one, and the prose and
    scenarios citations."""
    moru_conf.no_arguments()
    known, just = anchors(), recipes()
    cited: set[str] = set()
    status = 0
    rows = 0
    for number, raw in enumerate(
        TABLE.read_text(encoding="utf-8").splitlines(), start=1
    ):
        line = raw.strip()
        if not line.startswith("|") or SEPARATOR.fullmatch(line):
            continue
        cells = line.strip("|").split("|")
        if cells[0].strip() == "Rule":
            continue
        rows += 1
        if len(cells) != COLUMNS:
            print(
                f"checks-table: tests/checks.md:{number}: needs {COLUMNS} cells, got {len(cells)}",
                file=sys.stderr,
            )
            status = 1
            continue
        cited.update(SPAN.findall(cells[1]))
        for problem in check_row(cells, known, just):
            print(
                f"checks-table: tests/checks.md:{number} ({cells[0].strip()}): {problem}",
                file=sys.stderr,
            )
            status = 1
    for problem in uncited(cited):
        print(f"checks-table: {problem}", file=sys.stderr)
        status = 1
    if check_doc(TABLE, prose_only=True) + check_doc(SCENARIOS, prose_only=False):
        status = 1
    if status == 0:
        print(f"checks-table: ok ({rows} rows, and the cases tests/scenarios.md cites)")
    return status


if __name__ == "__main__":
    sys.exit(main())
