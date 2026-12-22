#!/usr/bin/env bash
# Regression tests of the checks of moru's own justfile that no shared script
# makes: `just structure` (.moru/rules/style.md#description),
# scripts/check-recipes.py, scripts/check-copies.py and the hooks check of
# `just check`, on a copy of this working tree; of scripts/run-tests.sh; of
# the `expect` helper of tests/lib.sh; and of the shared scripts under a
# member's own ty.
# shellcheck source=lib.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

src="$tmp/moru"
copy_moru "$src"
for f in README.md CLAUDE.md llms.txt; do cp "$src/$f" "$tmp/$f"; done
reset() { for f in README.md CLAUDE.md llms.txt; do cp "$tmp/$f" "$src/$f"; done; }
desc() { just --justfile "$src/justfile" structure; }

# A member that runs ty from its root, without moru's ty.toml, finds nothing
# in its copy of the shared scripts, which it may not edit.
mkdir -p "$tmp/member/.moru"
cp -r "$moru/.moru/scripts" "$tmp/member/.moru/"
git init -q "$tmp/member"
ty="$(grep -oE 'ty@[0-9.]+' "$moru/justfile")"
expect "a member's own ty finds nothing in the shared scripts" 0 \
  env -C "$tmp/member" uvx --quiet "$ty" check --error-on-warning --no-progress --output-format concise .moru/scripts

expect "check-description: the same in every copy" 0 desc
expect "check-description: takes no arguments" 2 "$src/scripts/check-description.py" --all
[[ "$out" == *"usage: check-description.py (no arguments; got --all)"* ]] || fail "  … says so" "$out"
# The description is the paragraph after the title; its last line ends it.
sed -i '3,/^$/ s/them\.$/them. Also more./' "$src/README.md"
expect "check-description: two sentences in README.md" 1 desc
[[ "$out" == *"README.md: the description must be one sentence"* ]] || fail "  … says so" "$out"
reset
sed -i '3s/^Common/Shared/' "$src/CLAUDE.md"
expect "check-description: CLAUDE.md differs" 1 desc
[[ "$out" == *"CLAUDE.md: description differs from README.md"* ]] || fail "  … names it" "$out"
reset
sed -i '3s/^> Common/> Shared/' "$src/llms.txt"
expect "check-description: llms.txt differs" 1 desc
[[ "$out" == *"llms.txt: description differs from README.md"* ]] || fail "  … names it" "$out"
reset
for f in README.md CLAUDE.md llms.txt; do sed -i '3,/^$/ s/them\.$/them/' "$src/$f"; done
expect "check-description: no final period" 1 desc
[[ "$out" == *"README.md: the description must be one sentence ending in '.'"* ]] || fail "  … says so, in every copy alike" "$out"
reset
sed -i 's/^Status: active /Status: stable /' "$src/llms.txt"
expect "check-description: llms.txt status label differs" 1 desc
[[ "$out" == *"status label 'stable' differs from README.md ('active')"* ]] || fail "  … names both" "$out"
reset
rm "$src/llms.txt"
expect "check-description: a missing llms.txt" 1 desc
[[ "$out" == *"missing llms.txt"* ]] || fail "  … names it" "$out"
reset
# moru's README: its own label and sections (.moru/rules/style.md#readme).
sed -i 's/^> \*\*Status: active\./> **Status: stable./; s/^Status: active /Status: stable /' "$src/README.md" "$src/llms.txt"
expect "check-description: a status label other than active" 1 desc
[[ "$out" == *"README.md: the status label is 'active' (got: stable)"* ]] || fail "  … says so" "$out"
reset
sed -i 's/^## Contents$/## Overview/' "$src/README.md"
expect "check-description: a README section of its own" 1 desc
[[ "$out" == *"found: ## Members|## Overview|## Setup"* ]] || fail "  … names it" "$out"
reset

# Two copies of a fact that differ are a finding: the Members lists, and
# the Python version against .moru/scripts/moru_conf.py's.
copies() { "$src/scripts/check-copies.py"; }
expect "check-copies: the copies agree" 0 copies
sed -i '/^- \[moru-net\]/d' "$src/llms.txt"
expect "check-copies: a member missing from llms.txt" 1 copies
[[ "$out" == *"llms.txt: the Members list differs from README.md's: missing ['- [moru-net]"* ]] || fail "  … names the item" "$out"
reset
sed -i 's/^- \[moru-quant\].*/- [moru-net](https:\/\/github.com\/nanticj\/moru-net)/' "$src/llms.txt"
expect "check-copies: a member listed twice in llms.txt" 1 copies
[[ "$out" == *"missing ['- [moru-quant]"*"extra ['- [moru-net]"* ]] || fail "  … names both" "$out"
reset
# The members in another order.
net="$(grep '^- \[moru-net\]' "$src/llms.txt")"
sed -i '/^- \[moru-net\]/d' "$src/llms.txt"
last="$(grep -n '^- \[moru-' "$src/llms.txt" | tail -1 | cut -d: -f1)"
sed -i "${last}a\\${net}" "$src/llms.txt"
expect "check-copies: the members in another order" 1 copies
reset
sed -i 's/^## Members$/## Repositories/' "$src/llms.txt"
expect "check-copies: llms.txt without a Members heading" 1 copies
[[ "$out" == *"llms.txt: no items under '## Members'"* ]] || fail "  … names it" "$out"
reset
printf '\xff' >"$src/llms.txt"
expect "check-copies: an llms.txt that is not UTF-8" 1 copies
[[ "$out" == *"llms.txt: cannot be read"* ]] || fail "  … names it" "$out"
reset
expect "check-copies: takes no arguments" 2 "$src/scripts/check-copies.py" --all
cp "$src/scripts/sync.py" "$tmp/sync.py"
sed -i '1s/--python >=[0-9.]* /--python >=3.1 /' "$src/scripts/sync.py"
expect "check-copies: a shebang with another Python" 1 copies
[[ "$out" == *"scripts/sync.py: Python 3.1 where"* ]] || fail "  … names it" "$out"
cp "$tmp/sync.py" "$src/scripts/sync.py"
sed -i '1s/--python >=\([0-9.]*\) /--python \1 /' "$src/scripts/sync.py"
expect "check-copies: a shebang in another form" 1 copies
[[ "$out" == *"scripts/sync.py: a Python version in another form: #!"* ]] || fail "  … names it" "$out"
cp "$tmp/sync.py" "$src/scripts/sync.py"
sed -i 's/^# requires-python = ">=[0-9.]*"$/# requires-python = ">=3.1"/' "$src/scripts/sync.py"
expect "check-copies: a requires-python with another Python" 1 copies
[[ "$out" == *"scripts/sync.py: Python 3.1 where"* ]] || fail "  … names it" "$out"
cp "$tmp/sync.py" "$src/scripts/sync.py"
sed -i 's/^# requires-python = ">=\([0-9.]*\)"$/# requires-python = ">= \1"/' "$src/scripts/sync.py"
expect "check-copies: a requires-python in another form" 1 copies
[[ "$out" == *"scripts/sync.py: a Python version in another form"* ]] || fail "  … names it" "$out"
cp "$tmp/sync.py" "$src/scripts/sync.py"
cp "$src/ty.toml" "$tmp/ty.toml"
sed -i 's/^python-version = .*/python-version = "3.1"/' "$src/ty.toml"
expect "check-copies: ty.toml with another Python" 1 copies
[[ "$out" == *"ty.toml: Python 3.1 where"* ]] || fail "  … names it" "$out"
cp "$tmp/ty.toml" "$src/ty.toml"
cp "$src/.moru/scripts/ruff.toml" "$tmp/ruff.toml"
sed -i 's/^target-version = .*/target-version = "py31"/' "$src/.moru/scripts/ruff.toml"
expect "check-copies: ruff.toml with another Python" 1 copies
[[ "$out" == *".moru/scripts/ruff.toml: Python 3.1 where"* ]] || fail "  … names it" "$out"
cp "$tmp/ruff.toml" "$src/.moru/scripts/ruff.toml"
expect "check-copies: restored, the copies agree" 0 copies
# The limit `just --list` shows is the one moru_recipes.py checks.
sed -i 's/at most 5 lines;/at most MAX_SHEBANG_LINES lines;/' "$src/.moru/scripts/moru-common.just"
expect "check-copies: a recipe limit not written as the number" 1 copies
[[ "$out" == *"gives MAX_SHEBANG_LINES where moru_recipes.MAX_SHEBANG_LINES is 5"* ]] || fail "  … names both" "$out"
sed -i 's/at most MAX_SHEBANG_LINES lines;/at most 5 lines;/' "$src/.moru/scripts/moru-common.just"
sed -i 's/at most 500$/at most 400/' "$src/justfile"
expect "check-copies: moru's justfile with another script limit" 1 copies
[[ "$out" == *"justfile: the comment of the recipes recipe gives 400 where moru_size.MAX_LINES is 500"* ]] || fail "  … names both" "$out"
sed -i 's/at most 400$/at most 500/' "$src/justfile"
# gate-tool.sh reads a tool's version from its first line in tools.txt.
cp "$src/.moru/scripts/tools.txt" "$tmp/tools.txt"
sed -i '0,/^cargo-deny 0\.22\.2 x86_64/s//cargo-deny 0.22.3 x86_64/' "$src/.moru/scripts/tools.txt"
expect "check-copies: a tool pinned at two versions" 1 copies
[[ "$out" == *"tools.txt: cargo-deny is pinned at 0.22.2, 0.22.3"* ]] || fail "  … names both" "$out"
cp "$tmp/tools.txt" "$src/.moru/scripts/tools.txt"

# A shebang recipe longer than the limit is a finding, in moru's justfile
# and in the shared recipe files.
recipes() { "$src/scripts/check-recipes.py"; }
expect "check-recipes: the recipes pass" 0 recipes
cp "$src/.moru/scripts/moru-common.just" "$tmp/common.just"
printf '\nlong:\n    #!/usr/bin/env bash\n    set -euo pipefail\n    echo 1\n    echo 2\n    echo 3\n' >>"$src/.moru/scripts/moru-common.just"
expect "check-recipes: a shebang recipe at the limit" 0 recipes
printf '    echo 4\n' >>"$src/.moru/scripts/moru-common.just"
expect "check-recipes: a shebang recipe over the limit" 1 recipes
[[ "$out" == *".moru/scripts/moru-common.just: recipe 'long' has 6 lines"* ]] || fail "  … names its file" "$out"
cp "$tmp/common.just" "$src/.moru/scripts/moru-common.just"
printf '\nlong:\n    #!/usr/bin/env bash\n    set -euo pipefail\n    echo 1\n    echo 2\n    echo 3\n    echo 4\n' >>"$src/justfile"
expect "check-recipes: a long one in moru's justfile" 1 recipes
[[ "$out" == *"justfile: recipe 'long' has 6 lines"* ]] || fail "  … names it" "$out"
git -C "$src" checkout -q -- justfile
# allow-duplicate-recipes lets moru's justfile replace a shared recipe, and
# would hide a recipe defined twice in one file: that is a finding.
printf '\ntwice:\n    echo 1\n\ntwice arg="x":\n    echo 2\n' >>"$src/justfile"
expect "check-recipes: a recipe defined twice in one file" 1 recipes
[[ "$out" == *"justfile: recipe 'twice' is defined 2 times"* ]] || fail "  … names it" "$out"
git -C "$src" checkout -q -- justfile
# A recipe is named by the file that defines it, not by one that defines a
# recipe whose name starts with it.
cp "$src/.moru/scripts/moru.just" "$tmp/moru.just"
printf '\nlong-other:\n    echo other\n' >>"$src/.moru/scripts/moru.just"
printf '\nlong:\n    #!/usr/bin/env bash\n    set -euo pipefail\n    echo 1\n    echo 2\n    echo 3\n    echo 4\n' >>"$src/.moru/scripts/moru-common.just"
expect "check-recipes: a recipe whose name another starts with" 1 recipes
[[ "$out" == *".moru/scripts/moru-common.just: recipe 'long' has 6 lines"* && "$out" != *".moru/scripts/moru.just: recipe 'long'"* ]] \
  || fail "  … names the file that defines it" "$out"
cp "$tmp/moru.just" "$src/.moru/scripts/moru.just"
cp "$tmp/common.just" "$src/.moru/scripts/moru-common.just"
expect "check-recipes: takes no arguments" 2 "$src/scripts/check-recipes.py" --all
[[ "$out" == *"usage: check-recipes.py"* ]] || fail "  … says so" "$out"

# Every script in scripts/, .moru/scripts/ and tests/ stays within 500
# lines (.moru/rules/code.md#code), untracked ones included; documents do not
# count.
seq 500 | sed 's/^/# /' >"$src/tests/long.sh"
seq 600 >"$src/tests/long.md"
expect "check-recipes: a script of 500 lines" 0 recipes
printf 'echo 501' >>"$src/tests/long.sh"
expect "check-recipes: a script over 500 lines" 1 recipes
[[ "$out" == *"tests/long.sh has 501 lines, at most 500"* && "$out" != *long.md* ]] || fail "  … names it, not the document" "$out"
rm "$src/tests/long.sh" "$src/tests/long.md"

# `just check` warns unless git runs moru's hooks, .moru/scripts/hooks, as
# in a member (moru_conf.py hooks).
hooks() { "$src/.moru/scripts/moru_conf.py" hooks "$src"; }
git -C "$src" config core.hooksPath "$src/scripts"
expect "check: another hooks directory" 1 hooks
git -C "$src" config core.hooksPath .moru/scripts/hooks
expect "check: moru's hooks enabled" 0 hooks

# run-tests.sh runs itself under guard.sh unless a guard encloses it: on a
# test slice of its own here, never the shared moru.slice. The cases after
# it run as nested in a guard, so they reach run-tests.sh itself.
mkdir -p "$src/tier" "$tmp/decoy/scripts" "$tmp/decoy/tier"
# shellcheck disable=SC2016 # expanded when the test file runs
printf 'echo "guarded: $MORU_GUARDED"\n' >"$src/tier/a.sh"
slice="morutest$$.slice"
expect "run-tests: an unguarded run goes through guard" 0 env -C "$src" -u MORU_GUARDED MORU_GUARD_SLICE="$slice" scripts/run-tests.sh tier
[[ "$out" == *"guard: "*"guarded: "@(capped|uncapped)* ]] || fail "  … and its files run in it" "$out"
# A test file's own guard never queues on the tier's lock, whatever
# XDG_CACHE_HOME the caller exported (tests/lib.sh drops it with the other
# XDG base directories).
cat >"$src/tier/a.sh" <<EOF
source "$src/tests/lib.sh"
timeout -k 2 60 env -u MORU_GUARDED MORU_GUARD_SLICE="morutest\$\$.slice" "$src/.moru/scripts/guard.sh" echo inner-ran
rc=\$?
systemctl --user stop "morutest\$\$.slice" 2>/dev/null || true
systemctl --user revert "morutest\$\$.slice" >/dev/null 2>&1 || true
exit "\$rc"
EOF
expect "run-tests: a test file's guard does not wait on the tier's queue lock under an exported XDG_CACHE_HOME" 0 \
  env -C "$src" -u MORU_GUARDED XDG_CACHE_HOME="$tmp/xdg-cache" MORU_GUARD_SLICE="$slice" scripts/run-tests.sh tier
[[ "$out" == *inner-ran* && "$out" != *"waiting for it to end"* ]] || fail "  … and its guard runs at once" "$out"
systemctl --user stop "$slice" 2>/dev/null || true
systemctl --user revert "$slice" >/dev/null 2>&1 || true
# Nor is a guard it runs nested, on another file system than the tier's
# (/proc), held to the user's start floor (tests/lib.sh sets a small one).
cat >"$src/tier/a.sh" <<EOF
source "$src/tests/lib.sh"
MORU_GUARD_DISK_DIR=/proc "$src/.moru/scripts/guard.sh" echo nested-ran
EOF
expect "run-tests: a test file's nested guard is not held to the user's min_free_disk" 0 \
  env -C "$src" MORU_GUARDED=uncapped MORU_GUARD_DISK_START=1023998976 scripts/run-tests.sh tier
[[ "$out" == *nested-ran* ]] || fail "  … and runs" "$out"
export MORU_GUARDED="${MORU_GUARDED:-uncapped}"
# run-tests.sh runs the tier of its own checkout, whatever an exported
# CDPATH holds.
printf 'echo real\n' >"$src/tier/a.sh"
printf 'echo decoy\n' >"$tmp/decoy/tier/a.sh"
expect "run-tests: an exported CDPATH" 0 env -C "$src" CDPATH="$tmp/decoy" scripts/run-tests.sh tier
[[ "$out" == *real* && "$out" != *decoy* ]] || fail "  … runs its own tests" "$out"
# The tier in another spelling runs the same files, tests/lib.sh never
# among them; the temporary files go on disk unless TMPDIR says otherwise.
rt="$tmp/rt"
mkdir -p "$rt/scripts" "$rt/tests"
cp "$src/scripts/run-tests.sh" "$rt/scripts/"
printf 'echo lib-ran\n' >"$rt/tests/lib.sh"
# shellcheck disable=SC2016 # expanded when the test file runs
printf 'echo "a-ran in $TMPDIR"\n' >"$rt/tests/a.sh"
for spelling in ./tests/ tests// "$rt/tests"; do
  expect "run-tests: a tier spelled another way skips lib.sh${spelling:+ ($spelling)}" 0 env -C "$tmp" -u TMPDIR "$rt/scripts/run-tests.sh" "$spelling"
  [[ "$out" == *"a-ran in /var/tmp"* && "$out" != *lib-ran* ]] || fail "  … runs the test file in /var/tmp" "$out"
done
expect "run-tests: a TMPDIR of the caller's is kept" 0 env TMPDIR="$tmp" "$rt/scripts/run-tests.sh" tests
[[ "$out" == *"a-ran in $tmp"$'\n'* || "$out" == *"a-ran in $tmp" ]] || fail "  … for the test files" "$out"
expect "run-tests: a relative TMPDIR is read from the caller's directory" 0 env -C "$tmp" TMPDIR=rel "$rt/scripts/run-tests.sh" tests
[[ "$out" == *"a-ran in $tmp/rel"$'\n'* || "$out" == *"a-ran in $tmp/rel" ]] || fail "  … for the test files" "$out"
# A Ctrl-C at the terminal stops the run, though timeout gives each file a
# process group of its own (script(1) gives the run a terminal). The key is
# sent once the file has started (it writes a marker), whatever the run's
# start-up takes; the file would sleep past the case's bound.
# started <marker>: wait, at most 30 s, until the file has written it.
started() { for _ in $(seq 300); do
  [[ -e "$1" ]] && return
  sleep 0.1
done; }
printf 'touch "%s"; sleep 60; echo a-ran\n' "$tmp/a.started" >"$src/tier/a.sh"
printf 'echo b-ran\n' >"$src/tier/b.sh"
expect "run-tests: Ctrl-C stops the run" nonzero bash -c \
  "$(declare -f started); (started '$tmp/a.started'; printf '\\003'; sleep 1) | timeout 45 script -qfec 'cd \"$src\" && scripts/run-tests.sh tier' /dev/null"
[[ -e "$tmp/a.started" && "$out" == *interrupted* && "$out" != *a-ran* && "$out" != *b-ran* ]] || fail "  … and the files after it" "$out"
# So does a TERM to the run (`timeout … just test`), and either stops the
# file's own background jobs too; the TERM is sent once the file has
# started its job. The output goes to a file: a capture would wait for
# every process left holding it.
# A duration of its own, so another run's sleep is never taken for it.
nap="97.$$"
printf '(sleep %s &)\ntouch "%s"\nsleep %s\n' "$nap" "$tmp/b.started" "$nap" >"$src/tier/a.sh"
(cd "$src" && exec scripts/run-tests.sh tier >"$tmp/run.out" 2>&1) &
run=$!
started "$tmp/b.started"
kill -TERM "$run"
rc=0 && wait "$run" || rc=$?
# The group's TERM is sent before the run exits; a job may take a moment
# to end after it.
for _ in $(seq 50); do
  left="$(pgrep -u "$(id -u)" -x -f "sleep $nap" || true)"
  [[ -n "$left" ]] || break
  sleep 0.1
done
out="$(cat "$tmp/run.out")"
if [[ -e "$tmp/b.started" && "$rc" == 130 && -z "$left" && "$out" == *interrupted* && "$out" != *b-ran* ]]; then
  pass "run-tests: a TERM stops the run and the file's own jobs"
else
  fail "run-tests: a TERM stops the run and the file's own jobs" "rc $rc; $out; left: $left"
fi
for p in $left; do kill "$p"; done
rm "$src/tier/b.sh"

# expect: a missing command or a traceback is not the failure a case
# expects. Run in a subshell, so its failure count is its own.
# outcome <name> <failures> <expect arguments...>: that call of expect
# counts that many failures.
outcome() {
  local name="$1" want="$2" got
  shift 2
  got="$( (failures=0 && expect "$@" >/dev/null && echo "$failures"))"
  if [[ "$got" == "$want" ]]; then pass "$name"; else fail "$name" "$got failures, expected $want"; fi
}
outcome "expect: 127 is not a nonzero failure" 1 x nonzero bash -c 'exit 127'
outcome "expect: 127 passes when named" 0 x 127 bash -c 'exit 127'
outcome "expect: a Python traceback fails" 1 x 1 bash -c 'echo "Traceback (most recent call last):"; exit 1'

# Every Python script of moru starts with the one first line that runs it
# offline on an installed Python (.moru/scripts/moru_conf.py's header
# says why); a module (not executable, no `#!`) has none.
first_line() {
  local l=''
  IFS= read -r l <"$moru/$1" || true
  printf '%s' "$l"
}
want="$(first_line .moru/scripts/moru_conf.py)"
odd=()
while IFS= read -r -d '' f; do
  line="$(first_line "$f")"
  if [[ -x "$moru/$f" || "$line" == '#!'* ]] && [[ "$line" != "$want" ]]; then odd+=("$f"); fi
done < <(git -C "$moru" ls-files -z --cached --others --exclude-standard -- '*.py')
if [[ "$want" =~ ^'#!/usr/bin/env -S uv run --offline --no-python-downloads --no-config --quiet --no-project --managed-python --python >='[0-9.]+' python -S -E'$ && ${#odd[@]} == 0 ]]; then
  pass "every Python script starts with the one offline first line"
else
  fail "every Python script starts with the one offline first line" "moru_conf.py: $want; others: ${odd[*]}"
fi

# A test file that does not end with `finish` exits 0 whatever failed.
unfinished=()
for f in "$moru"/tests/*.sh "$moru"/tests/release/*.sh; do
  [[ "$f" == */lib.sh || "$(tail -n1 "$f")" == finish ]] || unfinished+=("${f#"$moru"/}")
done
if ((${#unfinished[@]} == 0)); then pass "every test file ends with finish"; else fail "every test file ends with finish" "${unfinished[*]}"; fi

finish
