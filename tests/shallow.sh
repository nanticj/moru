#!/usr/bin/env bash
# Regression tests of the checks of `just verify` that read history
# (check-version, check-private --unpushed, check-commit-msg --unpushed) in a
# shallow clone (`git clone --depth 1`) and a partial clone
# (`--filter=blob:none`) of a member generated from this working tree by
# new-member.sh.
# shellcheck source=shared/member.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/member.sh"

# History: the start, released as v0.1.0; then a commit that does not
# raise the version, which check-version refuses.
fresh origin
git_ -C "$m" tag -a v0.1.0 -m "moru-test v0.1.0"
echo "// change" >>"$m/crates/moru-test/src/lib.rs"
commit
expect "full history: a version not above the release" 1 run .moru/scripts/check-version.py

c="$tmp/shallow"
git_ clone -q --depth 1 "file://$m" "$c"
[[ "$(git -C "$c" rev-parse --is-shallow-repository)" == true ]] || fail "test setup: the clone is shallow"
expect "shallow clone: a version not above the release" 1 bash -c "cd '$c' && .moru/scripts/check-version.py"
[[ "$out" == *"this clone is shallow"*"git fetch --unshallow --tags"* ]] || fail "  … says the clone is shallow and how to fetch" "$out"
git_ -C "$c" fetch -q --unshallow --tags
expect "  … and after fetching, refuses the version" 1 bash -c "cd '$c' && .moru/scripts/check-version.py"
[[ "$out" == *"not above the latest release v0.1.0"* ]] || fail "  … naming the release" "$out"

# The commits the clone holds are on its remote: nothing to check, and
# the shallow boundary is no error.
expect "shallow clone: --unpushed with nothing local" 0 bash -c "cd '$c' && .moru/scripts/check-private.sh --unpushed"
expect "shallow clone: commit messages with nothing local" 0 bash -c "cd '$c' && .moru/scripts/check-commit-msg.sh --unpushed"
# A local commit on top of the shallow history is checked.
at="@"
printf 'mail alice%scorp.io\n' "$at" >"$c/notes.txt"
git_ -C "$c" add notes.txt && git_ -C "$c" commit -qm "wip notes"
expect "shallow clone: --unpushed finds a local commit's address" 1 bash -c "cd '$c' && .moru/scripts/check-private.sh --unpushed"
[[ "$out" == *"notes.txt:1"* ]] || fail "  … names it" "$out"
expect "shallow clone: --unpushed finds a local commit's subject" 1 bash -c "cd '$c' && .moru/scripts/check-commit-msg.sh --unpushed"
[[ "$out" == *"commit $(git -C "$c" rev-parse --short=12 HEAD) subject is not"* ]] || fail "  … names it" "$out"

# A shallow clone without a remote: its whole history, from the shallow
# boundary, is local; the boundary commit is scanned whole, not failed.
d="$tmp/detached"
git_ clone -q --depth 1 "file://$m" "$d"
git_ -C "$d" remote remove origin
expect "shallow clone without a remote: --unpushed" 0 bash -c "cd '$d' && .moru/scripts/check-private.sh --unpushed"
expect "shallow clone without a remote: commit messages" 0 bash -c "cd '$d' && .moru/scripts/check-commit-msg.sh --unpushed"

# A partial clone (no blobs until needed): the checks fetch the blobs they
# read and find what a full clone finds.
git_ -C "$m" config uploadpack.allowFilter true
pc="$tmp/partial"
git_ clone -q --filter=blob:none "file://$m" "$pc"
expect "partial clone: a version not above the release" 1 bash -c "cd '$pc' && .moru/scripts/check-version.py"
printf 'mail alice%scorp.io\n' "$at" >"$pc/notes.txt"
git_ -C "$pc" add notes.txt && git_ -C "$pc" commit -qm "feat: notes"
expect "partial clone: --unpushed finds a local commit's address" 1 bash -c "cd '$pc' && .moru/scripts/check-private.sh --unpushed"
expect "partial clone: the file scan" 1 bash -c "cd '$pc' && .moru/scripts/check-private.sh"
[[ "$out" == *"notes.txt:1"* ]] || fail "  … names the file" "$out"

finish
