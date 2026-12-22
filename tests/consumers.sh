#!/usr/bin/env bash
# Regression tests of moru.conf (.moru/scripts/moru_conf.py): a private
# repository from `new-member.sh --private`, a pinned moru release, and the
# checks a repository may skip.
# shellcheck source=lib.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

src="$tmp/moru"
copy_moru "$src"
sync="$src/scripts/sync.py"
# commit_p: record the fixture's state, as a member commits a sync before
# the next one (sync.py refuses uncommitted changes).
commit_p() { git -C "$p" add -A && git -C "$p" -c core.hooksPath=/dev/null commit -qm "chore: sync" --allow-empty; }
p="$tmp/app"

expect "--private refuses a missing parent directory" 2 "$src/scripts/new-member.sh" --private "$tmp/nope/app" "A demo."
[[ "$out" == *"does not exist"* ]] || fail "--private: names the missing parent" "$out"
expect "--private refuses a path inside moru" 2 "$src/scripts/new-member.sh" --private "$src/app" "A demo."
# With several tags, column.ui would print them on one line.
for t in v0.0.0-a v0.0.0; do git_ -C "$src" tag -a "$t" -m "test release"; done
expect "new-member --private: column.ui does not hide the release tags" 0 env GIT_CONFIG_COUNT=1 \
  GIT_CONFIG_KEY_0=column.ui GIT_CONFIG_VALUE_0=always "$src/scripts/new-member.sh" --private "$tmp/columns" "A demo."
grep -qx 'moru = v0.0.1' "$tmp/columns/moru.conf" || fail "  … and pins the newest release" "$(cat "$tmp/columns/moru.conf")"
git -C "$src" tag -d v0.0.0-a v0.0.0 >/dev/null
rm -rf "$tmp/columns"
# git's hint about the first branch's name is not printed.
branch="$(git -C "$src" symbolic-ref --short HEAD)"
git_ -C "$src" checkout -q --detach
expect "new-member from a moru checkout on no branch" 0 "$src/scripts/new-member.sh" moru-detached "A member."
[[ "$out" != *"hint:"* ]] || fail "  … prints no hint of git's" "$out"
git_ -C "$src" checkout -q "$branch"
expect "new-member --private creates a repository" 0 "$src/scripts/new-member.sh" --private "$p" \
  "A private demonstration application."
for f in LICENSE-MIT LICENSE-APACHE SECURITY.md llms.txt; do
  [[ ! -e "$p/$f" ]] || fail "private: no $f"
done
grep -q '^publish = false$' "$p/crates/app/Cargo.toml" || fail "private: crate never published"
grep -q 'moru:' "$p/README.md" && fail "private: README.md has no moru regions"
grep -qx 'visibility = private' "$p/moru.conf" || fail "private: moru.conf written"
grep -qx 'moru = v0.0.1' "$p/moru.conf" || fail "private: pins the newest release"
grep -qE '^[|] .moru.conf. [|]' "$p/CLAUDE.md" || fail "private: CLAUDE.md maps moru.conf"
grep -qE 'llms.txt|SECURITY.md|LICENSE-|published library' "$p/CLAUDE.md" && fail "private: CLAUDE.md maps no public document"
expect "private: check-structure passes" 0 bash -c "cd '$p' && .moru/scripts/check-structure.py"
[[ "$out" == *"(app, private)"* ]] || fail "private: check-structure says private" "$out"
# A private repository's CLAUDE.md title is free, but is a title.
cp "$p/CLAUDE.md" "$tmp/claude.md"
sed -i '1s/.*/# Any name/' "$p/CLAUDE.md"
expect "private: a CLAUDE.md title of any name passes" 0 bash -c "cd '$p' && .moru/scripts/check-structure.py"
sed -i '1s/.*/Any name/' "$p/CLAUDE.md"
expect "private: a CLAUDE.md without its title is refused" 1 bash -c "cd '$p' && .moru/scripts/check-structure.py"
[[ "$out" == *"CLAUDE.md: first line must be a '# <name>' title"* ]] || fail "  … says so" "$out"
cp "$tmp/claude.md" "$p/CLAUDE.md"
cp -a "$p" "$tmp/app-copy"
expect "private: a copy under another name passes" 0 bash -c "cd '$tmp/app-copy' && .moru/scripts/check-structure.py"
rm -rf "$tmp/app-copy"
expect "private: sync again writes nothing" 0 "$sync" "$p"
[[ "$out" == *"(0 of "* ]] || fail "private: second sync writes nothing" "$out"
expect "private: check-moru passes" 0 bash -c "cd '$p' && .moru/scripts/check-moru.py"
# A private repository's own pages may be wider; their paths are still read.
printf 'notes/** moru-width=own\n' >>"$p/.gitattributes"
mkdir "$p/notes"
printf 'See [it](../docs/gone.md).\n' >"$p/notes/page.md"
expect "private: moru-width=own passes check-structure" 0 bash -c "cd '$p' && .moru/scripts/check-structure.py"
expect "private: a moru-width=own page's paths are read" 1 bash -c "cd '$p' && .moru/scripts/check-refs.py"
[[ "$out" == *"docs/gone.md"* ]] || fail "  … names the path" "$out"
sed -i '/moru-width=own$/d' "$p/.gitattributes"
rm -r "$p/notes"
cp "$p/moru.conf" "$tmp/moru.conf.good"
echo "kind = cobol" >>"$p/moru.conf"
expect "check-moru: a malformed moru.conf" 2 bash -c "cd '$p' && .moru/scripts/check-moru.py"
[[ "$out" == *"kind"* ]] || fail "  … names the setting" "$out"
cp "$tmp/moru.conf.good" "$p/moru.conf"
# Hooks are not part of a clone: check-moru warns while they are off, and
# setup --hooks enables only them.
git -C "$p" config --unset core.hooksPath || true
expect "hooks off: check-moru warns" 0 bash -c "cd '$p' && .moru/scripts/check-moru.py"
[[ "$out" == *"hooks are not enabled; run 'just hooks'"* ]] || fail "  … says so" "$out"
expect "setup --hooks enables them" 0 bash -c "cd '$p' && XDG_CONFIG_HOME='$tmp/xdg-hooks' .moru/scripts/setup.sh --hooks"
[[ ! -e "$tmp/xdg-hooks" ]] || fail "  … without writing the limits file"
[[ "$(git -C "$p" config core.hooksPath)" == .moru/scripts/hooks ]] || fail "  … core.hooksPath set"
[[ "$out" != *rustup* && "$out" != *"not found"* ]] || fail "  … and nothing else" "$out"
expect "hooks on: check-moru is quiet" 0 bash -c "cd '$p' && .moru/scripts/check-moru.py"
[[ "$out" != *"not enabled"* ]] || fail "  … no warning" "$out"
git -C "$p" config core.hooksPath "$p/.moru/scripts/hooks"
expect "hooks on by an absolute path: quiet" 0 bash -c "cd '$p' && .moru/scripts/check-moru.py"
[[ "$out" != *"not enabled"* ]] || fail "  … no warning" "$out"
git -C "$p" config core.hooksPath .moru/scripts/hooks
sed -i '/^publish = false$/d' "$p/crates/app/Cargo.toml"
expect "private: a publishable crate is refused" 1 bash -c "cd '$p' && .moru/scripts/check-structure.py"
echo 'publish = false' >>"$p/crates/app/Cargo.toml"
expect "private: publish = false outside [package] is refused" 1 bash -c "cd '$p' && .moru/scripts/check-structure.py"
sed -i '$d; s/^\[package\]$/[package]\npublish = false/' "$p/crates/app/Cargo.toml"
expect "private: publish = false under [package] passes" 0 bash -c "cd '$p' && .moru/scripts/check-structure.py"
# Inherited from [workspace.package], as cargo reads it.
sed -i 's/^publish = false$/publish.workspace = true/' "$p/crates/app/Cargo.toml"
sed -i 's/^\[workspace\.package\]$/&\npublish = false/' "$p/Cargo.toml"
expect "private: publish = false inherited from the workspace passes" 0 bash -c "cd '$p' && .moru/scripts/check-structure.py"
sed -i 's/^publish = false$/publish = true/' "$p/Cargo.toml"
expect "private: publish = true inherited from the workspace is refused" 1 bash -c "cd '$p' && .moru/scripts/check-structure.py"
sed -i '/^publish = true$/d' "$p/Cargo.toml"
sed -i 's/^publish.workspace = true$/publish = false/' "$p/crates/app/Cargo.toml"
expect "private: cargo deny accepts the unlicensed crate" 0 \
  bash -c "cd '$p' && cargo deny --offline --locked check licenses"

# Private terms keep names off the public record; a private repository is
# still scanned for everything else.
echo zorblax >"$HOME/.config/moru/private-terms.txt"
echo "zorblax runs here" >"$p/notes.txt"
git -C "$p" add notes.txt
expect "private: an unstaged moru.conf does not turn the terms off" 1 bash -c "cd '$p' && .moru/scripts/check-private.sh"
git -C "$p" add moru.conf
expect "private: a private term passes" 0 bash -c "cd '$p' && .moru/scripts/check-private.sh"
# A push is scanned with the moru.conf of the commits pushed, not the index.
git -C "$p" rm -q --cached moru.conf
git -C "$p" -c core.hooksPath=/dev/null commit -qm "chore: public start"
git -C "$p" add moru.conf
expect "private: a staged moru.conf does not cover a public commit's push" 1 \
  bash -c "cd '$p' && .moru/scripts/check-private.sh --commits HEAD"
printf 'see %s\n' "$(printf '%s' '/home/')someone" >"$p/notes.txt"
git -C "$p" add notes.txt
expect "private: a home path still fails" 1 bash -c "cd '$p' && .moru/scripts/check-private.sh"
git -C "$p" rm -qf notes.txt
: >"$HOME/.config/moru/private-terms.txt"

# A sync is a change of its own: uncommitted edits to tracked files other
# than moru.conf stop it; untracked files do not.
git -C "$p" add -A
git -C "$p" -c core.hooksPath=/dev/null commit -qm "chore: before the sync"
echo "# draft" >>"$p/docs/rules.md"
expect "sync refuses uncommitted changes" 1 "$sync" "$p"
[[ "$out" == *"uncommitted changes to files the sync does not write"*"docs/rules.md"* ]] || fail "  … and names them" "$out"
# The advice must undo a staged change too.
[[ "$out" == *"git restore --staged --worktree -- <path>"* ]] || fail "  … and says how to restore a staged one" "$out"
git -C "$p" checkout -q -- docs/rules.md
# A submodule moved to another commit is a change too, whatever
# diff.ignoreSubmodules says.
git_ init -q "$p/lib" && git_ -C "$p/lib" commit -q --allow-empty -m "chore: a"
git_ -C "$p" add lib 2>/dev/null && git_ -C "$p" commit -qm "chore: a gitlink"
git_ -C "$p/lib" commit -q --allow-empty -m "chore: b"
git_ -C "$p" config diff.ignoreSubmodules all
expect "sync refuses a moved submodule under diff.ignoreSubmodules=all" 1 "$sync" "$p"
[[ "$out" == *"uncommitted changes to files the sync does not write"*"lib"* ]] || fail "  … and names it" "$out"
git_ -C "$p" config --unset diff.ignoreSubmodules
# So is a change to a file it tracks; an untracked file in it is not.
git_ -C "$p/lib" checkout -q HEAD~
: >"$p/lib/built.o"
expect "sync takes a submodule holding only an untracked file" 0 env GIT_CONFIG_PARAMETERS="'status.showUntrackedFiles=all'" "$sync" "$p"
git_ -C "$p/lib" add built.o
expect "sync refuses a submodule with a tracked file changed" 1 env GIT_CONFIG_PARAMETERS="'diff.ignoreSubmodules=all'" "$sync" "$p"
git_ -C "$p" rm -q --cached lib && rm -rf "${p:?}/lib" && git_ -C "$p" commit -qm "chore: no gitlink"
# Changes to the files the sync writes are allowed: a sync not yet
# committed, a generated copy removed (adoption).
echo 'skip = docs  # no API outside this repository' >>"$p/moru.conf"
expect "sync with a changed moru.conf" 0 env GIT_LITERAL_PATHSPECS=1 "$sync" "$p"
sed -i '/^skip = docs/d' "$p/moru.conf"
rm "$p/rustfmt.toml"
expect "sync again before the first is committed, a copy removed" 0 env GIT_LITERAL_PATHSPECS=1 "$sync" "$p"
git -C "$p" diff --quiet || fail "  … back to the committed state" "$(git -C "$p" status --short)"
# What the sync removed, or asked to be removed, is its own change too.
printf 'old\n' >"$p/OLD.md"
printf 'keep\n<!-- >>> moru:old -->\nx\n<!-- <<< moru:old -->\n' >"$p/NOTES.md"
printf '%s OLD.md\n0000 NOTES.md#old\n' "$(sha256sum <"$p/OLD.md" | cut -d' ' -f1)" >>"$p/.moru/MANIFEST"
git -C "$p" add -A
git -C "$p" -c core.hooksPath=/dev/null commit -qm "chore: an older moru"
expect "a stale region blocks the sync" 1 "$sync" "$p"
printf 'keep\n' >"$p/NOTES.md"
expect "sync once the region is removed, before committing" 0 "$sync" "$p"
[[ ! -e "$p/OLD.md" ]] || fail "  … removes the stale copy" "$out"
expect "sync again before committing" 0 "$sync" "$p"
git -C "$p" add -A
git -C "$p" -c core.hooksPath=/dev/null commit -qm "chore: sync"
rm "$p/NOTES.md"
git -C "$p" -c core.hooksPath=/dev/null commit -qam "chore: no notes"
echo draft >"$p/untracked.txt"

# A pinned release: synced only from that tag, and the copies record it.
sed -i 's/^moru = .*/moru = v9.9.9/' "$p/moru.conf"
expect "pinned: check-moru fails before a sync from the tag" 1 bash -c "cd '$p' && .moru/scripts/check-moru.py"
expect "pinned: sync from another moru is refused" 1 "$sync" "$p"
[[ "$out" == *"follows moru v9.9.9"* ]] || fail "pinned: refusal names the pin" "$out"
git_ -C "$src" tag -a v9.9.9 -m "test release"
expect "pinned: sync from the tag" 0 "$sync" "$p"
rm "$p/untracked.txt"
grep -q '^# source moru@[0-9a-f]* v9.9.9$' "$p/.moru/MANIFEST" || fail "pinned: MANIFEST records the tag"
expect "pinned: check-moru passes" 0 bash -c "cd '$p' && .moru/scripts/check-moru.py"
# sync-moru fetches the pinned release from GitHub; here the URL is
# redirected to the local copy.
fetch=(env GIT_CONFIG_COUNT=1 "GIT_CONFIG_KEY_0=url.file://$src.insteadOf"
  "GIT_CONFIG_VALUE_0=https://github.com/nanticj/moru.git")
commit_p
expect "pinned: just sync-moru fetches the tag" 0 "${fetch[@]}" just --justfile "$p/justfile" sync-moru
[[ "$out" == *"moru@"*"(0 of "* ]] || fail "pinned: sync-moru synced from the tag" "$out"
expect "pinned: sync-moru from a subdirectory syncs the root" 0 \
  "${fetch[@]}" bash -c "cd '$p/docs' && ../.moru/scripts/sync-moru.sh"
[[ "$out" == *"moru@"*"(0 of "* ]] || fail "  … from the tag" "$out"
expect "pinned: sync-moru under GIT_DIR, as in a git hook, syncs the root" 0 \
  "${fetch[@]}" GIT_DIR="$p/.git" bash -c "cd '$p/docs' && ../.moru/scripts/sync-moru.sh"

# skip = docs (private only): the lints region leaves missing_docs out, and
# check-moru fails while the region does not match moru.conf.
echo 'skip = docs  # no API outside this repository' >>"$p/moru.conf"
expect "skip docs: check-moru fails before a sync" 1 bash -c "cd '$p' && .moru/scripts/check-moru.py"
[[ "$out" == *"skip = docs: yes; missing_docs off in the region: no"* ]] || fail "  … says why" "$out"
expect "skip docs: sync" 0 "$sync" "$p"
grep -q '^missing_docs' "$p/Cargo.toml" && fail "skip docs: missing_docs left out of the region"
grep -qx '# missing_docs: off (moru.conf: skip = docs)' "$p/Cargo.toml" || fail "skip docs: the region says so"
expect "skip docs: check-moru passes" 0 bash -c "cd '$p' && .moru/scripts/check-moru.py"
expect "skip docs: sync --check passes" 0 "$sync" --check "$p"
commit_p
sed -i '/^skip = docs/d' "$p/moru.conf"
expect "skip docs removed: check-moru fails" 1 bash -c "cd '$p' && .moru/scripts/check-moru.py"
expect "skip docs removed: sync" 0 "$sync" "$p"
grep -qx 'missing_docs = "warn"' "$p/Cargo.toml" || fail "skip docs removed: the lint is back"
expect "skip docs removed: check-moru passes" 0 bash -c "cd '$p' && .moru/scripts/check-moru.py"

# Skips need a known check and a reason; malformed files stop every check.
conf "skip = size  # generated tables"
expect "skip with a reason" 0 bash -c "cd '$p' && .moru/scripts/check-size.py"
[[ "$out" == *"size skipped (moru.conf: generated tables)"* ]] || fail "skip names its reason" "$out"
conf "skip = version  # tested elsewhere"
expect "skip = version turns check-version off" 0 bash -c "cd '$p' && .moru/scripts/check-version.py"
[[ "$out" == *"version skipped"* ]] || fail "  … and names it" "$out"
conf "skip = docs  # no API"
expect "skip docs in a public repository is refused" 2 bash -c "cd '$p' && .moru/scripts/check-size.py"
[[ "$out" == *"skip = docs needs visibility = private"* ]] || fail "  … says why" "$out"
conf "skip = size"
expect "skip without a reason is refused" 2 bash -c "cd '$p' && .moru/scripts/check-size.py"
conf "skip = size  # one" "skip = size  # two"
expect "a check skipped twice is refused" 2 bash -c "cd '$p' && .moru/scripts/check-size.py"
[[ "$out" == *"'skip = size' is set twice"* ]] || fail "  … says so" "$out"
conf "skip = lints  # no"
expect "a check that cannot be skipped is refused" 2 bash -c "cd '$p' && .moru/scripts/check-size.py"
conf "moru = 0.1.0"
expect "a pin that is not a release tag is refused" 2 bash -c "cd '$p' && .moru/scripts/check-size.py"
conf "colour = red"
expect "an unknown key is refused" 2 bash -c "cd '$p' && .moru/scripts/check-size.py"
conf "visibility = private" "visibility = public"
expect "a key set twice is refused" 2 bash -c "cd '$p' && .moru/scripts/check-size.py"
# A malformed line is named with what to write instead.
conf "kind = rust, python"
expect "a value holding a space is refused" 2 bash -c "cd '$p' && .moru/scripts/check-size.py"
[[ "$out" == *"moru.conf:1: a value holds no space, got kind = 'rust, python': a list is written without spaces"* ]] || fail "  … says what to write" "$out"
printf '\xef\xbb\xbfvisibility = public\n' >"$p/moru.conf"
expect "a byte-order mark is refused" 2 bash -c "cd '$p' && .moru/scripts/check-size.py"
[[ "$out" == *"moru.conf:1: starts with a byte-order mark (U+FEFF)"* ]] || fail "  … says so" "$out"
# The values the bash scripts get from moru_conf.py, whatever the line
# endings and the characters of a reason.
# shellcheck disable=SC2016 # a literal $(…) the parser must not run
printf 'visibility = private\r\nskip = size  # it'"'"'s $(touch pwned) # two \r\nguard_nice = 7' >"$p/moru.conf"
expect "CRLF, no final newline, a reason with quotes and #" 0 bash -c \
  "source '$p/.moru/scripts/moru-conf.sh' && moru_conf '$p' && printf '%s|' \"\$conf_visibility\" \"\${conf_skip[size]}\" \"\$conf_guard_nice\" \"\$conf_kind\""
[[ "$out" == "private|it's \$(touch pwned) # two|7|rust|" && ! -e "$p/pwned" ]] || fail "  … read as written, nothing run" "$out"
expect "a CDPATH set in the shell" 0 bash -c "cd '$p' && CDPATH=.:/usr && source .moru/scripts/moru-conf.sh && moru_conf ."
mkdir -p "$tmp/silent-uv"
printf '#!/bin/sh\nexit 0\n' >"$tmp/silent-uv/uv"
chmod +x "$tmp/silent-uv/uv"
expect "a uv that runs nothing" 2 env PATH="$tmp/silent-uv:$PATH" bash -c "cd '$p' && source .moru/scripts/moru-conf.sh && moru_conf ."
[[ "$out" == *"printed no settings"* ]] || fail "  … is named" "$out"

# kind = rust,python: a Rust repository with a Python project in the
# directory `python` names; the first language is at the root.
for bad in ../lab /lab .venv lab/ Lab; do
  conf "visibility = private" "kind = rust,python" "python = $bad"
  expect "python = $bad is refused" 2 bash -c "cd '$p' && .moru/scripts/check-size.py"
  [[ "$out" == *"must be a relative path of lowercase names"* ]] || fail "  … says why" "$out"
done
for kind in rust plain python; do
  conf "visibility = private" "kind = $kind" "python = lab"
  expect "python = <dir> with kind = $kind is refused" 2 bash -c "cd '$p' && .moru/scripts/check-size.py"
  [[ "$out" == *"is for python listed after the first language"* ]] || fail "  … says why" "$out"
done
conf "visibility = private" "kind = rust,python"
expect "kind = rust,python without python = <dir> is refused" 2 bash -c "cd '$p' && .moru/scripts/check-size.py"
[[ "$out" == *"needs python = <dir>"* ]] || fail "  … says why" "$out"
for kind in rust,rust plain,rust rust,plain rust+python "rust, python"; do
  conf "visibility = private" "kind = $kind" "python = lab"
  expect "kind = $kind is refused" 2 bash -c "cd '$p' && .moru/scripts/check-size.py"
done
conf "visibility = private" "kind = python,python" "python = lab"
expect "kind = python,python is refused" 2 bash -c "cd '$p' && .moru/scripts/check-size.py"
[[ "$out" == *"lists a language twice"* ]] || fail "  … says so" "$out"
conf "visibility = private" "kind = rust,plain"
expect "kind = rust,plain is refused" 2 bash -c "cd '$p' && .moru/scripts/check-size.py"
[[ "$out" == *"plain means no language and stands alone"* ]] || fail "  … says so" "$out"
conf "visibility = private" "kind = python,rust" "python = lab"
expect "kind = python,rust is refused" 2 bash -c "cd '$p' && .moru/scripts/check-size.py"
[[ "$out" == *"rust comes first"* ]] || fail "  … says rust comes first" "$out"
conf "visibility = private" "kind = rust,python" "python = research/lab" "skip = min-versions  # no users"
expect "kind = rust,python: the bash scripts get Rust and the directory" 0 bash -c \
  "source '$p/.moru/scripts/moru-conf.sh' && moru_conf '$p' && printf '%s|' \"\$conf_rust\" \"\$conf_python\""
[[ "$out" == "yes|research/lab|" ]] || fail "  … as written, a Rust-only skip allowed" "$out"
conf "visibility = private" "kind = python"
expect "kind = python: the bash scripts get the root, no Rust" 0 bash -c \
  "source '$p/.moru/scripts/moru-conf.sh' && moru_conf '$p' && printf '%s|' \"\$conf_rust\" \"\$conf_python\""
[[ "$out" == "|.|" ]] || fail "  … as ." "$out"
conf "visibility = private" "kind = rust,python" "python = research/lab"
expect "python = <dir>: check-structure without the project" 1 bash -c "cd '$p' && .moru/scripts/check-structure.py"
[[ "$out" == *"missing research/lab/pyproject.toml"* && "$out" == *"missing research/lab/uv.lock"* ]] || fail "  … names both files" "$out"
mkdir -p "$p/research/lab"
printf '[project]\nname = "lab"\nversion = "0.3.0"\nrequires-python = ">=3.8"\ndependencies = []\n' >"$p/research/lab/pyproject.toml"
(cd "$p/research/lab" && uv lock -q --no-python-downloads)
expect "python = <dir>: check-structure passes" 0 bash -c "cd '$p' && .moru/scripts/check-structure.py"
mv "$p/research/lab" "$tmp/outside-lab"
ln -s "$tmp/outside-lab" "$p/research/lab"
expect "python = <dir>: a link out of the repository fails" 1 bash -c "cd '$p' && .moru/scripts/check-structure.py"
[[ "$out" == *"leads outside the repository"* ]] || fail "  … says so" "$out"
rm "$p/research/lab"
mv "$tmp/outside-lab" "$p/research/lab"
sed -i 's/^version = "0.3.0"/version = "0.4.0"/' "$p/research/lab/pyproject.toml"
expect "python = <dir>: a stale uv.lock fails" 1 bash -c "cd '$p' && .moru/scripts/check-structure.py"
[[ "$out" == *"research/lab/uv.lock does not match research/lab/pyproject.toml"* ]] || fail "  … names the project's files" "$out"
sed -i '/^requires-python/d' "$p/research/lab/pyproject.toml"
expect "python = <dir>: no requires-python fails" 1 bash -c "cd '$p' && .moru/scripts/check-structure.py"
[[ "$out" == *"research/lab/pyproject.toml declares no requires-python"* ]] || fail "  … says so" "$out"
rm -r "$p/research"

# --private refuses a release whose CLAUDE.md map its edits do not know.
sed -i 's/| The published library crate |/| The published crate |/' "$src/skeleton/CLAUDE.md"
git_ -C "$src" commit -qam "chore: renamed map row"
git_ -C "$src" tag -a v10.0.0 -m "test release"
expect "--private refuses unknown public map rows" 1 "$src/scripts/new-member.sh" --private "$tmp/app2" "A demo."
[[ "$out" == *"still lists public documents"* && ! -e "$tmp/app2" ]] || fail "  … says so and leaves nothing" "$out"

finish
