#!/usr/bin/env bash
# Regression tests of secret-modes.sh and the hooks that run it: in a
# repository with skip = private, the files marked -text and the directories
# above them are closed to the group and others after a checkout or merge.
# shellcheck source=lib.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

umask 0002
r="$tmp/store"
mkdir -p "$r/.moru" "$r/credentials/aws"
cp -a "$moru/.moru/scripts" "$r/.moru/scripts"
git_r() { git_ -C "$r" "$@"; }
git_r init -q -b develop
printf 'visibility = private\nkind = plain\nskip = private  # holds credentials\n' >"$r/moru.conf"
printf 'credentials/** -text\ncredentials/*/*.pub text\n' >"$r/.gitattributes"
printf 'secret-value-1\n' >"$r/credentials/aws/id_rsa"
printf 'public key\n' >"$r/credentials/aws/id_rsa.pub"
printf 'notes\n' >"$r/notes.md"
git_r add -A
git_r commit -qm "chore: start"
modes() { (cd "$r" && stat -c '%n %a' . .git credentials credentials/aws credentials/aws/id_rsa credentials/aws/id_rsa.pub notes.md); }
run() { (cd "$r" && .moru/scripts/secret-modes.sh); }

expect "the secret file and its directories start open" 0 modes
[[ "$out" == *"credentials 775"*"credentials/aws/id_rsa 664"* ]] || fail "  … at the umask" "$out"

# Without skip = private nothing changes.
sed -i '/^skip = private/d' "$r/moru.conf"
expect "no skip = private: exit 0" 0 run
[[ -z "$out" ]] || fail "  … and prints nothing" "$out"
expect "  … modes unchanged" 0 modes
[[ "$out" == *"credentials/aws/id_rsa 664"* ]] || fail "  … the secret stays 664" "$out"
printf 'skip = private  # holds credentials\n' >>"$r/moru.conf"

expect "skip = private: closes the secrets" 0 run
[[ "$out" == "secret-modes: closed 5 path(s) to the group and others"* ]] || fail "  … counting the file, its two directories, the root and the git directory" "$out"
[[ "$out" != *secret-value* && "$out" != *credentials* ]] || fail "  … never what a file holds, nor its name" "$out"
expect "  … modes" 0 modes
[[ "$out" == *". 700"*".git 700"*"credentials 700"*"credentials/aws 700"*"credentials/aws/id_rsa 600"*"credentials/aws/id_rsa.pub 664"*"notes.md 664"* ]] \
  || fail "  … the public key and other files unchanged" "$out"
expect "a second run changes nothing" 0 run
[[ -z "$out" ]] || fail "  … and prints nothing" "$out"

# An untracked secret is closed too; a symbolic link is never followed.
printf 'secret-value-2\n' >"$r/credentials/aws/new_key"
chmod 664 "$r/credentials/aws/new_key"
printf 'outside\n' >"$tmp/outside"
chmod 664 "$tmp/outside"
ln -s "$tmp/outside" "$r/credentials/link"
expect "an untracked secret" 0 run
[[ "$(stat -c %a "$r/credentials/aws/new_key")" == 600 ]] || fail "  … is closed" "$out"
[[ "$(stat -c %a "$tmp/outside")" == 664 ]] || fail "  … and a link's target is left as it is" "$out"
rm "$r/credentials/aws/new_key" "$r/credentials/link"

# Any name: a leading dash, and a newline inside and at the end.
for n in "-n" $'a\nb' $'c\n'; do
  printf 'secret\n' >"$r/credentials/$n"
  chmod 664 "$r/credentials/$n"
done
expect "names with a leading dash or a newline are closed" 0 run
[[ "$(stat -c %a -- "$r/credentials/-n" "$r/credentials/"$'a\nb' "$r/credentials/"$'c\n' | tr '\n' ' ')" == "600 600 600 " ]] \
  || fail "  … are closed" "$out"
rm -- "$r/credentials/-n" "$r/credentials/"$'a\nb' "$r/credentials/"$'c\n'

# A tracked directory replaced by a link: nothing through it is changed.
mv "$r/credentials" "$tmp/kept"
mkdir -p "$tmp/outside-dir/aws"
printf 'other\n' >"$tmp/outside-dir/aws/id_rsa"
chmod 664 "$tmp/outside-dir/aws/id_rsa"
chmod 775 "$tmp/outside-dir/aws"
ln -s "$tmp/outside-dir" "$r/credentials"
expect "a directory replaced by a link" 0 run
[[ "$(stat -c %a "$tmp/outside-dir/aws/id_rsa") $(stat -c %a "$tmp/outside-dir/aws")" == "664 775" ]] \
  || fail "  … leaves what it points at as it is" "$out"
rm "$r/credentials"
mv "$tmp/kept" "$r/credentials"

# A secret deleted between the check and the chmod is named as vanished.
printf 'secret\n' >"$r/credentials/gone"
chmod 664 "$r/credentials/gone" "$r/credentials/aws/id_rsa"
mkdir -p "$tmp/bin"
printf '#!/bin/sh\nrm -f "%s"\nexec %s "$@"\n' "$r/credentials/gone" "$(command -v chmod)" >"$tmp/bin/chmod"
"$(command -v chmod)" +x "$tmp/bin/chmod"
expect "a secret that vanishes" 1 env PATH="$tmp/bin:$PATH" bash -c "cd '$r' && .moru/scripts/secret-modes.sh"
[[ "$out" == *"credentials/gone: vanished or unreadable during the run; run it again"* && "$out" == *"closed 1 path(s)"* ]] \
  || fail "  … is named, and the others are still closed" "$out"
[[ "$out" != *"cannot remove"* && "$out" != *"No such file"* ]] || fail "  … with one message, no ownership or raw error" "$out"
printf 'secret\n' >"$r/credentials/gone"
chmod 664 "$r/credentials/gone"
printf '#!/bin/sh\nrm -f "%s"\nexec %s "$@"\n' "$r/credentials/gone" "$(command -v stat)" >"$tmp/bin/stat"
rm "$tmp/bin/chmod"
"$(command -v chmod)" +x "$tmp/bin/stat"
expect "a secret that vanishes before the first look" 1 env PATH="$tmp/bin:$PATH" bash -c "cd '$r' && .moru/scripts/secret-modes.sh"
[[ "$out" == *"credentials/gone: vanished or unreadable during the run; run it again"* && "$out" != *"cannot statx"* ]] \
  || fail "  … is named the same way" "$out"
rm "$tmp/bin/stat"

# The hooks: a branch switch and a merge rewrite the secret with the umask.
hooked() { git -c core.hooksPath="$r/.moru/scripts/hooks" -C "$r" "$@"; }
git_r switch -qc other
printf 'secret-value-3\n' >"$r/credentials/aws/id_rsa"
git_r commit -qam "chore: rotate"
git_r switch -q develop
[[ "$(stat -c %a "$r/credentials/aws/id_rsa")" == 664 ]] || fail "without the hooks a switch leaves the secret at the umask"
chmod 600 "$r/credentials/aws/id_rsa"
expect "post-checkout: switch" 0 hooked switch -q other
[[ "$(stat -c %a "$r/credentials/aws/id_rsa")" == 600 ]] || fail "  … the secret is closed again" "$out"
hooked switch -q develop >/dev/null 2>&1
chmod 600 "$r/credentials/aws/id_rsa"
expect "post-merge: merge" 0 hooked merge -q --ff-only other
[[ "$(stat -c %a "$r/credentials/aws/id_rsa")" == 600 ]] || fail "  … the secret is closed again" "$out"

# A topic branch that adds a secret, rebased onto a develop that moved: the
# replayed commit writes the file with the umask, and only post-rewrite runs
# after it.
git_r switch -qc topic
printf 'secret-value-4\n' >"$r/credentials/aws/topic_key"
git_r add credentials/aws/topic_key
git_r commit -qm "chore: add a key"
git_r switch -q develop
printf 'more notes\n' >>"$r/notes.md"
git_r commit -qam "chore: notes"
git_r switch -q topic
chmod 600 "$r/credentials/aws/topic_key"
expect "post-rewrite: rebase of a branch that adds a secret" 0 hooked rebase -q develop
[[ "$(stat -c %a "$r/credentials/aws/topic_key")" == 600 ]] || fail "  … the secret is closed again" "$(stat -c %a "$r/credentials/aws/topic_key")"
hooked switch -q develop >/dev/null 2>&1

# A new worktree: its own files are closed, not the main tree's.
expect "post-checkout: worktree add" 0 hooked worktree add -q "$tmp/wt" other
[[ "$(stat -c %a "$tmp/wt/credentials") $(stat -c %a "$tmp/wt/credentials/aws/id_rsa")" == "700 600" ]] \
  || fail "  … the new worktree's secrets are closed" "$out"

# setup.sh --hooks closes them once, from any directory.
chmod 664 "$r/credentials/aws/id_rsa"
expect "setup --hooks" 0 bash -c "cd '$tmp' && '$r/.moru/scripts/setup.sh' --hooks"
[[ "$(stat -c %a "$r/credentials/aws/id_rsa")" == 600 ]] || fail "  … closes the secrets" "$out"
chmod 664 "$r/credentials/aws/id_rsa"
printf '#!/bin/sh\nexit 1\n' >"$tmp/bin/chmod"
"$(command -v chmod)" +x "$tmp/bin/chmod"
expect "  … fails when a secret cannot be closed" 1 env PATH="$tmp/bin:$PATH" bash -c "cd '$tmp' && '$r/.moru/scripts/setup.sh' --hooks"
[[ "$out" == *"not every secret is closed"* ]] || fail "  … and says so" "$out"
rm "$tmp/bin/chmod"
chmod 600 "$r/credentials/aws/id_rsa"

# A path in the repository names it; outside one, the error says so.
chmod 775 "$r"
expect "a path in a subdirectory names the repository" 0 bash -c "cd '$r/credentials' && ../.moru/scripts/secret-modes.sh ."
[[ "$(stat -c %a "$r")" == 700 ]] || fail "  … whose root is closed" "$out"
chmod 775 "$r"
expect "a file path names its repository" 0 "$r/.moru/scripts/secret-modes.sh" "$r/notes.md"
[[ "$(stat -c %a "$r")" == 700 ]] || fail "  … whose root is closed" "$out"
expect "outside a repository" 2 "$r/.moru/scripts/secret-modes.sh" "$tmp"
[[ "$out" == *"is not in a git working tree"* ]] || fail "  … says so" "$out"

# A linked worktree's git directory is under the main one's: both closed.
chmod 775 "$r" "$tmp/wt" "$r/.git"
expect "a linked worktree" 0 bash -c "cd '$tmp/wt' && '$r/.moru/scripts/secret-modes.sh'"
[[ "$(stat -c %a "$tmp/wt") $(stat -c %a "$r/.git")" == "700 700" ]] || fail "  … modes" "$out"

finish
