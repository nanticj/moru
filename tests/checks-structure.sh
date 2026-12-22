#!/usr/bin/env bash
# Regression tests of check-structure and check-size, and of the justfile
# recipes verify-local, live and mutants, on a member generated from this
# working tree by new-member.sh.
# shellcheck source=shared/member.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/member.sh"

# One negative case per structure rule, each giving the one finding its
# name states: <name>|<files>|<expected finding>|<sed script, run on each
# file>.
n=0
while IFS='|' read -r name files want script; do
  n=$((n + 1))
  fresh "structure-$n"
  read -ra paths <<<"$files"
  for f in "${paths[@]}"; do sed -i "$script" "$m/$f"; done
  expect "$name" 1 run .moru/scripts/check-structure.py
  [[ "$out" == *"$want"* && "$(grep -c '^check-structure: ' <<<"$out")" == 1 ]] \
    || fail "  … with exactly the finding '$want'" "$out"
done <<'CASES'
a README with another title is refused|README.md|README.md: first line must be '# moru-test'|1s/.*/# other/
a status label outside the list is refused|README.md llms.txt|README.md: status label 'experimental' is not one of|s/Status: pre-alpha/Status: experimental/
a status label in another case is refused as such|README.md llms.txt|README.md: status label 'Pre-alpha' is not one of|s/Status: pre-alpha/Status: Pre-alpha/
an llms.txt status label other than the README's is refused|llms.txt|llms.txt: status label 'alpha' differs from README.md ('pre-alpha')|s/^Status: pre-alpha/Status: alpha/
a README section of its own is refused|README.md|top-level sections outside the moru regions must be exactly '## Principles', '## Scope' (found: ## Principles|s/^<!-- >>> moru:development/## Extra\n\n&/
a README with its parts out of order is refused|README.md|README.md: ## Principles is out of order|/^<!-- >>> moru:about/,/^<!-- <<< moru:about/d; s/^## Scope$/<!-- >>> moru:about -->\n<!-- <<< moru:about -->\n\n&/
backlog headings out of order are refused|docs/plans/backlog.md|docs/plans/backlog.md: its top-level sections must be exactly|s/^## 2 — Next$/## 3 — Later0/; s/^## 3 — Later$/## 2 — Next/; s/^## 3 — Later0$/## 3 — Later/
a backlog heading renamed is refused|docs/plans/backlog.md|docs/plans/backlog.md: its top-level sections must be exactly|s/^## 2 — Next$/## Next/
a backlog heading in a multi-line HTML comment is refused|docs/plans/backlog.md|docs/plans/backlog.md: its top-level sections must be exactly|s/^## 2 — Next$/<!--\n&\n-->/
a docs index without its delimiter row is refused|docs/README.md|docs/README.md: needs its table|/^|---|---|$/d
a docs index in an HTML comment is refused|docs/README.md|docs/README.md: needs its table|s/^| Path | Purpose |$/<!--\n&/; s/^|---|---|$/&\n-->/
a CLAUDE.md section of its own is refused|CLAUDE.md|the only top-level section outside the moru regions is '## Map'|s/^## Map$/## Map\n\n## Notes\n\nx/
a CLAUDE.md description that differs is refused|CLAUDE.md|CLAUDE.md: description differs from README.md|3s/^A /One /
a lib.rs description that differs is refused|crates/moru-test/src/lib.rs|crates/moru-test/src/lib.rs: description differs from README.md|0,/^\/\/! A /s//\/\/! One /
an llms.txt with another title is refused|llms.txt|llms.txt: first line must be '# moru-test'|1s/.*/# other/
an llms.txt description that differs is refused|llms.txt|llms.txt: description differs from README.md|s/^> A /> One /
a CLAUDE.md with another title is refused|CLAUDE.md|CLAUDE.md: first line must be '# moru-test'|1s/.*/# other/
a crate manifest description that differs is refused|crates/moru-test/Cargo.toml|crates/moru-test/Cargo.toml: description differs from README.md|s/^description = "A /description = "One /
a description without its final period is refused|README.md CLAUDE.md llms.txt crates/moru-test/Cargo.toml crates/moru-test/src/lib.rs|README.md: the description must be one sentence ending in '.'|s/must wrap\.\("\?\)$/must wrap\1/
a Scope without its list is refused|README.md|## Scope: no list|/^- Nothing yet/d
a Scope that is a plain paragraph is refused|README.md|## Scope: unexpected 'Nothing yet|s/^- Nothing yet/Nothing yet/
a Scope list under a label is refused|README.md|## Scope: unexpected 'Available:'|s/^## Scope$/&\n\nAvailable:/
a Scope with a Planned list is refused|README.md|## Scope: unexpected 'Planned:'|s/^<!-- >>> moru:development/Planned:\n\n- one\n\n&/
a Scope of an Out of scope paragraph alone is refused|README.md|## Scope: unexpected 'Out of scope: x.'|s/^- Nothing yet.*$/Out of scope: x./
a Scope paragraph after Out of scope is refused|README.md|## Scope: unexpected 'More.'|s/^<!-- >>> moru:development/Out of scope: x.\n\nMore.\n\n&/
a Scope with two Out of scope paragraphs is refused|README.md|## Scope: unexpected 'Out of scope: y.'|s/^<!-- >>> moru:development/Out of scope: x.\n\nOut of scope: y.\n\n&/
a Scope item continued with a tab is refused|README.md|## Scope: unexpected 'continued' (continue a list item on lines indented with spaces)|s/^- Nothing yet.*$/- one,\n\tcontinued/
a README paragraph before the status line is refused|README.md|README.md:6: unexpected 'Extra.'; before '## Principles'|0,/^> \*\*Status/s//Extra.\n\n&/
a README paragraph before the about region is refused|README.md|README.md:9: unexpected 'Extra.'; before '## Principles'|s/^<!-- >>> moru:about/Extra.\n\n&/
a README paragraph before the first section is refused|README.md|README.md:17: unexpected 'Extra.'; before '## Principles'|s/^## Principles$/Extra.\n\n&/
a README paragraph between the closing regions is refused|README.md|unexpected 'Extra.'; from the moru:development region on|s/^<!-- >>> moru:license/Extra.\n\n&/
a CLAUDE.md paragraph before the map is refused|CLAUDE.md|CLAUDE.md:6: unexpected 'Extra.'; before '## Map'|s/^## Map$/Extra.\n\n&/
a CLAUDE.md paragraph between the closing regions is refused|CLAUDE.md|unexpected 'Extra.'; from the moru:claude-rules region on|s/^<!-- >>> moru:claude-assistant/Extra.\n\n&/
an llms.txt paragraph before Start here is refused|llms.txt|llms.txt:10: unexpected 'Extra.'; before '## Start here'|s/^## Start here$/Extra.\n\n&/
an llms.txt paragraph between the closing regions is refused|llms.txt|unexpected 'Extra.'; from the moru:llms-rules region on|s/^<!-- >>> moru:llms-optional/Extra.\n\n&/
CASES
fresh statusalone
sed -i 's/^\(> \*\*Status: pre-alpha\.\*\*\).*$/\1/; /^> \*\*Status/{n;d}' "$m/README.md"
expect "check-structure: a status line without its sentence is refused" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"README.md: missing status line"* ]] || fail "  … says so" "$out"
fresh llmsorder
sed -i 's/^## Start here$/## Started/; s/^<!-- <<< moru:llms-rules -->$/&\n\n## Start here\n\n- x/' "$m/llms.txt"
expect "check-structure: an llms.txt with its parts out of order is refused" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"llms.txt: moru:llms-rules region is out of order"* ]] || fail "  … says so" "$out"
# The backlog has exactly its four sections (.moru/rules/style.md#document-set).
fresh backlogextra
printf '\n## Done\n\n- x\n' >>"$m/docs/plans/backlog.md"
expect "check-structure: a backlog section of its own is refused" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"(found: ## 1 — Now|## 2 — Next|## 3 — Later|## 4 — Icebox|## Done;"* ]] || fail "  … naming the sections found" "$out"
fresh stray
sed -i 's/^## Principles$/Extra.\n\n&/' "$m/README.md"
expect "check-structure: a stray paragraph is named" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"README.md:"*": unexpected 'Extra.'; before '## Principles' come only"* ]] || fail "  … with its line" "$out"
# A heading or region marker in fenced code is not one: the order, Scope
# and the spans read past it.
fresh fencedmarks
sed -i 's/^## Principles$/&\n\n~~~text\n## Scope\nNotes:\n<!-- >>> moru:development -->\n~~~/' "$m/README.md"
expect "check-structure: a heading and a marker in fenced code" 0 run .moru/scripts/check-structure.py
# A heading inside a multi-line HTML comment is not one, while each region
# marker, a one-line comment that starts an HTML block, is read.
fresh htmlmarks
sed -i 's/^## Principles$/&\n\n<!--\n## Scope\n-->/' "$m/README.md"
expect "check-structure: a heading in a multi-line HTML comment, and the region markers" 0 run .moru/scripts/check-structure.py
fresh htmllater
sed -i 's/^## Scope$/<!--\n<!-- >>> moru:development -->\n\n&/' "$m/README.md"
expect "check-structure: a region marker on a later line of an HTML comment is not one" 0 run .moru/scripts/check-structure.py
# A script that takes no arguments refuses them (moru_conf.no_arguments),
# so an option meant for another is not read as a pass.
# no_args <name> <script>
no_args() {
  expect "$1" 2 run ".moru/scripts/$2" --release
  [[ "$out" == *"usage: $2 (no arguments; got --release)"* ]] || fail "  … says so" "$out"
}
no_args "check-structure: takes no arguments" check-structure.py
no_args "check-moru: takes no arguments" check-moru.py
no_args "check-deps: takes no arguments" check-deps.py
# A commit holds a tracked document whatever the ignore rules say, and an
# untracked one unless a rule git reads here ignores it: the repository's own
# .gitignore files, or the machine's own rules, which keep it out of `git add`
# here.
fresh ignored
git_ -C "$m" rm -q --cached docs/rules.md
echo /docs/rules.md >>"$m/.gitignore"
expect "check-structure: a required document git ignores" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"docs/rules.md: git ignores it (.gitignore:"*":/docs/rules.md)"* ]] || fail "  … names it and the rule" "$out"
git_ -C "$m" add -f docs/rules.md
git_ -C "$m" rm -q --cached Cargo.lock
echo /Cargo.lock >>"$m/.gitignore"
expect "check-structure: a Cargo.lock git ignores" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"Cargo.lock: git ignores it"* ]] || fail "  … names it" "$out"
git_ -C "$m" add -f Cargo.lock
expect "check-structure: a tracked required document the repository's own .gitignore matches passes" 0 run .moru/scripts/check-structure.py
fresh machineignore
# The user's default excludes file, which git reads with no setting.
mkdir -p "$tmp/xdg/git"
printf 'docs/references/\n' >"$tmp/xdg/git/ignore"
echo docs/rules.md >>"$m/.git/info/exclude"
XDG_CONFIG_HOME="$tmp/xdg" expect "check-structure: tracked documents the machine's own ignore rules match pass" 0 run .moru/scripts/check-structure.py
git_ -C "$m" rm -q --cached docs/rules.md docs/references/.gitkeep
XDG_CONFIG_HOME="$tmp/xdg" expect "check-structure: untracked documents only the machine's own ignore rules match fail" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"docs/rules.md: git ignores it (.git/info/exclude:"* && "$out" == *"missing docs/references/: it holds no file a commit keeps (git ignores docs/references/.gitkeep: $tmp/xdg/git/ignore:1:docs/references/)"* ]] \
  || fail "  … names each with its rule" "$out"
fresh setext
sed -i 's/^## Map$/&\n\nAnother title\n=============/' "$m/CLAUDE.md"
expect "check-structure: an underlined second title is counted" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"CLAUDE.md: needs exactly one '# ' heading, the title (found 2)"* ]] || fail "  … says so" "$out"
fresh sunread
# The root manifest names the repository, so the crate's is made unreadable.
chmod 000 "$m/crates/moru-test/Cargo.toml"
expect "check-structure: a crate manifest that cannot be read" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"crates/moru-test/Cargo.toml: cannot be read (Permission denied)"* ]] || fail "  … names the OS error" "$out"
chmod 644 "$m/crates/moru-test/Cargo.toml"
# A list item continued on an indented line, and an Out of scope paragraph
# pass.
fresh scope
sed -i 's/^- Nothing yet.*$/- one,\n  continued/; s/^<!-- >>> moru:development/Out of scope for now: two,\nthree.\n\n&/' "$m/README.md"
expect "check-structure: Scope with a list and Out of scope" 0 run .moru/scripts/check-structure.py
# A loose list (blank lines between items, a nested item after one), and an
# Out of scope paragraph with a list after a blank line.
sed -i 's/^  continued$/&\n\n- two\n\n  - nested/; s/^three\.$/three:\n\n- four/' "$m/README.md"
expect "check-structure: Scope with loose lists" 0 run .moru/scripts/check-structure.py
sed -i 's/^- one,$/Notes:/' "$m/README.md"
expect "check-structure: Scope with a plain paragraph" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"README.md: ## Scope: unexpected 'Notes:'"* ]] || fail "  … names the line" "$out"
sed -i 's/^Notes:$/- one,/; s/^Out of scope for now: two,$/More.\n\n&/' "$m/README.md"
expect "check-structure: Scope with a paragraph before Out of scope" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"unexpected 'More.'"* ]] || fail "  … names the paragraph" "$out"
sed -i '/^More\.$/,/^$/d; s/^  continued$/Planned:/' "$m/README.md"
expect "check-structure: Scope with a label right under the list" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"unexpected 'Planned:'"* ]] || fail "  … names the label" "$out"
# A `## ` line in fenced code is not a section.
fresh fenced
sed -i 's/^## Scope$/~~~text\n## not a heading\n~~~\n\n&/' "$m/README.md"
expect "check-structure: a heading-like line in fenced code" 0 run .moru/scripts/check-structure.py
# A fence closes only on the same character, at least as many (CommonMark):
# four backticks hold an odd number of three-backtick lines.
three='```' four='````'
sed -i "s/^## Scope\$/${four}md\n${three}\n# not a title\n## not a heading\n${four}\n\n&/" "$m/README.md"
expect "  … in a four-backtick fence holding a three-backtick line" 0 run .moru/scripts/check-structure.py
# A fence line shown indented inside a fence (Markdown shown in Markdown)
# does not close it, so a section after the fence is still read.
fresh fencedshown
three='```'
sed -i "s/^## Scope\$/${three}md\n- a\n  - b\n\n    ${three}sh\n    x\n    ${three}\n${three}\n\n## Roadmap\n\n&/" "$m/README.md"
expect "check-structure: a section after a fence holding an indented fence line" 1 run .moru/scripts/check-structure.py
[[ "$out" == *Roadmap* ]] || fail "  … names it" "$out"
# Nor does one open a fence, so a section after it is still read.
fresh indentedopen
sed -i "s/^## Scope\$/    ${three}sh\n\n## Roadmap\n\n&/" "$m/README.md"
expect "check-structure: a section after a fence line indented four spaces" 1 run .moru/scripts/check-structure.py
[[ "$out" == *Roadmap* ]] || fail "  … names it" "$out"
fresh missing
rm "$m/docs/design/terminology.md"
expect "check-structure: a missing required file" 1 run .moru/scripts/check-structure.py
expect "check-structure: run from a subdirectory, the whole repository is checked" 1 run env -C docs ../.moru/scripts/check-structure.py
[[ "$out" == "check-structure: missing docs/design/terminology.md" ]] || fail "  … named from the root, alone" "$out"

fresh sizereason
seq 1 501 >"$m/crates/moru-test/src/data.rs"
printf 'crates/moru-test/src/data.rs\n' >"$m/scripts/size-exceptions.txt"
expect "check-size: an exception without a reason" 1 run .moru/scripts/check-size.py
[[ "$out" == "check-size: scripts/size-exceptions.txt:1: 'crates/moru-test/src/data.rs' needs a '# reason' after it" ]] || fail "  … says so alone" "$out"
# A listed name holding a vertical tab is one path, not two lines.
fresh sizevt
seq 1 501 >"$m/crates/moru-test/src/a"$'\v'"b.rs"
printf 'crates/moru-test/src/a\vb.rs  # generated\n' >"$m/scripts/size-exceptions.txt"
expect "check-size: an exception whose name holds a vertical tab" 0 run .moru/scripts/check-size.py
# A stale exception fails: a file within the limit, or none counted here.
fresh sizestale
printf 'crates/moru-test/src/lib.rs  # generated\n' >"$m/scripts/size-exceptions.txt"
expect "check-size: an exception for a file within the limit fails" 1 run .moru/scripts/check-size.py
[[ "$out" == *"crates/moru-test/src/lib.rs is listed in scripts/size-exceptions.txt but has only"* ]] || fail "  … names it" "$out"
printf 'crates/moru-test/src/gone.rs  # generated\n' >"$m/scripts/size-exceptions.txt"
expect "check-size: an exception for no file here fails" 1 run .moru/scripts/check-size.py
[[ "$out" == *"lists 'crates/moru-test/src/gone.rs', which is not a .rs, .py or .sh file here"* ]] || fail "  … names it" "$out"
# The first entry for a file excuses it, so the same one again is stale; a
# directory excuses no file under it.
seq 1 501 >"$m/crates/moru-test/src/data.rs"
printf 'crates/moru-test/src/data.rs  # generated\n' >"$m/scripts/size-exceptions.txt"
expect "check-size: an exception for a file over the limit passes" 0 run .moru/scripts/check-size.py
printf 'crates/moru-test/src/data.rs  # again\n' >>"$m/scripts/size-exceptions.txt"
expect "check-size: a file listed twice fails" 1 run .moru/scripts/check-size.py
[[ "$(grep -c "lists 'crates/moru-test/src/data.rs', which an entry above it lists already" <<<"$out")" == 1 ]] || fail "  … names the later entry, once" "$out"
printf 'crates/moru-test/src/  # generated\ncrates/moru-test/src/data.rs  # generated\n' >"$m/scripts/size-exceptions.txt"
expect "check-size: a directory listed above a file in it fails" 1 run .moru/scripts/check-size.py
[[ "$out" == "check-size: scripts/size-exceptions.txt lists 'crates/moru-test/src/', which is not a .rs, .py or .sh file here; remove it" ]] || fail "  … names the directory alone" "$out"
fresh visibility
echo 'visibility = secret' >>"$m/moru.conf"
expect "moru.conf: an unknown visibility stops the check" 2 run .moru/scripts/check-structure.py

# The design documents' shapes (.moru/rules/style.md#document-set).
fresh designdocs
sed -i 's/^| Path | Purpose |$/| File | Purpose |/' "$m/docs/README.md"
sed -i 's/^| Korean | English (used in code and docs) | Context |$/| Korean | English | Context |/' "$m/docs/design/terminology.md"
printf '\n## Later notes\n' >>"$m/docs/design/architecture.md"
expect "check-structure: the design documents' shapes" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"docs/README.md: needs its table, headed '| Path | Purpose |'"* ]] || fail "  … the index table" "$out"
[[ "$out" == *"docs/design/terminology.md: needs its table, headed '| Korean | English (used in code and docs) | Context |'"* ]] || fail "  … the terminology table" "$out"
[[ "$out" == *"docs/design/architecture.md: must end with the section '## Open questions' (last: '## Later notes'"* ]] || fail "  … the last section" "$out"
# A shape is read as Markdown: a table header however it is aligned, a
# heading's text whatever its spacing and closing `#`s; a heading in a list
# item or block quote is no section.
fresh designaligned
sed -i 's/^| Path | Purpose |$/|  Path      |Purpose|/' "$m/docs/README.md"
sed -i 's/^| Korean | English (used in code and docs) | Context |$/| Korean | English (used in code and docs)  | Context | Provider terms |/; s/^|---|---|---|$/| :--- |---|---|---|/' "$m/docs/design/terminology.md"
sed -i 's/^## Open questions$/## Open questions ##/' "$m/docs/design/architecture.md"
sed -i 's/^## Principles$/ ##  Principles ##/; s/^3\. \*\*Minimal external dependencies\.\*\*.*$/&\n\n> ## Quoted\n\n- ## Listed/' "$m/README.md"
sed -i 's/^## Map$/## Map #/' "$m/CLAUDE.md"
expect "check-structure: aligned table headers, spaced headings and nested ones pass" 0 run .moru/scripts/check-structure.py
fresh designpipes
sed -i 's/^| Path | Purpose |$/Path | Purpose/; s/^|---|---|$/--- | ---/' "$m/docs/README.md"
expect "check-structure: a table header and delimiter row without their outer pipes pass" 0 run .moru/scripts/check-structure.py
fresh refs
echo 'docs/** moru-width=own' >>"$m/.gitattributes"
expect "check-structure: moru-width=own in a public repository" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"docs/rules.md: moru-width=own is for a private repository"* ]] || fail "  … names the file" "$out"
git_ -C "$m" checkout -q -- .gitattributes
rm -rf "$m/docs/references"
expect "check-structure: docs/references/ is required" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"missing docs/references/"* ]] || fail "  … names it" "$out"
# git keeps no empty directory, nor one whose files it ignores.
git_ -C "$m" rm -q --cached docs/references/.gitkeep
mkdir -p "$m/docs/references"
expect "check-structure: an empty docs/references/ fails" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"missing docs/references/: it holds no file a commit keeps"* ]] || fail "  … says so" "$out"
: >"$m/docs/references/.gitkeep"
echo '/docs/references/' >>"$m/.gitignore"
expect "check-structure: a docs/references/ git ignores fails" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"(git ignores docs/references/.gitkeep: .gitignore:"*":/docs/references/)"* ]] || fail "  … names the rule" "$out"

fresh size
{
  for i in $(seq 1 500); do echo "// line $i"; done
  printf '// last, no newline'
} >"$m/crates/moru-test/src/big.rs"
commit
expect "last line without newline counts" 1 run .moru/scripts/check-size.py
for v in GIT_LITERAL_PATHSPECS GIT_GLOB_PATHSPECS; do
  expect "  … with $v set" 1 run env "$v=1" .moru/scripts/check-size.py
done
fresh sizeuntracked
for i in $(seq 1 501); do echo "// line $i"; done >"$m/crates/moru-test/src/new.rs"
expect "check-size: an untracked file counts" 1 run .moru/scripts/check-size.py
expect "check-size: run from a subdirectory, the whole repository is counted" 1 run env -C docs ../.moru/scripts/check-size.py
[[ "$out" == *"crates/moru-test/src/new.rs has 501 lines"* ]] || fail "  … named from the root" "$out"
echo 'crates/moru-test/src/new.rs' >>"$m/.git/info/exclude"
expect "check-size: an ignored file does not" 0 run .moru/scripts/check-size.py
for f in tool.py tool.sh; do
  fresh "size-$f"
  mkdir -p "$m/tools"
  seq 501 | sed 's/^/# /' >"$m/tools/$f"
  expect "check-size: a long $f counts" 1 run .moru/scripts/check-size.py
  [[ "$out" == *"tools/$f has 501 lines, at most 500"* ]] || fail "  … names it" "$out"
done

fresh gitfail
expect "check-size: a failed listing stops the check" 2 run env PATH="$failgit:$PATH" FAIL_GIT=ls-files .moru/scripts/check-size.py
fresh gitfail2
expect "check-version: a failed tag listing stops the check" 2 run env PATH="$failgit:$PATH" FAIL_GIT=for-each-ref .moru/scripts/check-version.py

for attr in "" "[private]"; do
  fresh "local$attr"
  printf '\n%s\nverify-local:\n    @echo LOCAL-RAN\n' "$attr" >>"$m/justfile"
  expect "verify runs a verify-local recipe${attr:+ marked $attr}" 0 run just --no-deps verify
  [[ "$out" == *LOCAL-RAN* ]] || fail "verify: $attr verify-local ran" "$out"
done
# Last: after every check verify depends on, as just runs them.
expect "verify runs verify-local after every other check" 0 run just --dry-run verify
last="$(grep -v '^[[:space:]]*$' <<<"$out" | tail -n1)"
[[ "$last" == "just verify-local-if-any" && "$out" == *check-moru.py*"just verify-local-if-any"* ]] \
  || fail "  … its step comes last" "$out"
fresh live
expect "live without a live-local recipe fails" 1 run just --no-deps live
[[ "$out" == *"no live-local recipe; nothing was checked"* ]] || fail "  … says so" "$out"
printf '\nlive-local:\n    @echo LIVE-RAN\n    @exit 3\n' >>"$m/justfile"
expect "live runs live-local and fails with it" nonzero run just --no-deps live
[[ "$out" == *LIVE-RAN* ]] || fail "  … ran it" "$out"
# mutants runs with every feature on, as `just test` does: tests behind
# a feature would otherwise be compiled out while their code is mutated.
fresh mutants
mkdir -p "$tmp/argcargo"
# The stub writes the list of mutants found ($FOUND, one by default) and
# the missed list cargo-mutants would ($MISSED lines), and exits $RC, as
# cargo-mutants does: 3 when any mutant timed out, ahead of 2 for a missed
# one.
# It hands `cargo metadata`, which `check-lock.py --link` reads, to cargo.
# It answers `cargo mutants --version` with the version tools.txt pins,
# as the gate-tool check before the run asks.
mutants_version="$(awk '$1 == "cargo-mutants" { print $2; exit }' "$moru/.moru/scripts/tools.txt")"
# shellcheck disable=SC2016 # stub script: expanded when it runs
printf '#!/bin/sh\n[ "$1" = metadata ] && exec "%s" "$@"\n[ "$1 $2" = "mutants --version" ] && { echo "cargo-mutants %s"; exit 0; }\nif [ "$2" = --list ]; then [ -n "$LISTFAIL" ] && exit 1; if [ $# -eq 4 ]; then printf "%%s" "${ALL:-[0]}"; else printf "%%s" "${SCOPED:-[]}"; fi; exit 0; fi\necho "cargo $*"\n[ -n "$NOOUT" ] && exit "${RC:-0}"\nmkdir -p mutants.out\nprintf "%%s" "${FOUND:-[0]}" >mutants.out/mutants.json\nprintf "%%s" "$MISSED" >mutants.out/missed.txt\nexit "${RC:-0}"\n' "$(command -v cargo)" "$mutants_version" >"$tmp/argcargo/cargo"
chmod +x "$tmp/argcargo/cargo"
mutants() { run env MORU_GUARDED=1 PATH="$tmp/argcargo:$PATH" "$@" just mutants --file x.rs; }
expect "mutants runs with all features" 0 mutants
[[ "$out" == *"cargo mutants --all-features --gitignore true --output . --file x.rs"* ]] \
  || fail "  … passes --all-features, leaves out what git ignores, and its output place" "$out"
# The caller's target directory would keep a mutant's build for the next test run.
# shellcheck disable=SC2016 # written into the stub as is
sed -i 's/^echo "cargo \$\*"$/&\necho "target <$CARGO_TARGET_DIR$CARGO_BUILD_TARGET_DIR>"/' "$tmp/argcargo/cargo"
expect "mutants: builds outside the caller's target directory" 0 mutants CARGO_TARGET_DIR="$tmp/shared" CARGO_BUILD_TARGET_DIR="$tmp/shared"
[[ "$out" == *"target <>"* ]] || fail "  … neither variable reaches cargo-mutants" "$out"
expect "mutants: timeouts only count as caught" 0 mutants RC=3
[[ "$out" == *"count as caught"* ]] || fail "  … and says so" "$out"
expect "mutants: a missed one behind timeouts fails" 2 mutants RC=3 MISSED='src/x.rs:1: replace f -> 0'
rm -rf "$m/mutants.out"
expect "mutants: timeouts without a missed list fail" 3 mutants RC=3 NOOUT=1
expect "mutants: a missed one alone fails" 2 mutants RC=2 MISSED='src/x.rs:1: replace f -> 0'
# cargo-mutants reads --file from the root and exits 0 when it matches
# nothing (cargo-mutants 27.1.0: "Found 0 mutants to test").
expect "mutants: a scoped run that finds no mutant fails" 1 mutants FOUND='[ ]'
[[ "$out" == *"no mutant found for the arguments (--file x.rs), though the repository has some: they filtered out every mutant (a --file glob is read from the repository's root"* ]] \
  || fail "  … and says where the glob is read from" "$out"
# The list is removed before each run: a run that writes none is not judged
# by an earlier run's.
mkdir -p "$m/mutants.out" && echo '[]' >"$m/mutants.out/mutants.json"
expect "mutants: an earlier run's empty list does not fail a run that writes none" 0 mutants NOOUT=1
[[ "$out" != *"No such file"* ]] || fail "  … nor print an error for the missing list" "$out"
# mutants_with <VAR=value>... <arguments>...: just mutants with these
# arguments in place of --file x.rs.
mutants_with() {
  local -a vars=()
  while (($#)) && [[ "$1" == [A-Z]*=* ]]; do vars+=("$1") && shift; done
  run env MORU_GUARDED=1 PATH="$tmp/argcargo:$PATH" "${vars[@]}" just mutants "$@"
}
expect "mutants: a filter in any spelling that finds no mutant fails" 1 mutants_with FOUND='[]' -vfx.rs
expect "mutants: a run without arguments that finds no mutant passes" 0 mutants_with FOUND='[]'
# Only arguments that filter out the repository's mutants fail: `--list`
# (the stub: $ALL unscoped, one by default; $SCOPED with arguments, none by
# default) tells. An empty shard, and a repository with no mutants yet,
# pass.
expect "mutants: an empty shard passes" 0 mutants_with FOUND='[]' --shard 3/3
expect "mutants: an empty shard of a run whose filter finds some passes" 0 mutants_with FOUND='[]' SCOPED='[0]' --file x.rs --shard=3/3
expect "mutants: a filter and a shard that find none fail" 1 mutants_with FOUND='[]' --file x.rs --shard 3/3
[[ "$out" == *"no mutant found for the arguments (--file x.rs --shard 3/3), though the repository has some: they filtered out every mutant"* ]] || fail "  … naming the arguments" "$out"
expect "mutants: an option on a repository with no mutants yet passes" 0 mutants_with FOUND='[]' ALL='[]' --timeout 60
expect "mutants: a failed listing fails" 1 mutants_with FOUND='[]' LISTFAIL=1 --file x.rs
[[ "$out" == *"'cargo mutants --list' failed"* ]] || fail "  … says so" "$out"
# skip = mutants leaves the release gate out, not a run asked for
# (verify-release: tests/checks-recipes.sh).
cp "$m/moru.conf" "$tmp/moru.conf.kept"
printf 'visibility = private\nskip = mutants  # shares its machine\n' >>"$m/moru.conf"
expect "mutants: skip = mutants still runs a run asked for" 0 mutants_with --file x.rs
[[ "$out" == *"cargo mutants"* ]] || fail "  … runs cargo-mutants" "$out"
cp "$tmp/moru.conf.kept" "$m/moru.conf"

# Many mutants run in parts, each a run of its own. The stub lists $COUNT
# mutants, catches one mutant per part and misses one in the part $MISS
# names; it leaves no list for the part $STOP names, and changes a file in
# the part $EDIT names.
mkdir -p "$tmp/partcargo"
# shellcheck disable=SC2016 # stub script: expanded when it runs
{
  echo '#!/usr/bin/env bash'
  printf '[[ "$1" == metadata ]] && exec %q "$@"\n' "$(command -v cargo)"
  printf '[[ "$1 $2" == "mutants --version" ]] && { echo "cargo-mutants %s"; exit 0; }\n' "$mutants_version"
  echo '[[ "$2" == --list ]] && { seq "$COUNT"; exit 0; }'
  echo 'while (($#)) && [[ "$1" != --shard ]]; do shift; done; echo "SHARD ${2:-none}"'
  echo '[[ -n "${2:-}" && "${STOP:-}" == "$2" ]] && exit 2'
  echo '[[ -n "${2:-}" && "${HANG:-}" == "$2" ]] && { trap "MISS=$2" INT; : >"$STARTED"; sleep 30 & wait; }'
  echo 'if [[ -n "${LEAVE:-}" ]]; then sleep 10 >/dev/null 2>&1 & fi'
  echo '[[ -n "${2:-}" && "${EDIT:-}" == "$2" ]] && echo edited >>"${EDITED:-docs/rules.md}"'
  echo 'rm -rf mutants.out; mkdir mutants.out; echo "[0]" >mutants.out/mutants.json'
  echo 'echo "caught ${2:-}" >mutants.out/caught.txt; : >mutants.out/missed.txt'
  echo '[[ -z "${2:-}" || "${MISS:-}" != "$2" ]] || { echo "missed $2" >mutants.out/missed.txt; exit 2; }'
} >"$tmp/partcargo/cargo"
chmod +x "$tmp/partcargo/cargo"
parts() {
  local -a vars=()
  while (($#)) && [[ "$1" == [A-Z]*=* ]]; do vars+=("$1") && shift; done
  run env MORU_GUARDED=1 PATH="$tmp/partcargo:$PATH" "${vars[@]}" just mutants "$@"
}
expect "mutants: 200 run as one" 0 parts COUNT=200
[[ "$out" == *"SHARD none"* ]] || fail "  … without a shard" "$out"
expect "mutants: more run in parts" 0 parts COUNT=401
[[ "$out" == *"SHARD 0/3"*"SHARD 1/3"*"SHARD 2/3"*"none of 401 mutants missed, in 3 parts"* ]] || fail "  … each of them" "$out"
expect "mutants: a missed one in an early part fails after the last" 2 parts COUNT=401 MISS=0/3
[[ "$out" == *"SHARD 2/3"* && "$(cat "$m/mutants.out/missed.txt")" == "missed 0/3" && "$(wc -l <"$m/mutants.out/caught.txt")" == 3 ]] \
  || fail "  … with the lists of every part joined" "$out"
expect "mutants: a part that does not finish stops the run" 2 parts COUNT=401 MISS=0/3 STOP=1/3
[[ "$out" == *"part 2 of 3 did not finish"*"just mutants --shard 1/3"*"1 missed in the parts before it"* && "$out" != *"SHARD 2/3"* ]] || fail "  … names it, and the missed ones before it" "$out"
[[ "$(cat "$m/mutants.out.parts/missed.txt")" == "missed 0/3" ]] || fail "  … whose list is kept"
expect "mutants: a tree changed between parts stops the run" 1 parts COUNT=401 EDIT=0/3
[[ "$out" == *"the working tree changed while part 1 of 3 ran"* ]] || fail "  … and says so" "$out"
# The interrupted part reports a missed mutant, as one that only failed
# would; script(1) gives the run a terminal.
# shellcheck disable=SC2016 # expanded by the inner bash
expect "mutants: Ctrl-C stops a run in parts" nonzero run env MORU_GUARDED=1 COUNT=401 HANG=0/3 STARTED="$tmp/started" PATH="$tmp/partcargo:$PATH" bash -c \
  '(for _ in $(seq 300); do [[ -e "$STARTED" ]] && break; sleep 0.1; done; printf "\003"; sleep 1) | timeout 45 script -qfec .moru/scripts/mutants-parts.sh /dev/null'
[[ "$out" == *"SHARD 0/3"*interrupted* && "$out" != *"SHARD 1/3"* ]] || fail "  … before the next part" "$out"
git_ -C "$m" checkout -q -- docs/rules.md
expect "mutants: a new untracked file between parts stops the run" 1 parts COUNT=401 EDIT=0/3 EDITED=new.txt
git -C "$m" cat-file -e "$(git -C "$m" hash-object new.txt)" 2>/dev/null && fail "  … which leaves no copy in .git"
rm "$m/new.txt"
# A run that holds the lock stands for one waiting in the queue.
for args in "" "--file x.rs"; do
  # shellcheck disable=SC2086 # $args is split on purpose
  expect "mutants: a second run in one tree is refused${args:+, also with arguments}" 1 \
    flock "$m/mutants.out.lock" env MORU_GUARDED=1 COUNT=401 PATH="$tmp/partcargo:$PATH" just --justfile "$m/justfile" mutants $args
  [[ "$out" == *"another mutation run of this directory has not ended"* && "$out" != *SHARD* ]] || fail "  … and says why" "$out"
done
expect "mutants: a run that leaves a process behind" 0 parts COUNT=401 LEAVE=1
expect "  … and one with arguments" 0 parts COUNT=401 LEAVE=1 --file x.rs
expect "  … hold no lock against the next run" 0 parts COUNT=200
expect "mutants: a shard given by hand is one run" 0 parts COUNT=401 --shard 1/3
[[ "$out" == *"SHARD 1/3"* && "$out" != *"part 1"* ]] || fail "  … of that shard" "$out"
expect "mutants: any argument makes one run" 0 parts COUNT=401 --iterate
[[ "$out" == *"SHARD none"* ]] || fail "  … without a shard" "$out"
ln -s docs "$m/untracked-link"
ln -s gone "$m/dangling"
expect "mutants: untracked links do not stop a run in parts" 0 parts COUNT=401
rm "$m/untracked-link" "$m/dangling"

finish
