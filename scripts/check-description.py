#!/usr/bin/env -S uv run --offline --no-python-downloads --no-config --quiet --no-project --managed-python --python >=3.15 python -S -E
# /// script
# requires-python = ">=3.15"
# dependencies = []
# ///
"""Check this repository's description (.moru/rules/style.md#description): one
sentence, word for word the same in README.md, CLAUDE.md and llms.txt; and
its README's status label, `active`, the same in llms.txt, and top-level
sections outside the moru regions (.moru/rules/style.md#readme)
(`just structure`, in `just check`).

    scripts/check-description.py

The comparison is check-structure.py's, which members run, given moru's
file set: moru has no moru.conf, and is read as a public repository with
no crate or Python project. Exit 1 on a finding, a missing file among
them included; 2 on an argument (it takes none).
"""

import importlib.util
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / ".moru" / "scripts"))

import moru_conf
import moru_shapes

ROOT = Path(__file__).resolve().parent.parent
LABEL = "active"
SECTIONS = ["## Members", "## Contents", "## Setup"]
# check-structure.py is a script, not a module name Python can import.
_SPEC = importlib.util.spec_from_file_location(
    "check_structure", ROOT / ".moru" / "scripts" / "check-structure.py"
)
if _SPEC is None or _SPEC.loader is None:
    sys.exit("check-description: cannot load .moru/scripts/check-structure.py")
check_structure = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(check_structure)


def main() -> int:
    moru_conf.no_arguments()
    check = check_structure.Check(ROOT)
    # check_description compares only when all three exist; in a member,
    # check-structure reports a missing one.
    for path in ("README.md", "CLAUDE.md", "llms.txt"):
        if not check.exists(path):
            check.fail(f"missing {path}")
    check_structure.check_description(check, moru_conf.Conf(kind="plain"), "moru", [])
    if check.exists("README.md"):
        label = check_structure.status_label(
            check, "README.md", moru_shapes.STATUS_LINE
        )
        # Compared with README.md's where there is one (check_description).
        if check.exists("llms.txt") and not check_structure.status_label(
            check, "llms.txt", moru_shapes.LLMS_ORDER[1][1]
        ):
            check.fail("llms.txt: missing its status paragraph")
        if label != LABEL:
            check.fail(
                f"README.md: the status label is '{LABEL}' (got: {label or 'none'})"
            )
        sections = check.sections_outside_regions("README.md")
        if sections != SECTIONS:
            check.fail(
                "README.md: top-level sections outside the moru regions must be exactly "
                f"{', '.join(SECTIONS)} (found: {'|'.join(sections) or 'none'})"
            )
    if check.failed:
        return 1
    print("check-description: ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
