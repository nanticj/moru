# shellcheck shell=bash
# The version a pinned tool reports (sourced by install-tools.sh and
# gate-tool.sh, so both judge a copy alike).
#   reported_version <output of --version>   prints the first word that is a
#       version: `cargo-deny 0.22.3`, `cargo-nextest 0.9.155 (<commit>)` and
#       more lines, shfmt's `v3.15.0`, shellcheck's second line
#       `version: 0.12.0`; nothing when there is none
reported_version() {
  local pattern=$'(^|[ \t\n])v?([0-9]+(\\.[0-9]+)+[^ \t\n]*)'
  [[ ! "$1" =~ $pattern ]] || printf '%s\n' "${BASH_REMATCH[2]}"
}
