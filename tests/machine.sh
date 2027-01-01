#!/usr/bin/env bash
# Regression tests of scripts/machine.sh and its steps: the step arguments,
# the helpers in scripts/machine/lib.sh, and the rust and python steps with
# fake tools. Nothing is installed; ~/.bashrc and ~/.local/bin are the test
# HOME's.
# shellcheck source=lib.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

lib="$moru/scripts/machine/lib.sh"
bin="$tmp/bin"
mkdir -p "$bin" "$HOME/.local/bin"
# Only the test HOME's directories and the system ones: a tool of this
# machine's own ~/.local/bin or ~/.cargo/bin must not count as installed,
# nor a packaged rustup or uv, which the steps would run for real.
path="$HOME/.local/bin:$bin:$(PATH=/usr/bin:/bin path_without rustup uv)"

# in_home <code>: run bash code with lib.sh sourced, as the steps run.
in_home() { env PATH="$path" bash -c "set -euo pipefail; . '$lib'; $1"; }

# fake <name> [body]: a command that exists only in the test's bin/.
fake() {
  rm -f "$bin/$1"
  printf '#!/bin/sh\n%s\n' "${2:-}" >"$bin/$1"
  chmod +x "$bin/$1"
}

# A copy of machine.sh whose steps only print "ran <step>", so a broken
# argument check can never start a real install.
stub="$tmp/stub"
mkdir -p "$stub/machine"
cp "$moru/scripts/machine.sh" "$stub/"
cp "$lib" "$stub/machine/"
for s in apt claude tools rust python status; do
  printf 'echo "ran %s"\n' "$s" >"$stub/machine/$s.sh"
done
ran() { grep '^ran ' <<<"$out" | tr '\n' ' '; }

expect "an unknown step is refused" 2 "$stub/machine.sh" lib
[[ "$("$stub/machine.sh" lib 2>/dev/null)" == "" ]] || fail "  … with the usage on stderr"
[[ "$out" == *"unknown step: lib"* && -z "$(ran)" ]] || fail "  … before any step runs" "$out"
expect "a path as a step is refused" 2 "$stub/machine.sh" ../x
expect "every step is checked before any runs" 2 "$stub/machine.sh" status bogus
[[ -z "$(ran)" ]] || fail "  … none ran" "$out"
expect "all is no step" 2 "$stub/machine.sh" all
[[ "$out" == *"unknown step: all"* && -z "$(ran)" ]] || fail "  … none ran" "$out"
expect "the steps named run in order" 0 "$stub/machine.sh" python rust
[[ "$(ran)" == "ran python ran rust " ]] || fail "  … python, then rust" "$out"
expect "no step named runs every step" 0 "$stub/machine.sh"
[[ "$(ran)" == "ran apt ran claude ran tools ran rust ran python ran status " ]] || fail "  … in order" "$out"
expect "machine.sh --help prints the usage" 0 "$stub/machine.sh" --help
[[ "$("$stub/machine.sh" --help 2>/dev/null)" == usage:* ]] || fail "  … on stdout" "$out"
expect "a step name holding a space is refused" 2 "$stub/machine.sh" rust "apt claude"
[[ -z "$(ran)" ]] || fail "  … before any step runs" "$out"

# append_once writes a line once, and only a whole line counts as written.
expect "append_once writes a line once" 0 in_home 'append_once "export A=1"; append_once "export A=1"'
[[ "$(grep -cxF 'export A=1' "$HOME/.bashrc")" == 1 ]] || fail "  … writes the line once"
printf 'export B=1 # old\n' >>"$HOME/.bashrc"
expect "append_once after a longer line" 0 in_home 'append_once "export B=1"'
grep -qxF 'export B=1' "$HOME/.bashrc" || fail "  … still writes the line"
printf 'export C=1' >>"$HOME/.bashrc"
expect "append_once after a last line without a newline" 0 in_home 'append_once "export D=1"; append_once "export D=1"'
if ! grep -qxF 'export C=1' "$HOME/.bashrc" || [[ "$(grep -cxF 'export D=1' "$HOME/.bashrc")" != 1 ]]; then
  fail "  … keeps that line and writes its own once" "$(cat -A "$HOME/.bashrc")"
fi

# shellcheck disable=SC2016  # expanded by the inner bash
expect "ensure_local_bin twice" 0 env PATH="$bin:/usr/bin:/bin" bash -c ". '$lib'; ensure_local_bin; ensure_local_bin; echo \"\$PATH\""
[[ "$(tail -n1 <<<"$out" | tr ':' '\n' | grep -cxF "$HOME/.local/bin")" == 1 ]] || fail "  … puts ~/.local/bin on PATH once" "$out"
# shellcheck disable=SC2016  # the line is written literally
[[ "$(grep -cxF 'export PATH="$HOME/.local/bin:$PATH"' "$HOME/.bashrc")" == 1 ]] || fail "  … writes the PATH line once"

# link_alias.
fake real-cmd
link="$HOME/.local/bin/alias-cmd"
expect "link_alias links a missing alias" 0 in_home 'link_alias real-cmd alias-cmd'
[[ "$(readlink "$link")" == "$bin/real-cmd" ]] || fail "  … to the real command" "$(readlink "$link")"
rm -f "$link"
fake alias-cmd
expect "link_alias keeps an installed alias" 0 in_home 'link_alias real-cmd alias-cmd'
[[ ! -e "$link" ]] || fail "  … and links nothing over it"
rm -f "$bin/alias-cmd"
ln -s "$tmp/gone" "$link"
expect "link_alias replaces a broken link" 0 in_home 'link_alias real-cmd alias-cmd'
[[ "$(readlink "$link")" == "$bin/real-cmd" ]] || fail "  … with the real command" "$(readlink "$link")"
rm -f "$link" "$bin/real-cmd"
ln -s "$tmp/gone" "$link"
expect "link_alias without the real command" 0 in_home 'link_alias real-cmd alias-cmd'
[[ ! -L "$link" ]] || fail "  … removes the dangling link"

# newest_python: the newest stable minor uv offers, not a prerelease or
# another build.
fake uv 'cat <<"L"
cpython-3.16.0a1-linux-aarch64-gnu    <download available>
cpython-3.15.2+freethreaded-linux-aarch64-gnu    <download available>
cpython-3.15.2-linux-aarch64-gnu    <download available>
cpython-3.9.25-linux-aarch64-gnu    <download available>
cpython-3.14.6-linux-aarch64-gnu    <download available>
pypy-3.11.13-linux-aarch64-gnu    <download available>
L'
expect "newest_python picks the newest CPython" 0 in_home 'newest_python'
[[ "$out" == 3.15 ]] || fail "  … is 3.15" "$out"

# The python step installs that version by name: a bare `uv python install`
# would keep an older one.
calls="$tmp/calls"
fake uv "echo \"uv \$*\" >>'$calls'; case \"\$*\" in 'python list --only-downloads') echo 'cpython-3.15.2-linux-x86_64-gnu    <download available>' ;; 'python find'*) echo /py ;; esac"
fake curl
expect "python step" 0 env PATH="$path" bash "$moru/scripts/machine/python.sh"
grep -qx "uv python install 3.15" "$calls" || fail "  … installs Python 3.15 by name" "$(cat "$calls")"

# The rust step with a packaged rustup: no toolchain until `rustup default
# stable`, and no ~/.cargo/env to source.
fake rustup "echo \"rustup \$*\" >>'$calls'"
fake rustc 'echo rustc 1'
fake cargo 'echo cargo 1'
: >"$calls"
expect "rust step with a packaged rustup" 0 env PATH="$path" bash "$moru/scripts/machine/rust.sh"
grep -qx "rustup default stable" "$calls" || fail "  … makes stable the default" "$(cat "$calls")"
grep -qx "rustup update stable" "$calls" || fail "  … updates stable" "$(cat "$calls")"
! grep -qF '.cargo/env' "$HOME/.bashrc" || fail "  … and does not source the missing ~/.cargo/env"

# The rust step with rustup's installer (what curl fetches, run by sh), which
# puts a fake rustup and its env file in ~/.cargo.
printf '#!/bin/sh\necho "rustup $*" >>"%s"\n' "$calls" >"$tmp/rustup"
chmod +x "$tmp/rustup"
rm "$bin/rustup"
cat >"$tmp/rustup-init" <<EOF
mkdir -p "\$HOME/.cargo/bin"
cp "$tmp/rustup" "\$HOME/.cargo/bin/"
printf 'export PATH="%s/bin:\$PATH"\n' "\$HOME/.cargo" >"\$HOME/.cargo/env"
EOF
fake curl "cat '$tmp/rustup-init'"
: >"$calls"
expect "rust step with rustup's installer" 0 env PATH="$path" bash "$moru/scripts/machine/rust.sh"
grep -qx "rustup default stable" "$calls" || fail "  … runs the rustup it installed" "$(cat "$calls")"
# shellcheck disable=SC2016  # the line is written literally
grep -qxF '. "$HOME/.cargo/env"' "$HOME/.bashrc" || fail "  … and sources its env file in a new shell" "$(cat "$HOME/.bashrc")"

# The status step counts as missing a rustup proxy whose component is not
# installed, and a Python below what moru's scripts require.
fake rustfmt 'echo "error: rustfmt is not installed for the toolchain" >&2; exit 1'
fake uv 'case "$*" in "python find"*3.15*) exit 2 ;; "python find"*) echo /usr/bin/python3.12 ;; esac'
expect "the status step names what is missing" 0 env PATH="$path" bash "$moru/scripts/machine/status.sh"
# shellcheck disable=SC2001  # a regular expression: the colour codes
out="$(sed 's/\x1b\[[0-9;]*m//g' <<<"$out")"
[[ "$out" == *"[--] rustfmt (installed, but 'rustfmt --version' fails)"* ]] || fail "  … a rustup proxy without its component is missing" "$out"
[[ "$out" == *"[--] Python >=3.15"* ]] || fail "  … a Python below 3.15 is missing" "$out"

# The status step lists every machine prerequisite setup.sh checks.
status_cmds=" $(sed -n '/^cmds=(/,/^)/p' "$moru/scripts/machine/status.sh" | tr -s '()\n' ' ') "
read -ra prereqs <<<"$(sed -nE 's/^prerequisites=\((.*)\)$/\1/p' "$moru/.moru/scripts/setup.sh")"
unlisted=()
for c in "${prereqs[@]}"; do [[ "$status_cmds" == *" $c "* ]] || unlisted+=("$c"); done
if ((${#prereqs[@]} > 0 && ${#unlisted[@]} == 0)); then
  pass "machine status lists every prerequisite setup checks"
else fail "machine status lists every prerequisite setup checks" "unlisted: ${unlisted[*]:-none; no prerequisites read}"; fi

finish
