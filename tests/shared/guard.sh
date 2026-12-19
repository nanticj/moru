# shellcheck shell=bash disable=SC2034 # guard, conf, limit, nocap and cap are used by the test files
# Shared setup of tests/release/guard*.sh (sourced, not run): guard.sh, a
# test slice of its own (never the shared moru.slice) stopped at the end,
# the path of its resources.conf (written by lib.sh), a scratch repository
# as the current directory, a PATH directory without a working systemctl
# ($nocap), and $cap set when the memory cap applies here.
# shellcheck source-path=SCRIPTDIR/.. source=lib.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib.sh"

guard="$moru/.moru/scripts/guard.sh"
export MORU_GUARD_SLICE="morutest$$.slice"
cleanup() {
  systemctl --user stop "$MORU_GUARD_SLICE" 2>/dev/null || true
  # The --runtime drop-ins guard set on the slice outlive its stop.
  systemctl --user revert "$MORU_GUARD_SLICE" >/dev/null 2>&1 || true
  rm -rf "$tmp"
}
trap cleanup EXIT
unset MORU_GUARDED MORU_GUARD_DISK_START MORU_GUARD_DISK_FLOOR MORU_GUARD_DISK_DIR CARGO_BUILD_JOBS RUST_TEST_THREADS NEXTEST_TEST_THREADS CARGO_TARGET_DIR CARGO_BUILD_TARGET_DIR CARGO_BUILD_TARGET
# A runner already set keeps guard's test runner out (guard.sh).
# shellcheck disable=SC2046
unset $(compgen -v | grep -E '^CARGO_TARGET_[A-Z0-9_]+_RUNNER$')
conf="$HOME/.config/moru/resources.conf"
limit=(timeout -k 2 20)

repo="$tmp/repo"
git init -q "$repo"
cd "$repo" || exit 1

# A PATH where `systemctl` fails: guard runs without the memory cap.
nocap="$tmp/nocap"
mkdir -p "$nocap"
printf '#!/bin/sh\nexit 1\n' >"$nocap/systemctl"
chmod +x "$nocap/systemctl"

# Read from the machine, never from guard's output: a guard that stopped
# applying the cap would skip the cases that show it.
cap=""
manager="$(systemctl --user -p ControlGroup --value show 2>/dev/null)" || manager=""
if command -v systemd-run >/dev/null && [[ -n "$manager" ]] \
  && grep -qw memory "/sys/fs/cgroup$manager/cgroup.controllers" 2>/dev/null; then
  cap=1
fi
