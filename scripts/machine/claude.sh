#!/usr/bin/env bash
# Install or update Claude Code (official installer, ~/.local/bin).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$here/lib.sh"

have curl || die "curl is required: run the apt step first."

ensure_local_bin

if have claude; then
  log "Claude Code installed: updating"
  claude update || warn "claude update failed (expected if Claude Code was not installed by its own installer)"
else
  log "installing Claude Code"
  "${CURL[@]}" https://claude.ai/install.sh | bash
fi

ok "Claude Code ready: $(claude --version)"
