# shellcheck shell=bash disable=SC2034  # the variables are read by the scripts that source this file
# The bash side of moru.conf: sourced by the moru scripts written in bash.
# moru_conf.py, next to this file, is the one parser; its header documents
# the settings and their format.
#   moru_conf <repository-root> [file]   sets conf_visibility, conf_kind,
#       conf_pin, conf_rust (yes when kind lists rust, else
#       empty), conf_python (the main Python project's
#       directory: `.` with kind = python, its `python = <dir>` with
#       kind = rust,python, empty without one), conf_skip
#       (associative array: check ->
#       reason), conf_guard_nice, conf_guard_oom_score_adj,
#       conf_guard_require_memory_cap, conf_guard_min_free_disk,
#       conf_identity_domains (empty: not set) and MORU_URL; a malformed
#       file stops the caller with exit 2
#   moru_conf_read <repository-root> [file]   the same, but returns 2 where
#       moru_conf stops the caller (setup.sh, which goes on to the hooks)
#   repo_name <root>                     the repository's name
#   skipped <check> <script-name>        prints the skip notice and returns
#       0 if moru.conf turns the check off
#   python_missing                       the Python moru's scripts require
#       (their requires-python, one uv installed), as uv finds it here,
#       offline; prints what to install, and fails when uv finds it or uv is
#       missing (a prerequisite the caller reports)
moru_conf_py="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/moru_conf.py"

moru_conf() { moru_conf_read "$@" || exit 2; }

moru_conf_read() {
  local out
  command -v uv >/dev/null || {
    echo "moru.conf: uv is needed to read it; install the machine prerequisites (.moru/rules/dependencies.md#development-tools)" >&2
    return 2
  }
  out="$("$moru_conf_py" shell "$1" ${2:+"$2"})" || return 2
  # Declared here as well, so shellcheck sees them assigned.
  MORU_URL="" conf_visibility="" conf_kind="" conf_pin="" conf_rust="" conf_python=""
  conf_identity_domains=""
  conf_guard_nice="" conf_guard_oom_score_adj="" conf_guard_require_memory_cap="" conf_guard_min_free_disk=""
  declare -gA conf_skip=()
  eval "$out"
  # A uv that runs nothing (a stub) prints nothing.
  [[ -n "$conf_kind" ]] || {
    echo "moru.conf: moru_conf.py printed no settings; check that 'uv run' works" >&2
    return 2
  }
}

repo_name() { "$moru_conf_py" name "$1"; }

python_missing() {
  local required
  required="$(sed -nE 's/^# requires-python = "(.*)"$/\1/p' "$moru_conf_py")"
  command -v uv >/dev/null || return 1
  uv python find --offline --no-python-downloads --no-config --managed-python "$required" >/dev/null 2>&1 && return 1
  # moru_conf.py writes requires-python as `>=<x.y>`, so only `>=` is dropped.
  echo "Python $required (uv python install ${required#>=})"
}

skipped() {
  [[ -n "${conf_skip[$1]:-}" ]] || return 1
  echo "$2: $1 skipped (moru.conf: ${conf_skip[$1]})"
}
