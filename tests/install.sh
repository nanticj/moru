#!/usr/bin/env bash
# Regression tests of .moru/scripts/setup.sh, install-tools.sh and the
# optional-tool recipes of moru.just, in a member-shaped repository whose
# commands (curl, cargo, guard.sh) are stubs: nothing is downloaded or built.
# shellcheck source=lib.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

conf="$HOME/.config/moru/resources.conf"
# setup writes it where there is none.
rm "$conf"
# A run that hangs is stopped and fails.
limit=(timeout -k 2 20)
case "$(uname -m)" in aarch64 | arm64) arch=aarch64 ;; *) arch=x86_64 ;; esac

member="$tmp/member"
git init -q "$member"
mkdir -p "$member/.moru/scripts/hooks"
cp "$moru"/.moru/scripts/{setup.sh,install-tools.sh,tools.txt,guard.sh,guard-disk.sh,guard-nested.sh,guard-queue.sh,moru-conf.sh,git-user.sh,moru_conf.py,moru_repo.py,moru_resources.py,secret-modes.sh} "$member/.moru/scripts/"
stubs="$tmp/stubs"
mkdir -p "$stubs" "$tmp/decoy/scripts"
for c in just shellcheck shfmt; do printf '#!/bin/sh\nexit 0\n' >"$stubs/$c"; done
printf '#!/bin/sh\necho "rustup $*" >>"%s"\n' "$tmp/rustup-calls" >"$stubs/rustup"
# `uv run` (moru_conf.py) goes to the real uv.
# shellcheck disable=SC2016 # the stub's own variables
printf '#!/bin/sh\n[ "$1" = run ] && exec %s "$@"\nexit 0\n' "$(command -v uv)" >"$stubs/uv"
printf '#!/bin/sh\nexit 1\n' >"$stubs/cargo"
printf '#!/bin/sh\necho "curl: (6) could not resolve host" >&2\nexit 6\n' >"$stubs/curl"
chmod +x "$stubs"/*
# tools <line...>: the member's tools.txt, one line per argument.
tools() { printf '%s\n' "$@" >"$member/.moru/scripts/tools.txt"; }
# install: install-tools.sh in the member, with the stubs first on PATH,
# then where it installs, and stdin from /dev/null; output in $out, status
# in $rc.
install() {
  rc=0
  out="$("${limit[@]}" env -C "$member" CARGO_HOME="$tmp/cargo" PATH="$stubs:$tmp/cargo/bin:$PATH" \
    .moru/scripts/install-tools.sh 2>&1 </dev/null)" || rc=$?
}
# check <name> <command...>: pass when the command succeeds; the last
# output is the detail of a failure.
check() {
  local name="$1"
  shift
  if "$@"; then pass "$name"; else fail "$name" "${out:-}"; fi
}

# setup.sh: hooks and the limits file are set up even when a tool download
# fails; every tool is tried; the exit status reports the failure.
expect "setup with a failed download fails" nonzero \
  "${limit[@]}" env -C "$member" CDPATH="$tmp/decoy" CARGO_HOME="$tmp/cargo" PATH="$stubs:$PATH" .moru/scripts/setup.sh
check "setup enables the hooks first" test "$(git -C "$member" config core.hooksPath)" == .moru/scripts/hooks
check "setup writes the limits file first" test -f "$conf"
check "install-tools tries every tool" grep -q 'not installed: cargo-deny cargo-semver-checks' <<<"$out"
check "setup adds the toolchain components" grep -qx "rustup component add clippy rustfmt llvm-tools-preview" "$tmp/rustup-calls"

# Extra arguments are refused, not ignored.
expect "setup refuses an extra argument" 2 "${limit[@]}" env -C "$member" CARGO_HOME="$tmp/cargo" PATH="$stubs:$PATH" .moru/scripts/setup.sh --source --hooks
expect "install-tools refuses an extra argument" 2 "${limit[@]}" env -C "$member" CARGO_HOME="$tmp/cargo" PATH="$stubs:$PATH" .moru/scripts/install-tools.sh --source x
# A relative XDG_CONFIG_HOME or XDG_CACHE_HOME is ignored (XDG Base
# Directory spec): nothing is written under the current directory.
rm "$conf"
expect "setup with a relative XDG_CONFIG_HOME and XDG_CACHE_HOME" nonzero "${limit[@]}" env -C "$member" \
  XDG_CONFIG_HOME=cfg XDG_CACHE_HOME=cache CARGO_HOME="$tmp/cargo" PATH="$stubs:$PATH" .moru/scripts/setup.sh
check "  … writes the user's limits file, nothing in the repository" test -f "$conf" -a ! -e "$member/cfg" -a ! -e "$member/cache"
# A limits file that cannot be written leaves the hooks enabled.
git -C "$member" config --unset core.hooksPath
mkdir -m 555 "$tmp/readonly"
if [[ -w "$tmp/readonly" ]]; then
  skip "a limits file that cannot be written" "running as root"
else
  expect "setup that cannot write the limits file fails" 1 "${limit[@]}" env -C "$member" \
    XDG_CONFIG_HOME="$tmp/readonly" CARGO_HOME="$tmp/cargo" PATH="$stubs:$PATH" .moru/scripts/setup.sh
  check "  … says so" grep -qF "setup: cannot write $tmp/readonly/moru/resources.conf" <<<"$out"
  check "  … and enables the hooks" test "$(git -C "$member" config core.hooksPath)" == .moru/scripts/hooks
fi

# setup.sh with prerequisites missing: the hooks and the limits file are
# still set up, then it fails naming what is missing.
git -C "$member" config --unset core.hooksPath
rm "$conf"
few="$tmp/few"
mkdir -p "$few"
for c in bash dirname mkdir sed git realpath; do ln -s "$(command -v "$c")" "$few/$c"; done
expect "setup with prerequisites missing fails" 1 "${limit[@]}" env -C "$member" PATH="$few" bash .moru/scripts/setup.sh
check "setup with prerequisites missing names them" grep -q 'not found: curl tar sha256sum pgrep flock gcc g++ rustup cargo just uv shellcheck shfmt' <<<"$out"
check "setup with prerequisites missing enables the hooks" test "$(git -C "$member" config core.hooksPath)" == .moru/scripts/hooks
check "setup with prerequisites missing writes the limits file" grep -q '^# memory_max = ' "$conf"

# Without a Python that satisfies moru_conf.py, moru.conf cannot be read:
# the hooks are still enabled, then setup fails saying so.
git -C "$member" config --unset core.hooksPath
ln -s "$(command -v uv)" "$few/uv"
expect "setup without a Python for moru.conf fails" 1 "${limit[@]}" env -C "$member" PATH="$few" UV_PYTHON_INSTALL_DIR="$tmp/no-python" UV_CACHE_DIR="$tmp/no-python-cache" \
  bash .moru/scripts/setup.sh --hooks
check "  … enables the hooks" test "$(git -C "$member" config core.hooksPath)" == .moru/scripts/hooks
check "  … and says how to fix it" grep -q "uv python install" <<<"$out"
expect "setup without a Python for moru's scripts names it" 1 "${limit[@]}" env -C "$member" PATH="$few" UV_PYTHON_INSTALL_DIR="$tmp/no-python" UV_CACHE_DIR="$tmp/no-python-cache" \
  bash .moru/scripts/setup.sh
check "  … among the prerequisites" grep -qF "Python >=3.15 (UV_PYTHON_INSTALL_DIR=$(printf %q "$tmp")/no-python uv python install 3.15)" <<<"$out"
# A relative directory is named as an absolute one, and quoted for the shell.
expect "setup with a relative Python directory" 1 "${limit[@]}" env -C "$member" PATH="$few" UV_PYTHON_INSTALL_DIR="no python" UV_CACHE_DIR="$tmp/no-python-cache" \
  bash .moru/scripts/setup.sh
check "  … names it absolute and quoted" grep -qF "(UV_PYTHON_INSTALL_DIR=$(printf %q "$(realpath -m "$member/no python")") uv python install 3.15)" <<<"$out"
# A commit identity that is not a GitHub noreply address is named before
# the first commit, without printing the address.
expect "setup --hooks with a personal address" 0 "${limit[@]}" env -C "$member" PATH="$stubs:$PATH" bash .moru/scripts/setup.sh --hooks
check "  … warns" grep -q 'would not use a GitHub noreply address' <<<"$out"
check "  … without the address" test "$(grep -c 'test@example.com' <<<"$out")" == 0
expect "setup --hooks with a noreply address" 0 "${limit[@]}" env -C "$member" PATH="$stubs:$PATH" \
  GIT_AUTHOR_EMAIL=1+t@users.noreply.github.com GIT_COMMITTER_EMAIL=1+t@users.noreply.github.com bash .moru/scripts/setup.sh --hooks
check "  … does not warn" test "$(grep -c 'noreply address' <<<"$out")" == 0
expect "setup --hooks with no identity" 0 "${limit[@]}" env -u GIT_AUTHOR_EMAIL -u GIT_COMMITTER_EMAIL -C "$member" \
  PATH="$stubs:$PATH" GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=user.useConfigOnly GIT_CONFIG_VALUE_0=true \
  bash .moru/scripts/setup.sh --hooks
check "  … warns" grep -q 'would not use a GitHub noreply address' <<<"$out"
# In a recipe, the user's own identity is judged, not the shielded one
# (git-user.sh): here the shield's file has none and the user's is noreply.
printf '[user]\n\tuseConfigOnly = true\n' >"$tmp/shielded.gitconfig"
printf '[user]\n\tname = T\n\temail = 1+t@users.noreply.github.com\n' >"$tmp/own.gitconfig"
expect "setup --hooks in a recipe judges the user's own identity" 0 "${limit[@]}" env -u GIT_AUTHOR_EMAIL \
  -u GIT_COMMITTER_EMAIL -C "$member" PATH="$stubs:$PATH" GIT_CONFIG_GLOBAL="$tmp/shielded.gitconfig" \
  MORU_USER_GIT_CONFIG_GLOBAL="$tmp/own.gitconfig" bash .moru/scripts/setup.sh --hooks
check "  … does not warn" test "$(grep -c 'noreply address' <<<"$out")" == 0
# A malformed moru.conf is not a missing Python.
cp "$member/moru.conf" "$tmp/moru.conf.good" 2>/dev/null || : >"$tmp/moru.conf.good"
echo "kind = bogus" >>"$member/moru.conf"
expect "setup with a malformed moru.conf" 1 "${limit[@]}" env -C "$member" PATH="$stubs:$PATH" bash .moru/scripts/setup.sh --hooks
check "  … gives no Python hint" test "$(grep -c 'uv python install' <<<"$out")" == 0
cp "$tmp/moru.conf.good" "$member/moru.conf"
# A repository without Rust needs fewer prerequisites, pgrep among them
# (guard.sh's running disk floor).
echo "kind = plain" >>"$member/moru.conf"
expect "setup without Rust and with prerequisites missing" 1 "${limit[@]}" env -C "$member" PATH="$few" bash .moru/scripts/setup.sh
check "  … names them" grep -q 'not found: flock pgrep just shellcheck shfmt;' <<<"$out"
cp "$tmp/moru.conf.good" "$member/moru.conf"
# A Python project beside Rust (kind = rust,python) gets its environment
# from its uv.lock, as the root project of kind = python does.
mkdir -p "$tmp/uvlog" "$member/py"
# shellcheck disable=SC2016 # the stub's own variables
printf '#!/bin/sh\n[ "$1" = run ] && exec %s "$@"\necho "uv $*" >>"%s"\n' "$(command -v uv)" "$tmp/uvlog/calls" >"$tmp/uvlog/uv"
chmod +x "$tmp/uvlog/uv"
printf 'kind = rust,python\npython = py\n' >>"$member/moru.conf"
expect "setup of kind = rust,python" nonzero "${limit[@]}" env -C "$member" CARGO_HOME="$tmp/cargo" PATH="$tmp/uvlog:$stubs:$PATH" bash .moru/scripts/setup.sh
check "  … syncs the Python project's environment" grep -qE '^uv sync --locked --project .*/py$' "$tmp/uvlog/calls"
cp "$tmp/moru.conf.good" "$member/moru.conf"

# Installed versions: the whole version must match the pin, as the copy in
# $CARGO_HOME/bin reports it run from / (a rust-toolchain file in the
# current directory does not apply), whatever copy comes first on PATH.
installed="$tmp/cargo/bin/cargo-deny"
mkdir -p "$tmp/cargo/bin"
# installed <script>: the installed cargo-deny.
installed() {
  printf '#!/bin/sh\n%s\n' "$1" >"$installed"
  chmod +x "$installed"
}
tools "cargo-deny 0.22.2 $arch https://example.invalid/deny.tar.gz 00 test"
installed 'echo "cargo-deny 0.22.20"'
install
check "0.22.20 does not satisfy a 0.22.2 pin" grep -q 'download of cargo-deny 0.22.2 failed' <<<"$out"
# shellcheck disable=SC2016 # stub script: expanded when it runs
installed '[ "$1 $2" = "deny --version" ] || exit 1; if [ "$PWD" = / ]; then echo "cargo-deny 0.22.2"; else echo "cargo-deny 0.1.0"; fi'
install
if [[ "$rc" == 0 && "$out" == "install-tools: cargo-deny 0.22.2 already installed" ]]; then
  pass "version checked from /, as cargo runs it"
else fail "version checked from /, as cargo runs it" "rc $rc; output: $out"; fi
# The copy `cargo deny` runs is the installed one, or a warning names the
# one it runs. Each case is also run through the real cargo, whose lookup
# the warning predicts ($CARGO_HOME/bin first unless PATH names it as
# written, then PATH; never CARGO_INSTALL_ROOT): a stub cargo would test
# only a model of it.
real_cargo="$(command -v cargo || true)"
sys_path=/usr/bin:/bin
# lookup <name> <warn|quiet> <VAR=value...>: install-tools in the member, and
# `cargo deny --version` from /, in that environment.
lookup() {
  local name="$1" want="$2" warned=quiet ran="" runs=""
  shift 2
  rc=0
  out="$("${limit[@]}" env -C "$member" "$@" .moru/scripts/install-tools.sh 2>&1 </dev/null)" || rc=$?
  [[ "$out" != *warning* ]] || warned=warn
  if [[ -n "$real_cargo" ]]; then
    ran="$(env -C / "$@" "$real_cargo" deny --version 2>&1)" || true
    runs=quiet
    [[ "$ran" == "cargo-deny 0.22.2" ]] || runs=warn
  fi
  if [[ "$rc" == 0 && "$out" == *"cargo-deny 0.22.2 already installed"* && "$warned" == "$want" && "${runs:-$want}" == "$want" ]]; then
    pass "$name"
  else fail "$name" "rc $rc; cargo runs: ${ran:-not tried}; output: $out"; fi
}
printf '#!/bin/sh\necho "cargo-deny 0.1.0"\n' >"$stubs/cargo-deny"
chmod +x "$stubs/cargo-deny"
lookup "an older copy first on PATH is not reinstalled over" warn CARGO_HOME="$tmp/cargo" PATH="$stubs:$tmp/cargo/bin:$sys_path"
check "  … and is named in a warning" grep -qF "warning: \`cargo deny\` runs $stubs/cargo-deny, not $installed" <<<"$out"
lookup "  … no warning when CARGO_HOME's bin is not on PATH" quiet CARGO_HOME="$tmp/cargo" PATH="$stubs:$sys_path"
ln -s "$tmp/cargo/bin" "$tmp/binlink"
lookup "  … no warning when PATH names CARGO_HOME's bin through a symlink" quiet CARGO_HOME="$tmp/cargo" PATH="$stubs:$tmp/binlink:$sys_path"
rm "$tmp/binlink"
lookup "  … a warning when PATH names CARGO_HOME's bin with a final slash" warn CARGO_HOME="$tmp/cargo" PATH="$stubs:$tmp/cargo/bin/:$sys_path"
# A PATH entry is not a glob: one that would expand to bin_dir is not it.
lookup "  … no warning for a PATH entry that would glob to CARGO_HOME's bin" quiet CARGO_HOME="$tmp/cargo" PATH="$stubs:$tmp/cargo/b?n:$sys_path"
# Cargo never looks in CARGO_INSTALL_ROOT.
mkdir -p "$tmp/root/bin"
mv "$installed" "$tmp/root/bin/cargo-deny"
lookup "  … a warning when cargo runs another copy than CARGO_INSTALL_ROOT's" warn \
  CARGO_HOME="$tmp/cargo" CARGO_INSTALL_ROOT="$tmp/root" PATH="$stubs:$sys_path"
rm "$stubs/cargo-deny"
lookup "  … a warning when cargo finds no copy" warn CARGO_HOME="$tmp/cargo" CARGO_INSTALL_ROOT="$tmp/root" PATH="$stubs:$sys_path"
check "  … which says so" grep -qF "warning: \`cargo deny\` finds no cargo-deny" <<<"$out"
lookup "  … no warning when PATH names CARGO_INSTALL_ROOT's bin first" quiet \
  CARGO_HOME="$tmp/cargo" CARGO_INSTALL_ROOT="$tmp/root" PATH="$tmp/root/bin:$tmp/cargo/bin:$sys_path"
mv "$tmp/root/bin/cargo-deny" "$installed"
rm -r "$tmp/root"
# CARGO_INSTALL_ROOT, and a relative CARGO_HOME, name where the copy is.
mkdir -p "$tmp/root/bin"
cp "$installed" "$tmp/root/bin/cargo-deny"
rc=0
out="$("${limit[@]}" env -C "$member" CARGO_HOME="$tmp/empty" CARGO_INSTALL_ROOT="$tmp/root" PATH="$stubs:$PATH" \
  .moru/scripts/install-tools.sh 2>&1 </dev/null)" || rc=$?
check "the copy under CARGO_INSTALL_ROOT counts as installed" grep -q 'cargo-deny 0.22.2 already installed' <<<"$out"
rm -r "$tmp/root"
rc=0
out="$("${limit[@]}" env -C "$tmp" CARGO_HOME=cargo PATH="$stubs:$PATH" \
  "$member/.moru/scripts/install-tools.sh" 2>&1 </dev/null)" || rc=$?
check "a relative CARGO_HOME counts from where it runs" grep -q 'cargo-deny 0.22.2 already installed' <<<"$out"

# tools.txt is not the commands' stdin: a command reading stdin does not eat
# the next lines.
installed 'cat >/dev/null; exit 1'
tools "cargo-deny 0.22.2 $arch https://example.invalid/a.tar.gz 00 test" \
  "cargo-semver-checks 0.51.0 $arch https://example.invalid/b.tar.gz 00 test"
install
check "a command reading stdin leaves tools.txt alone" grep -q 'not installed: cargo-deny cargo-semver-checks' <<<"$out"
rm "$installed"

# The last line of tools.txt is read without a final newline.
printf 'cargo-deny 0.22.2 %s https://example.invalid/a.tar.gz 00 test' "$arch" >"$member/.moru/scripts/tools.txt"
install
check "last line without a newline is read" grep -q 'not installed: cargo-deny' <<<"$out"

# A package whose SHA-256 differs from the pin is not installed.
pkg="$tmp/pkg"
mkdir -p "$pkg/cargo-deny-new"
printf '#!/bin/sh\necho new\n' >"$pkg/cargo-deny-new/cargo-deny"
chmod +x "$pkg/cargo-deny-new/cargo-deny"
tar -czf "$pkg/deny.tar.gz" -C "$pkg" cargo-deny-new
# curl copies the package.
# shellcheck disable=SC2016 # stub script: expanded when it runs
printf '#!/bin/sh\nwhile [ $# -gt 0 ]; do [ "$1" = -o ] && out="$2"; shift; done\ncp "%s" "$out"\n' \
  "$pkg/deny.tar.gz" >"$stubs/curl"
printf '#!/bin/sh\nexit 1\n' >"$stubs/cargo"
tools "cargo-deny 9.9.9 $arch https://example.invalid/deny.tar.gz $(printf '0%.0s' {1..64}) test"
install
check "SHA-256 mismatch fails" test "$rc" != 0
check "SHA-256 mismatch is named" grep -q 'SHA-256 mismatch for cargo-deny 9.9.9 — refusing to install' <<<"$out"
check "SHA-256 mismatch installs nothing" test ! -e "$tmp/cargo/bin/cargo-deny"

# A binary is renamed into place, so an install interrupted before the
# rename leaves the old binary as it was and no staged copy.
tools "cargo-deny 9.9.9 $arch https://example.invalid/deny.tar.gz $(sha256sum "$pkg/deny.tar.gz" | awk '{print $1}') test"
# mv is interrupted: it signals the script and moves nothing, as a TERM
# arriving just before the rename would.
# shellcheck disable=SC2016 # stub script: expanded when it runs
printf '#!/bin/sh\nkill -TERM "$PPID"\nexit 0\n' >"$stubs/mv"
chmod +x "$stubs/mv"
mkdir -p "$tmp/cargo/bin"
printf '#!/bin/sh\necho old\n' >"$tmp/cargo/bin/cargo-deny"
chmod +x "$tmp/cargo/bin/cargo-deny"
install
check "interrupted install fails" test "$rc" != 0
left="$(ls -A "$tmp/cargo/bin")"
if [[ "$left" == cargo-deny && "$("$tmp/cargo/bin/cargo-deny")" == old ]]; then
  pass "interrupted install keeps the old binary, no staged copy"
else
  fail "interrupted install keeps the old binary, no staged copy" "bin: $left"
fi
rm "$stubs/mv"

# An optional-tool recipe names the missing tool and how to install it.
# The real just: the stubs directory has one for setup.sh.
just="$(command -v just)"
just_repo="$tmp/just-repo"
mkdir -p "$just_repo/.moru/scripts"
for f in moru.just moru-common.just git-shield.sh moru-conf.sh coverage.sh test-flags.sh test-target.sh msrv.sh; do
  [[ ! -f "$moru/.moru/scripts/$f" ]] || cp "$moru/.moru/scripts/$f" "$just_repo/.moru/scripts/"
done
echo "import '.moru/scripts/moru.just'" >"$just_repo/justfile"
# shellcheck disable=SC2016 # stub script: expanded when it runs
printf '#!/bin/sh\nexec "$@"\n' >"$just_repo/.moru/scripts/guard.sh"
# cargo: every subcommand is missing.
# shellcheck disable=SC2016 # stub script: expanded when it runs
printf '#!/bin/sh\necho "error: no such command: \\`$1\\`" >&2\nexit 101\n' >"$stubs/cargo"
chmod +x "$just_repo/.moru/scripts/guard.sh" "$stubs/cargo"
expect "just coverage without cargo-llvm-cov" 2 "${limit[@]}" env -C "$just_repo" PATH="$stubs:$PATH" "$just" coverage
check "just coverage names cargo-llvm-cov" grep -q "needs cargo-llvm-cov, an optional tool just setup does not install: cargo install --locked cargo-llvm-cov" <<<"$out"

# just test-target runs the tests on the named target: natively on that
# machine, through qemu on the other (and names what is missing there),
# in debug and release. The runner an enclosing guard exports (the one of
# `just test`) is not this case's: a native run shows none.
# shellcheck disable=SC2046
unset $(compgen -v | grep -E '^CARGO_TARGET_[A-Z0-9_]+_RUNNER$')
# shellcheck disable=SC2016 # stub scripts: expanded when they run
printf '#!/bin/sh\necho x86_64\n' >"$stubs/uname"
printf '#!/bin/sh\nexit 0\n' >"$stubs/rustup"
chmod +x "$stubs/uname" "$stubs/rustup"
expect "just test-target without the target installed" 2 "${limit[@]}" env -C "$just_repo" PATH="$stubs:$PATH" "$just" test-target aarch64
check "  … names how to add it" grep -q "needs optional tools just setup does not install: rustup target add aarch64-unknown-linux-gnu" <<<"$out"
expect "just test-target with an unknown target" 2 "${limit[@]}" env -C "$just_repo" PATH="$stubs:$PATH" "$just" test-target riscv64
for host in x86_64:aarch64:aarch64-linux-gnu aarch64:x86_64:x86_64-linux-gnu; do
  IFS=: read -r machine arch triple <<<"$host"
  printf '#!/bin/sh\necho %s\n' "$machine" >"$stubs/uname"
  printf '#!/bin/sh\necho %s-unknown-linux-gnu\n' "$arch" >"$stubs/rustup"
  printf '#!/bin/sh\nexit 0\n' | tee "$stubs/$triple-gcc" >"$stubs/qemu-$arch"
  var="CARGO_TARGET_$(tr '[:lower:]-' '[:upper:]_' <<<"$arch-unknown-linux-gnu")_RUNNER"
  # shellcheck disable=SC2016 # stub script: expanded when it runs
  printf '#!/bin/sh\necho "cargo $* | ${%s:-native}" >>"%s"\n' "$var" "$tmp/cross-calls-$machine" >"$stubs/cargo"
  chmod +x "$stubs/uname" "$stubs/rustup" "$stubs/$triple-gcc" "$stubs/qemu-$arch" "$stubs/cargo"
  expect "just test-target $arch on $machine" 0 "${limit[@]}" env -C "$just_repo" PATH="$stubs:$PATH" "$just" test-target "$arch" --test x
  expect "just test-target $machine on $machine" 0 "${limit[@]}" env -C "$just_repo" PATH="$stubs:$PATH" "$just" test-target "$machine" --test x
  for profile in dev release; do
    check "  … runs $profile on $arch under qemu" grep -qxF "cargo test --workspace --all-features --locked --target $arch-unknown-linux-gnu --profile $profile --test x | qemu-$arch -L /usr/$triple" "$tmp/cross-calls-$machine"
    check "  … runs $profile on $machine natively" grep -qxF "cargo test --workspace --all-features --locked --target $machine-unknown-linux-gnu --profile $profile --test x | native" "$tmp/cross-calls-$machine"
  done
  rm "$stubs/$triple-gcc" "$stubs/qemu-$arch"
done
rm "$stubs/uname"

# just msrv installs and checks with the toolchain rust-version names.
# shellcheck disable=SC2016 # stub scripts: expanded when they run
printf '#!/bin/sh\necho "$(basename "$0") $*" >>"%s"\n' "$tmp/calls" | tee "$stubs/cargo" >"$stubs/rustup"
chmod +x "$stubs/cargo" "$stubs/rustup"
printf '[workspace.package]\nrust-version = "1.85"  # MSRV\n' >"$just_repo/Cargo.toml"
expect "just msrv runs with the stubs" 0 "${limit[@]}" env -C "$just_repo" PATH="$stubs:$PATH" "$just" msrv
check "just msrv installs the MSRV toolchain" grep -qx "rustup toolchain install --no-self-update 1.85 --profile minimal" "$tmp/calls"
check "just msrv checks with it" grep -qx "cargo +1.85 check --workspace --all-features --locked" "$tmp/calls"
sed -i 's/^rust-version = .*/rust-version = "1.85.1"/' "$just_repo/Cargo.toml"
expect "just msrv with a rust-version of three parts" 2 "${limit[@]}" env -C "$just_repo" PATH="$stubs:$PATH" "$just" msrv
sed -i 's/^rust-version = .*/rust-version="1.85"/' "$just_repo/Cargo.toml"
expect "just msrv without a rust-version line" 2 "${limit[@]}" env -C "$just_repo" PATH="$stubs:$PATH" "$just" msrv

# guard.sh states its defaults twice: in the header lines setup.sh copies
# into resources.conf, and as the DEFAULT_* constants it applies.
guard="$moru/.moru/scripts/guard.sh"
header="$(sed -nE 's/^#   ([a-z_]+) = ([^ ]+) .*$/\1 \2/p' "$guard" | sort)"
constants="$(sed -nE 's/^DEFAULT_([A-Z_]+)="?([^"]*)"?$/\1 \2/p' "$guard" | awk '{ print tolower($1), $2 }' | sort)"
if [[ -n "$header" && "$header" == "$constants" ]]; then
  pass "guard.sh: the defaults its header lists are its DEFAULT_ constants"
else
  fail "guard.sh: the defaults its header lists are its DEFAULT_ constants" "$(diff <(echo "$header") <(echo "$constants"))"
fi

finish
