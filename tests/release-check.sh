#!/usr/bin/env bash
# Regression tests of `just release-check` (.moru/scripts/release-check.sh): the
# release checks in a fresh clone that is deleted however the run ends.
# shellcheck source=shared/member.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/member.sh"

limits="$HOME/.config/moru/resources.conf"
mkdir "$tmp/scratch" "$tmp/stub"
fresh checked
# $tmp/stub/just: stands for `just verify-release` in the clone. It names where
# it runs and what it finds there, and with $HANG waits to be stopped.
# shellcheck disable=SC2016 # the stub's own lines, expanded when it runs
printf '%s\n' '#!/usr/bin/env bash' 'echo "RAN $* in $PWD at $(git rev-parse HEAD)"' \
  'echo "NAME $(source .moru/scripts/moru-conf.sh && repo_name "$PWD")"' \
  '[[ -z "${EDIT:-}" ]] || printf "exit 9\n%.0s" {1..2000} >"$EDIT"' \
  '[[ -z "${HANG:-}" ]] || { : >"$HANG"; sleep 60; }' 'exit "${RC:-0}"' >"$tmp/stub/just"
chmod +x "$tmp/stub/just"
check_run() { run env PATH="$tmp/stub:$PATH" "$@" .moru/scripts/release-check.sh; }
left() { ls -A "$tmp/scratch"; }

git_ -C "$m" add -A
git_ -C "$m" diff --cached --quiet || git_ -C "$m" commit -qm "feat: start"
echo "scratch_dir = $tmp/scratch" >>"$limits"
expect "release-check: the checks pass in a fresh clone" 0 check_run
[[ "$out" == *"RAN verify-release in $tmp/scratch/moru-release-check."*"/moru-test at $(git -C "$m" rev-parse HEAD)"* ]] || fail "  … of this commit, in scratch_dir" "$out"
[[ -z "$(left)" ]] || fail "  … deleted after it" "$(left)"
expect "release-check: failing checks fail it" 3 check_run RC=3
[[ -z "$(left)" ]] || fail "  … with the clone deleted" "$(left)"
# bash reads a script as it runs it.
cp "$m/.moru/scripts/release-check.sh" "$tmp/kept"
expect "release-check: its script changed while the checks run" 0 check_run EDIT="$m/.moru/scripts/release-check.sh"
cp "$tmp/kept" "$m/.moru/scripts/release-check.sh"
# Stopped as `timeout` does, by a signal to the process group, once the checks
# have started.
stop() {
  local pid
  PATH="$tmp/stub:$PATH" HANG="$tmp/started" setsid .moru/scripts/release-check.sh &
  pid=$!
  for ((i = 0; i < 600; i++)); do
    [[ ! -e "$tmp/started" ]] || break
    sleep 0.1
  done
  kill -TERM -- "-$pid"
  wait "$pid"
}
expect "release-check: a stopped run" 130 run stop
[[ -e "$tmp/started" && -z "$(left)" ]] || fail "  … deletes the clone" "$out; left: $(left)"
# Without a manifest URL or an origin the directory names the repository, which a
# linked worktree's does not.
main="$m" m="$tmp/wt-hotfix"
git_ -C "$main" worktree add -q -b hotfix/x "$m"
sed -i '/^repository = /d' "$m/Cargo.toml"
git_ -C "$m" commit -qam "test: no manifest URL"
expect "release-check: a linked worktree" 0 check_run
[[ "$out" == *"NAME ${main##*/}"$'\n'* ]] || fail "  … is checked under the repository's name" "$out"
m="$main"
echo change >"$m/new.txt"
expect "release-check: an uncommitted file is refused" 2 check_run
[[ "$out" != *RAN* ]] || fail "  … before anything runs" "$out"
rm "$m/new.txt"
sed -i "s|^scratch_dir = .*|scratch_dir = $tmp/none|" "$limits"
expect "release-check: a scratch_dir that does not exist" 2 check_run
[[ "$out" == *"scratch_dir ($tmp/none)"* ]] || fail "  … names it" "$out"
sed -i "s|^scratch_dir = .*|scratch_dir = $m/target|" "$limits"
mkdir -p "$m/target"
expect "release-check: a scratch_dir inside the repository" 2 check_run
sed -i 's|^scratch_dir = .*|scratch_dir = scratch|' "$limits"
expect "release-check: a relative scratch_dir" 2 check_run
[[ "$out" == *"scratch_dir must be an absolute path"* ]] || fail "  … says so" "$out"
sed -i '/^scratch_dir/d' "$limits"
# A repository that holds secrets keeps every copy of them inside it.
printf 'visibility = private\nskip = private # a store of credentials\n' >>"$m/moru.conf"
git_ -C "$m" commit -qam "chore: secrets"
expect "release-check: a repository that holds secrets" 0 check_run
[[ "$out" == *"in $m/.local/moru-release-check."* && -z "$(ls -d "$m/.local/moru-release-check."* 2>/dev/null)" ]] || fail "  … is cloned in its own .local/" "$out"

finish
