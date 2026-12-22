#!/usr/bin/env bash
# Regression tests of how moru's Python scripts run (their first line,
# .moru/rules/dependencies.md#development-tools): on the installed Python
# their requires-python names, with no environment kept in uv's cache and
# none of a project's environment loaded.
# shellcheck source=lib.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

scripts=("$moru/scripts/sync.py")
for f in "$moru"/.moru/scripts/*.py; do
  [[ "$(head -c 2 "$f")" == "#!" ]] && scripts+=("$f")
done

# The first line names the Python that uv runs, the inline metadata the one
# setup.sh asks for: the two say the same. uv does not read the metadata, so
# a dependency listed there would never be installed.
for f in "${scripts[@]}"; do
  want="$(sed -nE 's/^# requires-python = "(.*)"$/\1/p' "$f")"
  name="$(basename "$f") runs the Python its requires-python names"
  if [[ -n "$want" && "$(head -1 "$f")" == *" --python $want python -S -E" ]]; then pass "$name"; else fail "$name" "$(head -1 "$f"); requires-python '$want'"; fi
  name="$(basename "$f") lists no dependencies"
  if grep -qx '# dependencies = \[\]' "$f"; then pass "$name"; else fail "$name"; fi
done

# A uv project whose environment runs code at start-up (a .pth file): the
# scripts run from inside it, and with VIRTUAL_ENV naming it, never load it.
# uv itself starts the environment's Python, with its site, to learn about
# it (`-c`, no script file) whenever its cached answer is stale, so the
# probe records only a process that runs a script file: a moru script.
proj="$tmp/proj"
mkdir -p "$proj"
printf '[project]\nname = "proj"\nversion = "0.1.0"\nrequires-python = ">=3.8"\n' >"$proj/pyproject.toml"
# On the Python the scripts ask for: an environment on another is skipped.
want="$(sed -nE 's/^# requires-python = "(.*)"$/\1/p' "$moru/.moru/scripts/moru_conf.py")"
expect "a project environment for the test" 0 env -C "$proj" uv venv --quiet --offline --no-python-downloads --no-config --python "$want"
uvc="$tmp/uv-cache"
site="$(compgen -G "$proj/.venv/lib/python*/site-packages")"
printf 'import pathlib, sys; any(a.endswith(".py") for a in sys.orig_argv[1:]) and pathlib.Path("%s").touch()\n' \
  "$tmp/loaded" >"$site/probe.pth"
# sync.py and moru_conf.py without arguments print their usage and fail
# after uv has started them; the checks fail outside a repository.
expect "sync.py runs inside a project" 2 env -C "$proj" UV_CACHE_DIR="$uvc" "$moru/scripts/sync.py"
expect "moru_conf.py runs with VIRTUAL_ENV set" 2 env -C "$tmp" UV_CACHE_DIR="$uvc" VIRTUAL_ENV="$proj/.venv" "$moru/.moru/scripts/moru_conf.py"
for f in "${scripts[@]}"; do
  (cd "$proj" && UV_CACHE_DIR="$uvc" "$f" >/dev/null 2>&1) || :
done
if [[ -e "$tmp/loaded" ]]; then fail "the scripts do not load a project's environment"; else pass "the scripts do not load a project's environment"; fi
# uv run --script would keep an environment per path, and every clone is a
# new path.
expect "the scripts keep no environment in uv's cache" 0 \
  bash -c "! compgen -G '$uvc/environments-*/*' >/dev/null"

finish
