#!/usr/bin/env bash
# What the machine steps installed, and its version; for Python, whether uv
# finds the one moru's scripts require.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$here/lib.sh"
# shellcheck source=../../.moru/scripts/moru-conf.sh
. "$here/../../.moru/scripts/moru-conf.sh"

# Right after an install the current shell may not have these on PATH yet.
export PATH="$LOCAL_BIN:$UV_BIN:$CARGO_HOME_DIR/bin:$PATH"

cmds=(
  gcc g++ make pkg-config git curl tar sha256sum pgrep flock unzip file
  shellcheck shfmt just
  jq rg fd tree
  tmux
  rustup rustc cargo rustfmt cargo-clippy rust-analyzer
  uv
  claude
)

# version_of <cmd>: its version line; fails when the command does not run
# (e.g. a rustup proxy whose component the toolchain lacks).
version_of() {
  local out
  case "$1" in
    tmux) out="$(tmux -V)" ;;
    unzip) out="$(unzip -v)" ;;
    shellcheck) out="$(shellcheck --version | sed -n 's/^version: /ShellCheck /p')" ;;
    *) out="$("$1" --version)" ;;
  esac 2>/dev/null || return 1
  head -1 <<<"$out" | cut -c1-60
}

missing=0
row_ok() { printf '  \033[32m[ok]\033[0m %-14s %s\n' "$1" "$2"; }
row_missing() {
  printf '  \033[31m[--]\033[0m %s\n' "$1"
  missing=$((missing + 1))
}
for c in "${cmds[@]}"; do
  if ! have "$c"; then
    row_missing "$c"
  elif version="$(version_of "$c")"; then
    row_ok "$c" "$version"
  else
    row_missing "$c (installed, but '$c --version' fails)"
  fi
done

# The Python moru's scripts require, found as `just setup` finds it.
if ! have uv; then
  row_missing "python (needs uv)"
elif python="$(python_missing)"; then
  row_missing "$python"
else
  row_ok "python (uv)" "found"
fi

if ((missing == 0)); then
  ok "everything installed"
else
  warn "$missing not installed"
fi
