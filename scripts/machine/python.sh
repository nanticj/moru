#!/usr/bin/env bash
# Install or update uv and the newest stable Python
# (.moru/rules/python.md#toolchain). ruff, rumdl and ty are not installed:
# `just verify` runs them through uvx at the versions pinned in formats.sh
# (ty: in moru's justfile).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$here/lib.sh"

have curl || die "curl is required: run the apt step first."

ensure_local_bin
# Resolved as UV_BIN is, so a symlinked HOME does not count as another
# directory.
if [[ "$UV_BIN" != "$(realpath -m -- "$LOCAL_BIN")" ]]; then
  ensure_on_path "$UV_BIN" "export PATH=\"$(in_dquotes "$UV_BIN"):\$PATH\""
fi

if have uv; then
  log "uv installed: updating"
  uv self update || warn "uv self update failed (expected if uv was not installed by the standalone installer)"
else
  log "installing uv"
  "${CURL[@]}" https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh
fi

# A bare `uv python install` installs nothing once any Python is there, and
# `uv python upgrade` stays within a minor version, so the newest minor is
# named.
version="$(newest_python)" || true
[[ -n "$version" ]] || die "uv lists no stable CPython to install (uv python list --only-downloads)"
log "installing Python $version"
uv python install "$version"
uv python upgrade || warn "uv python upgrade failed (uv may be too old)"

ok "Python ready: $(uv --version), $(uv python find "$version")"
