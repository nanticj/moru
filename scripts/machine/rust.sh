#!/usr/bin/env bash
# Install or update rustup and make the newest stable toolchain the default
# (.moru/rules/rust.md#toolchain), with rustfmt, clippy and rust-analyzer.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$here/lib.sh"

have curl || die "curl is required: run the apt step first."

if [[ -f "$CARGO_HOME_DIR/env" ]]; then
  # shellcheck source=/dev/null
  . "$CARGO_HOME_DIR/env"
fi

if have rustup; then
  log "rustup installed: updating"
  rustup self update || warn "rustup self update failed (expected if rustup came from a package manager)"
else
  log "installing rustup"
  "${CURL[@]}" https://sh.rustup.rs | sh -s -- -y --no-modify-path --profile default
  # shellcheck source=/dev/null
  . "$CARGO_HOME_DIR/env"
fi
rustup update stable
rustup default stable
rustup component add --toolchain stable rustfmt clippy rust-analyzer

# Only rustup's own installer writes this file; a packaged rustup is on PATH
# already, and sourcing a missing file would fail in every new shell.
# Without CARGO_HOME, the line as rustup writes it, so one already there
# counts.
if [[ -f "$CARGO_HOME_DIR/env" ]]; then
  line=". \"$(in_dquotes "$CARGO_HOME_DIR")/env\""
  # shellcheck disable=SC2016  # written literally to ~/.bashrc
  [[ -n "${CARGO_HOME:-}" ]] || line='. "$HOME/.cargo/env"'
  append_once "$line"
fi

ok "Rust ready: $(rustc --version), $(cargo --version)"
