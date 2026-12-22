#!/usr/bin/env bash
# Regression tests of check-version, on a member generated from this working
# tree by new-member.sh.
# shellcheck source=shared/member.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/member.sh"

# A tag with a leading zero is not a release: it does not exempt HEAD.
fresh tags
git_ -C "$m" tag -a v0.1.0 -m "moru-test v0.1.0"
echo "// change" >>"$m/crates/moru-test/src/lib.rs"
commit
git_ -C "$m" tag -a v0.01.0 -m "not a release"
expect "leading-zero tag on an unreleased commit" 1 run .moru/scripts/check-version.py
# `column.ui=always` must not change how the releases are listed.
expect "releases seen under column.ui=always" 1 run env GIT_CONFIG_PARAMETERS="'column.ui=always'" .moru/scripts/check-version.py
git_ -C "$m" tag -a v0.1.0-rc1 -m "not a release"
expect "a pre-release tag on an unreleased commit" 1 run .moru/scripts/check-version.py

# A release commit is exempt only as released: clean and tagged with its
# own version.
fresh released
git_ -C "$m" tag -a v0.1.0 -m "moru-test v0.1.0"
expect "the release commit itself" 0 run .moru/scripts/check-version.py
echo "// change" >>"$m/crates/moru-test/src/lib.rs"
expect "  … with a change in the working tree" 1 run .moru/scripts/check-version.py
git_ -C "$m" checkout -q -- crates/moru-test/src/lib.rs
echo "// new" >"$m/crates/moru-test/src/new.rs"
expect "  … with a new file" 1 run .moru/scripts/check-version.py
expect "  … whatever status.showUntrackedFiles says" 1 run env GIT_CONFIG_PARAMETERS="'status.showUntrackedFiles=no'" .moru/scripts/check-version.py
rm "$m/crates/moru-test/src/new.rs"
# A change in a submodule's working tree counts, whatever
# diff.ignoreSubmodules says.
fresh releasedsub
git init -q "$tmp/sub"
git_ -C "$tmp/sub" commit -q --allow-empty -m "chore: base"
echo x >"$tmp/sub/file"
git_ -C "$tmp/sub" add file && git_ -C "$tmp/sub" commit -qm "chore: file"
git_ -C "$m" -c protocol.file.allow=always submodule add -q "$tmp/sub" sub
commit
git_ -C "$m" tag -a v0.1.0 -m "moru-test v0.1.0"
expect "the release commit with a submodule" 0 run .moru/scripts/check-version.py
echo y >>"$m/sub/file"
expect "  … with a change in the submodule, whatever diff.ignoreSubmodules says" 1 run env GIT_CONFIG_PARAMETERS="'diff.ignoreSubmodules=all'" .moru/scripts/check-version.py
fresh released2
git_ -C "$m" tag -a v0.1.0 -m "moru-test v0.1.0"
git_ -C "$m" tag -a v0.2.0 -m "moru-test v0.2.0"
git_ -C "$m" tag -d v0.1.0 >/dev/null
expect "  … tagged with another version" 1 run .moru/scripts/check-version.py
# A lightweight tag is not a release (versioning.md#terms).
fresh lightweight
git_ -C "$m" tag -a v0.1.0 -m "moru-test v0.1.0"
echo "// change" >>"$m/crates/moru-test/src/lib.rs"
commit
git_ -C "$m" tag -d v0.1.0 >/dev/null && git_ -C "$m" tag v0.1.0
# A release above it, so the version must be exempt to pass.
git_ -C "$m" tag -a v0.2.0 -m "moru-test v0.2.0" HEAD~1
expect "  … tagged with a lightweight tag" 1 run .moru/scripts/check-version.py
[[ "$out" == *"the tag v0.1.0 at HEAD is lightweight"* ]] || fail "  … says so" "$out"
expect "--at-release: a lightweight tag" 1 run .moru/scripts/check-version.py --at-release
[[ "$out" == *"HEAD is not the release v0.1.0 (the tag v0.1.0 at HEAD is lightweight"* ]] || fail "  … says so" "$out"
git_ -C "$m" tag -d v0.1.0 >/dev/null && git_ -C "$m" tag -a v0.1.0 -m "moru-test v0.1.0"
expect "--at-release: at the annotated release tag" 0 run .moru/scripts/check-version.py --at-release
echo "// change" >>"$m/crates/moru-test/src/lib.rs"
expect "  … with a change in the working tree" 1 run .moru/scripts/check-version.py --at-release
git_ -C "$m" checkout -q -- crates/moru-test/src/lib.rs
printf 'skip = version  # test\n' >>"$m/moru.conf"
commit
expect "  … on a later commit, whatever skip = version says" 1 run .moru/scripts/check-version.py --at-release
[[ "$out" == *"(no tag v0.1.0 points at HEAD)"* ]] || fail "  … says so" "$out"

# setver <x.y.z>: the workspace version and the newest changelog section.
setver() {
  sed -i "s/^version = \".*\"$/version = \"$1\"/" "$m/Cargo.toml"
  sed -i "0,/^## \[.*\]$/s//## [$1]/" "$m/CHANGELOG.md"
}

# The release procedure after a hotfix (releasing.md#release-procedure):
# develop merges main, so the next release still fast-forwards main.
# hotfix_merge <name> <develop's version>: v0.1.0 released, develop at
# that version, hotfix v0.1.1 released, then develop merges main keeping
# its own version (check-version reads only the newest changelog section,
# so the hotfix's section is not added here).
hotfix_merge() {
  fresh "$1"
  git_ -C "$m" switch -q -C develop
  git_ -C "$m" tag -a v0.1.0 -m "moru-test v0.1.0"
  git_ -C "$m" branch -f main v0.1.0
  setver "$2" && commit
  git_ -C "$m" switch -q -c hotfix/x main
  setver 0.1.1 && echo "// fix" >>"$m/crates/moru-test/src/lib.rs" && commit
  git_ -C "$m" switch -q main && git_ -C "$m" merge -q --ff-only hotfix/x
  git_ -C "$m" tag -a v0.1.1 -m "moru-test v0.1.1"
  git_ -C "$m" switch -q develop
  git_ -C "$m" merge -q main >/dev/null 2>&1 || true
  # Without a conflict git has made the merge commit itself.
  git_ -C "$m" rev-parse -q --verify MERGE_HEAD >/dev/null || return 0
  git_ -C "$m" checkout -q --ours Cargo.toml CHANGELOG.md
  git_ -C "$m" add -A && git_ -C "$m" commit -q --no-edit
}
hotfix_merge hotfix 0.2.0
expect "after a hotfix: develop's merge of main passes check-version" 0 run .moru/scripts/check-version.py
git_ -C "$m" switch -q main
expect "  … and the next release fast-forwards main" 0 git -C "$m" merge -q --ff-only develop
# develop carried the hotfix's version: the merge raises it to the next
# PATCH (versioning.md#branches).
hotfix_merge hotfix-same 0.1.1
expect "after a hotfix of develop's own version: kept, it fails" 1 run .moru/scripts/check-version.py
setver 0.1.2 && git_ -C "$m" commit -qa --amend --no-edit
expect "  … raised to the next PATCH in the merge, it passes" 0 run .moru/scripts/check-version.py
fresh vmismatch
sed -i 's/^version = ".*"$/version = "0.2.0"/' "$m/Cargo.toml"
expect "check-version: Cargo.toml and CHANGELOG.md differ" 1 run .moru/scripts/check-version.py
fresh vheading
sed -i '0,/^## \[/s//## 0.2.0\n\n&/' "$m/CHANGELOG.md"
expect "check-version: a malformed newest heading" 1 run .moru/scripts/check-version.py
fresh vzero
sed -i '0,/^## \[.*\]$/s//## [0.01.0]/' "$m/CHANGELOG.md"
sed -i 's/^version = ".*"$/version = "0.01.0"/' "$m/Cargo.toml"
expect "check-version: a version with a leading zero" 1 run .moru/scripts/check-version.py
[[ "$out" == *"'## [0.01.0]' must be '## [<x.y.z>]' (no leading zeros)"* ]] || fail "  … says so" "$out"
fresh vfence
sed -i '0,/^## \[/s//~~~text\n## [<x.y.z>]\n~~~\n\n&/' "$m/CHANGELOG.md"
expect "check-version: a heading in fenced code is not the newest section" 0 run .moru/scripts/check-version.py
# Headings as CommonMark reads them: indented up to three spaces or after
# a tab, a heading; in an HTML comment, none.
fresh vcomment
sed -i '0,/^## \[/s//<!--\n## [9.9.9]\n-->\n\n&/' "$m/CHANGELOG.md"
expect "check-version: a heading in an HTML comment is not the newest section" 0 run .moru/scripts/check-version.py
fresh vlisted
sed -i '0,/^## \[/s//- ## [9.9.9]\n> ## [9.9.8]\n\n&/' "$m/CHANGELOG.md"
expect "check-version: a heading in a list item or block quote is not the newest section" 0 run .moru/scripts/check-version.py
# A line indented less than an item's content after a blank line ends the
# list: its heading is a section.
fresh vlistend
sed -i '0,/^## \[/s//1. a\n\n  ## [9.9.9]\n\n&/' "$m/CHANGELOG.md"
expect "check-version: a heading indented less than the list item's content above it is the newest section" 1 run .moru/scripts/check-version.py
[[ "$out" == *"[9.9.9]"* ]] || fail "  … names it" "$out"
# So does a fence or HTML block indented less; one in the item does not.
fresh vfenceends
sed -i '0,/^## \[/s//- a\n\n~~~\nx\n~~~\n\n  ## [9.9.9]\n\n&/' "$m/CHANGELOG.md"
expect "check-version: a fence indented less than a list item's content ends the item" 1 run .moru/scripts/check-version.py
fresh vhtmlends
sed -i '0,/^## \[/s//- a\n\n<div>\n\n  ## [9.9.9]\n\n&/' "$m/CHANGELOG.md"
expect "  … and an HTML block" 1 run .moru/scripts/check-version.py
fresh vfencein
sed -i '0,/^## \[/s//- a\n\n  ~~~\n  x\n  ~~~\n\n  ## [9.9.9]\n\n&/' "$m/CHANGELOG.md"
expect "  … but not a fence in the item" 0 run .moru/scripts/check-version.py
fresh vbreakspaced
sed -i '0,/^## \[/s//* * *\n\n  ## [9.9.9]\n\n&/' "$m/CHANGELOG.md"
expect "check-version: a thematic break written with spaces opens no list item" 1 run .moru/scripts/check-version.py
[[ "$out" == *"[9.9.9]"* ]] || fail "  … names the heading after it" "$out"
n=0
for written in ' ## [9.9.9]' '##\t[9.9.9]'; do
  n=$((n + 1))
  fresh "vindent$n"
  sed -i "0,/^## \\[/s//$written\\n\\n&/" "$m/CHANGELOG.md"
  expect "check-version: a newest heading written '$written' is named" 1 run .moru/scripts/check-version.py
  [[ "$out" == *"CHANGELOG.md:"*": the newest section heading '"*"[9.9.9]' must be '## [<x.y.z>]'"* ]] || fail "  … names it" "$out"
done
fresh vsetext
sed -i '0,/^## \[/s//[9.9.9]\n-------\n\n&/' "$m/CHANGELOG.md"
expect "check-version: an underlined newest heading is named by its text" 1 run .moru/scripts/check-version.py
[[ "$out" == *"the newest section heading '[9.9.9] (underlined)' must be '## [<x.y.z>]'"* ]] || fail "  … names it" "$out"
fresh vlightweight
git_ -C "$m" tag v9.0.0
expect "check-version: a lightweight tag is no release" 0 run .moru/scripts/check-version.py
fresh vtoml
printf '[[[\n' >>"$m/Cargo.toml"
expect "check-version: a Cargo.toml that is not TOML" 1 run .moru/scripts/check-version.py
[[ "$out" == *"Cargo.toml: not readable as TOML"* ]] || fail "  … says so" "$out"
fresh vunread
chmod 000 "$m/Cargo.toml"
expect "check-version: a Cargo.toml that cannot be read" 1 run .moru/scripts/check-version.py
[[ "$out" == *"Cargo.toml: cannot be read (Permission denied)"* ]] || fail "  … names the OS error" "$out"
chmod 644 "$m/Cargo.toml"
chmod 000 "$m/CHANGELOG.md"
expect "check-version: a CHANGELOG.md that cannot be read" 1 run .moru/scripts/check-version.py
[[ "$out" == *"CHANGELOG.md: cannot be read (Permission denied)"* ]] || fail "  … names the OS error" "$out"
chmod 644 "$m/CHANGELOG.md"
# A CR inside a line does not split it (the heading is malformed).
fresh vcr
sed -i '0,/^\(## \[[^]]*\]\)$/s//\1\rjunk/' "$m/CHANGELOG.md"
expect "check-version: a CR inside the newest heading" 1 run .moru/scripts/check-version.py
fresh vhighest
git_ -C "$m" tag -a v0.1.0 -m r
setver 0.3.0
commit
git_ -C "$m" tag -a v0.3.0 -m r
setver 0.2.0
commit
expect "check-version: a version below the highest release" 1 run .moru/scripts/check-version.py
setver 0.3.1
commit
expect "  … passes above it" 0 run .moru/scripts/check-version.py
# The highest release is the highest by number, not by text.
fresh vten
git_ -C "$m" tag -a v0.9.0 -m r
setver 0.9.5
commit
expect "check-version: 0.9.5 is above the release 0.9.0" 0 run .moru/scripts/check-version.py
git_ -C "$m" tag -a v0.10.0 -m r HEAD~1
expect "check-version: 0.9.5 is below the release 0.10.0" 1 run .moru/scripts/check-version.py

expect "--version: the newest CHANGELOG.md section's version, for release.sh" 0 run .moru/scripts/check-version.py --version
[[ "$out" == "$(sed -n 's/^## \[\(.*\)\]$/\1/p' "$m/CHANGELOG.md" | head -1)" ]] || fail "  … only that" "$out"
finish
