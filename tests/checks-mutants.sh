#!/usr/bin/env bash
# Regression tests of `just mutants` (.moru/scripts/mutants.sh and
# mutants-parts.sh), on a member generated from this working tree by
# new-member.sh, with a stub in cargo-mutants' place; the real tools:
# tests/release/mutants.sh.
# shellcheck source=shared/member.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/member.sh"

# mutants runs with every feature on, as `just test` does: tests behind
# a feature would otherwise be compiled out while their code is mutated.
fresh mutants
mkdir -p "$tmp/argcargo"
# The stub writes the list of mutants found ($FOUND, one by default) and
# the missed list cargo-mutants would ($MISSED) where --output says, and exits
# $RC, as cargo-mutants does: 3 when any mutant timed out, ahead of 2 for a
# missed one. The run that tests the missed ones again (no nextest) lists
# $CAUGHT2, $TIMEOUT2 and $MISSED2 and exits $RC2, by default missing the same.
# It hands `cargo metadata`, which `check-lock.py --link` reads, to cargo, and
# answers --version with the versions tools.txt pins, as gate-tool.sh asks.
pin() { awk -v t="$1" '$1 == t { print $2; exit }' "$moru/.moru/scripts/tools.txt"; }
mutants_version="$(pin cargo-mutants)"
# versions: the stub's answers to --version.
versions() {
  # shellcheck disable=SC2016 # stub script: expanded when it runs
  printf '[[ "$1 ${2:-}" == "mutants --version" ]] && { echo "cargo-mutants %s"; exit 0; }\n[[ "$1 ${2:-}" == "nextest --version" ]] && { echo "cargo-nextest %s (0 2027-06-21)"; exit 0; }\n' \
    "$mutants_version" "$(pin cargo-nextest)"
}
# shellcheck disable=SC2016,SC2028 # stub script: expanded when it runs
{
  echo '#!/usr/bin/env bash'
  printf '[[ "$1" == metadata ]] && exec %q "$@"\n' "$(command -v cargo)"
  versions
  echo 'if [[ "$2" == --list ]]; then'
  echo '  [[ -z "${LISTFAIL:-}" ]] || exit 1'
  echo '  if (($# == 4)); then printf "%s" "${ALL:-[0]}"; else printf "%s" "${SCOPED:-[]}"; fi; exit 0'
  echo 'fi'
  echo 'echo "cargo $*"'
  echo '[[ -z "${NOOUT:-}" ]] || exit "${RC:-0}"'
  echo 'if [[ "$*" == *" --output . "* ]]; then o=mutants.out caught="" timeout="" missed="${MISSED:-}" rc="${RC:-0}"'
  echo 'else o=mutants.out/mutants.out caught="${CAUGHT2:-}" timeout="${TIMEOUT2:-}" missed="${MISSED2-${MISSED:-}}" rc="${RC2:-2}"; fi'
  echo 'mkdir -p "$o"; printf "%s" "${FOUND:-[0]}" >"$o/mutants.json"'
  echo 'for l in caught timeout missed; do printf "%s" "${!l:+${!l}$'"'\\n'"'}" >"$o/$l.txt"; done'
  echo '[[ -z "${BLOCK:-}" || "$o" == mutants.out ]] || mkdir "$o/left.txt"; exit "$rc"'
} >"$tmp/argcargo/cargo"
chmod +x "$tmp/argcargo/cargo"
mutants() { run env MORU_GUARDED=1 PATH="$tmp/argcargo:$PATH" "$@" just mutants --file x.rs; }
expect "mutants runs with all features" 0 mutants
[[ "$out" == *"cargo mutants --all-features --gitignore true --output . --minimum-test-timeout 300 --test-tool nextest --cargo-test-arg=--no-tests=pass --cargo-test-arg=--tool-config-file --cargo-test-arg=moru:"*"/nextest.toml --file x.rs"* ]] \
  || fail "  … passes --all-features, leaves out what git ignores, its output place, a floor under the test timeout and nextest" "$out"
# The floor gives way to a timeout the run or .cargo/mutants.toml sets.
expect "mutants: a run's own timeout" 0 run env MORU_GUARDED=1 PATH="$tmp/argcargo:$PATH" just mutants --timeout 60 --file x.rs
[[ "$out" != *--minimum-test-timeout* ]] || fail "  … replaces the floor" "$out"
expect "mutants: a run's own minimum test timeout" 0 run env MORU_GUARDED=1 PATH="$tmp/argcargo:$PATH" just mutants --minimum-test-timeout 60 --file x.rs
[[ "$out" != *"--minimum-test-timeout 300"* ]] || fail "  … replaces the floor" "$out"
expect "mutants: CARGO_MUTANTS_MINIMUM_TEST_TIMEOUT" 0 mutants CARGO_MUTANTS_MINIMUM_TEST_TIMEOUT=60
[[ "$out" != *--minimum-test-timeout* ]] || fail "  … replaces the floor" "$out"
mkdir -p "$m/.cargo" && printf 'minimum_test_timeout = 120\n' >"$m/.cargo/mutants.toml"
expect "mutants: a repository's minimum_test_timeout" 0 mutants
[[ "$out" != *--minimum-test-timeout* ]] || fail "  … replaces the floor" "$out"
rm "$m/.cargo/mutants.toml"
expect "mutants: timeouts only count as caught" 0 mutants RC=3
[[ "$out" == *"count as caught"* ]] || fail "  … and says so" "$out"
expect "mutants: a missed one behind timeouts fails" 2 mutants RC=3 MISSED='src/x.rs:1: replace f -> 0'
rm -rf "$m/mutants.out"
expect "mutants: timeouts without a missed list fail" 3 mutants RC=3 NOOUT=1
expect "mutants: a missed one alone fails" 2 mutants RC=2 MISSED='src/x.rs:1: replace f -> 0'
# mutants_tmp of resources.conf; the stub prints the
# nextest settings it is given and its TMPDIR.
limits="$HOME/.config/moru/resources.conf"
cp "$limits" "$tmp/limits" && mkdir "$tmp/ram"
# shellcheck disable=SC2016 # the stub's own line, expanded when it runs
echo 'for a in "$@"; do [[ "$a" != *arg=moru:* ]] || { cat "${a#*moru:}"; echo "TMP ${TMPDIR:-}"; }; done' >"$tmp/show"
sed -i "/^echo \"cargo /r $tmp/show" "$tmp/argcargo/cargo"
in_tmp() { run env -u TMPDIR MORU_GUARDED=1 "$@" PATH="$tmp/argcargo:$PATH" just mutants --file x.rs; }
expect "mutants: the default limit per test" 0 in_tmp
[[ "$out" == *'period = "60s", terminate-after = 1'* && "$out" != *"TMP $tmp/ram"* ]] || fail "  … and place" "$out"
echo "mutants_tmp = $tmp/ram" >>"$limits"
expect "mutants: this machine's place for its builds" 2 in_tmp RC=2 MISSED=x
[[ "$out" == *"TMP $tmp/ram/moru-mutants."* && -z "$(ls -A "$tmp/ram")" ]] || fail "  … deleted after a failed run" "$out"
cp "$m/moru.conf" "$tmp/moru.conf"
printf 'visibility = private\nskip = private  # holds secrets\n' >>"$m/moru.conf"
expect "mutants: a repository that holds secrets" 0 in_tmp
[[ "$out" == *"TMP "* && "$out" != *"TMP $tmp/ram"* ]] || fail "  … is not copied to mutants_tmp" "$out"
cp "$tmp/moru.conf" "$m/moru.conf"
expect "mutants: a caller's TMPDIR is kept" 0 in_tmp TMPDIR="$tmp"
[[ "$out"$'\n' == *"TMP $tmp"$'\n'* ]] || fail "  … over mutants_tmp" "$out"
cp "$tmp/limits" "$limits"
# What nextest missed is tested again with cargo test, which runs the
# doctests: only what both miss is missed, and each is named exactly.
gone='src/x.rs:1:2: replace a | b -> Option<u8> with Some(0)' left='src/x.rs:3:4: replace f -> 0'
expect "mutants: one only a doctest catches is caught" 0 mutants RC=2 MISSED="$gone" MISSED2="" CAUGHT2="$gone" RC2=0
[[ "$out" == *'--output mutants.out --minimum-test-timeout 300 --test-tool cargo --re ^src/x\.rs:1:2: replace a \| b -> Option<u8> with Some\(0\)$'* ]] || fail "  … tested again by its exact name" "$out"
[[ ! -s "$m/mutants.out/missed.txt" && "$(cat "$m/mutants.out/caught.txt")" == "$gone" ]] || fail "  … and listed as caught"
expect "mutants: one that times out the second time is caught" 0 mutants RC=2 MISSED="$gone" MISSED2="" TIMEOUT2="$gone" RC2=3
expect "mutants: one both runs miss fails beside one that is caught" 2 mutants RC=2 MISSED="$gone"$'\n'"$left" MISSED2="$left" CAUGHT2="$gone"
[[ "$(cat "$m/mutants.out/missed.txt")" == "$left" ]] || fail "  … and is the only one listed" "$(cat "$m/mutants.out/missed.txt")"
expect "mutants: one the second run does not list stays missed" 2 mutants RC=2 MISSED="$gone" MISSED2="" CAUGHT2="$left" RC2=0
expect "mutants: lists that cannot be joined are no pass" 1 mutants RC=2 MISSED="$gone" MISSED2="" CAUGHT2="$gone" RC2=0 BLOCK=1
expect "mutants: unmutated tests that fail" 4 mutants RC=4
[[ "$out" == *"needs a 'slow-timeout' in the repository's .config/nextest.toml"* ]] || fail "  … names the limit per test" "$out"
expect "mutants: a second run that fails is no pass" 1 mutants RC=2 MISSED="$gone" RC2=4
[[ "$out" == *"the second run did not finish (exit 4"* ]] || fail "  … and says so" "$out"
for own in "--timeout 90" -t90 --minimum-test-timeout=90; do
  # shellcheck disable=SC2086 # the options, split into words
  expect "mutants: the second run keeps $own" 2 run env MORU_GUARDED=1 RC=2 MISSED="$gone" PATH="$tmp/argcargo:$PATH" just mutants $own --file x.rs
  [[ "$out" == *"--output mutants.out --test-tool cargo $own --re "* ]] || fail "  … in place of the floor" "$out"
done
expect "mutants: a run with its own test tool is one run" 2 run env MORU_GUARDED=1 RC=2 MISSED="$gone" PATH="$tmp/argcargo:$PATH" just mutants --test-tool cargo --file x.rs
[[ "$out" != *nextest* && "$out" != *"--re"* ]] || fail "  … with what it names" "$out"
# cargo-mutants reads --file from the root and exits 0 when it matches
# nothing (cargo-mutants 27.1.0: "Found 0 mutants to test").
expect "mutants: a scoped run that finds no mutant fails" 1 mutants FOUND='[ ]'
[[ "$out" == *"no mutant found for the arguments (--file x.rs), though the repository has some: they filtered out every mutant (a --file glob is read from the repository's root"* ]] \
  || fail "  … and says where the glob is read from" "$out"
# The list is removed before each run: a run that writes none is not judged
# by an earlier run's.
mkdir -p "$m/mutants.out" && echo '[]' >"$m/mutants.out/mutants.json"
expect "mutants: an earlier run's empty list does not fail a run that writes none" 0 mutants NOOUT=1
[[ "$out" != *"No such file"* ]] || fail "  … nor print an error for the missing list" "$out"
# mutants_with <VAR=value>... <arguments>...: just mutants with these
# arguments in place of --file x.rs.
mutants_with() {
  local -a vars=()
  while (($#)) && [[ "$1" == [A-Z]*=* ]]; do vars+=("$1") && shift; done
  run env MORU_GUARDED=1 PATH="$tmp/argcargo:$PATH" "${vars[@]}" just mutants "$@"
}
expect "mutants: a filter in any spelling that finds no mutant fails" 1 mutants_with FOUND='[]' -vfx.rs
expect "mutants: a run without arguments that finds no mutant passes" 0 mutants_with FOUND='[]'
# Only arguments that filter out the repository's mutants fail: `--list`
# (the stub: $ALL unscoped, one by default; $SCOPED with arguments, none by
# default) tells. An empty shard, and a repository with no mutants yet,
# pass.
expect "mutants: an empty shard passes" 0 mutants_with FOUND='[]' --shard 3/3
expect "mutants: an empty shard of a run whose filter finds some passes" 0 mutants_with FOUND='[]' SCOPED='[0]' --file x.rs --shard=3/3
expect "mutants: a filter and a shard that find none fail" 1 mutants_with FOUND='[]' --file x.rs --shard 3/3
[[ "$out" == *"no mutant found for the arguments (--file x.rs --shard 3/3), though the repository has some: they filtered out every mutant"* ]] || fail "  … naming the arguments" "$out"
expect "mutants: an option on a repository with no mutants yet passes" 0 mutants_with FOUND='[]' ALL='[]' --timeout 60
expect "mutants: a failed listing fails" 1 mutants_with FOUND='[]' LISTFAIL=1 --file x.rs
[[ "$out" == *"'cargo mutants --list' failed"* ]] || fail "  … says so" "$out"
# skip = mutants leaves the release gate out, not a run asked for
# (verify-release: tests/checks-recipes.sh).
cp "$m/moru.conf" "$tmp/moru.conf.kept"
printf 'visibility = private\nskip = mutants  # shares its machine\n' >>"$m/moru.conf"
expect "mutants: skip = mutants still runs a run asked for" 0 mutants_with --file x.rs
[[ "$out" == *"cargo mutants"* ]] || fail "  … runs cargo-mutants" "$out"
cp "$tmp/moru.conf.kept" "$m/moru.conf"

# Many mutants run in parts, each a run of its own. The stub lists $COUNT
# mutants, catches one mutant per part and misses one in the part $MISS
# names; it leaves no list for the part $STOP names, and changes a file in
# the part $EDIT names.
mkdir -p "$tmp/partcargo"
# shellcheck disable=SC2016 # stub script: expanded when it runs
{
  echo '#!/usr/bin/env bash'
  printf '[[ "$1" == metadata ]] && exec %q "$@"\n' "$(command -v cargo)"
  versions
  echo '[[ "$*" == *" --output mutants.out "* ]] && { mkdir -p mutants.out/mutants.out; : >mutants.out/mutants.out/caught.txt; : >mutants.out/mutants.out/timeout.txt; exit 2; }'
  echo '[[ "$2" == --list ]] && { seq "$COUNT"; exit 0; }'
  echo 'while (($#)) && [[ "$1" != --shard ]]; do shift; done; echo "SHARD ${2:-none}"'
  echo '[[ -n "${2:-}" && "${STOP:-}" == "$2" ]] && exit 2'
  echo '[[ -n "${2:-}" && "${HANG:-}" == "$2" ]] && { trap "MISS=$2" INT; : >"$STARTED"; sleep 30 & wait; }'
  echo 'if [[ -n "${LEAVE:-}" ]]; then sleep 10 >/dev/null 2>&1 & fi'
  echo '[[ -n "${2:-}" && "${EDIT:-}" == "$2" ]] && echo edited >>"${EDITED:-docs/rules.md}"'
  echo 'rm -rf mutants.out; mkdir mutants.out; echo "[0]" >mutants.out/mutants.json'
  echo 'echo "caught ${2:-}" >mutants.out/caught.txt; : >mutants.out/missed.txt'
  echo '[[ -z "${2:-}" || "${MISS:-}" != "$2" ]] || { echo "missed $2" >mutants.out/missed.txt; exit 2; }'
} >"$tmp/partcargo/cargo"
chmod +x "$tmp/partcargo/cargo"
parts() {
  local -a vars=()
  while (($#)) && [[ "$1" == [A-Z]*=* ]]; do vars+=("$1") && shift; done
  run env MORU_GUARDED=1 PATH="$tmp/partcargo:$PATH" "${vars[@]}" just mutants "$@"
}
expect "mutants: 200 run as one" 0 parts COUNT=200
[[ "$out" == *"SHARD none"* ]] || fail "  … without a shard" "$out"
expect "mutants: more run in parts" 0 parts COUNT=401
[[ "$out" == *"SHARD 0/3"*"SHARD 1/3"*"SHARD 2/3"*"none of 401 mutants missed, in 3 parts"* ]] || fail "  … each of them" "$out"
expect "mutants: a missed one in an early part fails after the last" 2 parts COUNT=401 MISS=0/3
[[ "$out" == *"SHARD 2/3"* && "$(cat "$m/mutants.out/missed.txt")" == "missed 0/3" && "$(wc -l <"$m/mutants.out/caught.txt")" == 3 ]] \
  || fail "  … with the lists of every part joined" "$out"
expect "mutants: a part that does not finish stops the run" 2 parts COUNT=401 MISS=0/3 STOP=1/3
[[ "$out" == *"part 2 of 3 did not finish"*"just mutants --shard 1/3"*"1 missed in the parts before it"* && "$out" != *"SHARD 2/3"* ]] || fail "  … names it, and the missed ones before it" "$out"
[[ "$(cat "$m/mutants.out.parts/missed.txt")" == "missed 0/3" ]] || fail "  … whose list is kept"
expect "mutants: a tree changed between parts stops the run" 1 parts COUNT=401 EDIT=0/3
[[ "$out" == *"the working tree changed while part 1 of 3 ran"* ]] || fail "  … and says so" "$out"
# The interrupted part reports a missed mutant, as one that only failed
# would; script(1) gives the run a terminal.
# shellcheck disable=SC2016 # expanded by the inner bash
expect "mutants: Ctrl-C stops a run in parts" nonzero run env MORU_GUARDED=1 COUNT=401 HANG=0/3 STARTED="$tmp/started" PATH="$tmp/partcargo:$PATH" bash -c \
  '(for _ in $(seq 300); do [[ -e "$STARTED" ]] && break; sleep 0.1; done; printf "\003"; sleep 1) | timeout 45 script -qfec .moru/scripts/mutants-parts.sh /dev/null'
[[ "$out" == *"SHARD 0/3"*interrupted* && "$out" != *"SHARD 1/3"* ]] || fail "  … before the next part" "$out"
git_ -C "$m" checkout -q -- docs/rules.md
expect "mutants: a new untracked file between parts stops the run" 1 parts COUNT=401 EDIT=0/3 EDITED=new.txt
git -C "$m" cat-file -e "$(git -C "$m" hash-object new.txt)" 2>/dev/null && fail "  … which leaves no copy in .git"
rm "$m/new.txt"
# A run that holds the lock stands for one waiting in the queue.
for args in "" "--file x.rs"; do
  # shellcheck disable=SC2086 # $args is split on purpose
  expect "mutants: a second run in one tree is refused${args:+, also with arguments}" 1 \
    flock "$m/mutants.out.lock" env MORU_GUARDED=1 COUNT=401 PATH="$tmp/partcargo:$PATH" just --justfile "$m/justfile" mutants $args
  [[ "$out" == *"another mutation run of this directory has not ended"* && "$out" != *SHARD* ]] || fail "  … and says why" "$out"
done
expect "mutants: a run that leaves a process behind" 0 parts COUNT=401 LEAVE=1
expect "  … and one with arguments" 0 parts COUNT=401 LEAVE=1 --file x.rs
expect "  … hold no lock against the next run" 0 parts COUNT=200
expect "mutants: a shard given by hand is one run" 0 parts COUNT=401 --shard 1/3
[[ "$out" == *"SHARD 1/3"* && "$out" != *"part 1"* ]] || fail "  … of that shard" "$out"
expect "mutants: any argument makes one run" 0 parts COUNT=401 --iterate
[[ "$out" == *"SHARD none"* ]] || fail "  … without a shard" "$out"
ln -s docs "$m/untracked-link"
ln -s gone "$m/dangling"
expect "mutants: untracked links do not stop a run in parts" 0 parts COUNT=401
rm "$m/untracked-link" "$m/dangling"

finish
