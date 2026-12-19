#!/usr/bin/env bash
# Regression tests of scripts/sync.py, scripts/new-member.sh and
# .moru/scripts/check-moru.py, on a copy of this working tree and a
# member created from it.
# shellcheck source=shared/sync.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/sync.sh"

expect "new-member creates a member" 0 "$src/scripts/new-member.sh" moru-demo \
  "A demonstration member whose description is long enough that it must be line-wrapped across lines."
grep -q 'line-wrapped' "$m/README.md" || fail "  … a hyphenated word stays on one line" "$(head -5 "$m/README.md")"
[[ "$out" != *"hooks are not enabled"* ]] || fail "new-member: no hooks hint before git init" "$out"
git -C "$src" diff --quiet || fail "new-member leaves moru unchanged"
grep -qx 'moru = v0.0.1' "$m/moru.conf" || fail "new-member pins the newest release" "$(cat "$m/moru.conf")"
"$sync" "$m" >/dev/null
max="$(awk '/^> / { if (length > n) n = length } END { print n + 0 }' "$m/llms.txt")"
if (("$(grep -c '^> ' "$m/llms.txt")" > 1)); then pass "llms.txt description on several lines"; else fail "llms.txt description on several lines"; fi
if ((max <= 80)); then pass "llms.txt description wrapped at 80 columns"; else fail "llms.txt description wrapped at 80 columns" "longest line $max"; fi

expect "second sync is idempotent" 0 "$sync" "$m"
[[ "$out" == *"(0 of "* ]] || fail "second sync writes nothing" "$out"
[[ "$out" != *"hooks are not enabled"* ]] || fail "sync: no hooks hint while they are enabled" "$out"
# Inside a git hook GIT_DIR names the hook's repository; the sync still
# reads moru and the member as each is.
expect "sync with GIT_DIR exported, as inside a hook" 0 env GIT_DIR="$m/.git" GIT_WORK_TREE="$m" "$sync" --check "$m"
# moru's `just sync` reads a relative path from where just was run.
expect "just sync: a relative path from a subdirectory" 0 bash -c "cd '$src/tests' && just sync ../../moru-demo"
[[ "$out" == *"sync: moru-demo <- moru@"* ]] || fail "  … syncs the member it names" "$out"
git -C "$src" diff --quiet || fail "  … and leaves moru unchanged"
# An option would reach sync.py, and the write of moru's own regions after
# it would run all the same.
expect "just sync refuses an option" 2 bash -c "cd '$src' && just sync --check ../moru-demo"
[[ "$out" == *"sync: takes repositories only, got '--check'"* && "$out" != *"sync: moru-demo"* ]] \
  || fail "  … before it runs anything" "$out"
git -C "$m" config --unset core.hooksPath
expect "sync without the hooks enabled" 0 "$sync" "$m"
[[ "$out" == *"the moru git hooks are not enabled; run 'just hooks'"* ]] || fail "  … names 'just hooks'" "$out"
git -C "$m" config core.hooksPath .moru/scripts/hooks
expect "--check passes when up to date" 0 "$sync" --check "$m"
[[ "$out" == *"is up to date with moru@"*" v"* ]] || fail "  … and says so, naming the release" "$out"
sed -i 's/^# source moru@[0-9a-f]*/# source moru@000000000000/' "$m/.moru/MANIFEST"
expect "--check fails when the MANIFEST names another commit of the release" 1 "$sync" --check "$m"
[[ "$out" == *".moru/MANIFEST names moru@000000000000 v0.0.1, expected moru@"*" v0.0.1: sync again"* ]] \
  || fail "  … naming both commits" "$out"
"$sync" "$m" >/dev/null
# The shared scripts are formatted and lint-clean where a member has them
# (shellcheck finds the files they source next to them).
expect "formats check passes in a new member" 0 bash -c "cd '$m' && .moru/scripts/formats.sh check"
expect "formats lint passes in a new member" 0 bash -c "cd '$m' && .moru/scripts/formats.sh lint"
# A long name must not push a generated line past the width check.
long="moru-abcdefghijklmnopqrstuvwxyzabcdefgh"
expect "new-member with a long name" 0 "$src/scripts/new-member.sh" "$long" "A member with a long name."
"$sync" "$tmp/$long" >/dev/null
expect "  … passes formats check" 0 bash -c "cd '$tmp/$long' && .moru/scripts/formats.sh check"

# A clean copy of the synced member to restore between cases.
cp -a "$m" "$tmp/clean"

# A malformed moru.conf stops the run with its message, not a traceback.
cp "$m/moru.conf" "$tmp/moru.conf.good"
echo "bogus = 1" >>"$m/moru.conf"
for mode in "" --check; do
  expect "sync ${mode:-(write)}: a malformed moru.conf" 2 "$sync" ${mode:+"$mode"} "$m"
  [[ "$out" == *"sync: $m: "*"unknown key 'bogus'"* && "$out" != *Traceback* ]] || fail "  … names the member and the key, no traceback" "$out"
done
expect "sync --check: a malformed moru.conf, then another member" 2 "$sync" --check "$m" "$tmp/$long"
[[ "$out" == *"$long is up to date"* ]] || fail "  … the other member is still checked" "$out"
cp "$tmp/moru.conf.good" "$m/moru.conf"

echo 'local edit' >>"$m/.moru/scripts/check-size.py"
expect "--check fails on an edited copy" 1 "$sync" --check "$m"
expect "sync refuses an edited copy" 1 "$sync" "$m"
if grep -q 'local edit' "$m/.moru/scripts/check-size.py"; then pass "edited copy kept"; else fail "edited copy kept"; fi
expect "check-moru fails on an edited copy" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *".moru/scripts/check-size.py differs from moru"* ]] || fail "  … names it" "$out"
reset_member
sed -i 's/^\(unwrap_used = \).*/\1"allow"/' "$m/Cargo.toml"
expect "check-moru fails on an edited lints region" 1 "$m/.moru/scripts/check-moru.py"
reset_member
sed -i '/<!-- >>> moru:about/a edited' "$m/README.md"
expect "check-moru fails on an edited README region" 1 "$m/.moru/scripts/check-moru.py"
reset_member
rm "$m/.moru/scripts/check-size.py"
expect "check-moru fails on a missing copy" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *"missing .moru/scripts/check-size.py"* ]] || fail "  … names it" "$out"
reset_member
# The pin names one release: v0.0.1 is not v0.0.10.
sed -i 's/^moru = .*/moru = v0.0.10/' "$m/moru.conf"
expect "check-moru: a pin is not matched by its prefix" 1 "$m/.moru/scripts/check-moru.py"
expect "sync: a pin is not matched by its prefix" 1 "$sync" "$m"
reset_member
# … nor the other way round: a pin v0.0.1 is not met by v0.0.10.
sed -i 's/^\(# source moru@[0-9a-f]*\) v0\.0\.1$/\1 v0.0.10/' "$m/.moru/MANIFEST"
expect "check-moru: a pin is not a prefix of the source" 1 "$m/.moru/scripts/check-moru.py"
reset_member
cp -a "$src" "$tmp/moru10"
git -C "$tmp/moru10" tag -d v0.0.1 >/dev/null
git -C "$tmp/moru10" -c user.name=T -c user.email=t@example.com tag -a v0.0.10 -m "test release"
expect "sync: a pin is not a prefix of the release" 1 "$tmp/moru10/scripts/sync.py" "$m"
rm -rf "$tmp/moru10"
reset_member
# A raised pin to a release with the same generated files still needs a sync:
# the MANIFEST names the release.
cp -a "$src" "$tmp/moru2"
git -C "$tmp/moru2" -c user.name=T -c user.email=t@example.com tag -a v0.0.2 -m "test release"
sed -i 's/^moru = .*/moru = v0.0.2/' "$m/moru.conf"
expect "--check fails after the pin is raised" 1 "$tmp/moru2/scripts/sync.py" --check "$m"
[[ "$out" == *".moru/MANIFEST is out of date"* ]] || fail "  … names the MANIFEST" "$out"
expect "  … and passes once synced" 0 bash -c "'$tmp/moru2/scripts/sync.py' '$m' >/dev/null && '$tmp/moru2/scripts/sync.py' --check '$m'"
rm -rf "$tmp/moru2"
reset_member
# A generated copy replaced by a symlink (even to identical content) is not
# the copy: the link, with its target, would be committed in its place.
cp "$m/.moru/scripts/check-size.py" "$tmp/linked.sh"
ln -sf "$tmp/linked.sh" "$m/.moru/scripts/check-size.py"
expect "check-moru: a copy replaced by a symlink" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *".moru/scripts/check-size.py is a symlink"* ]] || fail "  … names it" "$out"
reset_member
mv "$m/README.md" "$tmp/README.md"
ln -s "$tmp/README.md" "$m/README.md"
expect "check-moru: a file holding regions replaced by a symlink" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *"README.md is a symlink"* ]] || fail "  … names it" "$out"
reset_member

# Without a MANIFEST, files with other content are the member's.
rm "$m/.moru/MANIFEST"
echo 'max_width = 120 # member' >>"$m/rustfmt.toml"
expect "no MANIFEST: sync refuses to overwrite" 1 "$sync" "$m"
[[ "$out" == *rustfmt.toml* ]] || fail "no MANIFEST: names the file" "$out"
expect "no MANIFEST: --check names the member's own file as sync does" 1 "$sync" --check "$m"
[[ "$out" == *"rustfmt.toml is this repository's own file where moru now generates one (move it aside)"* ]] \
  || fail "  … not as out of date" "$out"
[[ "$out" != *"rustfmt.toml is out of date"* ]] || fail "  … and only once" "$out"
if grep -q 'member' "$m/rustfmt.toml"; then pass "no MANIFEST: member file kept"; else fail "no MANIFEST: member file kept"; fi
reset_member
# A .gitignore of the member's own, without the region (nor a final
# newline): the region goes first.
rm "$m/.moru/MANIFEST"
printf '/own/' >"$m/.gitignore"
rm "$m/.gitattributes"
expect "no MANIFEST: sync adds the git regions" 0 "$sync" "$m"
if ! head -n1 "$m/.gitignore" | grep -q '^# >>> moru:gitignore' || [[ "$(tail -n1 "$m/.gitignore")" != /own/ ]]; then
  fail "  … the .gitignore region first, the member's line kept" "$(cat "$m/.gitignore")"
fi
head -n1 "$m/.gitattributes" | grep -q '^# >>> moru:gitattributes' || fail "  … a missing .gitattributes created"
expect "  … and check-moru passes" 0 bash -c "cd '$m' && .moru/scripts/check-moru.py"
expect "  … and sync --check, as the sync wrote what it would write again" 0 "$sync" --check "$m"
# The region ignores a tool's output at the root, never a source file of the
# same name deeper down.
for path in target/x mutants.out/x .venv/x .local/x .env tmp/x; do
  expect "  … ignores $path" 0 git -C "$m" check-ignore -q --no-index "$path"
done
for path in src/dist/normal.rs src/build/x.rs src/target/x.rs tests/tmp/x tests/data/sample.log .env.example; do
  expect "  … keeps $path" 1 git -C "$m" check-ignore -q --no-index "$path"
done
reset_member
# Lines after the .gitignore region are the member's own; the region is not.
echo '/notes/' >>"$m/.gitignore"
expect "a line after the .gitignore region is the member's own" 0 bash -c "cd '$m' && .moru/scripts/check-moru.py"
expect "  … and sync keeps it" 0 "$sync" "$m"
[[ "$(tail -n1 "$m/.gitignore")" == /notes/ ]] || fail "  … kept last" "$(cat "$m/.gitignore")"
sed -i '2i /edited/' "$m/.gitignore"
expect "an edited .gitignore region fails check-moru" 1 bash -c "cd '$m' && .moru/scripts/check-moru.py"
[[ "$out" == *".gitignore#gitignore differs"* ]] || fail "  … naming it" "$out"
printf '/own/\n' >"$m/.gitignore"
expect "a .gitignore whose recorded region was removed is an edited copy" 1 "$sync" "$m"
[[ "$out" == *".gitignore#gitignore"* ]] || fail "  … naming it" "$out"
reset_member

# Regions must not nest or overlap.
awk '/^<!-- <<< moru:about -->$/ { held = $0; next }
     { print } /^<!-- <<< moru:development -->$/ { print held }' "$m/README.md" >"$tmp/r" && mv "$tmp/r" "$m/README.md"
cp "$m/README.md" "$tmp/nested"
expect "nested regions refused" 1 "$sync" "$m"
[[ "$out" == *"must not overlap"* ]] || fail "nested regions: message" "$out"
if cmp -s "$m/README.md" "$tmp/nested"; then pass "nested regions: README unchanged"; else fail "nested regions: README unchanged"; fi
reset_member

# A CR at the end of a marker line is named, not taken for a missing marker.
sed -i 's/$/\r/' "$m/.gitignore"
expect "sync: a .gitignore with CRLF line endings" 1 "$sync" "$m"
[[ "$out" == *"a marker line ends in CR (the file has CRLF line endings)"* ]] || fail "  … says so" "$out"
reset_member

# A missing final newline after the last region is not an edit.
truncate -s -1 "$m/README.md"
expect "missing final newline is not an edit" 0 "$sync" "$m"
if [[ "$(tail -c1 "$m/README.md" | od -An -c | tr -d ' ')" == '\n' ]]; then pass "final newline restored"; else fail "final newline restored"; fi
truncate -s -1 "$m/README.md"
expect "check-moru: a missing final newline is not an edit" 0 "$m/.moru/scripts/check-moru.py"
chmod -x "$m/.moru/scripts/hooks/commit-msg"
expect "check-moru: a hook that is not executable" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *".moru/scripts/hooks/commit-msg is not executable"* ]] || fail "  … names it" "$out"
expect "sync --check: a hook that is not executable" 1 "$sync" --check "$m"
[[ "$out" == *"if it was edited there, restore it with git; else run 'just sync-moru'"* ]] || fail "  … says how to bring it back" "$out"
rm "$m/.moru/scripts/hooks/commit-msg"
expect "a sync under umask 077" 0 bash -c 'umask 077 && exec "$@"' _ "$sync" "$m"
[[ "$(stat -c %a "$m/.moru/scripts/hooks/commit-msg")" == 700 ]] || fail "  … writes a hook executable for its owner only" "$(stat -c %a "$m/.moru/scripts/hooks/commit-msg")"
chmod +x "$m/.moru/scripts/hooks/commit-msg"
echo '# Our rules' >"$m/.moru/rules/extra.md"
expect "check-moru: a file of the member's own in .moru/" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *".moru/rules/extra.md is not a moru copy"* ]] || fail "  … names it" "$out"
rm "$m/.moru/rules/extra.md"
expect "check-moru: … passes without it" 0 "$m/.moru/scripts/check-moru.py"
reset_member

# Ignored files in moru never reach members.
echo 'scratch-*' >>"$src/.git/info/exclude"
echo '# private draft' >"$src/.moru/rules/scratch-notes.md"
echo 'draft' >"$src/.moru/templates/scratch-file.txt"
echo 'draft' >"$src/skeleton/docs/scratch-draft.md"
expect "sync with ignored files in moru" 0 "$sync" "$m"
if [[ ! -e "$m/.moru/rules/scratch-notes.md" && ! -e "$m/scratch-file.txt" ]]; then pass "ignored files not copied"; else fail "ignored files not copied"; fi
if grep -q -- '-dirty' "$m/.moru/MANIFEST"; then fail "ignored files do not mark moru dirty"; else pass "ignored files do not mark moru dirty"; fi
expect "new-member with ignored skeleton file" 0 "$src/scripts/new-member.sh" moru-other "Another member."
if [[ ! -e "$tmp/moru-other/docs/scratch-draft.md" ]]; then pass "ignored skeleton file not copied"; else fail "ignored skeleton file not copied"; fi
rm -f "$src/.moru/rules/scratch-notes.md" "$src/.moru/templates/scratch-file.txt" "$src/skeleton/docs/scratch-draft.md"
reset_member

# core.autocrlf must not give the clone new-member makes CRLF scripts.
expect "new-member under core.autocrlf=true" 0 env GIT_CONFIG_PARAMETERS="'core.autocrlf=true'" \
  "$src/scripts/new-member.sh" moru-crlf "A member made under autocrlf."
expect "new-member under another repository's GIT_DIR, as in a git hook" 0 env GIT_DIR="$m/.git" \
  "$src/scripts/new-member.sh" moru-gitdir "A member made from a git hook."
[[ -f "$tmp/moru-crlf/.gitattributes" ]] || fail "  … the member gets .gitattributes"
rm -rf "$tmp/moru-crlf" "$tmp/moru-gitdir"

# Stale copies: removed only when unedited.
echo 'old rule' >"$m/.moru/rules/old.md"
echo 'edited rule' >"$m/.moru/rules/edited.md"
{
  echo "$(sha256sum <"$m/.moru/rules/old.md" | cut -d' ' -f1) .moru/rules/old.md"
  echo "0000 .moru/rules/edited.md"
} >>"$m/.moru/MANIFEST"
expect "sync --check reports stale copies" 1 "$sync" --check "$m"
# .moru/ holds nothing of the member's own: an edited stale copy there stops
# the sync, which writes nothing.
cp "$m/.moru/MANIFEST" "$tmp/manifest"
expect "sync refuses an edited stale copy in .moru/" 1 "$sync" "$m"
[[ "$out" == *"in .moru/, which holds only moru's copies"*".moru/rules/edited.md"* ]] || fail "  … names it" "$out"
[[ "$out" != *"own file"* ]] || fail "  … without offering to keep it" "$out"
[[ -e "$m/.moru/rules/edited.md" && -e "$m/.moru/rules/old.md" ]] || fail "  … and removes nothing"
cmp -s "$m/.moru/MANIFEST" "$tmp/manifest" || fail "  … and keeps the MANIFEST"
rm "$m/.moru/rules/edited.md"
expect "sync with an unedited stale copy" 0 "$sync" "$m"
if [[ ! -e "$m/.moru/rules/old.md" ]]; then pass "unedited stale copy removed"; else fail "unedited stale copy removed"; fi
reset_member
# Outside .moru/, an edited stale copy stays as the member's own.
echo 'edited' >"$m/old-root.txt"
echo "0000 old-root.txt" >>"$m/.moru/MANIFEST"
expect "sync keeps an edited stale copy outside .moru/" 0 "$sync" "$m"
[[ "$out" == *"old-root.txt is no longer generated"*"own file"* ]] || fail "  … with a note" "$out"
[[ -e "$m/old-root.txt" ]] || fail "  … kept"
if grep -q ' old-root.txt$' "$m/.moru/MANIFEST"; then fail "  … and dropped from the MANIFEST"; fi
expect "  … and check-moru passes" 0 "$m/.moru/scripts/check-moru.py"
reset_member
# A stale copy that cannot be removed stays recorded, so the next sync
# removes it.
mkdir "$m/.moru/old"
echo 'old rule' >"$m/.moru/old/x.md"
echo "$(sha256sum <"$m/.moru/old/x.md" | cut -d' ' -f1) .moru/old/x.md" >>"$m/.moru/MANIFEST"
chmod 555 "$m/.moru/old"
expect "sync: a stale copy that cannot be removed" 1 "$sync" "$m"
chmod 755 "$m/.moru/old"
grep -q ' .moru/old/x.md$' "$m/.moru/MANIFEST" || fail "  … stays in the MANIFEST"
expect "  … and the next sync removes it" 0 "$sync" "$m"
[[ ! -e "$m/.moru/old/x.md" ]] || fail "  … removed"
reset_member

# A .git suffix is not part of the name.
sed -i 's|^repository = .*|repository = "https://github.com/example/moru-demo.git"|' "$m/Cargo.toml"
expect "sync with a .git suffix" 0 "$sync" "$m"
if grep -qF 'moru-demo.git' "$m/SECURITY.md"; then fail "'.git' suffix stripped"; else pass "'.git' suffix stripped"; fi
reset_member

# The MANIFEST order does not depend on the caller's locale.
if locale -a 2>/dev/null | grep -qix 'en_US.utf-\?8'; then
  expect "--check under another locale" 0 env LC_ALL=en_US.UTF-8 "$sync" --check "$m"
else
  skip "locale test" "en_US.UTF-8 is not installed"
fi

# A region moru no longer generates is reported, for the member to remove.
sed -i 's/^\(<!-- <<< moru:about -->\)$/\1\n\n<!-- >>> moru:old -->\nold text\n<!-- <<< moru:old -->/' "$m/README.md"
echo "0000 README.md#old" >>"$m/.moru/MANIFEST"
expect "--check reports a stale region" 1 "$sync" --check "$m"
[[ "$out" == *"README.md#old is no longer generated"* ]] || fail "--check names the stale region" "$out"
expect "sync reports a stale region" 1 "$sync" "$m"
[[ "$out" == *"README.md#old is no longer generated"* ]] || fail "sync names the stale region" "$out"
if grep -q 'old text' "$m/README.md"; then pass "stale region left for the member"; else fail "stale region left for the member"; fi
expect "  … and again on the next sync" 1 "$sync" "$m"
[[ "$out" == *"README.md#old is no longer generated"* ]] || fail "  … names it again" "$out"
sed -i '/<!-- >>> moru:old -->/,/<!-- <<< moru:old -->/d' "$m/README.md"
expect "  … a sync passes once it is removed" 0 "$sync" "$m"
reset_member

for sub in status ls-files for-each-ref; do
  expect "sync: a failed 'git $sub' in moru stops the sync" 2 env PATH="$failgit:$PATH" FAIL_GIT="$sub" "$sync" "$m"
  if [[ -f "$m/.moru/scripts/check-size.py" && -f "$m/.moru/rules/README.md" ]]; then pass "  … and removes nothing"; else fail "  … and removes nothing"; fi
done
reset_member
# Only "not a git repository" skips the check for uncommitted changes.
expect "sync: a failed 'git rev-parse' in the member stops the sync" 1 \
  env PATH="$failgit:$PATH" FAIL_GIT=--show-toplevel "$sync" "$m"
[[ "$out" == *"cannot tell whether moru-demo is a git repository: fatal: test failure"* ]] || fail "  … and says why" "$out"
# Files git status does not show (a sparse checkout, skip-worktree,
# assume-unchanged, deleted) are not the release's files: no sync from them.
hook=.moru/scripts/hooks/commit-msg
git -C "$src" update-index --skip-worktree "$hook" && mv "$src/$hook" "$tmp/hook"
expect "sync refuses a moru with a skip-worktree file" 2 "$sync" "$m"
[[ "$out" == *"does not hold these tracked files as committed"*"$hook"* ]] || fail "  … names it" "$out"
[[ -f "$m/.moru/scripts/hooks/commit-msg" ]] || fail "  … and removes nothing"
git -C "$src" update-index --no-skip-worktree "$hook"
expect "sync refuses a moru with a tracked file deleted" 2 "$sync" --check "$m"
mv "$tmp/hook" "$src/$hook"
echo '# edit' >>"$src/.moru/rules/code.md" && git -C "$src" update-index --assume-unchanged .moru/rules/code.md
expect "sync refuses a moru with an assume-unchanged file" 2 "$sync" "$m"
[[ "$out" == *".moru/rules/code.md"* ]] || fail "  … names it" "$out"
git -C "$src" update-index --no-assume-unchanged .moru/rules/code.md && git -C "$src" checkout -q -- .moru/rules/code.md
# The scripts that render the copies are the release's too.
echo '# edit' >>"$src/scripts/sync_render.py" && git -C "$src" update-index --assume-unchanged scripts/sync_render.py
expect "sync refuses a moru with an assume-unchanged script" 2 "$sync" "$m"
[[ "$out" == *"scripts/sync_render.py"* ]] || fail "  … names it" "$out"
git -C "$src" update-index --no-assume-unchanged scripts/sync_render.py && git -C "$src" checkout -q -- scripts/sync_render.py
reset_member
expect "check-moru: a failed listing of the member's files" 1 env PATH="$failgit:$PATH" FAIL_GIT=ls-files "$m/.moru/scripts/check-moru.py"
[[ "$out" == *"cannot list the repository's files with git"* ]] || fail "  … says so" "$out"

# Every repository pins a moru release.
mv "$src" "$src.away"
expect "check-moru passes without a moru checkout" 0 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *"v0.0.1)"* ]] || fail "  … names the release" "$out"
mv "$src.away" "$src"
: >"$m/moru.conf"
expect "check-moru refuses a repository without a pin" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *"pins no moru release"* ]] || fail "  … says so" "$out"
expect "sync refuses a repository without a pin" 1 "$sync" "$m"
[[ "$out" == *"pins no moru release"* ]] || fail "  … says so" "$out"
reset_member

# An untracked file in moru makes it no release, even when git status hides
# untracked files.
git -C "$src" config status.showUntrackedFiles no
echo 'new' >"$src/.moru/templates/untracked-new.txt"
expect "sync refuses a moru with an untracked file" 1 "$sync" "$m"
[[ "$out" == *"follows moru v0.0.1"*"-dirty; run 'just sync-moru' there"* ]] || fail "  … names the dirty source" "$out"
[[ "$out" == *"for a release not pushed yet, check out v0.0.1 in this moru checkout"* ]] \
  || fail "  … and how to sync from a release not pushed" "$out"
expect "sync --check refuses a moru with an untracked file" 1 "$sync" --check "$m"
[[ "$out" == *"-dirty; check out v0.0.1 in this moru checkout"* ]] || fail "  … and says to check out the pin" "$out"
rm "$src/.moru/templates/untracked-new.txt"
git -C "$src" config --unset status.showUntrackedFiles
reset_member
# A submodule moved to another commit makes it no release too, whatever
# diff.ignoreSubmodules says.
released="$(git_ -C "$src" rev-parse HEAD)"
git_ init -q "$src/scripts/lib" && git_ -C "$src/scripts/lib" commit -q --allow-empty -m "chore: a"
git_ -C "$src" add scripts/lib 2>/dev/null && git_ -C "$src" commit -qm "chore: a gitlink"
git_ -C "$src" tag -f -a v0.0.1 -m "test release" >/dev/null
git_ -C "$src/scripts/lib" commit -q --allow-empty -m "chore: b"
git_ -C "$src" config diff.ignoreSubmodules all
expect "sync refuses a moru with a moved submodule under diff.ignoreSubmodules=all" 1 "$sync" "$m"
[[ "$out" == *"follows moru v0.0.1"*"-dirty"* ]] || fail "  … names the dirty source" "$out"
git_ -C "$src" config --unset diff.ignoreSubmodules
git_ -C "$src" reset -q --hard "$released" && rm -rf "$src/scripts/lib"
git_ -C "$src" tag -f -a v0.0.1 -m "test release" "$released" >/dev/null
reset_member

# A lightweight tag is no release: not synced from, not followed by new-member.
git -C "$src" tag v0.0.5
sed -i 's/^moru = .*/moru = v0.0.5/' "$m/moru.conf"
expect "sync refuses a lightweight tag" 1 "$sync" "$m"
[[ "$out" == *"v0.0.5 at this moru checkout is a lightweight tag, and a lightweight tag is no release"* ]] \
  || fail "  … as no release" "$out"
expect "sync --check refuses a lightweight tag" 1 "$sync" --check "$m"
[[ "$out" == *"is a lightweight tag"* && "$out" != *"check out v0.0.5"* ]] || fail "  … says why" "$out"
expect "new-member skips a newer lightweight tag" 0 "$src/scripts/new-member.sh" moru-light "A member."
grep -qx 'moru = v0.0.1' "$tmp/moru-light/moru.conf" || fail "  … and pins the annotated one" "$(cat "$tmp/moru-light/moru.conf")"
rm -rf "$tmp/moru-light"
git -C "$src" tag -d v0.0.5 >/dev/null
reset_member

# A repository made private: its public regions are named as left out.
echo 'visibility = private' >>"$m/moru.conf"
expect "sync: a repository made private keeps its public regions" 1 "$sync" "$m"
[[ "$out" == *"README.md#about is left out of a private repository (visibility = private)"* ]] || fail "  … says why" "$out"
reset_member

# A commit can carry two release tags; the older one can still be pinned.
git_ -C "$src" tag -a v0.0.2 -m "test release"
expect "sync from a tag that shares its commit with a newer one" 0 "$sync" "$m"
grep -q '^# source moru@[0-9a-f]* v0.0.1$' "$m/.moru/MANIFEST" || fail "  … MANIFEST records the pin"
git -C "$src" tag -d v0.0.2 >/dev/null
reset_member

# new-member: a description check-structure refuses, or a skeleton that
# fails it, leaves nothing behind.
expect "new-member refuses two sentences" nonzero "$src/scripts/new-member.sh" moru-spaced "Two sentences. Here."
[[ ! -e "$tmp/moru-spaced" ]] || fail "refused description: nothing created"
expect "new-member refuses a tab in the description" 2 "$src/scripts/new-member.sh" moru-tab "A member with a"$'\t'"tab."
# An unquoted description arrives as several arguments: refused, not cut to
# its first word.
expect "new-member refuses an unquoted description" 2 "$src/scripts/new-member.sh" moru-words A member split.
[[ "$out" == *"exactly two arguments, after an optional --private; got 4: quote the description"* && ! -e "$tmp/moru-words" ]] \
  || fail "  … says so and creates nothing" "$out"
expect "new-member --private refuses an extra argument" 2 "$src/scripts/new-member.sh" --private "$tmp/words" "A demo." extra
# The command it prints for the next step is one shell word for the path.
mkdir "$tmp/with space"
expect "new-member --private under a path with a space" 0 "$src/scripts/new-member.sh" --private "$tmp/with space/app" "A demo."
[[ "$out" == *"cd $(printf %q "$tmp")/with\\ space/app && git add -A"* ]] || fail "  … prints the path quoted" "$out"
rm -rf "$tmp/with space"
# A word longer than a wrapped line stays whole, so the copies still agree.
word="$(printf 'x%.0s' {1..80})"
expect "new-member keeps a word longer than a line whole" 0 "$src/scripts/new-member.sh" moru-longword "A member about $word data."
grep -qx "//! $word" "$tmp/moru-longword/crates/moru-longword/src/lib.rs" || fail "  … on a line of its own" "$(head -n5 "$tmp/moru-longword/crates/moru-longword/src/lib.rs")"
rm -rf "$tmp/moru-longword"
# An area: a letter, then letters or digits.
expect "new-member refuses an area starting with a digit" 2 "$src/scripts/new-member.sh" moru-2d "A member."
expect "new-member accepts digits after the first letter" 0 "$src/scripts/new-member.sh" moru-x2 "A member with a digit."
# new-member builds from the newest release (by version, v0.0.10 above
# v0.0.9), not from the working tree.
sed -i '/^## Scope$/d' "$src/skeleton/README.md"
expect "new-member ignores the working tree" 0 "$src/scripts/new-member.sh" moru-tree "A member."
rm -rf "$tmp/moru-tree"
git_ -C "$src" tag -a v0.0.9 -m "test release"
git_ -C "$src" commit -qam "chore: broken skeleton"
git_ -C "$src" tag -a v0.0.10 -m "test release"
expect "new-member refuses a release that fails check-structure" nonzero "$src/scripts/new-member.sh" moru-broken "A broken member."
if [[ ! -e "$tmp/moru-broken" ]]; then pass "failed new-member leaves nothing"; else fail "failed new-member leaves nothing"; fi
git -C "$src" tag -d v0.0.10 v0.0.9 >/dev/null
git -C "$src" reset -q --hard v0.0.1
for sub in for-each-ref clone; do
  expect "new-member: a failed 'git $sub' stops it" 2 env PATH="$failgit:$PATH" FAIL_GIT="$sub" "$src/scripts/new-member.sh" moru-gitfail "A member."
  if [[ ! -e "$tmp/moru-gitfail" ]] && ! compgen -G "$tmp/.new-member.*" >/dev/null; then pass "  … and leaves nothing"; else fail "  … and leaves nothing"; fi
done
git -C "$src" tag -d v0.0.1 >/dev/null
expect "new-member refuses a moru without a release" 1 "$src/scripts/new-member.sh" moru-none "A member."
[[ "$out" == *"no annotated release tag"* ]] || fail "  … says so" "$out"
git_ -C "$src" tag -a v0.0.1 -m "test release"

# just passes the arguments as data: shell syntax in them never runs.
# Short relative names: new-member wraps the description, and a long path in
# it would be split.
cd "$tmp"
expect "just new-member with shell syntax in the name" 2 just -f "$src/justfile" new-member "moru-x;touch pwned1" "A member."
d="A \$(touch pwned2) \`touch pwned3\` member."
expect "just new-member with shell syntax in the description" 0 just -f "$src/justfile" new-member moru-y "$d"
if [[ ! -e "$tmp/pwned1" && ! -e "$tmp/pwned2" && ! -e "$tmp/pwned3" ]]; then pass "just new-member runs no argument"; else fail "just new-member runs no argument"; fi
if grep -qF "$d" "$tmp/moru-y/crates/moru-y/Cargo.toml"; then pass "description written literally"; else fail "description written literally"; fi
rm -rf "$tmp/moru-y"
cd - >/dev/null

# --self: moru's own generated files.
expect "sync --check --self passes" 0 "$sync" --check --self
echo '*.bin binary' >>"$src/.gitattributes"
expect "sync --check --self: a line after the .gitattributes region is moru's own" 0 "$sync" --check --self
sed -i '2i # drift' "$src/.gitattributes"
expect "sync --check --self reports a drifted .gitattributes region" 1 "$sync" --check --self
git -C "$src" checkout -q -- .gitattributes
echo '/scratch' >>"$src/.gitignore"
expect "sync --check --self: a line after the .gitignore region is moru's own" 0 "$sync" --check --self
sed -i '2i # drift' "$src/.gitignore"
expect "sync --check --self reports a drifted .gitignore region" 1 "$sync" --check --self
git -C "$src" checkout -q -- .gitignore
# A region of moru's own whose template is gone stops --self, as in a member.
git -C "$src" rm -q .moru/templates/regions/llms.txt/llms-optional.md
cp "$src/llms.txt" "$tmp/llms.txt"
for mode in --check ""; do
  expect "sync ${mode:-(write)} --self: a region without its template" 1 "$sync" ${mode:+"$mode"} --self
  [[ "$out" == *"moru/llms.txt#llms-optional has no template"* ]] || fail "  … names it" "$out"
done
cmp -s "$src/llms.txt" "$tmp/llms.txt" || fail "  … and leaves llms.txt as it was"
git -C "$src" checkout -q HEAD -- .moru/templates/regions/llms.txt/llms-optional.md

# An upgrade: a later release changes a rule; the unedited copy is replaced.
reset_member
echo 'A rule added in the next release.' >>"$src/.moru/rules/code.md"
git_ -C "$src" commit -qam "docs: next rule"
git_ -C "$src" tag -a v0.0.3 -m "test release"
sed -i 's/^moru = .*/moru = v0.0.3/' "$m/moru.conf"
expect "sync upgrades a member to the next release" 0 "$sync" "$m"
grep -q 'A rule added in the next release.' "$m/.moru/rules/code.md" || fail "  … the copy is replaced"
expect "  … and check-moru passes" 0 "$m/.moru/scripts/check-moru.py"
# A release that drops a rule: the sync removes its copy, and check-moru
# passes before the removal is staged.
git -C "$m" add -A && git -C "$m" -c core.hooksPath=/dev/null commit -qm "chore: v0.0.3"
git_ -C "$src" rm -q .moru/rules/language.md
expect "sync refuses a dropped rule still imported by CLAUDE.md" 1 "$sync" --check "$m"
[[ "$out" == *"imports language.md, which .moru/rules/ does not have"* ]] || fail "  … names it" "$out"
sed -i '/^@\.moru\/rules\/language\.md$/d' "$src/.moru/templates/regions/CLAUDE.md/claude-rules.md"
git_ -C "$src" commit -qam "docs: drop a rule"
git_ -C "$src" tag -a v0.0.4 -m "test release"
sed -i 's/^moru = .*/moru = v0.0.4/' "$m/moru.conf"
expect "sync removes a dropped rule" 0 "$sync" "$m"
[[ ! -e "$m/.moru/rules/language.md" ]] || fail "  … the copy is gone"
expect "  … and check-moru passes before staging" 0 "$m/.moru/scripts/check-moru.py"

finish
