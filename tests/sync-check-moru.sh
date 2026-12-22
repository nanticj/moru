#!/usr/bin/env bash
# Regression tests of .moru/scripts/check-moru.py: the deny.toml policy,
# the shared lints and release overflow checks; and of scripts/sync.py
# with symlinks in place of copies or of their directories; on a member
# created from a copy of this working tree.
# shellcheck source=shared/sync.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/sync.sh"

"$src/scripts/new-member.sh" moru-demo "A demonstration member." >/dev/null
"$sync" "$m" >/dev/null
# A clean copy of the synced member to restore between cases.
cp -a "$m" "$tmp/clean"

# A symlinked directory never leads a write out of the member, and a failed
# write leaves the MANIFEST as it was.
mkdir "$tmp/outside"
rm -rf "$m/.moru/scripts/hooks" && ln -s "$tmp/outside" "$m/.moru/scripts/hooks"
sed -i 's/^\([0-9a-f]*\) \(.moru\/rules\/code.md\)$/0000 \2/' "$m/.moru/MANIFEST"
cp "$m/.moru/MANIFEST" "$tmp/manifest"
expect "symlinked directory refused" 1 "$sync" "$m"
if [[ -z "$(ls -A "$tmp/outside")" ]]; then pass "nothing written outside"; else fail "nothing written outside"; fi
if cmp -s "$m/.moru/MANIFEST" "$tmp/manifest"; then pass "MANIFEST kept after a failed write"; else fail "MANIFEST kept after a failed write"; fi
reset_member
# A copy reached through a symlinked directory is not moru's copy (git
# tracks the link), even when what the link leads to is identical.
cp -a "$m/.moru/rules" "$tmp/rules" && rm -rf "$m/.moru/rules" && ln -s "$tmp/rules" "$m/.moru/rules"
expect "sync refuses a copy reached through a symlinked directory" 1 "$sync" "$m"
[[ "$out" == *"in place of generated files or of their directories"*".moru/rules"* ]] || fail "  … names the link" "$out"
expect "--check: a copy reached through a symlinked directory" 1 "$sync" --check "$m"
[[ "$out" == *"reached through the symlink .moru/rules"* ]] || fail "  … names the link" "$out"
reset_member

# So is one outside .moru/, whether the MANIFEST lists the copy or not.
mkdir "$m/tools" && mv "$m/.claude" "$m/tools/claude" && ln -s tools/claude "$m/.claude"
expect "sync refuses .claude linked to a directory of the repository" 1 "$sync" "$m"
[[ "$out" == *"in place of generated files or of their directories"*".claude"* ]] || fail "  … names the link" "$out"
expect "--check: .claude linked to a directory of the repository" 1 "$sync" --check "$m"
expect "check-moru: .claude linked to a directory of the repository" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *".claude is a symlink"* ]] || fail "  … names the link" "$out"
git_ -C "$m" add -A && git_ -C "$m" commit -q --no-verify -m "chore: link"
rm "$m/.claude" && cp -r "$m/tools/claude" "$m/.claude"
git_ -C "$m" add -A && git_ -C "$m" commit -q --no-verify -m "chore: directory"
expect "sync passes once a committed link is replaced as its message says" 0 "$sync" "$m"
reset_member
rm -r "$m/.claude" && ln -s "$tmp/outside" "$m/.claude"
sed -i '/ \.claude\/settings\.json/d' "$m/.moru/MANIFEST"
expect "sync writes nothing through .claude linked out of the repository" 1 "$sync" "$m"
[[ "$out" == *".claude/settings.json is reached through the symlink .claude"* && -z "$(ls -A "$tmp/outside")" ]] || fail "  … and says so" "$out"
reset_member
mv "$m/.moru/rules" "$m/rules" && ln -s ../rules "$m/.moru/rules"
expect "check-moru: a directory of .moru/ linked to one of the repository" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *".moru/rules is a symlink"* ]] || fail "  … names the link" "$out"
expect "sync refuses a directory of .moru/ linked to one of the repository" 1 "$sync" "$m"
reset_member

# A copy replaced by a symlink is never written through.
mkdir "$tmp/linked"
rm "$m/SECURITY.md" && ln -s "$tmp/linked" "$m/SECURITY.md"
expect "symlinked copy refused" 1 "$sync" "$m"
[[ "$out" == *"symlinks or other non-regular files in place of generated files"*SECURITY.md* ]] \
  || fail "symlinked copy: named as a link, not as edited" "$out"
if [[ -z "$(ls -A "$tmp/linked")" && -L "$m/SECURITY.md" ]]; then pass "symlinked copy: nothing written through"; else fail "symlinked copy: nothing written through"; fi
expect "--check: a symlinked copy" 1 "$sync" --check "$m"
[[ "$out" == *"SECURITY.md is a symlink or other non-regular file in place of a generated file"* &&
  "$out" != *"out of date"* ]] || fail "  … named as a link, as sync names it" "$out"
reset_member

# A copy the repository's own .gitignore lines ignore never reaches a commit.
echo '*.txt' >>"$m/.gitignore"
expect "check-moru: a copy git ignores" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *".moru/scripts/tools.txt is ignored by git (.gitignore:"*":*.txt)"* && "$out" == *"llms.txt is ignored by git"* ]] \
  || fail "  … names each" "$out"
echo '!/.moru/scripts/tools.txt' >>"$m/.gitignore"
expect "  … not once it is excepted" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" != *"tools.txt is ignored"* ]] || fail "  … names only the others" "$out"
reset_member
# The MANIFEST and moru.conf are required too: a clone without them fails.
echo MANIFEST >>"$m/.gitignore"
expect "check-moru: the MANIFEST git ignores" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *".moru/MANIFEST is ignored by git"* ]] || fail "  … names it" "$out"
reset_member
echo '/moru.conf' >>"$m/.gitignore"
expect "check-moru: moru.conf git ignores" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *"moru.conf is ignored by git"* ]] || fail "  … names it" "$out"
reset_member
# A directory of copies git ignores is named once: no exception for a file
# under it can take that file back.
printf '/.moru/*\n!/.moru/MANIFEST\n!/.moru/README.md\n!/.moru/scripts/tools.txt\n' >>"$m/.gitignore"
expect "check-moru: a directory of copies git ignores" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *".moru/scripts/ is ignored by git"* && "$out" == *".moru/rules/ is ignored by git"* ]] \
  || fail "  … names each directory" "$out"
[[ "$out" != *"tools.txt is ignored"* && "$out" != *"'!/"* ]] || fail "  … and no file in it" "$out"
reset_member
# A commit holds a tracked copy whatever the ignore rules say, and an
# untracked one unless a rule git reads here ignores it: `git add` obeys the
# machine's own rules too, so a commit made here would leave it out.
echo '.moru/' >>"$m/.git/info/exclude"
expect "check-moru: untracked copies the machine's own ignore rules match fail" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *".moru/ is ignored by git (.git/info/exclude:"* ]] || fail "  … names the rule" "$out"
sed -i '$d' "$m/.git/info/exclude"
echo '/.moru/rules/code.md' >>"$m/.git/info/exclude"
expect "check-moru: an untracked copy the machine's own rules match alone fails" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *".moru/rules/code.md is ignored by git (.git/info/exclude:"* && "$out" != *".moru/rules/ is ignored"* ]] \
  || fail "  … names the file, not its directory" "$out"
sed -i '$d' "$m/.git/info/exclude"
reset_member
git_ -C "$m" add -A && git_ -C "$m" commit -qm "chore: start"
echo '*.txt' >>"$m/.gitignore"
expect "check-moru: a tracked copy an ignore rule matches passes" 0 "$m/.moru/scripts/check-moru.py"
reset_member

# check-moru: a [[bans.skip]] crate needs an exact version.
for spec in 'x@1.x' 'x@1' 'x@1.2.3, <9'; do
  printf '\n[[bans.skip]]\ncrate = "%s"\nreason = "test"\n' "$spec" >>"$m/deny.toml"
  "$m/.moru/scripts/check-moru.py" >"$tmp/out" 2>&1 || true
  if grep -q 'deny.toml adds only' "$tmp/out"; then pass "deny skip '$spec' refused"; else fail "deny skip '$spec' refused"; fi
  reset_member
done
printf '\n[[bans.skip]]\ncrate = "x@1.2.3"\nreason = "test"\n' >>"$m/deny.toml"
expect "check-moru: exact deny skip accepted" 0 "$m/.moru/scripts/check-moru.py"
reset_member
# A table before the region is part of the file cargo-deny reads.
{
  printf '[[licenses.clarify]]\ncrate = "x"\nexpression = "MIT"\nlicense-files = []\n\n'
  cat "$m/deny.toml"
} >"$m/deny.toml.new"
mv "$m/deny.toml.new" "$m/deny.toml"
expect "check-moru: a table before the deny region" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *"licenses.clarify: differs from the moru:deny region"* ]] || fail "  … names it" "$out"
reset_member
printf "\n[[bans.skip]]\ncrate = 'x@1.2.3'  # literal string\nreason = 'test'\n" >>"$m/deny.toml"
expect "check-moru: a deny skip in literal strings" 0 "$m/.moru/scripts/check-moru.py"
reset_member
printf '\n[[bans.skip]]\ncrate = "x@1.2.3"\n' >>"$m/deny.toml"
expect "check-moru: a deny skip without a reason" 1 "$m/.moru/scripts/check-moru.py"
reset_member
printf '\n[[bans.skip]]\ncrate = "x@1.2.3"\nreason = ""\n' >>"$m/deny.toml"
expect "check-moru: a deny skip with an empty reason" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *"[[bans.skip]] #1 needs one crate and one reason"* ]] || fail "  … names it" "$out"
reset_member
# Each table has its own fields: a reason in the next table does not count.
printf '\n[[bans.skip]]\ncrate = "x@1.2.3"\n\n[[bans.skip]]\ncrate = "y@1.2.3"\nreason = "a"\nreason = "b"\n' >>"$m/deny.toml"
expect "check-moru: a reason belongs to its own table" 1 "$m/.moru/scripts/check-moru.py"
reset_member
printf '[[[\n' >>"$m/deny.toml"
expect "check-moru: a deny.toml that is not TOML" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *"deny.toml: not readable as TOML"* && "$out" != *"deny.toml adds only"* ]] \
  || fail "  … reported as unreadable, not as an exception" "$out"
reset_member
chmod 000 "$m/crates/moru-demo/Cargo.toml"
expect "check-moru: a crate manifest that cannot be read" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *"crates/moru-demo/Cargo.toml: cannot be read (Permission denied)"* ]] || fail "  … names the OS error" "$out"
chmod 644 "$m/crates/moru-demo/Cargo.toml"
reset_member
printf '\n[[advisories.ignore]]\nid = "RUSTSEC-2020-0159"\nreason = "test"\n' >>"$m/deny.toml"
expect "check-moru: an advisory ignore with an id and a reason" 0 "$m/.moru/scripts/check-moru.py"
reset_member
printf '\n[[advisories.ignore]]\nid = "RUSTSEC-2020-0159"\n' >>"$m/deny.toml"
expect "check-moru: an advisory ignore without a reason" 1 "$m/.moru/scripts/check-moru.py"
reset_member
printf '\n[[advisories.ignore]]\nid = "RUSTSEC-2020-0159"\nreason = ""\n' >>"$m/deny.toml"
expect "check-moru: an advisory ignore with an empty reason" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *"[[advisories.ignore]] #1 needs one id and one reason"* ]] || fail "  … names it" "$out"
reset_member
printf '\n[[advisories.ignore]]\nid = "chrono"\nreason = "test"\n' >>"$m/deny.toml"
expect "check-moru: an advisory ignore by crate name" 1 "$m/.moru/scripts/check-moru.py"
reset_member
printf '\n[advisories]\nignore = ["RUSTSEC-2020-0159"]\n' >>"$m/deny.toml"
expect "check-moru: a second [advisories] table" 1 "$m/.moru/scripts/check-moru.py"
# A license for one crate: a private repository only.
exception='\n# zstd for the approved parquet support\n[[licenses.exceptions]]\ncrate = "zstd-sys"\nallow = ["BSD-2-Clause"]\n'
reset_member
printf '%b' "$exception" >>"$m/deny.toml"
expect "check-moru: a license exception in a public repository" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *"only a private repository"* && "$out" != *"licenses.exceptions: differs"* ]] || fail "  … says so, once" "$out"
echo 'visibility = private' >>"$m/moru.conf"
expect "  … in a private one" 0 "$m/.moru/scripts/check-moru.py"
sed -i '/^# zstd for/d' "$m/deny.toml"
expect "  … without a reason above it" 1 "$m/.moru/scripts/check-moru.py"
reset_member
echo 'visibility = private' >>"$m/moru.conf"
printf '[[licenses.exceptions]]\ncrate = "zstd-sys"\nallow = ["BSD-2-Clause"]\n' >>"$m/deny.toml"
expect "  … right under the region's end marker, without a reason" 1 "$m/.moru/scripts/check-moru.py"
reset_member
echo 'visibility = private' >>"$m/moru.conf"
printf '\n# r\n[[ licenses.exceptions ]]  # spaced\ncrate = "zstd-sys"\nallow = ["BSD-2-Clause"]\n' >>"$m/deny.toml"
expect "  … with a spaced header and a comment" 0 "$m/.moru/scripts/check-moru.py"
reset_member
echo 'visibility = private' >>"$m/moru.conf"
printf '\n# r\n[[licenses.exceptions]]\ncrate = "zstd-sys"\nallow = ["BSD-2-Clause"]\nreason = "r"\n' >>"$m/deny.toml"
expect "  … with a reason key, which cargo-deny refuses" 1 "$m/.moru/scripts/check-moru.py"
reset_member
echo 'visibility = private' >>"$m/moru.conf"
printf '\n# r\n[[licenses.exceptions]]\ncrate = "zstd-sys"\nallow = []\n' >>"$m/deny.toml"
expect "  … with no license" 1 "$m/.moru/scripts/check-moru.py"
reset_member
echo 'visibility = private' >>"$m/moru.conf"
printf '\n[licenses]\nallow = ["GPL-3.0"]\n' >>"$m/deny.toml"
expect "check-moru: a private repository still cannot widen the shared allow-list" 1 "$m/.moru/scripts/check-moru.py"

# check-moru: the shared lints are only made stricter.
lint_case() { # <name> <expected-rc> <file> <text to append after the line matching <re>> <re> [<expected message>]
  reset_member
  sed -i "s|$5|&\n$4|" "$m/$3"
  expect "check-moru: $1" "$2" "$m/.moru/scripts/check-moru.py"
  [[ "$2" == 0 || "$out" == *"$6"* ]] || fail "check-moru: $1: message" "$out"
}
lowered="shared lints may only be made stricter"
lint_case "allow after the region" 1 Cargo.toml 'unwrap-used = "allow"' '^# <<< moru:lints$' "$lowered"
# A key the region already sets makes the file invalid TOML, which cargo refuses too.
lint_case "a region lint set again" 1 Cargo.toml 'unwrap_used = "allow"' '^# <<< moru:lints$' "not readable as TOML"
lint_case "stricter lint after the region" 0 Cargo.toml 'float_cmp = "deny" # exact equality' '^# <<< moru:lints$'
lint_case "stricter lint as a table" 0 Cargo.toml 'float_cmp = { level = "deny", priority = 1 }' '^# <<< moru:lints$'
reset_member
printf '[[[\n' >>"$m/Cargo.toml"
expect "check-moru: a Cargo.toml that is not TOML" 1 "$m/.moru/scripts/check-moru.py"
if [[ "$(grep -c 'Cargo.toml: ' <<<"$out")" == 1 && "$out" == *"not readable as TOML"* && "$out" != *"no \"overflow-checks"* ]]; then
  pass "  … reported once, as a parse error"
else fail "  … reported once, as a parse error" "$out"; fi
lint_case "lint group allowed after the region" 1 Cargo.toml 'restriction = { level = "allow", priority = 1 }' '^# <<< moru:lints$' "$lowered"
lint_case "lint table after the region" 1 Cargo.toml '\n[workspace.lints.rust.missing-docs]\nlevel = "allow"\npriority = 1' '^# <<< moru:lints$' "$lowered"
lint_case "stricter rust lint as a sub-table" 0 Cargo.toml '\n[workspace.lints.rust.dead_code]\nlevel = "deny"' '^# <<< moru:lints$'
lint_case "dotted workspace.lints key" 1 Cargo.toml 'lints.rust.missing_docs = "allow"' '^\[workspace\]$' "not readable as TOML"
lint_case "crate [lints] table" 1 crates/moru-demo/Cargo.toml '\n[lints.clippy]\nunwrap_used = "allow"' '^workspace = true$' "$lowered"
reset_member
mkdir -p "$m/.cargo"
printf '[build]\ntarget-dir = "out"\n' >"$m/.cargo/config.toml"
expect "check-moru: a cargo config without rustflags" 0 "$m/.moru/scripts/check-moru.py"
printf "[target.'cfg(all())']\nrustflags = [\n  \"-D\", \"warnings\",\n  \"-Aclippy::unwrap_used\",\n]\n" >"$m/.cargo/config.toml"
expect "check-moru: rustflags in a cargo config" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *".cargo/config.toml: target.cfg(all()).rustflags"* ]] || fail "  … names it" "$out"
printf '[build]\nrustflags = "--cap-lints warn"\n' >"$m/.cargo/config.toml"
expect "check-moru: build.rustflags as a string" 1 "$m/.moru/scripts/check-moru.py"
rm -f "$m/.cargo/config.toml"
printf 'too-many-arguments-threshold = 9\n' >"$m/clippy.toml"
expect "check-moru: a clippy.toml that relaxes nothing" 0 "$m/.moru/scripts/check-moru.py"
mkdir -p "$m/fuzz"
cp "$m/clippy.toml" "$m/fuzz/clippy.toml"
expect "check-moru: a clippy.toml in fuzz/" 0 "$m/.moru/scripts/check-moru.py"
rm -r "$m/fuzz"
for f in .clippy.toml crates/moru-demo/clippy.toml; do
  cp "$m/clippy.toml" "$m/$f"
  expect "check-moru: a $f beside clippy.toml" 1 "$m/.moru/scripts/check-moru.py"
  [[ "$out" == *"$f: clippy can read it instead of the root clippy.toml"* ]] || fail "  … names it" "$out"
  rm "$m/$f"
done
printf 'allow-unwrap-in-tests = true\n' >"$m/crates/moru-demo/.clippy.toml"
expect "check-moru: allow-… = true in a clippy.toml" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *"crates/moru-demo/.clippy.toml: allow-unwrap-in-tests = true"* ]] || fail "  … names it" "$out"
rm -f "$m/clippy.toml" "$m/crates/moru-demo/.clippy.toml"
# A manifest outside the workspace, under a non-ASCII path (git quotes
# those by default) and with a pathspec variable set.
mkdir -p "$m/tools/café"
printf '[lints.rust]\nunsafe_code = "allow"\n' >"$m/tools/café/Cargo.toml"
expect "check-moru: a crate [lints] table under a non-ASCII path" 1 "$m/.moru/scripts/check-moru.py"
mv "$m/tools/café" "$m/tools/plain"
for v in GIT_LITERAL_PATHSPECS GIT_GLOB_PATHSPECS; do
  expect "check-moru: a crate [lints] table with $v set" 1 env "$v=1" "$m/.moru/scripts/check-moru.py"
done
rm -rf "$m/tools"

# check-moru: release builds keep overflow checks.
overflow_case() { # <name> <expected-rc>
  expect "check-moru: $1" "$2" "$m/.moru/scripts/check-moru.py"
  [[ "$2" == 0 || "$out" == *"must stop on integer overflow"* ]] || fail "check-moru: $1: message" "$out"
}
reset_member
sed -i 's/^overflow-checks = true$/overflow-checks = true # loud/' "$m/Cargo.toml"
overflow_case "overflow-checks with a comment" 0
# TOML is parsed: any spelling cargo reads the same way is accepted.
reset_member
sed -i 's/^overflow-checks = true$/"overflow-checks"=true/' "$m/Cargo.toml"
overflow_case "overflow-checks as a quoted key without spaces" 0
reset_member
sed -i '/^overflow-checks = true$/d; s/^\[profile\.release\]$/[profile]\nrelease = { overflow-checks = true }/' "$m/Cargo.toml"
overflow_case "overflow-checks in an inline table" 0
reset_member
sed -i '/^overflow-checks = true$/d' "$m/Cargo.toml"
overflow_case "no overflow-checks in [profile.release]" 1
printf '\n[profile.dev]\noverflow-checks = true\n' >>"$m/Cargo.toml"
overflow_case "overflow-checks only in another profile" 1
reset_member
printf '\n[profile.release.package.moru-demo]\noverflow-checks = false\n' >>"$m/Cargo.toml"
overflow_case "overflow-checks turned off for a package" 1
[[ "$out" == *"Cargo.toml: profile.release.package.moru-demo.overflow-checks = false"* ]] || fail "  … names it" "$out"
reset_member
mkdir -p "$m/.cargo"
printf '[profile.release]\noverflow-checks = false\n' >"$m/.cargo/config.toml"
overflow_case "overflow-checks turned off in a cargo config" 1
reset_member

# A MANIFEST path outside the member is refused, never removed as a stale
# copy, though its recorded hash matches.
echo 'not moru' >"$tmp/victim.txt"
victim="$(sha256sum <"$tmp/victim.txt" | cut -d' ' -f1)"
for path in ../victim.txt "$tmp/victim.txt" .moru/./x.md; do
  reset_member
  echo "$victim $path" >>"$m/.moru/MANIFEST"
  expect "sync refuses a MANIFEST path outside the repository" 1 "$sync" "$m"
  [[ "$out" == *"'$path' is not a relative path inside the repository"* && -e "$tmp/victim.txt" ]] \
    || fail "  … says so and removes nothing" "$out"
  expect "  … so does --check ($path)" 1 "$sync" --check "$m"
  expect "  … and check-moru" 1 "$m/.moru/scripts/check-moru.py"
  [[ "$out" == *"'$path' is not a relative path inside the repository"* ]] || fail "  … which names it" "$out"
done
reset_member
: >"$m/x#"
echo "$victim x#" >>"$m/.moru/MANIFEST"
expect "sync: a MANIFEST entry with no region name after its #" 1 "$sync" "$m"
[[ "$out" == *"'x#' names no region after its '#'"* && "$out" != *Traceback* ]] || fail "  … says so" "$out"
rm "$m/x#"
reset_member
sed -i 's/$/\r/' "$m/.moru/MANIFEST"
expect "check-moru: a MANIFEST with CRLF line endings" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *"it has CRLF line endings"* && "$out" != *missing* ]] || fail "  … says so" "$out"
expect "sync: a MANIFEST with CRLF line endings" 1 "$sync" "$m"
[[ "$out" == *"it has CRLF line endings"* ]] || fail "  … says so" "$out"
reset_member
mv "$m/.moru/MANIFEST" "$m/manifest" && ln -s ../manifest "$m/.moru/MANIFEST"
expect "check-moru: a MANIFEST replaced by a symlink" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *".moru/MANIFEST is a symlink"* ]] || fail "  … says so" "$out"
# A sync reads nothing through it: a path it lists outside the member is
# never removed.
echo "$victim ../victim.txt" >>"$m/manifest"
expect "sync: a MANIFEST replaced by a symlink" 1 "$sync" "$m"
[[ "$out" == *".moru/MANIFEST is a symlink"* && -e "$tmp/victim.txt" ]] || fail "  … says so and removes nothing" "$out"
reset_member

# A copy's mode is moru's, both ways: git records it.
chmod +x "$m/.moru/rules/code.md"
expect "check-moru: a copy made executable" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *".moru/rules/code.md is executable (restore it with git, or chmod -x it)"* ]] || fail "  … names it" "$out"
reset_member
# An unreadable MANIFEST is reported, not a traceback.
chmod 000 "$m/.moru/MANIFEST"
if [[ -r "$m/.moru/MANIFEST" ]]; then
  skip "an unreadable MANIFEST" "running as a user who reads it anyway"
else
  expect "check-moru: an unreadable MANIFEST" 1 "$m/.moru/scripts/check-moru.py"
  [[ "$out" == *"cannot read .moru/MANIFEST"* ]] || fail "  … says so" "$out"
  expect "sync: an unreadable MANIFEST" 1 "$sync" "$m"
  [[ "$out" == *"cannot read moru-demo/.moru/MANIFEST"* ]] || fail "  … says so" "$out"
fi
chmod 644 "$m/.moru/MANIFEST"
reset_member
# An unreadable copy is reported, not a traceback.
chmod 000 "$m/.moru/rules/code.md"
if [[ -r "$m/.moru/rules/code.md" ]]; then
  skip "an unreadable copy" "running as a user who reads it anyway"
else
  expect "check-moru: an unreadable copy" 1 "$m/.moru/scripts/check-moru.py"
  [[ "$out" == *"cannot read .moru/rules/code.md"* ]] || fail "  … names it" "$out"
  expect "sync: an unreadable copy" 1 "$sync" "$m"
  [[ "$out" == *"cannot read moru-demo/.moru/rules/code.md"* ]] || fail "  … names it" "$out"
  expect "sync --check: an unreadable copy" 1 "$sync" --check "$m"
fi
chmod 644 "$m/.moru/rules/code.md"
reset_member
# So is an unreadable file that holds regions, once however many it holds.
chmod 000 "$m/README.md"
if [[ -r "$m/README.md" ]]; then
  skip "an unreadable file of regions" "running as a user who reads it anyway"
else
  expect "check-moru: an unreadable file of regions" 1 "$m/.moru/scripts/check-moru.py"
  [[ "$(grep -c 'cannot read README.md' <<<"$out")" == 1 ]] || fail "  … names it once" "$out"
  expect "sync: an unreadable file of regions" 1 "$sync" "$m"
  [[ "$out" == *"cannot read moru-demo/README.md"* && "$out" != *Traceback* ]] || fail "  … names it" "$out"
fi
chmod 644 "$m/README.md"
reset_member

# moru.conf changed after the sync: the MANIFEST lists another kind's copies.
sed -i '/^kind = /d' "$m/moru.conf" && echo 'kind = plain' >>"$m/moru.conf"
expect "check-moru: kind changed without a sync" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *"was written for another kind than moru.conf names (kind = plain); run 'just sync-moru'"* ]] || fail "  … says so" "$out"
reset_member

finish
