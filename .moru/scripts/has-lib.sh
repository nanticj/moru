#!/usr/bin/env bash
# Which library targets the workspace has for cargo to run a step on.
# cargo refuses `--lib` and `--doc` without one ("no library targets
# found"), as in a private repository whose only crate is a binary, so
# `just test` and min-versions.sh leave those steps out then.
#
#     .moru/scripts/has-lib.sh
#
# Prints `lib` when a workspace crate has a library target of any crate
# type, `lib doc` when cargo doctests one (lib, rlib, proc-macro; not dylib,
# cdylib or staticlib), and nothing when none has, so a caller takes the
# answer in one assignment (`libs="$(has-lib.sh)"`), which stops a `set -e`
# script on a failure, and reads it as `${libs:+--lib}` and `$libs == *doc`;
# exit 2 when cargo metadata fails or an argument is given.
set -euo pipefail
if (($# != 0)); then
  echo "has-lib: usage: has-lib.sh" >&2
  exit 2
fi
meta="$(cargo metadata --format-version 1 --no-deps --offline)" || {
  echo "has-lib: cargo metadata failed" >&2
  exit 2
}
"$(dirname -- "${BASH_SOURCE[0]}")/cargo-metadata.py" library-targets <<<"$meta"
