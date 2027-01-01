#!/usr/bin/env bash
# Regression tests of check-structure and check-size, of what check-version
# and check-moru read the same way (a manifest with a byte-order mark, a
# failed git listing), and of the justfile recipes verify-local and live, on a
# member generated from this working tree by new-member.sh.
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
mkdir -p "$HOME/.config/git"
printf 'docs/references/\n' >"$HOME/.config/git/ignore"
echo docs/rules.md >>"$m/.git/info/exclude"
expect "check-structure: tracked documents the machine's own ignore rules match pass" 0 run .moru/scripts/check-structure.py
git_ -C "$m" rm -q --cached docs/rules.md docs/references/.gitkeep
expect "check-structure: untracked documents only the machine's own ignore rules match fail" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"docs/rules.md: git ignores it (.git/info/exclude:"* && "$out" == *"missing docs/references/: it holds no file a commit keeps (git ignores docs/references/.gitkeep: $HOME/.config/git/ignore:1:docs/references/)"* ]] \
  || fail "  … names each with its rule" "$out"
rm "$HOME/.config/git/ignore"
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
# A Cargo.toml that starts with a byte-order mark, which cargo reads, is read
# by every check that reads it.
fresh bom
for f in Cargo.toml crates/moru-test/Cargo.toml; do
  printf '\xef\xbb\xbf' | cat - "$m/$f" >"$tmp/bom.toml" && mv "$tmp/bom.toml" "$m/$f"
done
expect "check-structure: a Cargo.toml with a byte-order mark" 0 run .moru/scripts/check-structure.py
expect "check-version: a Cargo.toml with a byte-order mark" 0 run .moru/scripts/check-version.py
expect "check-moru: a Cargo.toml with a byte-order mark" 0 run .moru/scripts/check-moru.py
# A file it cannot read stops the check with exit 2, not a traceback.
fresh sizeunreadable
printf 'x = 1\n' >"$m/crates/moru-test/unreadable.py"
git_ -C "$m" add crates/moru-test/unreadable.py
chmod 000 "$m/crates/moru-test/unreadable.py"
expect "check-size: a file it cannot read" 2 run .moru/scripts/check-size.py
[[ "$out" == "check-size: cannot read crates/moru-test/unreadable.py; nothing more was checked: Permission denied" ]] || fail "  … says so alone" "$out"
chmod 644 "$m/crates/moru-test/unreadable.py"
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

finish
