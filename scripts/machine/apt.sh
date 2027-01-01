#!/usr/bin/env bash
# Install or upgrade the apt packages in packages.txt (only those; no
# system-wide upgrade).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$here/lib.sh"

have apt-get || die "apt-get not found: only Debian-based systems are supported."

mapfile -t pkgs < <(sed -e 's/#.*//' -e 's/[[:space:]]//g' "$here/packages.txt" | grep -v '^$')
((${#pkgs[@]})) || die "packages.txt is empty."

log "installing apt packages: ${pkgs[*]}"
as_root apt-get update
as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${pkgs[@]}"

# Debian renames fd to avoid a clash with another package.
ensure_local_bin
link_alias fdfind fd

ok "apt step done"
