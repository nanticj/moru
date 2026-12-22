#!/usr/bin/env bash
# Regression tests of a repository without Rust (kind = plain or python in
# moru.conf): what sync copies into it, the checks that apply to it, and
# the moru.conf combinations refused.
# shellcheck source=lib.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

src="$tmp/moru"
copy_moru "$src"
sync="$src/scripts/sync.py"
p="$tmp/notes"

# A private Rust repository turned into a plain one: its Rust files go, and
# the next sync removes the Rust-only copies it does not get.
expect "a private repository to convert" 0 "$src/scripts/new-member.sh" --private "$p" "A private notes repository."
printf 'kind = plain\n' >>"$p/moru.conf"
expect "plain: a Cargo.toml left with its region is refused" 1 "$sync" "$p"
[[ "$out" == *"Cargo.toml#lints is left out of a repository without Rust (kind = plain)"* ]] || fail "  … says why" "$out"
rm -rf "$p/crates" "$p/Cargo.toml" "$p/Cargo.lock" "$p/deny.toml"
sed -i "s|^import '.moru/scripts/moru.just'$|import '.moru/scripts/moru-plain.just'|" "$p/justfile"
# The CLAUDE.md map drops the crates (check-refs.py).
sed -i -e '/^| `crates\//d' -e 's|\.moru/scripts/moru\.just|.moru/scripts/moru-plain.just|' "$p/CLAUDE.md"
expect "plain: sync" 0 "$sync" "$p"
for f in rustfmt.toml .moru/scripts/{check-deps.py,moru_patch.py,min-versions.sh,install-tools.sh,tools.txt,moru.just} \
  .moru/scripts/{fmt.sh,lint.sh,test.sh,test-flags.sh,coverage.sh,test-target.sh,mutants.sh,mutants-parts.sh,fuzz.sh,verify-release.sh} \
  .moru/scripts/{msrv.sh,gate-tool.sh,check-pushed.sh,cargo-metadata.py,semver.sh}; do
  [[ -e "$src/$f" || -e "$src/.moru/templates/$f" ]] || fail "plain: $f is a template"
  [[ ! -e "$p/$f" ]] || fail "plain: no $f"
done
for f in .moru/scripts/moru-plain.just .moru/scripts/moru-common.just .moru/scripts/formats.sh .moru/scripts/check-private.sh .moru/scripts/hooks/pre-push .moru/rules/code.md .moru/scripts/check-size.py; do
  [[ -f "$p/$f" ]] || fail "plain: $f copied"
done
grep -qE ' (Cargo|deny)\.toml#' "$p/.moru/MANIFEST" && fail "plain: no TOML regions in the MANIFEST"
expect "plain: sync --check passes" 0 "$sync" --check "$p"
expect "plain: check-moru passes" 0 bash -c "cd '$p' && .moru/scripts/check-moru.py"
mkdir -p "$p/fixtures/x"
printf '[lints.rust]\nunsafe_code = "allow"\n' >"$p/fixtures/x/Cargo.toml"
expect "plain: a Cargo.toml fixture is not a crate" 0 bash -c "cd '$p' && .moru/scripts/check-moru.py"
rm -r "$p/fixtures"
expect "plain: check-structure passes" 0 bash -c "cd '$p' && .moru/scripts/check-structure.py"
# A private repository's backlog has no prescribed headings.
cp "$p/docs/plans/backlog.md" "$tmp/backlog.md"
printf '# Backlog\n\n## Doing\n' >"$p/docs/plans/backlog.md"
expect "plain: a private backlog of its own shape passes" 0 bash -c "cd '$p' && .moru/scripts/check-structure.py"
mv "$tmp/backlog.md" "$p/docs/plans/backlog.md"
# core.hooksPath as git reads it: `~/` is the home directory.
# shellcheck disable=SC2088 # git expands it, not the shell
git_ -C "$p" config core.hooksPath "~/../notes/.moru/scripts/hooks"
expect "plain: hooks on by a path from ~/" 0 bash -c "cd '$p' && .moru/scripts/check-moru.py"
[[ "$out" != *"not enabled"* ]] || fail "  … no warning" "$out"
git_ -C "$p" config --unset core.hooksPath
expect "plain: the recipes load" 0 just --justfile "$p/justfile" --summary
[[ " $out " == *" verify "* && " $out " == *" sync-moru "* && " $out " != *" clippy"* && " $out " != *" doc "* ]] \
  || fail "plain: shared and plain recipes, no Rust ones" "$out"
git_ -C "$p" add -A
git_ -C "$p" commit -qm "chore: plain"
expect "plain: just verify" 0 just --justfile "$p/justfile" verify
# verify checks the repository's own recipes (.moru/rules/code.md#code).
printf '\nlong:\n    #!/usr/bin/env bash\n    set -euo pipefail\n    echo 1\n    echo 2\n    echo 3\n    echo 4\n' >>"$p/justfile"
git_ -C "$p" commit -qam "chore: long"
expect "plain: just verify fails a shebang recipe over the limit" 1 just --justfile "$p/justfile" verify
[[ "$out" == *"recipes: justfile: recipe 'long' has 6 lines"* ]] || fail "  … names the justfile and the recipe" "$out"
sed -i '$d' "$p/justfile"
git_ -C "$p" commit -qam "chore: short"
expect "plain: just verify passes one at the limit" 0 just --justfile "$p/justfile" verify
expect "plain: just verify-release records the commit for just release" 0 just --justfile "$p/justfile" verify-release
record="${XDG_CACHE_HOME:-$HOME/.cache}/moru/release-checks/$(git -C "$p" rev-parse HEAD)"
[[ -f "$record" ]] || fail "  … in the moru cache directory" "$out"

seq 501 | sed 's/^/# /' >"$p/long.py"
git_ -C "$p" add long.py
git_ -C "$p" commit -qm "chore: long script"
expect "plain: just verify fails a long Python file" 1 just --justfile "$p/justfile" verify
[[ "$out" == *"long.py has 501 lines, at most 500"* ]] || fail "  … names it" "$out"
git_ -C "$p" rm -q long.py
git_ -C "$p" commit -qm "chore: drop the long script"

# Back to Rust: a repository without a Cargo.toml must say it is plain.
sed -i '/^kind = plain$/d' "$p/moru.conf"
expect "rust without Cargo.toml is refused" 1 "$sync" "$p"
[[ "$out" == *"kind = plain"* ]] || fail "  … pointing at kind = plain" "$out"
printf 'kind = plain\n' >>"$p/moru.conf"

# setup in a plain repository needs no Rust tool.
stubs="$tmp/stubs"
mkdir -p "$stubs"
for c in git flock pgrep just uv shellcheck shfmt realpath dirname sed mkdir cat; do
  real="$(command -v "$c")" && ln -sf "$real" "$stubs/$c"
done
expect "plain: setup without Rust tools" 0 env PATH="$stubs" "$BASH" "$p/.moru/scripts/setup.sh"
[[ "$out" != *rustup* ]] || fail "  … and does not ask for them" "$out"

# A Python repository: a uv project at the root.
sed -i 's/^kind = plain$/kind = python/' "$p/moru.conf"
printf '[project]\nname = "notes"\nversion = "0.1.0"\nrequires-python = ">=3.8"\ndependencies = []\n' >"$p/pyproject.toml"
expect "python: check-structure without uv.lock" 1 bash -c "cd '$p' && .moru/scripts/check-structure.py"
[[ "$out" == *"missing uv.lock"* ]] || fail "  … names it" "$out"
(cd "$p" && uv lock -q --no-python-downloads)
expect "python: sync" 0 "$sync" "$p"
[[ -f "$p/.moru/scripts/moru-plain.just" && ! -e "$p/rustfmt.toml" ]] || fail "python: the plain recipes, no Rust copies"
expect "python: check-structure passes" 0 bash -c "cd '$p' && .moru/scripts/check-structure.py"
# The project's own target version does not reformat moru's scripts.
sed -i 's/^requires-python = .*/requires-python = ">=3.14"/' "$p/pyproject.toml"
expect "python: moru's scripts formatted under a py314 project" 0 bash -c "cd '$p' && .moru/scripts/formats.sh check"
sed -i 's/^requires-python = .*/requires-python = ">=3.8"/' "$p/pyproject.toml"
nouv="$tmp/nouv"
mkdir -p "$nouv"
for c in git bash sed grep dirname cat; do ln -sf "$(command -v "$c")" "$nouv/$c"; done
# A Python script cannot run without uv: env names it.
expect "python: check-structure without uv" 127 env PATH="$nouv" bash -c "cd '$p' && .moru/scripts/check-structure.py"
[[ "$out" == *"uv"* ]] || fail "  … names uv" "$out"
sed -i 's/^version = "0.1.0"/version = "0.2.0"/' "$p/pyproject.toml"
expect "python: a stale uv.lock fails" 1 bash -c "cd '$p' && .moru/scripts/check-structure.py"
[[ "$out" == *"uv.lock does not match pyproject.toml"* ]] || fail "  … says so" "$out"
sed -i 's/^version = "0.2.0"/version = "0.1.0"/; /^requires-python/d' "$p/pyproject.toml"
expect "python: no requires-python fails" 1 bash -c "cd '$p' && .moru/scripts/check-structure.py"
[[ "$out" == *"declares no requires-python"* ]] || fail "  … says so" "$out"
# setup syncs the environment from uv.lock. The link to the real uv is
# removed first: writing through it would overwrite the machine's uv.
realuv="$(readlink -f "$stubs/uv")"
rm -f "$stubs/uv"
# `uv run` (moru_conf.py) goes to the real uv.
# shellcheck disable=SC2016 # the stub's own variables
printf '#!/bin/sh\n[ "$1" = run ] && exec %s "$@"\necho "uv $*" >>"%s"\n' "$realuv" "$tmp/uv-calls" >"$stubs/uv"
chmod +x "$stubs/uv"
expect "python: setup" 0 env PATH="$stubs" "$BASH" "$p/.moru/scripts/setup.sh"
grep -q "^uv sync --locked --project " "$tmp/uv-calls" || fail "  … runs uv sync --locked" "$(cat "$tmp/uv-calls" 2>/dev/null)"
[[ "$out" != *rustup* ]] || fail "  … and asks for no Rust tool" "$out"

# A public member without Rust: the public documents, no crates.
q="$tmp/moru-docs"
expect "a public member to convert" 0 "$src/scripts/new-member.sh" moru-docs "A public documents repository."
rm -rf "$q/crates" "$q/Cargo.toml" "$q/Cargo.lock" "$q/deny.toml"
sed -i "s|^import '.moru/scripts/moru.just'$|import '.moru/scripts/moru-plain.just'|" "$q/justfile"
printf 'kind = plain\n' >>"$q/moru.conf"
expect "public plain: sync" 0 "$sync" "$q"
[[ -f "$q/LICENSE-MIT" && -f "$q/SECURITY.md" && ! -e "$q/rustfmt.toml" ]] || fail "  … the license and SECURITY.md, no Rust copies"
expect "public plain: check-structure passes" 0 bash -c "cd '$q' && .moru/scripts/check-structure.py"
[[ "$out" == *"(moru-docs)"* ]] || fail "  … named by its directory" "$out"
mv "$q/llms.txt" "$tmp/llms.txt"
expect "public plain: the public documents are still required" 1 bash -c "cd '$q' && .moru/scripts/check-structure.py"
[[ "$out" == *"missing llms.txt"* ]] || fail "  … names llms.txt" "$out"
mv "$tmp/llms.txt" "$q/llms.txt"
# A linked worktree, with no origin or manifest URL, is named by its main
# checkout's directory, not by its own (named for its branch).
git_ -C "$q" add -A && git_ -C "$q" commit -qm "chore: start"
git_ -C "$q" worktree add -q -b feat2 "$tmp/feat2"
expect "public plain: a linked worktree, named by its main checkout" 0 bash -c "cd '$tmp/feat2' && .moru/scripts/check-structure.py"
[[ "$out" == *"(moru-docs)"* ]] || fail "  … moru-docs" "$out"
expect "  … and by sync --check" 0 "$sync" --check "$tmp/feat2"
git_ -C "$q" worktree remove --force "$tmp/feat2"
git_ -C "$q" branch -q -D feat2
# A worktree of a bare repository or of a separate git directory, which
# know no checkout, is named by that directory, its .git suffix dropped.
# worktree_name <name> <git dir> <commit>
worktree_name() {
  git_ --git-dir="$2" remote remove origin 2>/dev/null || true
  git_ --git-dir="$2" worktree add -q -b feat3 "$tmp/feat3" "$3"
  expect "$1" 0 bash -c "source '$tmp/feat3/.moru/scripts/moru-conf.sh' && repo_name '$tmp/feat3'"
  [[ "$out" == moru-docs ]] || fail "  … is moru-docs" "$out"
  git_ --git-dir="$2" worktree remove --force "$tmp/feat3"
}
git_ clone -q --bare "$q" "$tmp/bare/moru-docs.git"
worktree_name "repo_name of a worktree of a bare repository" "$tmp/bare/moru-docs.git" HEAD
mkdir -p "$tmp/gitdirs" && git_ init -q --separate-git-dir "$tmp/gitdirs/moru-docs" "$tmp/sep"
git_ -C "$tmp/sep" fetch -q "$q" HEAD
worktree_name "repo_name of a worktree of a separate git directory" "$tmp/gitdirs/moru-docs" FETCH_HEAD
rm -rf "$tmp/bare" "$tmp/gitdirs" "$tmp/sep"
# A copy under another directory name (a worktree) is named by its origin.
cp -r "$q" "$tmp/wt-plain"
git_ -C "$tmp/wt-plain" remote add origin https://github.com/nanticj/moru-docs.git
expect "public plain: a renamed copy, named by its origin" 0 bash -c "cd '$tmp/wt-plain' && .moru/scripts/check-structure.py"
[[ "$out" == *"(moru-docs)"* ]] || fail "  … moru-docs" "$out"
# `git clone . <dir>` records the origin as <path>/. (a review's scratch
# clone): named by that path.
git_ -C "$tmp/wt-plain" remote set-url origin "$q/."
expect "public plain: a clone of '.', named by its origin's path" 0 bash -c "cd '$tmp/wt-plain' && .moru/scripts/check-structure.py"
[[ "$out" == *"(moru-docs)"* ]] || fail "  … moru-docs" "$out"
for origin in "$q/sub/.." "$q/.git" "file://$q/."; do
  [[ "$origin" != */sub/.. ]] || mkdir -p "$q/sub"
  git_ -C "$tmp/wt-plain" remote set-url origin "$origin"
  expect "public plain: origin $origin, named by the directory" 0 bash -c "cd '$tmp/wt-plain' && .moru/scripts/check-structure.py"
  [[ "$out" == *"(moru-docs)"* ]] || fail "  … moru-docs" "$out"
done
rmdir "$q/sub"
git_ -C "$tmp/wt-plain" remote set-url origin https://github.com/nanticj/moru-docs.git
mkdir "$tmp/wt-plain/sub"
expect "repo_name of a directory inside a repository" 0 bash -c "source '$tmp/wt-plain/.moru/scripts/moru-conf.sh' && repo_name '$tmp/wt-plain/sub'"
[[ "$out" == sub ]] || fail "  … is its own name, not the outer origin's" "$out"
sed -i 's/^kind = plain$/kind = python/' "$q/moru.conf"
printf '[project]\nname = "moru-docs"\nversion = "0.1.0"\ndescription = "A public documents repository."\nrequires-python = ">=3.8"\ndependencies = []\n\n[project.urls]\nRepository = "https://github.com/nanticj/moru-docs"\n' >"$q/pyproject.toml"
(cd "$q" && uv lock -q --no-python-downloads)
expect "public python: check-structure passes" 0 bash -c "cd '$q' && .moru/scripts/check-structure.py"
# A copy under another directory name keeps the name of its URL, in sync
# and in the checks alike.
cp -r "$q" "$tmp/wt-python"
rm -f "$tmp/wt-python/SECURITY.md"
expect "public python: sync a renamed copy" 0 "$sync" "$tmp/wt-python"
security="$(cat "$tmp/wt-python/SECURITY.md")"
[[ "$security" == *moru-docs* && "$security" != *wt-python* ]] || fail "  … SECURITY.md names moru-docs" "$security"
expect "public python: check-structure in a renamed copy" 0 bash -c "cd '$tmp/wt-python' && .moru/scripts/check-structure.py"
[[ "$out" == *"(moru-docs)"* ]] || fail "  … names moru-docs" "$out"
sed -i 's/^name = .*/name = "moru-other"/' "$q/pyproject.toml"
expect "public python: the project name is checked" 1 bash -c "cd '$q' && .moru/scripts/check-structure.py"
[[ "$out" == *"[project] name must be 'moru-docs'"* ]] || fail "  … says so" "$out"
sed -i 's/^name = .*/name = "moru-docs"/' "$q/pyproject.toml"
sed -i 's/^description = .*/description = "Another sentence."/' "$q/pyproject.toml"
(cd "$q" && uv lock -q --no-python-downloads)
expect "public python: the description in pyproject.toml is checked" 1 bash -c "cd '$q' && .moru/scripts/check-structure.py"
[[ "$out" == *"pyproject.toml: description differs"* ]] || fail "  … names pyproject.toml" "$out"
expect "public python: check-version with the same version" 0 bash -c "cd '$q' && .moru/scripts/check-version.py"
sed -i 's/^version = "0.1.0"/version = "0.2.0"/' "$q/pyproject.toml"
expect "public python: a version that differs from CHANGELOG.md" 1 bash -c "cd '$q' && .moru/scripts/check-version.py"
[[ "$out" == *"pyproject.toml [project] version is '0.2.0'"* ]] || fail "  … says so" "$out"

# Refused combinations.
conf "visibility = private" "kind = plain" "skip = docs  # no API"
expect "skip = docs with kind = plain is refused" 2 bash -c "cd '$p' && .moru/scripts/moru_conf.py shell ."
conf "visibility = private" "kind = plain" "skip = deps-default  # x"
expect "skip = deps-default with kind = plain is refused" 2 bash -c "cd '$p' && .moru/scripts/moru_conf.py shell ."
conf "visibility = private" "kind = plain" "skip = size  # generated tables"
expect "skip = size with kind = plain is accepted" 0 bash -c "cd '$p' && .moru/scripts/check-size.py"
[[ "$out" == *"size skipped (moru.conf: generated tables)"* ]] || fail "  … and names its reason" "$out"
conf "visibility = private" "kind = python" "skip = docs  # no API"
expect "skip = docs with kind = python is refused" 2 bash -c "cd '$p' && .moru/scripts/moru_conf.py shell ."
conf "kind = go"
expect "an unknown kind is refused" 2 bash -c "cd '$p' && .moru/scripts/moru_conf.py shell ."

finish
