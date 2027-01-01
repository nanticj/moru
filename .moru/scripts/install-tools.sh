#!/usr/bin/env bash
# Install the pinned developer tools listed in .moru/scripts/tools.txt.
#
#   .moru/scripts/install-tools.sh            prebuilt binaries for this machine
#   .moru/scripts/install-tools.sh --source   also build the `src` tools
#   .moru/scripts/install-tools.sh --common   only the tools every repository
#                                             needs, whatever its kind: those
#                                             that are no cargo subcommand
#
# A cargo subcommand (`cargo-<tool>`) goes into $CARGO_HOME/bin, where cargo
# looks first for it, any other into ~/.local/bin. Binaries come from the
# official release URL in tools.txt and are installed only if their SHA-256
# matches the pin. Source builds run one at a time
# through .moru/scripts/guard.sh (memory cap, jobs, free-disk floor), each in a
# target directory of its own on disk (never tmpfs), deleted afterwards;
# concurrent runs never share or delete each other's. A tool already
# installed at the pinned version is kept as it is. A tool that fails
# does not stop the others; the failures are listed at the end.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=tool-version.sh
source "$here/tool-version.sh"
tools="$here/tools.txt"
cargo_home="${CARGO_HOME:-$HOME/.cargo}"
work="$HOME/.cache/moru-tools"

with_source=0 common=0
case "$#:${1:-}" in
  0:) ;;
  1:--source) with_source=1 ;;
  1:--common) common=1 ;;
  *)
    echo "usage: $0 [--source | --common]" >&2
    exit 2
    ;;
esac

case "$(uname -m)" in
  aarch64 | arm64) arch=aarch64 ;;
  x86_64 | amd64) arch=x86_64 ;;
  *)
    echo "install-tools: unsupported architecture $(uname -m)" >&2
    exit 1
    ;;
esac
[[ "$(uname -s)" == Linux ]] || {
  echo "install-tools: Linux only (pins are linux-musl builds)" >&2
  exit 1
}

mkdir -p "$work"
# This run's downloads and builds, and a binary not yet renamed into place,
# removed however the script ends (bash runs the EXIT trap on a fatal signal
# too).
run_dir="$(mktemp -d "$work/run.XXXXXX")"
staged=""
trap 'rm -rf "$run_dir"; [[ -z "$staged" ]] || rm -f "$staged"' EXIT

# bin_dir <name>: where the tool goes.
bin_dir() {
  case "$1" in
    cargo-*) echo "$cargo_home/bin" ;;
    *) echo "$HOME/.local/bin" ;;
  esac
}

# installed_version_ok <name> <version>: the copy in its bin_dir, where this
# script installs, reports the version, a cargo subcommand run as cargo runs
# it (`cargo-<tool> <tool> --version`). Not the first on PATH: an older copy
# there would be reinstalled on every run.
installed_version_ok() {
  local out
  local -a run=("$(bin_dir "$1")/$1")
  [[ "$1" != cargo-* ]] || run+=("${1#cargo-}")
  # From /, so a toolchain pinned by the current directory does not apply.
  out="$(cd / && "${run[@]}" --version 2>/dev/null)" || true
  [[ "$(reported_version "$out")" == "$2" ]]
}

# Called in an `||` list, where `set -e` does not apply: every step checks.
install_bin() { # name version url sha256 provenance
  local name="$1" version="$2" url="$3" sha="$4" prov="$5" dir file found bin
  bin="$(bin_dir "$name")"
  if installed_version_ok "$name" "$version"; then
    echo "install-tools: $name $version already installed"
    return
  fi
  dir="$(mktemp -d "$run_dir/XXXXXX")" || return 1
  file="$dir/$(basename "$url")"
  curl --proto '=https' --tlsv1.2 -fsSL --retry 2 --max-time 300 -o "$file" "$url" \
    || {
      echo "install-tools: download of $name $version failed" >&2
      return 1
    }
  if [[ "$(sha256sum "$file" | awk '{print $1}')" != "$sha" ]]; then
    echo "install-tools: SHA-256 mismatch for $name $version — refusing to install" >&2
    return 1
  fi
  found="$file"
  if [[ "$url" == *.tar.gz ]]; then
    tar -xzf "$file" -C "$dir" || {
      echo "install-tools: cannot unpack $name $version" >&2
      return 1
    }
    found="$(find "$dir" -type f -name "$name" -perm -u+x -print -quit)"
    [[ -n "$found" ]] || {
      echo "install-tools: $name not found in archive" >&2
      return 1
    }
  fi
  # Renamed into place: an interrupted install never leaves a partial binary.
  staged="$bin/.$name.tmp.$$"
  if ! { mkdir -p "$bin" && install -m 0755 "$found" "$staged" && mv -f "$staged" "$bin/$name"; }; then
    rm -f "$staged"
    staged=""
    echo "install-tools: cannot install $name into $bin" >&2
    return 1
  fi
  staged=""
  echo "install-tools: $name $version installed ($prov)"
}

install_src() { # name version
  local name="$1" version="$2" target rc=0
  if installed_version_ok "$name" "$version"; then
    echo "install-tools: $name $version already installed"
    return
  fi
  target="$(mktemp -d "$run_dir/build-$name.XXXXXX")" || return 1
  echo "install-tools: building $name $version from source"
  CARGO_TARGET_DIR="$target" TMPDIR="$run_dir" \
    "$here/guard.sh" cargo install --locked --root "$cargo_home" --version "$version" "$name" || rc=$?
  rm -rf "$target"
  return "$rc"
}

failed=()
# tools.txt on fd 3: the commands in the loop keep the caller's stdin.
while read -r name version tarch url sha prov <&3 || [[ -n "${name:-}" ]]; do
  [[ -z "$name" || "$name" == "#"* ]] && continue
  ((common)) && [[ "$name" == cargo-* ]] && continue
  if [[ "$tarch" == src ]]; then
    if ((with_source)); then
      install_src "$name" "$version" || failed+=("$name")
    elif ! installed_version_ok "$name" "$version"; then
      echo "install-tools: $name $version needs a source build (just setup-source)"
    fi
  elif [[ "$tarch" == "$arch" ]]; then
    install_bin "$name" "$version" "$url" "$sha" "$prov" || failed+=("$name")
  fi
done 3<"$tools"
if ((${#failed[@]})); then
  echo "install-tools: not installed: ${failed[*]}" >&2
  exit 1
fi
