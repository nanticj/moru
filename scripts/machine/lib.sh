# shellcheck shell=bash
# Helpers of scripts/machine.sh and its steps (sourced).

BASHRC="${BASHRC:-$HOME/.bashrc}"
LOCAL_BIN="$HOME/.local/bin"
# Where rustup's installer puts rustup, cargo and its env file.
# shellcheck disable=SC2034  # used by the steps that source this file
CARGO_HOME_DIR="$(realpath -m -- "${CARGO_HOME:-$HOME/.cargo}")"
# Where uv's installer puts uv: UV_INSTALL_DIR, else XDG_BIN_HOME, else
# XDG_DATA_HOME/../bin, else ~/.local/bin (its install.sh 0.13.15, read
# 2026-12-14; it takes a relative value as written).
UV_BIN="${UV_INSTALL_DIR:-${XDG_BIN_HOME:-${XDG_DATA_HOME:+$XDG_DATA_HOME/../bin}}}"
UV_BIN="$(realpath -m -- "${UV_BIN:-$LOCAL_BIN}")"
# Downloads: HTTPS only, TLS 1.2 or later (.moru/rules/security.md).
# shellcheck disable=SC2034  # used by the steps that source this file
# Bounded like every network wait (.moru/rules/principles.md).
CURL=(curl --proto '=https' --tlsv1.2 -fsSL --retry 2 --connect-timeout 30 --max-time 300)

log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok() { printf '\033[1;32m ✓\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m !\033[0m %s\n' "$*" >&2; }
die() {
  printf '\033[1;31m ✗\033[0m %s\n' "$*" >&2
  exit 1
}

have() { command -v "$1" >/dev/null 2>&1; }

as_root() {
  if [[ "$(id -u)" -eq 0 ]]; then
    "$@"
  else
    have sudo || die "sudo is required."
    sudo "$@"
  fi
}

# append_once <line> [file]: add the line to the file (default ~/.bashrc)
# unless the file already has it as a whole line.
append_once() {
  local line="$1" file="${2:-$BASHRC}"
  touch "$file"
  if grep -qxF "$line" "$file"; then
    ok "already set: $line"
  else
    printf '%s\n' "$line" >>"$file"
    ok "added ($file): $line"
  fi
}

# in_dquotes <text>: the text escaped for a double-quoted shell string, so a
# line written to ~/.bashrc keeps a path that holds `"`, `$`, `` ` `` or `\`.
# shellcheck disable=SC2001 # one bracket class, where ${//} would take four
in_dquotes() { sed 's/[\\"$`]/\\&/g' <<<"$1"; }

# ensure_on_path <dir> <line>: put <dir> on PATH here, and <line> (which
# does it in a new shell) in ~/.bashrc.
ensure_on_path() {
  mkdir -p "$1"
  case ":$PATH:" in
    *":$1:"*) ;;
    *) export PATH="$1:$PATH" ;;
  esac
  append_once "$2"
}

ensure_local_bin() {
  # shellcheck disable=SC2016  # written literally to ~/.bashrc
  ensure_on_path "$LOCAL_BIN" 'export PATH="$HOME/.local/bin:$PATH"'
}

# link_alias <real> <alias>: link <alias> in ~/.local/bin to <real> when only
# <real> is installed.
link_alias() {
  local real="$1" alias="$2" link
  link="$LOCAL_BIN/$alias"
  # A link left behind after <real> was uninstalled would dangle forever:
  # nothing else removes it.
  if [[ -L "$link" && ! -e "$link" ]]; then
    rm -f "$link"
    warn "removed broken link: $link"
  fi
  if have "$real" && ! have "$alias"; then
    ln -sf "$(command -v "$real")" "$link"
    ok "linked: $alias -> $real"
  fi
}

# newest_python: the newest stable CPython minor version (x.y) uv can
# install, from `uv python list --only-downloads`; prereleases (3.15.0a1)
# and other builds (+freethreaded) do not match.
newest_python() {
  uv python list --only-downloads 2>/dev/null \
    | sed -nE 's/^cpython-([0-9]+\.[0-9]+)\.[0-9]+-[^ +]*-gnu .*/\1/p' \
    | sort -V | tail -n1
}
