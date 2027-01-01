#!/usr/bin/env -S uv run --offline --no-python-downloads --no-config --quiet --no-project --managed-python --python >=3.15 python -S -E
# /// script
# requires-python = ">=3.15"
# dependencies = []
# ///
"""Read a machine's resources.conf (its keys and defaults are in guard.sh's
header), with the line reader of moru.conf (moru_conf.py).

    .moru/scripts/moru_resources.py <resources.conf>
    .moru/scripts/moru_resources.py <resources.conf> <key>

Prints bash assignments for guard.sh to evaluate: each key the file sets,
and `seen`, the keys set, between spaces. With a key of DEFAULTS, which guard.sh
does not use, prints its value, or its default when the file is missing or does
not set it. Exit 2, with the file and line, on a malformed line, an unknown
key, a value out of range or a key set twice.
"""

import shlex
import sys
from pathlib import Path

# A sibling in .moru/scripts/, found at run time; a member's type checker,
# run from the member's root, cannot resolve it.
import moru_conf  # type: ignore

YES_NO = (r"yes|no", "must be yes or no")
ZERO_OR_SIZE = (rf"0|{moru_conf.SIZE}", "must be 0 or <n>M / <n>G")
SIZE = (moru_conf.SIZE, "must be <n>M or <n>G")
PATH = r"/[A-Za-z0-9._/-]*"
# Each key: the pattern its value must match, and the error's description.
VALUES = {
    "memory_max": (rf"[1-9][0-9]?%|{moru_conf.SIZE}", "must be 1%-99% or <n>M / <n>G"),
    "swap_max": ZERO_OR_SIZE,
    "memory_per_job": SIZE,
    "test_memory_max": SIZE,
    "min_free_disk": SIZE,
    "min_free_disk_running": ZERO_OR_SIZE,
    "nice": moru_conf.NICE,
    "oom_score_adj": moru_conf.OOM_SCORE_ADJ,
    "require_memory_cap": YES_NO,
    "queue_wait": (r"[1-9][0-9]{0,5}", "must be 1-999999 seconds"),
    "scratch_dir": (PATH, "must be an absolute path"),
    "mutants_tmp": (rf"target/tmp|{PATH}", "must be target/tmp or an absolute path"),
}
# The keys other scripts ask for one at a time, and their defaults.
DEFAULTS = {
    # Only the parent: release-check.sh makes its own directory in it (mktemp).
    "scratch_dir": "/var/tmp",  # noqa: S108
    "mutants_tmp": "target/tmp",
}


def main(argv: list[str]) -> int:
    if len(argv) not in (1, 2) or (argv[1:] and argv[1] not in DEFAULTS):
        print(
            f"usage: moru_resources.py <resources.conf> [{' | '.join(DEFAULTS)}]",
            file=sys.stderr,
        )
        return 2
    path = Path(argv[0])
    if argv[1:] and not path.exists():
        print(DEFAULTS[argv[1]])
        return 0
    seen: set[str] = set()
    values = dict(DEFAULTS)
    out = []
    try:
        for n, key, value, _ in moru_conf.settings(path, str(path)):
            moru_conf.check_value(
                f"{path}:{n}", key, value, VALUES, known=tuple(VALUES), seen=seen
            )
            values[key] = value
            out.append(f"{key}={shlex.quote(value)}")
    except moru_conf.ConfError as error:
        print(f"guard: {error}", file=sys.stderr)
        return 2
    except OSError as error:
        print(f"guard: cannot read {path} ({error.strerror})", file=sys.stderr)
        return 2
    if argv[1:]:
        print(values[argv[1]])
        return 0
    out.append(f"seen={shlex.quote(' ' + ' '.join(sorted(seen)) + ' ')}")
    print("\n".join(out))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
