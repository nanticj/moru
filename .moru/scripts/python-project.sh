#!/usr/bin/env bash
# The type check and the tests of a Python repository (kind = python), the uv
# project at the root, in its own environment as uv.lock pins it (just types,
# just test; .moru/rules/python.md#projects).
#
#   .moru/scripts/python-project.sh types
#   .moru/scripts/python-project.sh test [<pytest arguments>...]
#   .moru/scripts/python-project.sh audit
#   .moru/scripts/python-project.sh ty [<ty arguments>...]   ty at its pin,
#       outside any project (moru's own scripts)
#
# types: every Python file of the project but moru's copies in .moru/, with the
# repository's own [tool.ty] settings; a warning fails. Through guard.sh, since
# uv may build the project's environment first. uvx downloads ty on first
# use and runs it from its cache after, as it does ruff (formats.sh).
#
# test: pytest, a development dependency of the project, through guard.sh, and
# the project's own copy, so one on PATH cannot stand in for it. target/, where
# guard.sh keeps temporary files, holds no tests. A test that runs longer than
# TEST_TIMEOUT, or than `faulthandler_timeout` in the section pytest reads of
# the repository's settings (0 is no limit), ends the whole run with every thread's
# stack: pytest's own timeout, which needs no plugin and exists from 9.0 on.
# The tests after it do not run. Settings that turn pytest's faulthandler plugin
# off turn the limit off too. No test at all fails (pytest's exit 5).
#
# audit: `uv audit` of every package uv.lock pins, development ones included, a
# release gate (just audit). It needs the network, and sends each package's
# name and version to osv.dev; `skip = audit` in moru.conf leaves it out of
# verify-release. A known vulnerability fails it, and so does a service that
# cannot be reached. One accepted is named in the project's [tool.uv.audit]
# `ignore` or `ignore-until-fixed`. uv calls the command experimental, and its
# warning is turned off here (uv 0.14.0): a later uv that drops or renames it
# fails.
set -euo pipefail
here="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TY_VERSION=1.5.0
# Seconds one test may take, as in mutants.sh.
TEST_TIMEOUT=60
PYTEST_MAJOR=9
# The files pytest looks for its settings in, in its order, each with the section
# that makes it the one pytest reads, and no other (none: the file alone does).
PYTEST_SETTINGS='pytest.toml
.pytest.toml
pytest.ini
.pytest.ini
pyproject.toml ^\[tool\.pytest(\.ini_options)?\]
tox.ini ^\[pytest\]
setup.cfg ^\[tool:pytest\]'
# pytest_settings: the lines pytest reads of the file it takes, or nothing. Read
# by line: a line of a multi-line string that looks like a table header ends
# the section here, so the limit is set above such a string; a header that
# holds a quote or a comma does not end it.
pytest_settings() {
  local file section
  while read -r file section; do
    if [[ -f "$file" ]] && { [[ -z "$section" ]] || grep -qE "$section" "$file"; }; then
      awk -v section="$section" '
        /^[[:space:]]*\[[^],"]+\]+[[:space:]]*(#.*)?$/ { inside = section != "" && $0 ~ section }
        section == "" || inside' "$file"
      return
    fi
  done <<<"$PYTEST_SETTINGS"
}
mode="${1:-}"
shift || true
[[ "$mode" != types && "$mode" != audit ]] || (($# == 0)) || {
  echo "usage: $0 $mode" >&2
  exit 2
}
case "$mode" in
  types)
    exec "$here/guard.sh" uv run --quiet --locked -- uvx --quiet "ty@$TY_VERSION" check --error-on-warning --no-progress --output-format concise --exclude .moru/
    ;;
  audit) exec uv audit --locked --preview-features audit-command ;;
  ty) exec uvx --quiet "ty@$TY_VERSION" "$@" ;;
  test)
    version="$(awk '/^name = / { name = $3 } /^version = / && name == "\"pytest\"" { gsub(/"/, "", $3); print $3; exit }' uv.lock)"
    found="${version:+pytest $version}"
    if [[ ! "$version" =~ ^[0-9]+\. ]] || ((${version%%.*} < PYTEST_MAJOR)); then
      echo "test: uv.lock has ${found:-no pytest}; the tests need pytest $PYTEST_MAJOR or newer: uv add --dev 'pytest>=$PYTEST_MAJOR'" >&2
      exit 1
    fi
    limit=(-o faulthandler_exit_on_timeout=true)
    grep -qE '^[[:space:]]*faulthandler_timeout[[:space:]]*=' <<<"$(pytest_settings)" || limit+=(-o "faulthandler_timeout=$TEST_TIMEOUT")
    exec "$here/guard.sh" uv run --quiet --locked -- .venv/bin/pytest --ignore=target "${limit[@]}" "$@"
    ;;
  *)
    echo "usage: $0 types | test [<pytest arguments>...] | audit | ty [<ty arguments>...]" >&2
    exit 2
    ;;
esac
