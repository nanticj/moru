#!/usr/bin/env bash
# Regression tests of .moru/scripts/guard.sh (the test runner:
# release/guard-runner.sh; setup.sh and install-tools.sh: tests/install.sh).
# The memory-cap cases are skipped, and said so, without a systemd user
# manager that controls memory. Every run is bounded by `timeout`.
# shellcheck source=../shared/guard.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/../shared/guard.sh"

# The setup of these tests itself, where no manager answers.
# shellcheck disable=SC2016 # expanded by the inner bash
expect "without a systemd user manager, the tests run and skip the cap cases" 0 \
  env PATH="$nocap:$PATH" bash -c 'source "$1"; [[ -z "$cap" ]]' _ "$moru/tests/shared/guard.sh"
expect "exit code of the command (no cap)" 7 "${limit[@]}" env PATH="$nocap:$PATH" "$guard" bash -c 'exit 7'
expect "missing command exits 127" 127 "${limit[@]}" "$guard" /nonexistent/command
if [[ -n "$cap" ]]; then
  expect "exit code of the command (cap)" 7 "${limit[@]}" "$guard" bash -c 'exit 7'
  [[ "$out" == *"guard: memory cap "[0-9]* ]] || fail "  … with the cap applied" "$out"
  [[ "$out" != *"left running"* ]] || fail "  … and stops nothing when nothing is left" "$out"
  # A process the command leaves running, in its own session and immune to
  # SIGTERM, ends with the run.
  # shellcheck disable=SC2016 # expanded by the inner shells
  leaver=(env "LEFT=$tmp/left" bash -c 'setsid bash -c "trap \"\" TERM; echo \$\$ >\"\$LEFT\"; sleep 60" >/dev/null 2>&1 </dev/null & sleep 0.5')
  expect "a process left running is stopped with the run" 0 "${limit[@]}" "$guard" \
    "${leaver[@]}"
  [[ "$out" == *"stopping processes the command left running"* ]] || fail "  … says so" "$out"
  sleep 0.5
  left="$(cat "$tmp/left" 2>/dev/null)"
  if [[ -z "$left" ]] || kill -0 "$left" 2>/dev/null; then fail "  … and it is gone" "${left:-no pid written}"; fi
  rm -f "$tmp/left"
  expect "  … under POSIXLY_CORRECT too" 0 "${limit[@]}" env POSIXLY_CORRECT=1 "$guard" \
    "${leaver[@]}"
  sleep 0.5
  left="$(cat "$tmp/left" 2>/dev/null)"
  if [[ -z "$left" ]] || kill -0 "$left" 2>/dev/null; then fail "  … and it is gone" "${left:-no pid written}"; fi
  # systemctl under POSIXLY_CORRECT reads options after the verb as units.
  expect "memory cap under POSIXLY_CORRECT" 0 "${limit[@]}" env POSIXLY_CORRECT=1 "$guard" true
  [[ "$out" == *"guard: memory cap "[0-9]* ]] || fail "memory cap under POSIXLY_CORRECT: applied" "$out"
  # The memory controller counts when the manager's cgroup has it available
  # (cgroup.controllers), even before any unit enabled it for its children
  # (cgroup.subtree_control). Shown with a leaf cgroup: this test's own.
  own="$(sed -n 's/^0:://p' /proc/self/cgroup)"
  if grep -qw memory "/sys/fs/cgroup$own/cgroup.controllers" 2>/dev/null \
    && ! grep -qw memory "/sys/fs/cgroup$own/cgroup.subtree_control" 2>/dev/null; then
    leaf="$tmp/leaf"
    mkdir -p "$leaf"
    printf '#!/bin/sh\nif [ "$*" = "--user -p ControlGroup --value show" ]; then echo "%s"; exit 0; fi\nexec %s "$@"\n' \
      "$own" "$(command -v systemctl)" >"$leaf/systemctl"
    chmod +x "$leaf/systemctl"
    expect "memory controller available but not yet enabled" 0 "${limit[@]}" env PATH="$leaf:$PATH" "$guard" true
    [[ "$out" == *"guard: memory cap "[0-9]* ]] || fail "memory controller available: cap applied" "$out"
  else
    skip "memory controller detection" "this test's cgroup is not a leaf with memory available"
  fi

  # A command that exceeds the cap is OOM-killed, and guard names the limits.
  cp "$conf" "$tmp/conf.good"
  printf 'memory_max = 64M\nswap_max = 0\n' >>"$conf"
  expect "command over the cap is stopped" nonzero "${limit[@]}" "$guard" bash -c 'head -c 512M /dev/zero | tail -c 512M >/dev/null'
  [[ "$out" == *"stopped at the 64M memory cap (out of memory)"*"raise memory_max in $conf"* ]] \
    || fail "out-of-memory message names the limits" "$out"
  expect "  … under POSIXLY_CORRECT too" nonzero "${limit[@]}" \
    env POSIXLY_CORRECT=1 "$guard" bash -c 'head -c 512M /dev/zero | tail -c 512M >/dev/null'
  [[ "$out" == *"stopped at the 64M memory cap (out of memory)"* ]] || fail "  … under POSIXLY_CORRECT too: message" "$out"
  cp "$tmp/conf.good" "$conf"
else
  skip "memory-cap cases" "no systemd user manager with the memory controller"
fi

# Configuration errors stop the run, each with its own message.
cp "$conf" "$tmp/conf.good"
echo 'memory_max = 120%' >>"$conf"
expect "invalid value is refused" 2 "${limit[@]}" "$guard" true
[[ "$out" == *"memory_max must be"* ]] || fail "invalid value message" "$out"
for line in 'memory_mx = 4G' 'swap_max = 10%' 'memory_per_job = 0M' 'memory_max = 4G\nmemory_max = 5G' \
  'nice = 20' 'oom_score_adj = 1001' 'require_memory_cap = maybe' 'queue = 1'; do
  printf 'min_free_disk = 1M\n%b\n' "$line" >"$conf"
  expect "refused: ${line//\\n/; }" 2 "${limit[@]}" "$guard" true
  [[ "$out" =~ guard:\ "$conf":[23]:\  ]] || fail "  … names the file and line" "$out"
done
for slice in moru-x.slice morux 'moru x.slice'; do
  expect "refused: MORU_GUARD_SLICE=$slice" 2 "${limit[@]}" env MORU_GUARD_SLICE="$slice" "$guard" true
done
cp "$tmp/conf.good" "$conf"
expect "a config without uv to read it is refused" 2 "${limit[@]}" env PATH="$(path_without uv)" "$guard" true
[[ "$out" == *"uv is needed to read $conf"* ]] || fail "  … names uv" "$out"
chmod 000 "$conf"
if [[ -r "$conf" ]]; then
  skip "unreadable config" "running as root"
else
  expect "unreadable config is refused" 2 "${limit[@]}" "$guard" true
  [[ "$out" == *"is not a readable file"* ]] || fail "unreadable config message" "$out"
fi
chmod 644 "$conf"
mv "$conf" "$tmp/conf.saved"
mkdir "$conf"
expect "directory in place of the config is refused" 2 "${limit[@]}" "$guard" true
[[ "$out" == *"is not a readable file"* ]] || fail "directory in place of the config message" "$out"
rmdir "$conf"
mv "$tmp/conf.saved" "$conf"
cp "$tmp/conf.good" "$conf"

# Disk floor, with df reporting 1 MiB free: refused below min_free_disk,
# allowed at it.
smalldisk="$tmp/smalldisk"
mkdir -p "$smalldisk"
printf '#!/bin/sh\necho Avail\necho 1024\n' >"$smalldisk/df"
chmod +x "$smalldisk/df"
echo 'min_free_disk = 2M' >"$conf"
expect "below the disk floor is refused" 2 "${limit[@]}" env PATH="$smalldisk:$nocap:$PATH" "$guard" true
[[ "$out" == *"only 1M free on "*"; 2M required (min_free_disk in $conf)"* ]] || fail "disk floor message" "$out"
# With no min_free_disk in the file, the floor is the default, and says so.
echo 'nice = 10' >"$conf"
expect "  … below the default floor too" 2 "${limit[@]}" env PATH="$smalldisk:$nocap:$PATH" "$guard" true
[[ "$out" == *"required (the default; min_free_disk in $conf)"* ]] || fail "  … names the default" "$out"
echo 'min_free_disk = 1M' >"$conf"
expect "at the disk floor runs" 0 "${limit[@]}" env PATH="$smalldisk:$nocap:$PATH" "$guard" true

# Temporary files: TMPDIR becomes target/tmp unless the caller set it.
rm -rf target
# shellcheck disable=SC2016 # expanded by the command's shell
expect "caller's TMPDIR is kept" 0 "${limit[@]}" \
  env TMPDIR="$tmp/mine" PATH="$nocap:$PATH" "$guard" bash -c 'echo "TMPDIR=$TMPDIR"'
[[ "$out" == *"TMPDIR=$tmp/mine"* ]] || fail "caller's TMPDIR is kept: value" "$out"
[[ "$out" == *"TMPDIR $tmp/mine (the caller's; the disk floors hold it only on the file system of $repo/target)"* ]] \
  || fail "caller's TMPDIR is kept: named in the summary" "$out"
[[ ! -e target ]] || fail "caller's TMPDIR is kept: no target/tmp created"
# shellcheck disable=SC2016 # expanded by the command's shell
expect "TMPDIR moves to target/tmp" 0 "${limit[@]}" \
  env -u TMPDIR PATH="$nocap:$PATH" "$guard" bash -c 'echo "TMPDIR=$TMPDIR"'
[[ "$out" == *"TMPDIR=$repo/target/tmp"* && -d target/tmp ]] || fail "TMPDIR moves to target/tmp: value" "$out"
# Cargo tags only a target directory it creates; guard tags one it creates.
if grep -qx 'Signature: 8a477f597d28d172789f06886806bc55' target/CACHEDIR.TAG; then
  pass "  … a new target/ gets cargo's CACHEDIR.TAG"
else
  fail "  … a new target/ gets cargo's CACHEDIR.TAG"
fi
rm -rf target
mkdir target
expect "  … an existing target/ is not tagged" 0 "${limit[@]}" \
  env -u TMPDIR PATH="$nocap:$PATH" "$guard" true
[[ ! -e target/CACHEDIR.TAG ]] || fail "  … an existing target/ is not tagged: tag written"
rm -rf target
# shellcheck disable=SC2016 # expanded by the command's shell
expect "TMPDIR follows CARGO_BUILD_TARGET_DIR" 0 "${limit[@]}" \
  env -u TMPDIR CARGO_BUILD_TARGET_DIR="$tmp/btd" PATH="$nocap:$PATH" "$guard" bash -c 'echo "TMPDIR=$TMPDIR"'
[[ "$out" == *"TMPDIR=$tmp/btd/tmp"* && ! -e target ]] || fail "TMPDIR follows CARGO_BUILD_TARGET_DIR: value" "$out"
# shellcheck disable=SC2016 # expanded by the command's shell
expect "  … CARGO_TARGET_DIR wins over it" 0 "${limit[@]}" \
  env -u TMPDIR CARGO_TARGET_DIR="$tmp/td" CARGO_BUILD_TARGET_DIR="$tmp/btd" PATH="$nocap:$PATH" "$guard" bash -c 'echo "TMPDIR=$TMPDIR"'
[[ "$out" == *"TMPDIR=$tmp/td/tmp"* ]] || fail "  … CARGO_TARGET_DIR wins over it: value" "$out"
# target_case <argument>...: the target directory given to the command.
target_case() {
  # shellcheck disable=SC2016 # expanded by the command's shell
  expect "  … $* wins over both" 0 "${limit[@]}" \
    env -u TMPDIR CARGO_TARGET_DIR="$tmp/td" PATH="$nocap:$PATH" "$guard" bash -c 'echo "TMPDIR=$TMPDIR"' "$@"
  [[ "$out" == *"TMPDIR=$tmp/cli/tmp"* ]] || fail "  … $* wins over both: value" "$out"
}
target_case --target-dir "$tmp/cli"
target_case --target-dir="$tmp/cli"
# shellcheck disable=SC2016 # expanded by the command's shell
expect "  … an empty --target-dir= is the current directory" 0 "${limit[@]}" \
  env -u TMPDIR PATH="$nocap:$PATH" "$guard" bash -c 'echo "TMPDIR=$TMPDIR"' --target-dir=
[[ "$out" == *"TMPDIR=$repo/tmp"* ]] || fail "  … an empty --target-dir= is the current directory: value" "$out"
rm -rf tmp

# Parallelism follows memory: memory_per_job divides the available memory,
# within 1..CPU count; a value set by the caller is kept.
jobs_env() { echo "$CARGO_BUILD_JOBS $RUST_TEST_THREADS $NEXTEST_TEST_THREADS"; }
export -f jobs_env
# jobs_case <name> <expected> <conf lines> [env assignments...]
jobs_case() {
  local name="$1" want="$2"
  printf 'min_free_disk = 1M\n%b' "$3" >"$conf"
  shift 3
  expect "$name" 0 "${limit[@]}" env "$@" PATH="$nocap:$PATH" "$guard" bash -c jobs_env
  [[ "$out" == *$'\n'"$want" ]] || fail "$name: jobs" "expected '$want'; output: $out"
}
cpus="$(env -u OMP_NUM_THREADS -u OMP_THREAD_LIMIT nproc)"
jobs_case "jobs bounded by the CPU count" "$cpus $cpus $cpus" 'memory_per_job = 1M\n'
# nproc honours OpenMP's variables, which say nothing of the CPUs.
jobs_case "  … not by OMP_NUM_THREADS" "$cpus $cpus $cpus" 'memory_per_job = 1M\n' OMP_NUM_THREADS=1
jobs_case "  … nor lifted by OMP_NUM_THREADS" "$cpus $cpus $cpus" 'memory_per_job = 1M\n' OMP_NUM_THREADS=999999
jobs_case "jobs at least 1" "1 1 1" 'memory_per_job = 999999G\n'
# Two jobs' worth of the memory available (2.5 at the time it is read; the
# rounding leaves room for it to move by a fifth), on three CPUs or more,
# so the CPU bound alone could not give 2.
avail_mib=$(($(awk '/^MemAvailable:/ { print $2 }' /proc/meminfo) / 1024))
if ((cpus >= 3 && avail_mib >= 10)); then
  jobs_case "jobs follow the memory available" "2 2 2" "memory_per_job = $((avail_mib * 2 / 5))M\n"
else
  skip "jobs follow the memory available" "under three CPUs, or under 10 MiB available"
fi
jobs_case "caller's jobs kept" "5 1 1" 'memory_per_job = 999999G\n' CARGO_BUILD_JOBS=5
mkdir -p .config
printf '[profile.default]\ntest-threads = 1\n' >.config/nextest.toml
jobs_case "nextest's own test-threads kept" "1 1 " 'memory_per_job = 999999G\n'
rm -rf .config
echo 'min_free_disk = 1M' >"$conf"

# Priority: the command runs at the configured niceness and OOM preference.
# Neither can be lowered, and this file runs under the guard of
# `just verify-release`, at the user's own resources.conf values (guard's
# defaults without one): a value it inherits at or above the one tested
# would pass without guard applying it, so that check is skipped.
inherited_nice="$(nice)" inherited_adj="$(</proc/self/oom_score_adj)"
# priority <name> <nice> <oom_score_adj>: $out, a line `n=<nice>
# a=<oom_score_adj>`, shows the command ran at these values.
priority() {
  if ((inherited_nice >= $2)); then
    skip "$1: niceness $2" "this run inherits niceness $inherited_nice"
  else
    grep -qx "n=$2 a=[0-9]*" <<<"$out" || fail "$1: niceness $2" "$out"
  fi
  if ((inherited_adj >= $3)); then
    skip "$1: oom_score_adj $3" "this run inherits oom_score_adj $inherited_adj"
  else
    grep -qx "n=[0-9]* a=$3" <<<"$out" || fail "$1: oom_score_adj $3" "$out"
  fi
}
printf 'min_free_disk = 1M\nnice = 14\noom_score_adj = 650\n' >"$conf"
# shellcheck disable=SC2016  # expanded by the guarded shell
expect "nice and oom_score_adj apply" 0 "${limit[@]}" env PATH="$nocap:$PATH" "$guard" bash -c 'echo "n=$(nice) a=$(</proc/self/oom_score_adj)"'
priority "  … to the command" 14 650
# nice -n 3 raises the niceness the guard inherits, at most to 19; at 14
# or above, guard has nothing to raise.
raised=$((inherited_nice + 3 > 19 ? 19 : inherited_nice + 3))
if ((raised < 14)); then
  # shellcheck disable=SC2016  # expanded by the guarded shell
  expect "  … as a value, not an increment, under POSIXLY_CORRECT" 0 "${limit[@]}" nice -n 3 env POSIXLY_CORRECT=1 PATH="$nocap:$PATH" "$guard" bash -c 'echo "n=$(nice)"'
  grep -qx "n=14" <<<"$out" || fail "  … niceness 14" "$out"
else
  skip "  … as a value, not an increment, under POSIXLY_CORRECT" "this run inherits niceness $inherited_nice"
fi
echo 'min_free_disk = 1M' >"$conf"
# A repository's minimums in moru.conf: the stricter of each and the
# user's value applies (guard.sh next to it, in .moru/scripts/).
member="$tmp/member"
mkdir -p "$member/.moru/scripts"
cp "$moru"/.moru/scripts/{guard.sh,guard-disk.sh,guard-nested.sh,guard-queue.sh,moru-conf.sh,moru_conf.py,moru_repo.py,moru_resources.py} "$member/.moru/scripts/"
printf 'guard_nice = 12\nguard_oom_score_adj = 600\nguard_require_memory_cap = yes\n' >"$member/moru.conf"
# shellcheck disable=SC2016  # expanded by the guarded shell
expect "moru.conf minimums refuse without a cap" 2 "${limit[@]}" env PATH="$nocap:$PATH" CARGO_TARGET_DIR="$member/target" "$member/.moru/scripts/guard.sh" bash -c 'echo ran'
[[ "$out" == *"moru.conf requires it (guard_require_memory_cap = yes)"* && "$out" != *ran* ]] || fail "  … names moru.conf and runs nothing" "$out"
[[ ! -e "$member/target" ]] || fail "  … and creates nothing" "$(ls -A "$member/target")"
# A script guard sources: a missing one is named, an error inside one is
# shown as bash reports it.
mv "$member/.moru/scripts/guard-queue.sh" "$tmp/guard-queue.sh"
expect "a missing guard-queue.sh is named" 2 "${limit[@]}" env PATH="$nocap:$PATH" "$member/.moru/scripts/guard.sh" bash -c 'echo ran'
[[ "$out" == *"cannot read guard-queue.sh next to guard.sh"*"nothing was run"* && "$out" != *ran* ]] || fail "  … says nothing was run, and nothing runs" "$out"
expect "  … inside another guarded run too" 2 "${limit[@]}" env MORU_GUARDED=capped "$member/.moru/scripts/guard.sh" bash -c 'echo ran'
[[ "$out" == *"cannot read guard-queue.sh next to guard.sh"*"nothing was run"* && "$out" != *ran* ]] || fail "  … and nothing runs there" "$out"
printf 'take_queue() {\n' >"$member/.moru/scripts/guard-queue.sh"
expect "an error inside guard-queue.sh stops guard" 2 "${limit[@]}" env PATH="$nocap:$PATH" "$member/.moru/scripts/guard.sh" bash -c 'echo ran'
[[ "$out" == *"guard-queue.sh: line "*"syntax error"*"guard-queue.sh did not load"*"nothing was run"* && "$out" != *"cannot read"* && "$out" != *ran* ]] || fail "  … shown as bash reports it, and nothing runs" "$out"
printf 'take_queue() { :; }\nfalse\n' >"$member/.moru/scripts/guard-queue.sh"
expect "a guard-queue.sh that fails as it loads stops guard" 2 "${limit[@]}" env PATH="$nocap:$PATH" "$member/.moru/scripts/guard.sh" bash -c 'echo ran'
[[ "$out" == *"guard-queue.sh did not load"*"nothing was run"* && "$out" != *ran* ]] || fail "  … and says so" "$out"
mv "$tmp/guard-queue.sh" "$member/.moru/scripts/guard-queue.sh"
# Inside another guarded run, the minimums still hold: a required cap must
# hold in the enclosing run, and the priority is raised.
for outer in 1 uncapped; do
  expect "nested run ($outer) refuses without the cap moru.conf requires" 2 "${limit[@]}" env MORU_GUARDED="$outer" "$member/.moru/scripts/guard.sh" bash -c 'echo ran'
  [[ "$out" == *"guard_require_memory_cap = yes), and the enclosing run has none"* && "$out" != *ran* ]] || fail "  … says so and runs nothing" "$out"
done
if [[ -n "$cap" ]]; then
  expect "nested run inside a capped run meets the required cap" 0 "${limit[@]}" "$member/.moru/scripts/guard.sh" "$member/.moru/scripts/guard.sh" bash -c 'echo ran'
  [[ "$out" == *ran* ]] || fail "  … and runs" "$out"
fi
# shellcheck disable=SC2016  # expanded by the guarded shell
expect "nested run raises the priority to the minimums" 0 "${limit[@]}" env MORU_GUARDED=capped "$member/.moru/scripts/guard.sh" bash -c 'echo "n=$(nice) a=$(</proc/self/oom_score_adj)"'
priority "  … apply" 12 600
printf 'guard_nice = 12\nguard_oom_score_adj = 600\n' >"$member/moru.conf"
# shellcheck disable=SC2016  # expanded by the guarded shell
expect "moru.conf minimums above the user's" 0 "${limit[@]}" env PATH="$nocap:$PATH" "$member/.moru/scripts/guard.sh" bash -c 'echo "n=$(nice) a=$(</proc/self/oom_score_adj)"'
priority "  … apply" 12 600
printf 'min_free_disk = 1M\nnice = 15\noom_score_adj = 700\n' >"$conf"
# shellcheck disable=SC2016  # expanded by the guarded shell
expect "moru.conf minimums below the user's" 0 "${limit[@]}" env PATH="$nocap:$PATH" "$member/.moru/scripts/guard.sh" bash -c 'echo "n=$(nice) a=$(</proc/self/oom_score_adj)"'
priority "  … leave the user's" 15 700
printf 'guard_nice = 20\n' >"$member/moru.conf"
expect "moru.conf with a bad minimum stops guard" 2 "${limit[@]}" env PATH="$nocap:$PATH" "$member/.moru/scripts/guard.sh" bash -c 'echo ran'
[[ "$out" == *"guard_nice must be 0-19"* && "$out" != *ran* ]] || fail "  … names the key" "$out"
printf 'min_free_disk = 1M\n' >"$conf"
# Running disk floor: df reports what $tmp/free holds. The command lowers
# it and waits; guard stops the command and every process under it.
watchdisk="$tmp/watchdisk"
mkdir -p "$watchdisk"
printf '#!/bin/sh\necho Avail\ncat "%s"\n' "$tmp/free" >"$watchdisk/df"
chmod +x "$watchdisk/df"
# shellcheck disable=SC2016  # expanded by the guarded shell
# The grandchild writes nowhere, so the test's capture does not wait for it.
fill=(bash -c 'sleep 60 >/dev/null 2>&1 & echo $! >"$1"; echo 1024 >"$2"; wait' _ "$tmp/grandchild" "$tmp/free")
for mode in nocap cap; do
  [[ "$mode" == nocap || -n "$cap" ]] || continue
  path="$watchdisk:$nocap:$PATH"
  [[ "$mode" == nocap ]] || path="$watchdisk:$PATH"
  echo 4096 >"$tmp/free"
  printf 'min_free_disk = 4M\nmin_free_disk_running = 2M\n' >"$conf"
  expect "below the running disk floor stops the run ($mode)" 143 "${limit[@]}" env PATH="$path" "$guard" "${fill[@]}"
  [[ "$out" == *"only 1M free on "*", below 2M (min_free_disk_running in $conf); stopping the run"*"the run was stopped below the running disk floor"* ]] \
    || fail "  … says why" "$out"
  ! kill -0 "$(cat "$tmp/grandchild")" 2>/dev/null || fail "  … and every process under it"
  # A command that ignores SIGTERM, and its child, are killed after the
  # grace, long before the limit's 20s would stop them.
  echo 4096 >"$tmp/free"
  # shellcheck disable=SC2016  # expanded by the guarded shell
  expect "  … and kills what ignores SIGTERM ($mode)" 137 "${limit[@]}" env PATH="$path" "$guard" \
    bash -c 'trap "" TERM; sleep 60 >/dev/null 2>&1 & echo $! >"$1"; echo 1024 >"$2"; wait' _ "$tmp/grandchild" "$tmp/free"
  [[ "$out" == *"outlived SIGTERM by "*"killing them (SIGKILL)"* ]] || fail "  … says so" "$out"
  ! kill -0 "$(cat "$tmp/grandchild")" 2>/dev/null || fail "  … and its child"
done
# A df that cannot be read is said once, and the run goes on.
echo 4096 >"$tmp/free"
# shellcheck disable=SC2016  # expanded by the guarded shell
expect "an unreadable free space is reported, not ignored" 0 "${limit[@]}" env PATH="$watchdisk:$nocap:$PATH" "$guard" \
  bash -c 'echo x >"$1"; sleep 11; echo 4096 >"$1"' _ "$tmp/free"
[[ "$(grep -c 'cannot read the free space on .*the running disk floor is not checked until it can be' <<<"$out")" == 1 ]] \
  || fail "  … once" "$out"
# A command that exits 0 when stopped still fails the run.
echo 4096 >"$tmp/free"
# shellcheck disable=SC2016  # expanded by the guarded shell
expect "a run stopped below the floor fails even if its command exits 0" 1 "${limit[@]}" env PATH="$watchdisk:$nocap:$PATH" "$guard" \
  bash -c 'trap "exit 0" TERM; echo 1024 >"$1"; sleep 60 & wait' _ "$tmp/free"
printf 'min_free_disk = 1M\nmin_free_disk_running = 2M\n' >"$conf"
expect "a running floor above the start floor is refused" 2 "${limit[@]}" env PATH="$nocap:$PATH" "$guard" true
[[ "$out" == *"min_free_disk_running (2M) is above min_free_disk (1M)"* ]] || fail "  … names both" "$out"
# moru.conf's guard_min_free_disk raises both floors.
printf 'min_free_disk = 1M\n' >"$conf"
printf 'guard_min_free_disk = 3M\n' >"$member/moru.conf"
echo 2048 >"$tmp/free"
expect "guard_min_free_disk raises the start floor" 2 "${limit[@]}" env PATH="$watchdisk:$nocap:$PATH" "$member/.moru/scripts/guard.sh" true
[[ "$out" == *"only 2M free on "*"; 3M required (guard_min_free_disk in moru.conf)"* ]] || fail "  … names moru.conf" "$out"
expect "  … and holds in a nested run" 2 "${limit[@]}" env MORU_GUARDED=capped PATH="$watchdisk:$PATH" "$member/.moru/scripts/guard.sh" true
[[ "$out" == *"inside another guarded run, only 2M free"* ]] || fail "  … says so" "$out"
# Inside another run, that run's floor must hold the minimum while it runs.
echo 4096 >"$tmp/free"
for floor in unset "" 2 0 08 12345678901; do
  if [[ "$floor" == unset ]]; then
    expect "  … nested, refused when the enclosing floor is unset" 2 "${limit[@]}" \
      env -u MORU_GUARD_DISK_FLOOR MORU_GUARDED=capped PATH="$watchdisk:$PATH" "$member/.moru/scripts/guard.sh" true
    [[ "$out" == *"(MORU_GUARD_DISK_FLOOR=unset)"* ]] || fail "  … names it unset" "$out"
    continue
  fi
  expect "  … nested, refused when the enclosing floor is ${floor:-unknown}" 2 "${limit[@]}" \
    env MORU_GUARDED=capped MORU_GUARD_DISK_FLOOR="$floor" PATH="$watchdisk:$PATH" "$member/.moru/scripts/guard.sh" true
  [[ "$out" == *"requires 3M free while the run goes on"*"(and min_free_disk, which it may not exceed)"* ]] || fail "  … says why" "$out"
  [[ -n "$floor" || "$out" == *"(MORU_GUARD_DISK_FLOOR=)"* ]] || fail "  … an empty value is shown empty" "$out"
done
for floor in 3 1023998976; do
  expect "  … nested, run when the enclosing floor ($floor) holds it" 0 "${limit[@]}" \
    env MORU_GUARDED=capped MORU_GUARD_DISK_FLOOR="$floor" MORU_GUARD_DISK_DIR="$tmp/x" PATH="$watchdisk:$PATH" "$member/.moru/scripts/guard.sh" true
done
# … on the file system the enclosing run watches (/proc: another), and
# one it names.
for dir in /proc "" relative; do
  expect "  … nested, refused on another file system${dir:+ than $dir}" 2 "${limit[@]}" \
    env MORU_GUARDED=capped MORU_GUARD_DISK_FLOOR=3 MORU_GUARD_DISK_DIR="$dir" PATH="$watchdisk:$PATH" "$member/.moru/scripts/guard.sh" true
  [[ "$out" == *"the enclosing run watches the disk of "*", not that of $repo/target"* ]] || fail "  … says why" "$out"
done
# A file system stat cannot read is refused, not compared as an empty
# device number.
nostat="$tmp/nostat"
mkdir -p "$nostat"
printf '#!/bin/sh\necho "stat: test failure" >&2\nexit 1\n' >"$nostat/stat"
chmod +x "$nostat/stat"
expect "  … nested, refused when stat fails" 2 "${limit[@]}" \
  env MORU_GUARDED=capped MORU_GUARD_DISK_FLOOR=3 MORU_GUARD_DISK_DIR="$tmp/x" PATH="$nostat:$watchdisk:$PATH" "$member/.moru/scripts/guard.sh" true
[[ "$out" == *"cannot read the file system of $repo/target (stat failed)"* ]] || fail "  … says why" "$out"
# A nested run on a disk the enclosing run does not watch (/proc: another
# file system) is checked at its start against the start floor the
# enclosing run passes on, whatever its running floor, not against this
# run's resources.conf.
echo 4096 >"$tmp/free"
printf 'min_free_disk = 999999G\n' >"$conf"
for floor in 0 2; do
  elsewhere=(env MORU_GUARDED=capped MORU_GUARD_DISK_FLOOR="$floor" MORU_GUARD_DISK_DIR=/proc PATH="$watchdisk:$PATH")
  expect "nested, on another file system: the enclosing run's start floor is checked at the start (running floor $floor)" 2 "${limit[@]}" \
    "${elsewhere[@]}" MORU_GUARD_DISK_START=5 "$guard" bash -c 'echo ran'
  [[ "$out" == *"inside another guarded run, only 4M free on $repo/target; 5M required (the enclosing run's start floor, MORU_GUARD_DISK_START: "* && "$out" != *ran* ]] \
    || fail "  … names it and runs nothing" "$out"
  expect "  … and the run starts at it" 0 "${limit[@]}" "${elsewhere[@]}" MORU_GUARD_DISK_START=4 "$guard" bash -c 'echo ran'
  [[ "$out" == *ran* ]] || fail "  … and runs" "$out"
done
expect "  … not on the file system the enclosing run watches" 0 "${limit[@]}" \
  env MORU_GUARDED=capped MORU_GUARD_DISK_START=5 MORU_GUARD_DISK_FLOOR=0 MORU_GUARD_DISK_DIR="$repo" PATH="$watchdisk:$PATH" "$guard" true
# Where the enclosing run passes none guard can read, the user's start
# floor holds, as at the top.
for start in unset "" 08; do
  passed=(MORU_GUARD_DISK_START="$start")
  [[ "$start" != unset ]] || passed=()
  expect "nested, on another file system, the enclosing start floor ${start:-empty}: the user's min_free_disk is checked at the start" 2 "${limit[@]}" \
    "${elsewhere[@]}" "${passed[@]}" "$guard" bash -c 'echo ran'
  [[ "$out" == *"inside another guarded run, only "*" free on $repo/target; 999999G required (min_free_disk in $conf)"* && "$out" != *ran* ]] \
    || fail "  … names it and runs nothing" "$out"
done
expect "  … and when the enclosing run names no directory" 2 "${limit[@]}" env MORU_GUARDED=capped "$guard" true
# The whole way: an outer run that watches no disk, a nested one on
# another file system once the disk has filled.
printf 'min_free_disk = 4M\nmin_free_disk_running = 0\n' >"$conf"
# shellcheck disable=SC2016  # expanded by the guarded shell
expect "min_free_disk_running = 0: a nested run on another file system is held to min_free_disk" 2 "${limit[@]}" \
  env PATH="$watchdisk:$nocap:$PATH" "$guard" bash -c 'echo 2048 >"$1"; CARGO_TARGET_DIR=/proc "$2" echo ran' _ "$tmp/free" "$guard"
[[ "$out" == *"only 2M free on /proc; 4M required (the enclosing run's start floor"* && "$out" != *ran* ]] || fail "  … names it and runs nothing" "$out"
echo 4096 >"$tmp/free"
printf 'min_free_disk = 1M\n' >"$conf"
# shellcheck disable=SC2016  # expanded by the guarded shell
expect "  … the floors passed on to a nested run" 0 "${limit[@]}" env PATH="$watchdisk:$nocap:$PATH" "$member/.moru/scripts/guard.sh" bash -c 'echo "start=$MORU_GUARD_DISK_START floor=$MORU_GUARD_DISK_FLOOR dir=$MORU_GUARD_DISK_DIR"'
[[ "$out" == *"start=3 floor=3 dir=$repo/target"* ]] || fail "  … are both with moru.conf's minimum, on the target directory" "$out"
# Sizes print exactly: G only when whole.
rm "$member/moru.conf"
echo $((1500 * 1024)) >"$tmp/free" # df -k: KiB
printf 'min_free_disk = 1501M\n' >"$conf"
expect "sizes print exactly" 2 "${limit[@]}" env PATH="$watchdisk:$nocap:$PATH" "$guard" true
[[ "$out" == *"only 1500M free on "*"; 1501M required"* ]] || fail "  … in M when not whole G" "$out"
printf 'min_free_disk = 1M\n' >"$conf"
printf 'guard_min_free_disk = 3M\n' >"$member/moru.conf"
echo 4096 >"$tmp/free"
# shellcheck disable=SC2016  # expanded by the guarded shell
expect "guard_min_free_disk raises the running floor" 143 "${limit[@]}" env PATH="$watchdisk:$nocap:$PATH" "$member/.moru/scripts/guard.sh" \
  bash -c 'echo 2048 >"$1"; sleep 60 & wait' _ "$tmp/free"
[[ "$out" == *"below 3M (guard_min_free_disk in moru.conf)"* ]] || fail "  … names moru.conf" "$out"
# Without pgrep the floor cannot be held: guard refuses, and offers to turn
# the floor off only where moru.conf does not keep it on.
nopgrep="$(path_without pgrep)"
echo 4096 >"$tmp/free"
printf 'min_free_disk = 4M\nmin_free_disk_running = 4M\n' >"$conf"
expect "without pgrep, a run with a disk floor is refused" 2 "${limit[@]}" env PATH="$watchdisk:$nocap:$nopgrep" "$member/.moru/scripts/guard.sh" true
[[ "$out" == *"pgrep (procps) is needed"*"(guard_min_free_disk in moru.conf keeps the floor on)"* && "$out" != *"min_free_disk_running = 0"* ]] \
  || fail "  … not offering to turn off the floor moru.conf keeps on" "$out"
rm "$member/moru.conf"
expect "  … and without moru.conf's minimum" 2 "${limit[@]}" env PATH="$watchdisk:$nocap:$nopgrep" "$member/.moru/scripts/guard.sh" true
[[ "$out" == *"or set min_free_disk_running = 0 in $conf"* ]] || fail "  … offers to turn it off" "$out"
# Without a cap: run and say so, or refuse with require_memory_cap = yes.
printf 'min_free_disk = 1M\nrequire_memory_cap = yes\n' >"$conf"
expect "require_memory_cap = yes refuses without a cap" 2 "${limit[@]}" env PATH="$nocap:$PATH" "$guard" bash -c 'echo ran'
[[ "$out" == *"require_memory_cap = yes"* && "$out" != *ran* ]] || fail "  … and runs nothing" "$out"
# Queue: a run waits while another holds the lock, and says so.
printf 'min_free_disk = 1M\n' >"$conf"
mkdir -p "$HOME/.cache/moru"
flock "$HOME/.cache/moru/guard.lock" sleep 3 &
holder=$!
sleep 0.5
printf 'pid %s since 2026-01-01T00:00:00 in /x: cargo test\n' "$holder" >"$HOME/.cache/moru/guard.lock"
expect "queue: a run waits for the lock" 0 "${limit[@]}" env PATH="$nocap:$PATH" "$guard" bash -c 'echo ran'
[[ "$out" == *"waiting for it to end"*ran* && "$out" =~ "guard: waited "[0-9]+\.[0-9]"s for the queue" ]] || fail "  … says so and how long it waited, in tenths of a second, then runs" "$out"
[[ "$out" == *"(pid $holder since 2026-01-01T00:00:00 in /x: cargo test)"* ]] || fail "  … naming the holder" "$out"
wait "$holder"
[[ "$(cat "$HOME/.cache/moru/guard.lock")" == "pid "*" in $PWD: bash -c echo ran" ]] \
  || fail "  … and names itself as the holder after" "$(cat "$HOME/.cache/moru/guard.lock")"
printf 'min_free_disk = 1M\nqueue = no\n' >"$conf"
flock "$HOME/.cache/moru/guard.lock" sleep 3 &
holder=$!
sleep 0.5
expect "queue = no: no wait" 0 timeout 2 env PATH="$nocap:$PATH" "$guard" bash -c 'echo ran'
wait "$holder"
# A relative XDG_* value is ignored (XDG Base Directory spec): the user's
# limits and lock apply, not a copy under the current directory.
printf 'min_free_disk = 1M\nqueue_wait = 1\n' >"$conf"
mkdir -p cfg/moru
echo 'nice = 99' >cfg/moru/resources.conf
flock "$HOME/.cache/moru/guard.lock" sleep 3 &
holder=$!
sleep 0.5
expect "a relative XDG_CONFIG_HOME or XDG_CACHE_HOME is ignored" 2 timeout 3 \
  env XDG_CONFIG_HOME=cfg XDG_CACHE_HOME=cache PATH="$nocap:$PATH" "$guard" bash -c 'echo ran'
[[ "$out" == *"after 1s"* && ! -e cache ]] || fail "  … the user's limits and lock apply" "$out"
rm -r cfg
expect "HOME unset stops guard, with no lock under /" 2 "${limit[@]}" env -u HOME PATH="$nocap:$PATH" "$guard" bash -c 'echo ran'
[[ "$out" == *"HOME is unset"*"set HOME"* && "$out" != *ran* ]] || fail "  … says why and runs nothing" "$out"
wait "$holder"
# The wait is bounded, and the command does not inherit the lock: a process
# it leaves behind does not hold up the next run.
printf 'min_free_disk = 1M\nqueue_wait = 1\n' >"$conf"
flock "$HOME/.cache/moru/guard.lock" sleep 4 &
holder=$!
sleep 0.5
expect "queue_wait bounds the wait" 2 timeout 3 env PATH="$nocap:$PATH" "$guard" bash -c 'echo ran'
[[ "$out" == *"after 1s"* && "$out" != *$'\n'ran* ]] || fail "  … says so and runs nothing" "$out"
# The line the last guard left names a pid that has ended: not a holder.
[[ "$out" == *"(holder unknown: "* ]] || fail "  … and names no ended holder" "$out"
wait "$holder"
expect "a command leaves a process behind" 0 "${limit[@]}" env PATH="$nocap:$PATH" "$guard" bash -c 'sleep 4 >/dev/null 2>&1 </dev/null &'
expect "  … which does not hold the lock" 0 timeout 3 env PATH="$nocap:$PATH" "$guard" bash -c 'echo ran'
[[ "$out" != *waiting* ]] || fail "  … no wait" "$out"
if [[ -n "${cap:-}" ]]; then
  sleep 4
  expect "capped: a command leaves a process behind" 0 "${limit[@]}" "$guard" bash -c 'sleep 4 >/dev/null 2>&1 </dev/null &'
  expect "  … which does not hold the lock" 0 timeout 3 "$guard" bash -c 'echo ran'
  [[ "$out" != *waiting* ]] || fail "  … no wait" "$out"
fi

finish
