# shellcheck shell=bash
# The user's git configuration in moru's hooks (sourced, not run).
#   git_shield        from here on, git reads only the user-level settings of
#       the supported setup (git-shield.sh) and no system configuration, as
#       in moru's recipes (moru-common.just)
git_shield() {
  local file
  file="$("$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/git-shield.sh")" || exit 2
  export GIT_CONFIG_GLOBAL="$file" GIT_CONFIG_NOSYSTEM=1
}
