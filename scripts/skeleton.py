#!/usr/bin/env -S uv run --offline --no-python-downloads --no-config --quiet --no-project --managed-python --python >=3.15 python -S -E
# /// script
# requires-python = ">=3.15"
# dependencies = []
# ///
"""Render skeleton/ of a moru checkout into a new repository
(new-member.sh).

    scripts/skeleton.py <moru-checkout> <dest> <name> <description>

Each file git lists under skeleton/ of the checkout is written to
the same path under <dest>, `{{REPO}}` in its path replaced by the name.
Placeholders, rendered by sync_render.replace: {{REPO}}, {{DESCRIPTION}}
(one line), {{DESCRIPTION_WRAPPED}} (prose wrapped at 78 columns),
{{DESCRIPTION_DOC}} (`//! ` lines); a line that is only `> {{DESCRIPTION}}`
becomes wrapped `> ` lines. A word longer than a line is kept whole, on a
line of its own, as check-structure compares the copies word for word.
Exit 2 when the files cannot be listed or written.
"""

import re
import sys
import textwrap
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / ".moru" / "scripts"))

import moru_repo
import sync_render

SKELETON = "skeleton/"
# Within the 80-character prose width the generated description lines must
# pass (.moru/rules/style.md#formats).
WIDTH = 78
# A space before a Markdown block marker (a heading's in rustdoc too), and
# what holds its place in wrapping.
MARKER = re.compile(r" (?=[-+*] |\d+[.)] |>|#+(?: |$))")
GLUE = "\x01"
USAGE = ("<moru-checkout>", "<dest>", "<name>", "<description>")


def wrapped(text: str, prefix: str) -> bytes:
    """The text wrapped to WIDTH columns with the prefix on each line, at
    spaces only, and not before what would start a list, a quote or a
    heading (`- `, `1) `, `>`, `# `)."""
    lines = textwrap.wrap(
        MARKER.sub(GLUE, text),
        WIDTH - len(prefix),
        break_long_words=False,
        break_on_hyphens=False,
    )
    joined = "\n".join(prefix + line for line in lines).replace(GLUE, " ")
    return joined.encode(errors="surrogateescape")


def main() -> int:
    arguments = sys.argv[1:]
    if len(arguments) != len(USAGE):
        print(f"usage: {sys.argv[0]} {' '.join(USAGE)}", file=sys.stderr)
        return 2
    checkout, dest, name, description = (
        Path(arguments[0]),
        Path(arguments[1]),
        arguments[2],
        arguments[3],
    )
    repo = name.encode(errors="surrogateescape")
    values = {
        b"{{REPO}}": repo,
        b"{{DESCRIPTION}}": description.encode(errors="surrogateescape"),
        b"{{DESCRIPTION_WRAPPED}}": wrapped(description, ""),
        b"{{DESCRIPTION_DOC}}": wrapped(description, "//! "),
    }
    whole_lines = {b"> {{DESCRIPTION}}": wrapped(description, "> ")}
    try:
        files = moru_repo.git_files(checkout, SKELETON)
        for file in files:
            target = dest / file.removeprefix(SKELETON).replace("{{REPO}}", name)
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(
                sync_render.replace((checkout / file).read_bytes(), values, whole_lines)
            )
    except OSError as error:
        print(f"skeleton: {error}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
