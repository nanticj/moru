#!/usr/bin/env bash
# Regression tests of the checks of the commits no remote holds
# (check-private.sh --unpushed and check-commit-msg.sh --unpushed, as
# `just verify` runs them).
# Private-looking values are assembled at run time, so this file itself passes
# the private-data check.
# shellcheck source=shared/private.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/private.sh"

# --unpushed (just verify): the local commits no remote holds, made with the
# hooks off, are checked as pre-push checks them.
r="$tmp/unpushed"
repo "$r"
expect "--unpushed: no commit yet (private)" 0 bash -c "cd '$r' && '$scripts/check-private.sh' --unpushed"
expect "--unpushed: no commit yet (message)" 0 bash -c "cd '$r' && '$scripts/check-commit-msg.sh' --unpushed"
[[ "$out" == "check-commit-msg: ok, unpushed commits (none yet)" ]] || fail "  … says so" "$out"
expect "--unpushed takes no arguments" 2 bash -c "cd '$r' && '$scripts/check-private.sh' --unpushed HEAD"
commit_file "$r" a.txt ok 'chore: base'
git_ -C "$r" push -q origin develop
GIT_AUTHOR_EMAIL="$mail" git_ -C "$r" commit -q --allow-empty -m 'feat: identity'
expect "--unpushed finds an identity committed with the hooks off" 1 bash -c "cd '$r' && '$scripts/check-private.sh' --unpushed"
has "  … names the commit" "(message/identity)"
expect "  … also without private-terms.txt" 1 bash -c "cd '$r' && HOME='$tmp/none' '$scripts/check-private.sh' --unpushed"
git_ -C "$r" push -q origin develop
expect "--unpushed: a pushed commit is not checked again" 0 bash -c "cd '$r' && '$scripts/check-private.sh' --unpushed"
expect "--unpushed: clean, without private-terms.txt" 0 bash -c "cd '$r' && HOME='$tmp/none' '$scripts/check-private.sh' --unpushed"
git_ -C "$r" commit -q --allow-empty -m 'bad subject'
expect "--unpushed finds a subject committed with the hooks off" 1 bash -c "cd '$r' && '$scripts/check-commit-msg.sh' --unpushed"
git_ -C "$r" checkout -q --detach
expect "  … also on a detached HEAD" 1 bash -c "cd '$r' && '$scripts/check-commit-msg.sh' --unpushed"
git_ -C "$r" checkout -q develop
git_ -C "$r" push -q origin develop
expect "--unpushed: a pushed subject is not checked again" 0 bash -c "cd '$r' && '$scripts/check-commit-msg.sh' --unpushed"
[[ "$out" == "check-commit-msg: ok, unpushed commits"* ]] || fail "  … says so" "$out"
# develop and main are pushed whatever HEAD is; another local branch is not.
git_ -C "$r" branch -q feature/x
GIT_AUTHOR_EMAIL="$mail" git_ -C "$r" commit -q --allow-empty -m 'bad develop subject'
git_ -C "$r" checkout -q feature/x
expect "--unpushed checks develop from another branch" 1 bash -c "cd '$r' && '$scripts/check-commit-msg.sh' --unpushed"
has "  … names its commit" "commit $(git -C "$r" rev-parse --short=12 develop) "
expect "  … for private data too" 1 bash -c "cd '$r' && '$scripts/check-private.sh' --unpushed"
git_ -C "$r" checkout -q -b main develop
git_ -C "$r" branch -q -f develop origin/develop
git_ -C "$r" checkout -q feature/x
expect "--unpushed checks main from another branch" 1 bash -c "cd '$r' && '$scripts/check-commit-msg.sh' --unpushed"
git_ -C "$r" branch -q -f main origin/develop
git_ -C "$r" checkout -q -b feature/y
GIT_AUTHOR_EMAIL="$mail" git_ -C "$r" commit -q --allow-empty -m 'feat: on y'
git_ -C "$r" checkout -q feature/x
expect "--unpushed leaves another local branch alone" 0 bash -c "cd '$r' && '$scripts/check-private.sh' --unpushed"
git_ -C "$r" checkout -q develop

finish
