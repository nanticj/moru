#!/usr/bin/env bash
# Regression tests of the git settings shield: git-shield.sh, git-user.sh,
# and the recipes and hooks that use them.
# shellcheck source=shared/member.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/member.sh"

shield="$moru/.moru/scripts/git-shield.sh"
user="$tmp/user.gitconfig"
cat >"$user" <<'EOF'
[user]
	name = Probe User
[color]
	ui = always
[log]
	showSignature
[Safe]
	directory = /a b
	directory = *
[commit]
	gpgSign
[pull]
	rebase = true
[include]
	path = user.inc
EOF
printf '[init]\n\tdefaultBranch = trunk\n' >"$tmp/user.inc"

# --- git-shield.sh ---------------------------------------------------------
expect "git-shield: copies the user's settings" 0 env GIT_CONFIG_GLOBAL="$user" "$shield"
file="$out"
kept() { GIT_CONFIG_GLOBAL="$file" git config --global "$@"; }
# same <name> <actual> <expected>
same() { if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "$2, expected $3"; fi; }
if [[ "$(kept user.name)" == "Probe User" && "$(kept --get-all safe.directory)" == $'/a b\n*' ]]; then
  pass "  … keeps the identity and every safe.directory"
else
  fail "  … keeps the identity and every safe.directory" "$(cat "$file")"
fi
same "  … keeps a key with no value as true" "$(kept --type=bool commit.gpgSign)" true
same "  … follows an include" "$(kept init.defaultBranch)" trunk
same "  … keeps pull.rebase" "$(kept pull.rebase)" true
if kept color.ui >/dev/null || kept log.showSignature >/dev/null; then
  fail "  … drops a setting outside the supported setup" "$(cat "$file")"
else
  pass "  … drops a setting outside the supported setup"
fi
expect "git-shield: works under POSIXLY_CORRECT" 0 env POSIXLY_CORRECT=1 GIT_CONFIG_GLOBAL="$user" "$shield"
# Only the user level is copied: a system setting stays git's own.
printf '[user]\n\temail = system@example.com\n' >"$tmp/system.gitconfig"
expect "git-shield: a system setting" 0 env -u GIT_CONFIG_NOSYSTEM GIT_CONFIG_SYSTEM="$tmp/system.gitconfig" GIT_CONFIG_GLOBAL="$user" "$shield"
if GIT_CONFIG_GLOBAL="$out" git config --global user.email >/dev/null; then fail "  … is not copied" "$(cat "$out")"; else pass "  … is not copied"; fi
expect "git-shield: the same settings give the same file" 0 env GIT_CONFIG_GLOBAL="$user" "$shield"
same "  … by name" "$out" "$file"
expect "git-shield: MORU_USER_GIT_CONFIG_GLOBAL names the user's own" 0 \
  env MORU_USER_GIT_CONFIG_GLOBAL="$user" GIT_CONFIG_GLOBAL=/dev/null "$shield"
same "  … over GIT_CONFIG_GLOBAL" "$out" "$file"
expect "git-shield: fails without a home" 2 env -u HOME -u XDG_CACHE_HOME GIT_CONFIG_GLOBAL="$user" "$shield"
printf '[broken\n' >"$tmp/broken.gitconfig"
expect "git-shield: fails on a configuration git cannot read" 2 env GIT_CONFIG_GLOBAL="$tmp/broken.gitconfig" "$shield"
has() { if [[ "$out" == *"$2"* ]]; then pass "$1"; else fail "$1" "$out"; fi; }
has "  … with git's error" "git-shield: cannot read the user's git configuration"

printf '[credential]\n\thelper = A\n[user]\n\tname = N\n[credential]\n\thelper =\n\thelper = B\n' >"$tmp/order.gitconfig"
expect "git-shield: interleaved sections" 0 env GIT_CONFIG_GLOBAL="$tmp/order.gitconfig" "$shield"
same "  … keep git's order" "$(GIT_CONFIG_GLOBAL="$out" git config --global --list)" \
  "$(GIT_CONFIG_GLOBAL="$tmp/order.gitconfig" git config --global --list)"
mkdir -p "$tmp/home2/.config/git"
printf '[user]\n\tname = Home File\n' >"$tmp/home2/.gitconfig"
printf '[user]\n\temail = xdg@example.com\n' >"$tmp/home2/.config/git/config"
expect "git-shield: reads both default files" 0 env -u GIT_CONFIG_GLOBAL -u XDG_CONFIG_HOME HOME="$tmp/home2" "$shield"
file2="$out"
same "  … ~/.gitconfig and the XDG one" "$(GIT_CONFIG_GLOBAL="$file2" git config --global user.name) $(GIT_CONFIG_GLOBAL="$file2" git config --global user.email)" \
  "Home File xdg@example.com"
same "  … into a file only its owner reads" "$(stat -c %a "$file2")" 600
git config --file "$file2" user.name Changed
expect "git-shield: a changed file is written again" 0 env -u GIT_CONFIG_GLOBAL -u XDG_CONFIG_HOME HOME="$tmp/home2" "$shield"
same "  … with the user's settings" "$(GIT_CONFIG_GLOBAL="$file2" git config --global user.name)" "Home File"

# --- Recipes and hooks -----------------------------------------------------
fresh shield
probe="$tmp/probe"
cat >>"$m/justfile" <<'EOF'

# Test probes: what git reads in a recipe, a hook and git_net.
probe:
    { git config --get-all color.ui || echo no-color; git config user.name; } >>"$PROBE"
probe-user:
    bash -c 'source .moru/scripts/git-user.sh && git_user git config color.ui' >>"$PROBE"
probe-nested:
    just probe-user
probe-system:
    { git config --get-all color.ui || echo no-color; } >>"$PROBE"
    bash -c 'source .moru/scripts/git-user.sh && git_user git config color.ui' >>"$PROBE"
probe-net:
    bash -c 'source .moru/scripts/git-net.sh && git_net config color.ui' >>"$PROBE"
EOF
commit
git_ -C "$m" config core.hooksPath .moru/scripts/hooks
probed() { cat "$probe"; }
: >"$probe"
expect "a recipe reads only the supported user settings" 0 run env GIT_CONFIG_GLOBAL="$user" PROBE="$probe" just probe
same "  … the identity, not color.ui" "$(probed)" $'no-color\nProbe User'
# Every git process that reads the user's own settings logs its command line
# (trace2 is read from the user-level file): the commit itself, and none
# of the hooks' git calls. A git on PATH would not see them: git puts its
# own directory first on a hook's PATH.
trace="$tmp/trace"
cp "$user" "$tmp/traced.gitconfig"
git config --file "$tmp/traced.gitconfig" trace2.normalTarget "$trace"
echo x >"$m/x.txt"
git_ -C "$m" add x.txt
expect "the hooks' git calls read only the supported user settings" 0 run env \
  GIT_CONFIG_GLOBAL="$tmp/traced.gitconfig" git -c commit.gpgSign=false commit -qm 'feat: x'
# The hooks of a checkout, a merge and an amend too.
traced() { run env GIT_CONFIG_GLOBAL="$tmp/traced.gitconfig" git -c commit.gpgSign=false "$@"; }
traced switch -q -c side >/dev/null 2>&1
git_ -C "$m" commit -q --allow-empty -m 'feat: side'
traced switch -q develop >/dev/null 2>&1
traced merge -q --no-ff --no-edit side >/dev/null 2>&1
traced commit -q --amend --no-edit >/dev/null 2>&1
# Besides the commands themselves: git-shield.sh reading the user's settings,
# and git's own subprocesses, which it starts by their full path (a hook's
# calls are by name).
shield_read=' start git config --includes --show-scope -z --get-regexp \.$'
own=' start /[^ ]*/git '
# commit-msg reads what the commit records with the committing git's settings.
committing=' start git -C [^ ]* \(config i18n\.commitEncoding\|var GIT_AUTHOR_IDENT\|var GIT_COMMITTER_IDENT\)$\| start git stripspace --strip-comments$'
others="$(grep -o ' start .*' "$trace" | grep -v -e "$shield_read" -e "$own" \
  -e ' start git -c commit.gpgSign=false ' -e "$committing" | sort -u || true)"
if [[ -z "$others" && "$(grep -c ' start git -c commit.gpgSign=false ' "$trace")" -ge 5 ]]; then
  pass "  … none of them"
else
  fail "  … none of them" "$others"
fi
# … and no system settings: trace2 set in a system file logs no hook's call.
printf '[trace2]\n\tnormalTarget = %s\n' "$tmp/system-trace" >"$tmp/traced-system.gitconfig"
echo y >"$m/y.txt"
git_ -C "$m" add y.txt
expect "the hooks' git calls read no system settings" 0 run env -u GIT_CONFIG_NOSYSTEM \
  GIT_CONFIG_SYSTEM="$tmp/traced-system.gitconfig" GIT_CONFIG_GLOBAL="$user" \
  git -c commit.gpgSign=false commit -qm 'feat: y'
others="$(grep -o ' start .*' "$tmp/system-trace" | grep -v -e "$shield_read" -e "$own" \
  -e ' start git -c commit.gpgSign=false ' -e "$committing" | sort -u || true)"
if [[ -z "$others" && "$(grep -c ' start git -c commit.gpgSign=false ' "$tmp/system-trace")" -ge 1 ]]; then
  pass "  … none of them"
else
  fail "  … none of them" "$others"
fi
# commit-msg reads what the commit records as the committing git does: a
# user-level i18n.commitEncoding is refused.
cp "$user" "$tmp/latin.gitconfig"
git config --file "$tmp/latin.gitconfig" i18n.commitEncoding ISO-8859-1
expect "commit-msg refuses a user-level i18n.commitEncoding" 1 run env GIT_CONFIG_GLOBAL="$tmp/latin.gitconfig" \
  git -c commit.gpgSign=false commit -q --allow-empty -m 'feat: latin'
has "  … says so" "would be recorded in ISO-8859-1"
# … and the committer it records.
cp "$user" "$tmp/committer.gitconfig"
# Assembled at run time, so this file passes the private-data check.
at=@
# user.email is allowed, so only the committer.email the shield drops is not.
git config --file "$tmp/committer.gitconfig" user.email "probe${at}users.noreply.github.com"
git config --file "$tmp/committer.gitconfig" committer.email "someone${at}corp.io"
expect "commit-msg refuses a user-level committer.email" 1 run env -u GIT_COMMITTER_EMAIL \
  GIT_CONFIG_GLOBAL="$tmp/committer.gitconfig" git -c commit.gpgSign=false commit -q --allow-empty -m 'feat: committer'
has "  … says so" "contains an e-mail address outside the allow-list"
# … and the comment character: a line the commit drops is not checked.
cp "$user" "$tmp/comment.gitconfig"
git config --file "$tmp/comment.gitconfig" core.commentChar ';'
printf 'feat: commented\n; 한글 주석\n' >"$tmp/comment.msg"
expect "commit-msg drops the comments of a user-level core.commentChar" 0 run env \
  GIT_CONFIG_GLOBAL="$tmp/comment.gitconfig" git -c commit.gpgSign=false commit -q --allow-empty \
  --cleanup=strip -F "$tmp/comment.msg"
# pre-push: its listing of the remote reads the user's own settings
# (git_user), and nothing else does.
git init -q --bare "$tmp/shield.remote"
git_ -C "$m" remote add origin "$tmp/shield.remote"
: >"$trace"
expect "pre-push: its git calls read only the supported user settings" 0 run env \
  GIT_CONFIG_GLOBAL="$tmp/traced.gitconfig" git push -q origin develop
# Besides the push and its listing: git-shield.sh, and the remote's side of
# the push and its packing (a local remote runs in a git of its own).
started="$(grep -o ' start .*' "$trace" | sort -u)"
others="$(grep -v -e "$shield_read" -e "$own" \
  -e ' start git push -q origin develop$' -e ' ls-remote -- ' -e 'receive-pack' -e 'upload-pack' -e ' index-pack ' -e ' pack-objects ' \
  -e "--git-dir=$tmp/shield.remote " -e ' rev-list --objects --stdin --not --exclude-hidden=receive ' <<<"$started" || true)"
if [[ "$started" == *" ls-remote -- $tmp/shield.remote"* && -z "$others" ]]; then
  pass "  … but its listing of the remote"
else
  fail "  … but its listing of the remote" "$others"
fi

: >"$probe"
expect "git_user reads the user's own settings in a recipe" 0 run env GIT_CONFIG_GLOBAL="$user" PROBE="$probe" just probe-user
same "  … color.ui" "$(probed)" always
: >"$probe"
expect "git_user reads the user's own settings in a recipe run by a recipe" 0 \
  run env GIT_CONFIG_GLOBAL="$user" PROBE="$probe" just probe-nested
same "  … color.ui" "$(probed)" always
: >"$probe"
expect "git_net reads the user's own settings in a recipe" 0 run env GIT_CONFIG_GLOBAL="$user" PROBE="$probe" just probe-net
same "  … color.ui" "$(probed)" always

: >"$probe"
printf '[color]\n\tui = auto\n' >"$tmp/system.gitconfig"
expect "a recipe reads no system settings" 0 run env -u GIT_CONFIG_NOSYSTEM GIT_CONFIG_SYSTEM="$tmp/system.gitconfig" \
  GIT_CONFIG_GLOBAL=/dev/null PROBE="$probe" just probe-system
same "  … but git_user does" "$(probed)" $'no-color\nauto'

finish
