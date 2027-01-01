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
[commit]
	gpgSign
EOF

# --- git-shield.sh ---------------------------------------------------------
expect "git-shield: copies the user's settings" 0 env GIT_CONFIG_GLOBAL="$user" "$shield"
file="$out"
kept() { GIT_CONFIG_GLOBAL="$file" git config --global "$@"; }
# same <name> <actual> <expected>
same() { if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "$2, expected $3"; fi; }
same "  … keeps the identity" "$(kept user.name)" "Probe User"
same "  … keeps a key with no value as true" "$(kept --type=bool commit.gpgSign)" true
if kept color.ui >/dev/null || kept log.showSignature >/dev/null; then
  fail "  … drops a setting outside the supported setup" "$(cat "$file")"
else
  pass "  … drops a setting outside the supported setup"
fi
# Only the user level is copied: a system setting stays git's own.
printf '[user]\n\temail = system@example.com\n' >"$tmp/system.gitconfig"
expect "git-shield: a system setting" 0 env -u GIT_CONFIG_NOSYSTEM GIT_CONFIG_SYSTEM="$tmp/system.gitconfig" GIT_CONFIG_GLOBAL="$user" "$shield"
if GIT_CONFIG_GLOBAL="$out" git config --global user.email >/dev/null; then fail "  … is not copied" "$(cat "$out")"; else pass "  … is not copied"; fi
expect "git-shield: the same settings give the same file" 0 env GIT_CONFIG_GLOBAL="$user" "$shield"
same "  … by name" "$out" "$file"
expect "git-shield: its own file gives the same file" 0 env GIT_CONFIG_GLOBAL="$file" "$shield"
same "  … by name" "$out" "$file"
printf '[broken\n' >"$tmp/broken.gitconfig"
expect "git-shield: fails on a configuration git cannot read" 2 env GIT_CONFIG_GLOBAL="$tmp/broken.gitconfig" "$shield"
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

# Test probes: what git reads in a recipe, one run by a recipe, and git_net.
probe:
    { git config --get-all color.ui || echo no-color; git config user.name; } >>"$PROBE"
probe-nested:
    just probe
probe-net:
    bash -c 'source .moru/scripts/git-net.sh && { git_net config color.ui || echo no-color; }' >>"$PROBE"
EOF
commit
git_ -C "$m" config core.hooksPath .moru/scripts/hooks
probed() { cat "$probe"; }
: >"$probe"
expect "a recipe reads only the supported user settings" 0 run env GIT_CONFIG_GLOBAL="$user" PROBE="$probe" just probe
same "  … the identity, not color.ui" "$(probed)" $'no-color\nProbe User'
: >"$probe"
expect "a recipe run by a recipe reads only the supported user settings" 0 run env GIT_CONFIG_GLOBAL="$user" PROBE="$probe" just probe-nested
same "  … the identity, not color.ui" "$(probed)" $'no-color\nProbe User'
: >"$probe"
expect "git_net in a recipe reads only the supported user settings" 0 run env GIT_CONFIG_GLOBAL="$user" PROBE="$probe" just probe-net
same "  … not color.ui" "$(probed)" no-color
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
others="$(grep -o ' start .*' "$trace" | grep -v -e "$shield_read" -e "$own" \
  -e ' start git -c commit.gpgSign=false ' | sort -u || true)"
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
  -e ' start git -c commit.gpgSign=false ' | sort -u || true)"
if [[ -z "$others" && "$(grep -c ' start git -c commit.gpgSign=false ' "$tmp/system-trace")" -ge 1 ]]; then
  pass "  … none of them"
else
  fail "  … none of them" "$others"
fi
# pre-push: none of its git calls, its listing of the remote included.
git init -q --bare "$tmp/shield.remote"
git_ -C "$m" remote add origin "$tmp/shield.remote"
: >"$trace"
expect "pre-push: its git calls read only the supported user settings" 0 run env \
  GIT_CONFIG_GLOBAL="$tmp/traced.gitconfig" git push -q origin develop
# Besides the push: git-shield.sh, and the remote's side of the push and its
# packing (a local remote runs in a git of its own).
started="$(grep -o ' start .*' "$trace" | sort -u)"
others="$(grep -v -e "$shield_read" -e "$own" \
  -e ' start git push -q origin develop$' -e 'receive-pack' -e 'upload-pack' -e ' index-pack ' -e ' pack-objects ' \
  -e "--git-dir=$tmp/shield.remote " -e ' rev-list --objects --stdin --not --exclude-hidden=receive ' <<<"$started" || true)"
if [[ "$started" == *" start git push -q origin develop"* && -z "$others" ]]; then
  pass "  … none of them"
else
  fail "  … none of them" "$others"
fi

: >"$probe"
printf '[color]\n\tui = auto\n' >"$tmp/system.gitconfig"
expect "a recipe reads no system settings" 0 run env -u GIT_CONFIG_NOSYSTEM GIT_CONFIG_SYSTEM="$tmp/system.gitconfig" \
  GIT_CONFIG_GLOBAL="$user" PROBE="$probe" just probe
same "  … not color.ui" "$(probed)" $'no-color\nProbe User'

finish
