#!/usr/bin/env bash
# Tests of a Rust repository (just test): nextest, then cargo test for the
# doctests, which nextest does not run, all features; with no arguments, each crate alone
# too, with its default features, as its users build it
# (.moru/rules/rust.md#code). The arguments go to the first run; a test name
# narrows it. Every word after `just test` is such an argument, a recipe's
# name included (`just test doc`). A run with arguments that select no test
# fails.
#
#   .moru/scripts/test.sh [<nextest arguments>...]
set -euo pipefail
here="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=test-flags.sh
source "$here/test-flags.sh"
"$here/gate-tool.sh" cargo-nextest
# cargo refuses --doc without a library target it doctests (has-lib.sh).
libs="$("$here/has-lib.sh")"
# A filter that selects nothing is a mistyped one.
(($# == 0)) || nextest_flags=("${nextest_flags[@]/--no-tests=pass/--no-tests=fail}")
"$here/guard.sh" cargo nextest run "${nextest_flags[@]}" "$@"
[[ "$libs" != *doc ]] || "$here/guard.sh" cargo test "${cargo_test_flags[@]}" --doc
if (($# == 0)); then
  list="$("$here/crates.sh")"
  mapfile -t crates <<<"$list"
  for crate in "${crates[@]}"; do
    "$here/guard.sh" cargo test -p "$crate" --locked
  done
fi
