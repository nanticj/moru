#!/usr/bin/env bash
# Install the pinned tools every repository needs, whatever its kind (just,
# shfmt, shellcheck: .moru/scripts/tools.txt), into ~/.local/bin. just is the
# one `just setup` cannot bring first.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$here/lib.sh"

have curl || die "curl is required: run the apt step first."

ensure_local_bin
"$here/../../.moru/scripts/install-tools.sh" --common
ok "tools ready: $(just --version)"
