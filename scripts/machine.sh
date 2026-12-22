#!/usr/bin/env bash
# Machine setup for moru development on Debian, tested on Debian 13 (trixie)
# (.moru/rules/dependencies.md#development-tools):
#   scripts/machine.sh                 every step (apt, claude, rust, python), then status
#   scripts/machine.sh rust python     only the steps named, in that order
#   scripts/machine.sh status          what is installed, and its version
# Every step installs what is missing and updates what is there, so running
# it again brings the machine to the latest stable versions; a step that
# fails for an expected reason says why in a warning. Only the apt step uses
# sudo; the others install into the home directory. A new step is
# scripts/machine/<name>.sh, added to `all_steps` here and to `cmds` in
# machine/status.sh; an apt package is a line in machine/packages.txt.
# The vendors' installers (rustup, uv, Claude Code) run from HTTPS without a
# hash, since they change with every release. Their download is bounded
# (`CURL`, machine/lib.sh); the waits of apt-get, rustup, uv, `claude update`
# and what the installers start use those tools' own timeouts, under the
# session's own bound on each command (.moru/rules/dependencies.md#machine-resources).
set -euo pipefail
unset CDPATH
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=machine/lib.sh
. "$here/machine/lib.sh"

all_steps=(apt claude rust python)

usage() { # <exit code>: on stderr when it is an error
  echo "usage: $0 [${all_steps[*]}|all|status] ..." >&"$((${1} ? 2 : 1))"
  exit "$1"
}

case "${1:-}" in -h | --help) usage 0 ;; esac

# `all` stands alone: with more arguments it is checked like any step name,
# so a typo after it is refused instead of starting the full install.
if [[ $# -eq 0 || ($# -eq 1 && "$1" == all) ]]; then
  steps=("${all_steps[@]}" status)
else
  steps=("$@")
fi

# Step names become script paths: anything unknown (lib, ../x) is refused
# before any step runs, so a typo never leaves a half-done install.
for step in "${steps[@]}"; do
  known=""
  for name in "${all_steps[@]}" status; do [[ "$step" == "$name" ]] && known=1; done
  [[ -n "$known" ]] || {
    warn "unknown step: $step"
    usage 2
  }
done

for step in "${steps[@]}"; do
  log "──── [$step] ────"
  bash "$here/machine/$step.sh"
done

[[ "${steps[*]}" == status ]] && exit 0
echo
ok "done: ${steps[*]}"
echo "   Open a new shell or run 'source ~/.bashrc' to apply PATH changes."
