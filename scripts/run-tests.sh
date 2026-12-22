#!/usr/bin/env bash
# Run moru's regression tests (just test): every file of a tier, each in
# its own temporary directory, within a time limit, so a test that hangs
# fails instead of holding `just verify` (.moru/rules/principles.md); the
# files that failed are listed last. The tier is read relative to the
# checkout's root, in any spelling (a leading `./`, a trailing `/`).
#
#   scripts/run-tests.sh <tests | tests/release>
#
# The temporary directories (tests/lib.sh's `mktemp -d`) go in TMPDIR, by
# default /var/tmp, the place for temporary files kept on disk (FHS 3.0,
# 5.15): /tmp may be RAM-backed (.moru/rules/dependencies.md#machine-resources).
# Not under the repository, whose .editorconfig and ruff.toml the tests'
# repositories would read, nor under $HOME, whose path check-private.sh
# refuses in the files the tests scan.
#
# The run goes through .moru/scripts/guard.sh, as every build and test does
# (.moru/rules/dependencies.md#machine-resources): it re-runs itself there
# unless a guard encloses it already (MORU_GUARDED), after setting TMPDIR,
# which guard would otherwise move into the repository's target/. The
# guard scripts the tests run are then nested in that run, bounded by it;
# the guard tests start guards of their own on a test slice
# (tests/shared/guard.sh). The tier is one guarded run: it holds the
# user's guard queue (`queue = yes`) until its last file ends, so the
# user's other guarded runs, in any repository, wait for it.
set -euo pipefail
(($# == 1)) || {
  echo "usage: $0 <tests | tests/release>" >&2
  exit 2
}
unset CDPATH
# Made absolute from the caller's directory, as any relative path the
# caller gives, so it names one directory wherever a test changes to;
# keeping it off this checkout is the caller's choice.
TMPDIR="$(realpath -m -- "${TMPDIR:-/var/tmp}")"
export TMPDIR
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
[[ -n "${MORU_GUARDED:-}" ]] || exec .moru/scripts/guard.sh "$PWD/scripts/run-tests.sh" "$1"
tier="$(realpath -m --relative-to=. -- "$1")"
# Seconds a test file may run: well above the slowest (release/matrix.sh).
limit=1800
failed=()
# timeout runs a file in a process group of its own, which a signal to the
# run's group (Ctrl-C, a closed terminal, `timeout … just test`) does not
# reach: the trap sends TERM to timeout, which passes it to that whole group,
# the file's own background jobs included, and the run ends. Between two
# files no job runs, and `|| true` lets the trap end the run all the same
# (a timing race no test hits).
trap 'kill -TERM $(jobs -p) 2>/dev/null || true; wait; echo "interrupted" >&2; exit 130' INT TERM HUP
for t in "$tier"/*.sh; do
  [[ "$t" == tests/lib.sh ]] && continue
  echo "== $t"
  timeout -k 10 "$limit" bash "$t" &
  wait "$!" && continue
  rc=$?
  # 124: timeout's TERM; 137: its KILL, 10 s later. A file that exits so
  # by itself is named the same way.
  ((rc != 124 && rc != 137)) || echo "$t: exit $rc, as when it runs past the limit of $limit s (limit= in scripts/run-tests.sh)" >&2
  failed+=("$t")
done
((${#failed[@]} == 0)) || {
  echo "failed: ${failed[*]}" >&2
  exit 1
}
