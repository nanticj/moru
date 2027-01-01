#!/usr/bin/env bash
# The type check, the tests and the audit of a Python repository (`just types`,
# `just test`, `just audit` of .moru/scripts/moru-python.just) with the real ty
# and pytest, which uv fetches from PyPI, and osv.dev: release tier (.moru/rules/testing.md, *Two tiers*).
# shellcheck source=../lib.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib.sh"

src="$tmp/moru"
copy_moru "$src"
p="$tmp/calc"
"$src/scripts/new-member.sh" --private "$p" "A private calculator." >/dev/null
rm -rf "$p/crates" "$p/Cargo.toml" "$p/Cargo.lock" "$p/deny.toml" "$p/scripts/allowed-deps.txt"
sed -i "s|^import '.moru/scripts/moru.just'$|import '.moru/scripts/moru-python.just'|" "$p/justfile"
sed -i -e '/crates\//d' -e 's|\.moru/scripts/moru\.just|.moru/scripts/moru-python.just|' "$p/CLAUDE.md"
printf 'kind = python\n' >>"$p/moru.conf"
mkdir -p "$p/src/calc" "$p/tests"
printf '[project]\nname = "calc"\nversion = "0.1.0"\nrequires-python = ">=3.15"\ndependencies = []\n\n[build-system]\nrequires = ["uv_build"]\nbuild-backend = "uv_build"\n\n[dependency-groups]\ndev = ["pytest>=9"]\n' >"$p/pyproject.toml"
printf '"""Calc."""\n\n\ndef double(x: int) -> int:\n    """Twice x."""\n    return x * 2\n' >"$p/src/calc/__init__.py"
# pytest is found by ty only in the project's environment.
printf 'import pytest\n\nfrom calc import double\n\n\ndef test_double_two(monkeypatch: pytest.MonkeyPatch) -> None:\n    monkeypatch.undo()\n    assert double(2) == 4\n' >"$p/tests/test_calc.py"
(cd "$p" && uv lock -q --no-python-downloads)
"$src/scripts/sync.py" "$p" >/dev/null
git_ -C "$p" add -A
git_ -C "$p" commit -qm "chore: start"
in_p() { env -C "$p" MORU_GUARDED=1 "$@"; }

# What an earlier run's temporary files left is no test of the project.
mkdir -p "$p/target/tmp"
printf 'def test_old() -> None:\n    raise AssertionError\n' >"$p/target/tmp/test_old.py"
expect "python: just verify type-checks and tests the project" 0 in_p just verify
[[ "$out" == *"All checks passed"*"1 passed"* ]] || fail "  … with ty, then pytest" "$out"
expect "python: an argument goes to pytest" 5 in_p just test -k nothing
# jinja2 3.1.5: PYSEC-2026-1471, fixed in 3.1.6. That an audit passes is not
# tested: a vulnerability found later in any package would fail it.
cp "$p/pyproject.toml" "$tmp/pyproject.toml" && cp "$p/uv.lock" "$tmp/uv.lock"
sed -i 's/^dependencies = \[\]$/dependencies = ["jinja2==3.1.5"]/' "$p/pyproject.toml"
(cd "$p" && uv lock -q --no-python-downloads)
expect "python: a known vulnerability fails just audit" nonzero in_p just audit
[[ "$out" == *"PYSEC-2026-1471"* && "$out" != *experimental* ]] || fail "  … names it" "$out"
cp "$tmp/pyproject.toml" "$tmp/uv.lock" "$p/"
printf '\n\nhalf: int = double("2")\n' >>"$p/src/calc/__init__.py"
expect "python: a type error fails just types" nonzero in_p just types
[[ "$out" == *"invalid-argument-type"* ]] || fail "  … names it" "$out"
git_ -C "$p" checkout -q src
printf 'import time\n\n\ndef test_hang() -> None:\n    time.sleep(50)\n' >"$p/tests/test_hang.py"
printf '\n[tool.pytest.ini_options]\nfaulthandler_timeout = 2\n' >>"$p/pyproject.toml"
SECONDS=0
expect "python: a hanging test ends at the repository's own limit" nonzero in_p just test
if [[ "$out" != *"test_hang.py"* ]] || ((SECONDS >= 40)); then fail "  … and is named" "$SECONDS s: $out"; fi

finish
