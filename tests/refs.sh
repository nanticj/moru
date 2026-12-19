#!/usr/bin/env bash
# Regression tests of .moru/scripts/check-refs.py (just refs, in
# just verify): every path and anchor a document or a script's comment
# names exists, in moru and in a member made by new-member.sh.
# shellcheck disable=SC2016 # the backquotes in single quotes are Markdown
# shellcheck source=shared/sync.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/sync.sh"

refs() { (cd "$1" && "$1/.moru/scripts/check-refs.py"); }
expect "check-refs: moru passes" 0 refs "$src"
# moru's documents name a plan so the check reads no path: none of its
# exceptions goes stale while a plan is open.
mkdir -p "$src/docs/plans/active"
printf '# Plan\n\nCreates `scripts/planned.py`.\n' >"$src/docs/plans/active/x.md"
expect "check-refs: moru with a plan open passes" 0 refs "$src"
expect "  … and so does its structure check" 0 just --justfile "$src/justfile" structure
rm -r "$src/docs/plans"

# A file renamed in moru leaves the statements that name it wrong.
git_ -C "$src" mv scripts/check-copies.py scripts/copies.py
expect "check-refs: a renamed script fails" 1 refs "$src"
[[ "$out" == *"CLAUDE.md:"*": check-copies.py"* || "$out" == *"scripts/check-copies.py: no such file"* ]] \
  || fail "  … naming the file, line and path" "$out"
git_ -C "$src" mv scripts/copies.py scripts/check-copies.py
# A document named alone, deleted and the deletion not staged yet.
printf '# Extra\n' >"$src/docs/extra.md"
git_ -C "$src" add docs/extra.md
rm "$src/docs/extra.md"
printf '# Notes\n\nSee `extra.md`.\n' >"$src/docs/notes.md"
expect "check-refs: a deleted document named alone fails before the deletion is staged" 1 refs "$src"
[[ "$out" == *"docs/notes.md:3: extra.md"* ]] || fail "  … names it" "$out"
git_ -C "$src" rm -q --cached docs/extra.md
# A removed top-level directory, named as a file path in a code span.
printf '# Notes\n\nSee `templates/scripts/sync.py`.\n' >"$src/docs/notes.md"
expect "check-refs: a path under a directory that is gone fails" 1 refs "$src"
[[ "$out" == *"docs/notes.md:3: templates/scripts/sync.py: no such file"* ]] || fail "  … names it" "$out"
# An anchor of a rule that is gone, in a script comment.
printf '#!/usr/bin/env bash\n# As versioning.md#no-such-section says.\n' >"$src/scripts/x.sh"
expect "check-refs: a missing anchor in a comment fails" 1 refs "$src"
[[ "$out" == *"scripts/x.sh:2: versioning.md#no-such-section: no heading"* ]] || fail "  … names it" "$out"
rm "$src/scripts/x.sh"
# Python docstrings are read; a link to a heading of the same file too.
printf '"""Reads tests/no-such.sh."""\n' >"$src/scripts/y.py"
printf '# Notes\n\n[up](#no-such)\n\n```sh\ncat templates/old.sh `templates/old.sh`\n```\n' >"$src/docs/notes.md"
expect "check-refs: a docstring and a link to a missing heading fail" 1 refs "$src"
[[ "$out" == *"scripts/y.py:1: tests/no-such.sh"* && "$out" == *"docs/notes.md:3: #no-such"* ]] || fail "  … both named" "$out"
[[ "$out" != *old.sh* ]] || fail "  … fenced code is not read" "$out"
rm "$src/scripts/y.py" "$src/docs/notes.md"
# A `file:line` names the file: one that exists passes, one that does not
# fails.
printf '# Notes

As `scripts/sync.py:12` and `scripts/sync.py:12-14` show.
' >"$src/docs/notes.md"
expect "check-refs: a file:line of a file that exists passes" 0 refs "$src"
printf 'And `scripts/gone.py:12`.
' >>"$src/docs/notes.md"
expect "check-refs: a file:line of a file that is gone fails" 1 refs "$src"
[[ "$out" == *"docs/notes.md:4: scripts/gone.py:12: no such file"* ]] || fail "  … names it" "$out"
rm "$src/docs/notes.md"
# A file of another project, `<project>:<path>`, is not read; a local
# file:line, a Rust path and a drive letter read like any other path.
printf '# Notes

As `rustls:src/crypto/aws_lc_rs/mod.rs:248`, `serde_json:src/read.rs`,
`moru-types:docs/design/architecture.md#decimal`, `Random123:tests/kat_vectors/`,
`std::fs::read`, `README.md:10` and `scripts/sync.py:12:5` show.
' >"$src/docs/notes.md"
expect "check-refs: a file of another project passes" 0 refs "$src"
printf 'And `scripts/gone.py:12:5`, `gone.md:3`, `std::x/gone.md` and `C:/gone.md`.
' >>"$src/docs/notes.md"
expect "check-refs: a local file:line that is gone still fails" 1 refs "$src"
for gone in scripts/gone.py:12:5 gone.md:3 std::x/gone.md C:/gone.md; do
  [[ "$out" == *"docs/notes.md:6: $gone: no "* ]] || fail "  … names $gone" "$out"
done
rm "$src/docs/notes.md"
# What is not read: the changelog, a -moru-width page, prose that is not a
# path, a placeholder, a URL, a directory named alone.
printf '\n- Removed `scripts/gone.py`\n' >>"$src/CHANGELOG.md"
printf '# Notes\n\n`crates/<name>/`, `~/.config/moru/`, `release/`, <https://example.com/a/b.md>, `example.com/a/`, `origin/main`\n' >"$src/docs/notes.md"
mkdir -p "$src/docs/kept"
printf '# Kept\n\n`scripts/gone.py`\n' >"$src/docs/kept/width.md"
printf '# Kept\n\n`scripts/gone.py`\n' >"$src/docs/kept/exact.md"
printf 'width.md -moru-width\nexact.md -text\n' >"$src/docs/kept/.gitattributes"
expect "check-refs: history, placeholders, URLs and a lone directory are not references" 0 refs "$src"
rm -r "$src/docs/kept"
git_ -C "$src" checkout -q -- CHANGELOG.md
# A link's target is read as GitHub reads it: from the linking file's
# directory, `./` and `../` included, with a title or in `<…>`; a Markdown
# file named alone names a file of the repository.
# notes <line>: a notes file in docs/ holding that line, its third.
notes() { printf '# Notes\n\n%s\n' "$1" >"$src/docs/notes.md"; }
notes '[a](nope.md)'
expect "check-refs: a link to a missing file fails" 1 refs "$src"
[[ "$out" == *"docs/notes.md:3: nope.md: no such file"* ]] || fail "  … names it" "$out"
notes '[b](./nope2.md)'
expect "check-refs: a ./ link to a missing file fails" 1 refs "$src"
[[ "$out" == *"docs/notes.md:3: ./nope2.md: no such file"* ]] || fail "  … names it" "$out"
notes '[c](../nope3.md)'
expect "check-refs: a ../ link to a missing file fails" 1 refs "$src"
[[ "$out" == *"docs/notes.md:3: ../nope3.md: no such file"* ]] || fail "  … names it" "$out"
notes '[d](nope4.md "t")'
expect "check-refs: a link with a title fails" 1 refs "$src"
[[ "$out" == *"docs/notes.md:3: nope4.md: no such file"* ]] || fail "  … names it" "$out"
notes '[e](<nope 5.md>)'
expect "check-refs: a link in <> fails" 1 refs "$src"
[[ "$out" == *"docs/notes.md:3: nope 5.md: no such file"* ]] || fail "  … names it" "$out"
notes '[f](../../x.md)'
expect "check-refs: a link out of the repository fails" 1 refs "$src"
[[ "$out" == *"docs/notes.md:3: ../../x.md: outside the repository"* ]] || fail "  … names it" "$out"
notes '[g](scripts/sync.py)'
expect "check-refs: a link read from the root, not the file, fails" 1 refs "$src"
[[ "$out" == *"docs/notes.md:3: scripts/sync.py: no such file"* ]] || fail "  … names it" "$out"
notes 'As `nope7.md` says.'
expect "check-refs: a Markdown file named alone that is gone fails" 1 refs "$src"
[[ "$out" == *"docs/notes.md:3: nope7.md: no file of this name"* ]] || fail "  … names it" "$out"
printf '# Notes\n\n## The [link](notes.md) heading\n\n[h](#the-link-heading)\n' >"$src/docs/notes.md"
expect "check-refs: a heading's link counts by its text" 0 refs "$src"
printf '# Notes\n\nAn underlined\nheading\n-------\n\n   ## Indented ##\n\n<!--\n## Hidden\n-->\n\n[a](#an-underlined-heading) [b](#indented)\n' >"$src/docs/notes.md"
expect "check-refs: an underlined or indented heading has an anchor" 0 refs "$src"
notes '[c](#hidden)'
printf '<!--\n## Hidden\n-->\n' >>"$src/docs/notes.md"
expect "check-refs: a heading in an HTML comment has none" 1 refs "$src"
[[ "$out" == *"docs/notes.md:3: #hidden: no heading for it here"* ]] || fail "  … names it" "$out"
# As GitHub reads them: a heading in a list item or block quote, one
# underlined after a thematic break, not one in an HTML block.
printf '# Notes\n\n- ## Listed\n> ## Quoted\n\n---\nAfter\n---\n\n[a](#listed) [b](#quoted) [c](#after)\n' >"$src/docs/notes.md"
expect "check-refs: a heading in a list item, a block quote or after a thematic break has an anchor" 0 refs "$src"
notes '[d](#folded)'
printf '<details>\n## Folded\n</details>\n' >>"$src/docs/notes.md"
expect "check-refs: a heading in an HTML block has none" 1 refs "$src"
[[ "$out" == *"docs/notes.md:3: #folded: no heading for it here"* ]] || fail "  … names it" "$out"
# Headings as CommonMark 0.31.2 reads them, around HTML blocks, fences
# and list items (checked against markdown-it-py; moru_markdown.py):
# heading <name> <rc> <anchor> <Markdown after the link to it>.
heading() {
  notes "[a](#$3)"
  printf '\n%s\n' "$4" >>"$src/docs/notes.md"
  expect "check-refs: $1" "$2" refs "$src"
}
heading "a percent-encoded anchor is read decoded" 0 caf%C3%A9 $'## Café'
heading "an HTML comment closed on its opening line (<!-->) hides nothing after it" 0 after $'<!-->\n## After'
heading "  … nor one written <!--->" 0 after $'<!--->\n## After'
heading "a fence line inside an HTML comment opens no fence" 0 after $'<!--\n```\n-->\n\n## After'
heading "a fence line inside a block-level HTML block opens no fence" 0 after $'<div>\n```\n\n## After'
heading "a <pre> block hides a heading until its closing tag" 1 hidden $'<pre>\n## Hidden\n</pre>'
heading "  … and not after it" 0 after $'<pre>\n</pre>\n## After'
heading "a block-level HTML block ends at a blank line" 0 after $'<div>\n\n## After'
heading "a lone tag opens an HTML block that hides a heading" 1 hidden $'<span>\n## Hidden'
heading "  … which ends at a blank line" 0 after $'<span>\n\n## After'
heading "  … but does not interrupt a paragraph" 0 seen $'Text\n<span>\n## Seen'
heading "  … nor is it paragraph text after a thematic break" 1 hidden $'---\n<span>\n## Hidden'
heading "  … nor after a setext underline" 1 hidden $'Title\n=====\n<span>\n## Hidden'
heading "a list item's content five spaces after its marker is code, not a heading" 1 code $'-     ## Code'
heading "a list item's paragraph above a thematic break is no setext heading" 1 text $'- ## E\n  text\n---'
heading "an HTML comment ends only at -->, not at a blank line" 1 in $'<!--\n\n## In\n\n-->'
heading "a heading in a list item's content four columns in has an anchor" 0 n $'10. a\n\n    ## n'
heading "  … and three columns in" 0 n $' - a\n\n    ## n'
heading "  … but not four columns past it, which is code" 1 code $'- a\n\n      ## Code'
heading "a heading six columns in, in the content of a two-digit item, has an anchor" 0 n $'10. a\n\n      ## n'
heading "a heading in a list item nested four columns in has an anchor" 0 deep $'- a\n    - b\n\n      ## Deep'
heading "a heading after a tab, in a list item opened with a tab, has an anchor" 0 x $'-\tfoo\n\n\t## X'
printf '# Notes\n\n[a](../scripts/sync.py) [b](./notes.md#notes) [c](/SECURITY.md "t") [d](<../README.md>) [e](mailto:x@example.com) `SECURITY.md` `architecture.md`\n' >"$src/docs/notes.md"
expect "check-refs: links that resolve from the file pass" 0 refs "$src"
notes '[a](../README.md?plain=1) and `[b](nope.md)` in a code span'
expect "check-refs: a query is dropped, a link in a code span is not read" 0 refs "$src"
notes '[^1]: Footnote text, not a link.'
expect "check-refs: a footnote is not a link" 0 refs "$src"
notes '[id]: ../nope8.md'
expect "check-refs: a reference definition to a missing file fails" 1 refs "$src"
[[ "$out" == *"docs/notes.md:3: ../nope8.md: no such file"* ]] || fail "  … names it" "$out"
mkdir -p "$src/.local" && : >"$src/.local/built.md"
notes '[t](../.local/built.md)'
expect "check-refs: a link to an ignored file fails" 1 refs "$src"
[[ "$out" == *"../.local/built.md: git ignores it"* ]] || fail "  … names it" "$out"
rm -r "$src/.local"
# A code span or a comment naming a machine-local path git ignores passes,
# whether or not it exists; a path git does not ignore, or a tracked file
# an ignore pattern matches, is read like any other path.
notes 'Drafts in `.local/out/x.md`, `../.local/work/`, `.claude/settings.local.json`.'
printf '#!/usr/bin/env bash
# Writes `.local/out/report.md`.
' >"$src/scripts/x.sh"
expect "check-refs: a code span naming an ignored path that is absent passes" 0 refs "$src"
rm "$src/scripts/x.sh"
notes 'Drafts in `.locl/out/x.md` and `scripts/synk.py`.'
expect "check-refs: a misspelled path that git does not ignore fails" 1 refs "$src"
[[ "$out" == *".locl/out/x.md: no such file"* && "$out" == *"scripts/synk.py: no such file"* ]] || fail "  … names both" "$out"
: >"$src/docs/kept.local.md"
git_ -C "$src" add -f docs/kept.local.md
rm "$src/docs/kept.local.md"
notes 'As `docs/kept.local.md` says.'
expect "check-refs: a tracked file an ignore pattern matches, missing, fails" 1 refs "$src"
[[ "$out" == *"docs/kept.local.md: no such file"* ]] || fail "  … names it" "$out"
git_ -C "$src" rm -q --cached docs/kept.local.md
# Only the .gitignore files a commit holds count, by git's rules: a path
# only a machine's excludes file (even one named .gitignore),
# .git/info/exclude or a .gitignore that ignores itself ignores is reported
# on every machine, and so is one a negation takes back.
notes 'Drafts in `drafts/x.md`.'
mkdir -p "$tmp/global" && printf 'drafts/\n' >"$tmp/global/.gitignore"
printf '[core]\n\texcludesFile = %s\n' "$tmp/global/.gitignore" >"$tmp/gitconfig"
GIT_CONFIG_GLOBAL="$tmp/gitconfig" expect "check-refs: a path a global excludes file named .gitignore ignores fails" 1 refs "$src"
[[ "$out" == *"drafts/x.md: no such file"* ]] || fail "  … names it" "$out"
mkdir -p "$tmp/template/info" && printf 'drafts/\n' >"$tmp/template/info/exclude"
printf '[init]\n\ttemplateDir = %s\n' "$tmp/template" >"$tmp/gitconfig"
GIT_CONFIG_GLOBAL="$tmp/gitconfig" expect "check-refs: a path a global init.templateDir's exclude ignores fails" 1 refs "$src"
[[ "$out" == *"drafts/x.md: no such file"* ]] || fail "  … names it" "$out"
notes 'Drafts in `.LOCAL/x.md`.'
printf '[core]\n\tignoreCase = true\n' >"$tmp/gitconfig"
GIT_CONFIG_GLOBAL="$tmp/gitconfig" expect "check-refs: a global core.ignoreCase does not make another case ignored" 1 refs "$src"
[[ "$out" == *".LOCAL/x.md: no such file"* ]] || fail "  … names it" "$out"
exclude="$(git_ -C "$src" rev-parse --path-format=absolute --git-path info/exclude)"
cp "$exclude" "$tmp/exclude.saved" 2>/dev/null || : >"$tmp/exclude.saved"
mkdir -p "$(dirname -- "$exclude")" && printf 'scratch/\nnotes/\n' >>"$exclude"
notes 'Drafts in `scratch/y.md`.'
expect "check-refs: a path only .git/info/exclude ignores fails" 1 refs "$src"
[[ "$out" == *"scratch/y.md: no such file"* ]] || fail "  … names it" "$out"
notes 'Drafts in `notes/a.local.md`.'
expect "check-refs: a .gitignore path under a directory .git/info/exclude ignores passes" 0 refs "$src"
mkdir -p "$src/docs/held" && printf 'parked/\n' >"$src/docs/held/.gitignore"
printf 'docs/held/.gitignore\n' >>"$exclude"
notes 'Drafts in `docs/held/parked/x.md`.'
expect "check-refs: an untracked .gitignore .git/info/exclude hides is read" 0 refs "$src"
rm -r "$src/docs/held"
cp "$tmp/exclude.saved" "$exclude"
mkdir -p "$src/scripts/gone" && printf '*\n' >"$src/scripts/gone/.gitignore"
notes 'As `scripts/gone/x.py` says.'
expect "check-refs: a path only a .gitignore that ignores itself ignores fails" 1 refs "$src"
[[ "$out" == *"scripts/gone/x.py: no such file"* ]] || fail "  … names it" "$out"
rm -r "$src/scripts/gone"
# git reads no .gitignore that is a symlink (Verified: git 2.47.3,
# 2026-12-18: "unable to access", the path not ignored), so a tracked one
# ignores nothing here either.
printf 'parked/\n' >"$src/docs/ignore-list.txt"
ln -s ignore-list.txt "$src/docs/.gitignore"
git_ -C "$src" add docs/ignore-list.txt docs/.gitignore
notes 'As `docs/parked/x.md` says.'
expect "check-refs: a path only a symlinked .gitignore ignores fails" 1 refs "$src"
[[ "$out" == *"docs/parked/x.md: no such file"* ]] || fail "  … names it" "$out"
git_ -C "$src" rm -q --cached docs/ignore-list.txt docs/.gitignore
rm "$src/docs/ignore-list.txt" "$src/docs/.gitignore"
notes 'Keys in `docs/.env.local`, an example in `docs/.env.example`.'
expect "check-refs: a path a .gitignore negation takes back fails" 1 refs "$src"
[[ "$out" == *"docs/.env.example: no such file"* && "$out" != *".env.local"* ]] || fail "  … names it alone" "$out"
# A pattern for a directory's contents does not ignore the directory.
cp "$src/.gitignore" "$tmp/gitignore.saved"
printf '/docs/drafts/*\n' >>"$src/.gitignore"
notes 'Drafts in `docs/drafts/`.'
expect "check-refs: a directory whose contents alone a .gitignore ignores fails when missing" 1 refs "$src"
[[ "$out" == *"docs/drafts/: no such file"* ]] || fail "  … names it" "$out"
cp "$tmp/gitignore.saved" "$src/.gitignore"
# The backlog and plans name the files their work will create: a missing
# path there, in a code span or a link, passes; in another directory of
# docs it fails, and a file that exists, ignored or with an anchor, is
# checked in a plan too. moru's exception for a member's backlog would
# excuse nothing while a backlog exists, so it goes.
rm "$src/docs/notes.md"
sed -i '/^docs\/plans\/backlog\.md /d' "$src/scripts/ref-exceptions.txt"
mkdir -p "$src/docs/plans/active"
printf '# Backlog\n\nCreates `scripts/planned.py`, [the doc](../guide/new.md) and `future.md`.\n' >"$src/docs/plans/backlog.md"
printf '# Plan\n\nCreates `docs/guide/new.md` and [it](../../guide/new.md).\n' >"$src/docs/plans/active/x.md"
expect "check-refs: a missing path in the backlog or a plan passes" 0 refs "$src"
mkdir -p "$src/docs/guide"
cp "$src/docs/plans/active/x.md" "$src/docs/guide/x.md"
expect "check-refs: the same missing path outside the backlog and plans fails" 1 refs "$src"
[[ "$out" == *"docs/guide/x.md:3: docs/guide/new.md: no such file"* && "$out" != *"check-refs: docs/plans/"* ]] || fail "  … names it there alone" "$out"
rm -r "$src/docs/guide"
printf 'See `SECURITY.md#no-such-heading` and [it](../../../SECURITY.md#no-such).\n' >>"$src/docs/plans/active/x.md"
expect "check-refs: a bad anchor on an existing file in a plan fails" 1 refs "$src"
[[ "$out" == *"x.md:4: SECURITY.md#no-such-heading: no heading"* && "$out" == *"x.md:4: ../../../SECURITY.md#no-such: no heading"* ]] || fail "  … both named" "$out"
mkdir -p "$src/.local" && printf '# X\n' >"$src/.local/x.md"
printf '# C\n\n[l](../../../.local/x.md#zz)\n' >"$src/docs/plans/active/x.md"
expect "check-refs: a link in a plan to an ignored file that exists fails" 1 refs "$src"
[[ "$out" == *"x.md:3: ../../../.local/x.md#zz: git ignores it"* ]] || fail "  … names it" "$out"
rm -r "$src/.local"
git_ -C "$src" checkout -q -- scripts/ref-exceptions.txt
rm -r "$src/docs/plans" && mkdir -p "$src/docs/plans/done"
printf '# Notes\n\nCreates `scripts/planned.py`.\n' >"$src/docs/plans/notes.md"
printf '# Old\n\nCreated `scripts/old.py`.\n' >"$src/docs/plans/done/old.md"
expect "check-refs: a missing path in another file under docs/plans/ fails" 1 refs "$src"
[[ "$out" == *"plans/notes.md:3: scripts/planned.py: no such file"* && "$out" == *"done/old.md:3: scripts/old.py: no such file"* ]] || fail "  … names both" "$out"
rm -r "$src/docs/plans"
# `...` is a placeholder, like `<…>`.
notes 'In `scripts/raw/...` and `scripts/.../gone.py`.'
expect "check-refs: a path holding ... is not a reference" 0 refs "$src"
notes '[s](../SECURITY.md/)'
expect "check-refs: a link to a file written as a directory fails" 1 refs "$src"
[[ "$out" == *"../SECURITY.md/: a file, not a directory"* ]] || fail "  … names it" "$out"
notes 'As `backlog.md` says.'
expect "check-refs: a name only the skeleton holds fails" 1 refs "$src"
[[ "$out" == *"backlog.md: no file of this name"* ]] || fail "  … names it" "$out"
rm "$src/docs/notes.md"
# A renamed root document or rule leaves its links and names wrong.
git_ -C "$src" mv SECURITY.md SEC.md
expect "check-refs: a renamed SECURITY.md fails" 1 refs "$src"
[[ "$out" == *"llms.txt:"*"SECURITY.md: no such file"* ]] || fail "  … at its link" "$out"
git_ -C "$src" mv SEC.md SECURITY.md
git_ -C "$src" mv .moru/rules/testing.md .moru/rules/tests.md
expect "check-refs: a renamed rule fails" 1 refs "$src"
[[ "$out" == *": testing.md: no file of this name"* ]] || fail "  … where it is named alone" "$out"
git_ -C "$src" mv .moru/rules/tests.md .moru/rules/testing.md
# An exception: a path moru's documents name for a member, with its
# reason; one that excuses nothing is reported.
printf 'See `docs/other/plan.md`.\n' >>"$src/docs/notes.md"
expect "check-refs: an unlisted member path fails" 1 refs "$src"
echo 'docs/other/  # a member'"'"'s' >>"$src/scripts/ref-exceptions.txt"
expect "check-refs: a path in scripts/ref-exceptions.txt passes" 0 refs "$src"
# A `./` path is matched against the exceptions as the path it names from
# the file's own directory, not from the root.
printf 'See `./fuzz/x.md`.\n' >>"$src/docs/notes.md"
expect "check-refs: a ./ path an exception names only from the root fails" 1 refs "$src"
[[ "$out" == *"docs/notes.md:"*": ./fuzz/x.md: no such file"* ]] || fail "  … names it" "$out"
sed -i 's|`./fuzz/x.md`|`./other/x.md`|' "$src/docs/notes.md"
expect "check-refs: a ./ path an exception names from its file's directory passes" 0 refs "$src"
# An entry is used only by a path that would otherwise be a finding: a
# directory entry is needed while a path under it is missing, whatever
# else the repository holds there, and is stale once every path it covers
# resolves; a file entry naming a held file excuses nothing.
mkdir -p "$src/docs/other" && : >"$src/docs/other/held.md"
expect "check-refs: a directory exception that excuses a missing path under it passes" 0 refs "$src"
[[ "$out" != *"lists 'docs/other/'"* ]] || fail "  … and is not called stale" "$out"
: >"$src/docs/other/plan.md" && : >"$src/docs/other/x.md"
expect "check-refs: a directory exception whose paths all resolve fails" 1 refs "$src"
[[ "$out" == *"scripts/ref-exceptions.txt lists 'docs/other/', which excuses no finding"* ]] || fail "  … names it" "$out"
rm "$src/docs/other/plan.md" "$src/docs/other/x.md"
# The first entry in the file that covers a path excuses it: the same one
# again, or a path under a directory listed above it, is stale.
cp "$src/scripts/ref-exceptions.txt" "$tmp/exceptions.saved"
echo 'docs/other/  # again' >>"$src/scripts/ref-exceptions.txt"
expect "check-refs: an exception listed twice fails" 1 refs "$src"
[[ "$(grep -c "lists 'docs/other/', which excuses no finding" <<<"$out")" == 1 && "$out" != *"docs/notes.md"* ]] || fail "  … names the later entry, once" "$out"
cp "$tmp/exceptions.saved" "$src/scripts/ref-exceptions.txt"
echo 'docs/other/plan.md  # under it' >>"$src/scripts/ref-exceptions.txt"
expect "check-refs: an exception under a directory listed above it fails" 1 refs "$src"
[[ "$out" == *"lists 'docs/other/plan.md', which excuses no finding"* && "$out" != *"lists 'docs/other/'"* ]] || fail "  … names it alone" "$out"
cp "$tmp/exceptions.saved" "$src/scripts/ref-exceptions.txt"
printf 'And `scripts/sync.py`.\n' >>"$src/docs/notes.md"
echo 'scripts/sync.py  # held' >>"$src/scripts/ref-exceptions.txt"
expect "check-refs: an exception naming a held file fails" 1 refs "$src"
[[ "$out" == *"scripts/ref-exceptions.txt lists 'scripts/sync.py', which excuses no finding"* ]] || fail "  … names it" "$out"
sed -i '$d' "$src/scripts/ref-exceptions.txt"
rm -r "$src/docs/other"
# git's ignore rules come before the exceptions: an entry for a path they
# excuse excuses nothing.
printf 'Drafts in `.local/out/`.\n' >>"$src/docs/notes.md"
echo '.local/out/  # machine-local' >>"$src/scripts/ref-exceptions.txt"
expect "check-refs: an exception for a path git ignores fails" 1 refs "$src"
[[ "$out" == *"scripts/ref-exceptions.txt lists '.local/out/', which excuses no finding"* && "$out" != *"docs/notes.md"* && "$out" != *"'docs/other/'"* ]] || fail "  … names it alone" "$out"
sed -i '$d' "$src/scripts/ref-exceptions.txt"
echo 'docs/unused/  # named nowhere' >>"$src/scripts/ref-exceptions.txt"
expect "check-refs: a stale exception fails" 1 refs "$src"
[[ "$out" == *"scripts/ref-exceptions.txt lists 'docs/unused/', which excuses no finding"* ]] || fail "  … names it" "$out"
echo 'docs/other/' >>"$src/scripts/ref-exceptions.txt"
expect "check-refs: an exception without a reason fails" 1 refs "$src"
[[ "$out" == *"scripts/ref-exceptions.txt:"*": 'docs/other/' needs a '# reason' after it"* ]] || fail "  … names it" "$out"
printf 'docs/caf\xe9/  # not UTF-8\n' >>"$src/scripts/ref-exceptions.txt"
expect "check-refs: an exceptions file not in UTF-8 fails" 1 refs "$src"
[[ "$out" == *"scripts/ref-exceptions.txt: not UTF-8"* ]] || fail "  … says so" "$out"
git_ -C "$src" checkout -q -- scripts/ref-exceptions.txt
rm "$src/docs/notes.md"
# The root is the repository's wherever the check runs; a `./` path names
# the file's own directory alone, as a link does; the justfile's comments
# are read; a curly quote is punctuation, as a straight one is; a linked
# file that is not UTF-8 is a finding, not a traceback.
printf '# See `scripts/gone.py`.\n' >>"$src/justfile"
expect "check-refs: the justfile's comments are read" 1 refs "$src"
[[ "$out" == *"justfile:"*": scripts/gone.py: no such file"* ]] || fail "  … names it" "$out"
expect "check-refs: run from a subdirectory, the whole repository is read" 1 \
  bash -c 'cd "$1/docs" && ../.moru/scripts/check-refs.py' _ "$src"
[[ "$out" == *"check-refs: justfile:"*": scripts/gone.py: no such file"* ]] || fail "  … named from the root" "$out"
git_ -C "$src" checkout -q -- justfile
notes 'As `./scripts/sync.py` says.'
expect "check-refs: a ./ path names the file's own directory alone" 1 refs "$src"
[[ "$out" == *"docs/notes.md:3: ./scripts/sync.py: no such file"* ]] || fail "  … names it" "$out"
notes "$(printf 'In \xe2\x80\x98scripts/sync.py\xe2\x80\x99 and `scripts/sync.py\xe2\x80\x99s` header.')"
printf '#!/usr/bin/env bash\n# As scripts/sync.py\xe2\x80\x99s header and \xe2\x80\x98scripts/sync.py\xe2\x80\x99 say.\n' >"$src/scripts/x.sh"
expect "check-refs: a curly quote is punctuation" 0 refs "$src"
rm "$src/scripts/x.sh"
notes "$(printf 'In \xe2\x80\x98`scripts/gone.py`\xe2\x80\x99.')"
printf '#!/usr/bin/env bash\n# As \xe2\x80\x98scripts/missing.py\xe2\x80\x99 says.\n' >"$src/scripts/x.sh"
expect "check-refs: a missing path in curly quotes is reported" 1 refs "$src"
for p in "docs/notes.md:3: scripts/gone.py" "scripts/x.sh:2: scripts/missing.py"; do
  [[ "$out" == *"$p"*": no such file"* ]] || fail "  … $p" "$out"
done
rm "$src/scripts/x.sh"
printf '# Caf\xe9\n' >"$src/docs/latin.md"
notes 'As `docs/latin.md#cafe` says.'
expect "check-refs: an anchor on a file not in UTF-8 is a finding" 1 refs "$src"
[[ "$out" == *"docs/latin.md is not UTF-8"* ]] || fail "  … says so" "$out"
rm "$src/docs/latin.md" "$src/docs/notes.md"

# A member: its own files are read, .moru/ is not (moru checks it); a path
# named from a crate's directory resolves there.
"$src/scripts/new-member.sh" moru-demo "A demonstration member." >/dev/null
expect "check-refs: a new member passes" 0 refs "$m"
printf '\nThe tests: `tests/api.rs`; the root: `crates/moru-demo/src/lib.rs`.\n' >>"$m/docs/design/architecture.md"
mkdir -p "$m/crates/moru-demo/tests" && : >"$m/crates/moru-demo/tests/api.rs"
expect "check-refs: a path from a crate's directory resolves" 0 refs "$m"
printf 'See `docs/design/architecture.md#no-such`.\n' >>"$m/docs/README.md"
expect "check-refs: a member's own missing anchor fails" 1 refs "$m"
[[ "$out" == *"docs/README.md:"*"#no-such: no heading"* && "$out" != *".moru/"* ]] || fail "  … and .moru/ is not read" "$out"

finish
