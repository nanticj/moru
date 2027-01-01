# shellcheck shell=bash
# The end of a temporary directory of hours of builds (sourced by mutants.sh and
# release-check.sh from an EXIT trap).
#   delete_scratch <name> <directory>   deletes it, trying again for a few
#       seconds while a process that outlived a stopped run still writes there;
#       says so, for <name>, when it stays
delete_scratch() {
  local try
  for try in 1 2 3 4 5; do
    rm -rf -- "$2" 2>/dev/null
    [[ -e "$2" ]] || return 0
    ((try == 5)) || sleep 1
  done
  echo "$1: could not delete $2; delete it by hand" >&2
  return 1
}
