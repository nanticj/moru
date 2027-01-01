#!/usr/bin/env bash
# shellcheck disable=SC2016 # backticks of Markdown code spans, not commands
# Regression tests of scripts/checks-table.py, which checks tests/checks.md
# (the table from each rule to its check and test), on a copy of this
# working tree. Runs in its own temporary directory.
# shellcheck source=lib.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

src="$tmp/moru"
copy_moru "$src"
table="$src/tests/checks.md"
cp "$table" "$tmp/checks.md"
cp "$src/.moru/rules/code.md" "$tmp/code.md"
scenarios="$src/tests/scenarios.md"
cp "$scenarios" "$tmp/scenarios.md"
cp "$src/tests/formats.sh" "$tmp/formats.sh"
reset() {
  cp "$tmp/checks.md" "$table" && cp "$tmp/code.md" "$src/.moru/rules/code.md" && cp "$tmp/scenarios.md" "$scenarios"
  cp "$tmp/formats.sh" "$src/tests/formats.sh"
}
run() { "$src/scripts/checks-table.py"; }

expect "checks-table: the table passes" 0 run
[[ "$out" == *"checks-table: ok ("*" rows, and the cases tests/scenarios.md cites)"* ]] || fail "  … and counts its rows" "$out"
# A Check path must be the repository's: ../checks.md is the saved copy.
sed -i '0,/`scripts\/check-description.py`, `just structure`/s//`..\/checks.md`, `just structure`/' "$table"
expect "checks-table: a Check path outside the repository" 1 run
[[ "$out" == *"no file ../checks.md in this repository"* ]] || fail "  … names it" "$out"
reset

sed -i 's|`.moru/rules/style.md#llmstxt` the title|`.moru/rules/style.md#llms-txt` the title|' "$table"
expect "checks-table: an anchor with no heading" 1 run
[[ "$out" == *"tests/checks.md:"*"no heading for the anchor .moru/rules/style.md#llms-txt"* ]] || fail "  … names it" "$out"
reset
# A heading inside fenced code is not one.
printf '\n```md\n## Fenced heading\n```\n' >>"$src/.moru/rules/code.md"
sed -i 's|`.moru/rules/code.md#code` a size exception|`.moru/rules/code.md#fenced-heading` a size exception|' "$table"
expect "checks-table: a heading in fenced code is no anchor" 1 run
[[ "$out" == *"no heading for the anchor .moru/rules/code.md#fenced-heading"* ]] || fail "  … names it" "$out"
reset

sed -i 's|"a README with another title is refused"|"a README with another titel is refused"|' "$table"
expect "checks-table: a case the test file does not hold" 1 run
[[ "$out" == *'no case "a README with another titel is refused" in tests/checks-structure.sh'* ]] || fail "  … names it" "$out"
reset
# A name that only starts a case's name is not that case.
sed -i 's|"a README with another title is refused"|"a README with another title"|' "$table"
expect "checks-table: the start of a case name" 1 run
reset

sed -i 's|`.moru/scripts/check-size.py`, `just size`|`.moru/scripts/check-sizes.py`, `just size`|' "$table"
expect "checks-table: a script that does not exist" 1 run
[[ "$out" == *"no file .moru/scripts/check-sizes.py"* ]] || fail "  … names it" "$out"
reset
sed -i 's|`just semver`|`just semvers`|' "$table"
expect "checks-table: a recipe that does not exist" 1 run
[[ "$out" == *"no recipe 'semvers'"* ]] || fail "  … names it" "$out"
reset

# A check the rules name, with no row.
printf '\nChecked by `.moru/scripts/check-new.sh`.\n' >>"$src/.moru/rules/code.md"
expect "checks-table: a check the rules name with no row" 1 run
[[ "$out" == *".moru/rules/ names .moru/scripts/check-new.sh, which no row of tests/checks.md cites"* ]] || fail "  … names it" "$out"
reset
sed -i '/`.moru\/scripts\/secret-modes.sh`, `just secret-modes`/d' "$table"
expect "checks-table: a row removed leaves its check unlisted" 1 run
[[ "$out" == *".moru/scripts/secret-modes.sh"* ]] || fail "  … names it" "$out"
reset

# tests/scenarios.md: a case cited in a table row, and one in a list item
# wrapped over two lines.
sed -i 's|"pre-commit: .git/info/attributes hides nothing"|"pre-commit: .git/info/attributes hides none"|' "$scenarios"
expect "checks-table: scenarios.md cites a case that does not exist" 1 run
[[ "$out" == *'tests/scenarios.md:'*'no case "pre-commit: .git/info/attributes hides none" in tests/private-commit.sh'* ]] || fail "  … names it" "$out"
reset
grep -qx '  "plain: a private backlog of its own shape passes".' "$scenarios" || fail "test setup: a wrapped citation in scenarios.md"
sed -i 's|^  "plain: a private backlog of its own shape passes"\.$|  "plain: a private backlog of any shape passes".|' "$scenarios"
expect "checks-table: scenarios.md cites a missing case over two lines" 1 run
[[ "$out" == *'no case "plain: a private backlog of any shape passes" in tests/plain.sh'* ]] || fail "  … names it" "$out"
reset
grep -qF '`claude-hooks.sh`: "post-edit: a file of another' "$scenarios" || fail "test setup: a citation of claude-hooks.sh in scenarios.md"
sed -i 's|`claude-hooks.sh`: "post-edit: a file of another|`claude-hook.sh`: "post-edit: a file of another|' "$scenarios"
expect "checks-table: scenarios.md cites a test file that does not exist" 1 run
[[ "$out" == *"no test file tests/claude-hook.sh"* ]] || fail "  … names it" "$out"
reset
grep -qF '`release/matrix.sh`: "plain: just verify"' "$scenarios" || fail "test setup: a release-tier citation in scenarios.md"
sed -i 's|`release/matrix.sh`: "plain: just verify"|`release/matrix.sh`: "plain: just verified"|' "$scenarios"
expect "checks-table: scenarios.md cites a missing case in tests/release/" 1 run
[[ "$out" == *'no case "plain: just verified" in tests/release/matrix.sh'* ]] || fail "  … names it" "$out"
reset

# A test file named without a case: the file must exist all the same.
grep -qF '`consumers.sh` |' "$scenarios" || fail "test setup: a bare test file in scenarios.md"
sed -i 's/`consumers.sh` |$/`consumer.sh` |/' "$scenarios"
expect "checks-table: scenarios.md names a test file that does not exist" 1 run
[[ "$out" == *"no test file tests/consumer.sh"* ]] || fail "  … names it" "$out"
reset
# A test-file span that names a script of the same name elsewhere is still
# a test file in the Tests column.
printf '
| Setup | Tests |
|---|---|
| Extra | `check-private.sh` |
' >>"$scenarios"
expect "checks-table: a Tests cell names a script, not a test file" 1 run
[[ "$out" == *"no test file tests/check-private.sh"* ]] || fail "  … names it" "$out"
reset
# A later table has its own columns: without a Tests header, a script span
# there is prose, resolved anywhere.
printf '
| Setup | Script |
|---|---|
| Extra | `check-private.sh` |
' >>"$scenarios"
expect "checks-table: a later table without a Tests column" 0 run
reset
# A Tests cell stays under tests/.
printf '
| Setup | Tests |
|---|---|
| Extra | `../.moru/scripts/guard.sh` |
' >>"$scenarios"
expect "checks-table: a Tests cell that leaves tests/" 1 run
reset
printf '
| Setup | Tests |
|---|---|
| Extra | `/etc/x.sh` |
' >>"$scenarios"
expect "checks-table: a Tests cell with an absolute path" 1 run
[[ "$out" == *"/etc/x.sh is not a plain path under tests/ (a Tests cell names a file under tests/)"* ]] || fail "  … names it, without a traceback" "$out"
reset
# A rule naming a hook by its .moru/scripts/hooks/ path asks for the hook's
# row, not one for the directory.
printf '\nThe `.moru/scripts/hooks/pre-push` hook.\n' >>"$src/.moru/rules/code.md"
expect "checks-table: a hook named by its .moru path" 0 run
reset

# A case removed from its test file does not survive in a comment or an
# echo of its name.
sed -i 's|^expect "a long prose line fails check" 1 formats$|# expect "a long prose line fails check" 1 formats|' "$src/tests/release/rumdl.sh"
expect "checks-table: a case left only in a comment" 1 run
[[ "$out" == *'no case "a long prose line fails check" in tests/release/rumdl.sh'* ]] || fail "  … names it" "$out"
reset
sed -i 's|^expect "a long prose line fails check" 1 formats$|echo "a long prose line fails check"|' "$src/tests/release/rumdl.sh"
expect "checks-table: a case left only in an echo" 1 run
reset

# A hook the rules name, with no row.
sed -i '/`.moru\/scripts\/hooks\/pre-merge-commit`/d' "$table"
expect "checks-table: a hook the rules name with no row" 1 run
[[ "$out" == *".moru/rules/ names the hook pre-merge-commit"* ]] || fail "  … names it" "$out"
reset

# A citation wrapped in a paragraph, or in a list continuation indented by
# four spaces, is checked, not skipped.
printf '
A paragraph citing `formats.sh`:
"no such case".
' >>"$scenarios"
expect "checks-table: a citation wrapped in a paragraph" 1 run
[[ "$out" == *'no case "no such case" in tests/formats.sh'* ]] || fail "  … names it" "$out"
reset
printf '
- An item
    `formats.sh`: "no such case".
' >>"$scenarios"
expect "checks-table: a citation in a four-space continuation" 1 run
[[ "$out" == *'no case "no such case" in tests/formats.sh'* ]] || fail "  … names it" "$out"
reset
printf '
A citation `formats.sh`: "no closing quote.
' >>"$scenarios"
expect "checks-table: a citation it cannot read" 1 run
[[ "$out" == *"a citation that is not"* ]] || fail "  … says so" "$out"
reset
# A malformed citation is a finding, not plain text whose case goes
# unchecked: curly quotes, no colon, a dash.
# malformed <name> <line>: the line added to scenarios.md is a finding.
malformed() {
  printf '\n%s\n' "$2" >>"$scenarios"
  expect "$1" 1 run
  [[ "$out" == *"a citation that is not"* ]] || fail "  … says so" "$out"
  reset
}
malformed "checks-table: a citation with curly quotes" 'A citation `formats.sh`: “no such case”.'
malformed "checks-table: a citation without a colon" 'A citation `formats.sh` "no such case".'
malformed "checks-table: a citation with a dash" 'A citation `formats.sh` — "no such case".'

# Malformed rows are findings, not crashes, and an indented row is a row.
sed -i 's|`just semver`|`just `|' "$table"
expect "checks-table: a recipe span without a recipe" 1 run
[[ "$out" == *"must be \`just <recipe>\`"* && "$out" != *Traceback* ]] || fail "  … says so" "$out"
reset
printf ' | `.moru/rules/code.md#nowhere` x | `just size` | none |\n' >>"$table"
expect "checks-table: a row with a leading space" 1 run
[[ "$out" == *"no heading for the anchor .moru/rules/code.md#nowhere"* ]] || fail "  … is checked" "$out"
reset
printf '| `.moru/rules/code.md#code` x | `just size` | none: |\n' >>"$table"
expect "checks-table: none without its reason" 1 run
reset

finish
