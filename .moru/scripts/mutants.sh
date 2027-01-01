#!/usr/bin/env bash
# Mutation testing with every feature on, as `just test` runs the tests
# (.moru/rules/rust.md#testing): all of `just mutants`, or one part of it
# (mutants-parts.sh). A timed-out mutant counts as caught. The arguments
# scope the run (`--file crates/x/src/y.rs`); a run with arguments that
# finds no mutant fails when its arguments, a shard (`--shard k/n`) left
# aside, filter out mutants the repository has (cargo-mutants --list, which
# builds nothing, tells), as cargo-mutants reads a --file glob from the
# repository's root, not from the directory just runs in, and passes when
# none matches; an empty shard, a repository with no mutants yet, and a run
# that writes no list of mutants (`--in-diff` with a diff that holds none,
# `--list`) pass.
#
#   .moru/scripts/mutants.sh [<cargo-mutants arguments>...]
#
# --output . keeps mutants.out at the root, its default place, over
# CARGO_MUTANTS_OUTPUT and the config file: missed.txt is this run's.
# cargo-mutants builds a copy in guard's TMPDIR, where a local checkout
# beside the repository is linked first (check-lock.py --link). The copy
# leaves out what matches .gitignore (fuzz/target/, .local/, mutants.out/),
# so it stays small. It builds in its own target/.
# A file tracked despite .gitignore (`git add -f`) is left out of the copy
# too, and a baseline build that needs it fails naming it (un-ignore it). A
# caller's -o is refused by cargo-mutants (--output twice).
# cargo-mutants sets the test timeout from the baseline's test time, at least
# its own minimum (20 s in 27.1.0): after a short baseline a missed mutant,
# which runs the whole suite, can time out and count as caught. So the run
# gets a floor of MINIMUM_TEST_TIMEOUT unless it sets a timeout itself
# (`--timeout`, `--minimum-test-timeout`, CARGO_MUTANTS_MINIMUM_TEST_TIMEOUT)
# or .cargo/mutants.toml sets `minimum_test_timeout`. A caught mutant fails
# its tests before the floor, so it costs time only for one that hangs.
#
# The tests run through nextest, which stops a hanging test by itself after
# TEST_TIMEOUT. A repository sets its own limit, the same on every machine, as
# `slow-timeout` in its .config/nextest.toml, which ranks above it (with
# `terminate-after`: without it nextest only warns). A mutant caught so is in
# caught.txt, not timeout.txt, also one that only makes a test slower than the
# limit. nextest runs no doctests, so the mutants it missed
# are tested again with `cargo test`, in mutants.out/mutants.out/, and only
# those it misses too are missed. They are named one by one: --iterate under
# --shard picks the shard after leaving out the caught ones, and so tests
# other mutants (cargo-mutants 27.1.0). A run that names its own --test-tool,
# or arguments for cargo test after `--`, is one run with what it names.
#
# With `mutants_tmp` in resources.conf the copies are built in a directory made
# there, in place of guard's, deleted however the run ends (only SIGKILL leaves
# it). A TMPDIR the caller sets is kept, and so is guard's for a repository that
# holds secrets (skip = private), which are not copied outside it.
set -uo pipefail
# Seconds; above a whole suite's run after a short baseline (30–36 s
# reported for a suite whose baseline took 1 s).
MINIMUM_TEST_TIMEOUT=300
# Seconds one test may take; above the slowest test of a usual suite.
TEST_TIMEOUT=60
floor=(--minimum-test-timeout "$MINIMUM_TEST_TIMEOUT")
# The run's own timeout options, which the second run gets in the floor's
# place: without them it could take a missed mutant for a timed-out one. It gets
# no other option of the run, which can only leave a mutant missed or fail the
# run; a setting both need goes in .cargo/mutants.toml.
own=() takes_value=""
for a in "$@"; do
  if [[ -n "$takes_value" ]]; then
    own+=("$a") takes_value=""
    continue
  fi
  case "$a" in
    --timeout | -t | --minimum-test-timeout) own+=("$a") takes_value=yes ;;
    --timeout=* | -t* | --minimum-test-timeout=*) own+=("$a") ;;
  esac
done
((${#own[@]} == 0)) || floor=()
[[ -z "${CARGO_MUTANTS_MINIMUM_TEST_TIMEOUT:-}" ]] || floor=()
! grep -qE '^[[:space:]]*minimum_test_timeout[[:space:]]*=' .cargo/mutants.toml 2>/dev/null || floor=()
rm -f mutants.out/mutants.json
here="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
"$here/gate-tool.sh" cargo-mutants || exit
# shellcheck source=moru-conf.sh
source "$here/moru-conf.sh"
moru_conf "$PWD"
tmp="$("$here/moru_resources.py" "$HOME/.config/moru/resources.conf" mutants_tmp)" || exit 2
if [[ "$tmp" == target/tmp || -n "${TMPDIR:-}" || -n "${conf_skip[private]:-}" ]]; then
  work="$(mktemp -d)" || exit 2
else
  work="$(mktemp -d -p "$tmp" moru-mutants.XXXXXX)" || {
    echo "mutants: cannot make a directory in mutants_tmp ($tmp); create it, or set another in $HOME/.config/moru/resources.conf" >&2
    exit 2
  }
  export TMPDIR="$work"
fi
# shellcheck source=scratch.sh
source "$here/scratch.sh" || exit 2
trap 'delete_scratch mutants "$work"' EXIT
trap 'exit 130' INT TERM HUP
printf '[profile.default]\nslow-timeout = { period = "%ss", terminate-after = 1 }\n' "$TEST_TIMEOUT" >"$work/nextest.toml" || exit 2
nextest=(--test-tool nextest --cargo-test-arg=--no-tests=pass
  --cargo-test-arg=--tool-config-file "--cargo-test-arg=moru:$work/nextest.toml")
for a in "$@"; do
  case "$a" in --test-tool | --test-tool=* | --) nextest=() ;; esac
done
((${#nextest[@]} == 0)) || "$here/gate-tool.sh" cargo-nextest || exit
# mutate <output directory> [<arguments>...]
mutate() {
  local output="$1"
  shift
  # shellcheck disable=SC2016 # expanded by the inner bash, under guard
  "$here/guard.sh" bash -c '"$0" --link "${TMPDIR:-/tmp}" && exec cargo mutants "$@"' \
    "$here/check-lock.py" --all-features --gitignore true --output "$output" "${floor[@]}" "$@"
}
# selected <grep arguments>...: grep, failing only when it could not read or
# write, not when it selects no line.
selected() { grep "$@" || (($? == 1)); }
mutate . "${nextest[@]}" "$@"
rc=$?
if ((rc == 4 && ${#nextest[@]})); then
  echo "mutants: the unmutated tests failed under nextest (above); a test slower than $TEST_TIMEOUT s needs a 'slow-timeout' in the repository's .config/nextest.toml (.moru/rules/rust.md#testing)" >&2
fi
# Only a list of this run's: mutants.json was removed before it.
if ((${#nextest[@]} && (rc == 2 || rc == 3))) && [[ -f mutants.out/mutants.json && -s mutants.out/missed.txt ]]; then
  echo "mutants: testing the $(wc -l <mutants.out/missed.txt) nextest missed again with cargo test, doctests included" >&2
  names=()
  while IFS= read -r name; do
    names+=(--re "$name")
  done < <(sed 's/[][\\.^$*+?(){}|]/\\&/g; s/^/^/; s/$/$/' mutants.out/missed.txt)
  again=mutants.out/mutants.out
  rm -rf "$again"
  mutate mutants.out --test-tool cargo "${own[@]}" "${names[@]}"
  again_rc=$?
  # 0 none missed, 2 some missed, 3 some timed out; anything else tells nothing.
  if ! [[ "$again_rc" =~ ^[023]$ && -f "$again/caught.txt" && -f "$again/timeout.txt" ]]; then
    echo "mutants: the second run did not finish (exit $again_rc, above); mutants.out/missed.txt is what nextest missed" >&2
    exit 1
  fi
  for list in caught timeout; do
    # Only what was missed moves, each a whole line.
    { selected -Fxf mutants.out/missed.txt "$again/$list.txt" >>"mutants.out/$list.txt" \
      && selected -vFxf "$again/$list.txt" mutants.out/missed.txt >"$again/left.txt" \
      && cp "$again/left.txt" mutants.out/missed.txt; } || {
        echo "mutants: cannot join the lists of the two runs (above), so what was missed is unknown" >&2
        exit 1
      }
  done
  rc=0
  [[ ! -s mutants.out/timeout.txt ]] || rc=3
  [[ ! -s mutants.out/missed.txt ]] || rc=2
fi
# mutants.json lists every mutant found, `[]` when there are none; it was
# removed before the run, so an earlier run's list is never read. Any
# argument but a shard may filter, however cargo-mutants spells its filters
# (options, aliases, clusters), so the run is listed again without them.
none() { [[ "$(tr -d '[:space:]')" == "[]" ]]; }
if ((rc == 0 && $# > 0)) && [[ -f mutants.out/mutants.json ]] && none <mutants.out/mutants.json; then
  arguments="$*" unsharded=()
  while (($#)); do
    case "$1" in
      --shard) shift ;;
      --shard=*) ;;
      *) unsharded+=("$1") ;;
    esac
    shift
  done
  listed() { cargo mutants --list --json --all-features "$@"; }
  if ((${#unsharded[@]})); then
    if ! scoped="$(listed "${unsharded[@]}")" || ! all="$(listed)"; then
      echo "mutants: no mutant found for the arguments ($arguments), and 'cargo mutants --list' failed (above), so whether they filter out the repository's mutants is unknown" >&2
      exit 1
    fi
    if none <<<"$scoped" && ! none <<<"$all"; then
      echo "mutants: no mutant found for the arguments ($arguments), though the repository has some: they filtered out every mutant (a --file glob is read from the repository's root, not the directory just runs in)" >&2
      exit 1
    fi
  fi
fi
# cargo-mutants exits 3 when a mutant timed out, ahead of 2 for a missed
# one; a timed-out mutant is caught, so missed.txt decides.
((rc == 3)) || exit "$rc"
if [[ ! -f mutants.out/missed.txt ]]; then
  echo "mutants: cargo-mutants reported timeouts but wrote no mutants.out/missed.txt; cannot tell whether a mutant was missed" >&2
  exit 3
fi
if [[ -s mutants.out/missed.txt ]]; then
  echo "mutants: missed mutants, listed in mutants.out/missed.txt (timeouts, counted as caught, in mutants.out/timeout.txt)" >&2
  exit 2
fi
echo "mutants: no mutant missed; the timed-out ones, listed in mutants.out/timeout.txt, count as caught (.moru/rules/rust.md#testing)" >&2
