# shellcheck shell=bash
# Run several commands, each also after another failed, then one result line
# each: sourced by verify-release.sh (the release gates) and fuzz.sh (every
# fuzz target), so one run shows all that is left to fix.
#   each_run <name> <command>...   run the command; record `<name>: ok` or
#                                  `<name>: FAILED (exit <code>)`
#   each_end <label>               print `<label>: <result>` per line and exit
#                                  1 when any failed, else 0
# A caller adds a line of its own to `each_results` (a gate skipped).
each_results=()
each_status=0
# The interrupted command can exit as if it had only failed, and the loop
# would go on to the next one.
trap 'echo "interrupted" >&2; exit 130' INT TERM HUP

each_run() {
  local name="$1" rc=0
  shift
  "$@" || rc=$?
  if ((rc == 0)); then
    each_results+=("$name: ok")
  else
    each_results+=("$name: FAILED (exit $rc)")
    each_status=1
  fi
}

each_end() {
  printf '%s\n' "${each_results[@]/#/$1: }"
  exit "$each_status"
}
