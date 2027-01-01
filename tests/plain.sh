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
for f in rustfmt.toml .moru/scripts/{check-deps.py,moru_patch.py,min-versions.sh,moru.just} \
  .moru/scripts/{lint.sh,test.sh,test-flags.sh,test-target.sh,mutants.sh,mutants-parts.sh,fuzz.sh} \
  .moru/scripts/{msrv.sh,check-pushed.sh,cargo-metadata.py,semver.sh}; do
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
record="$HOME/.cache/moru/release-checks/$(git -C "$p" rev-parse HEAD)"
[[ -f "$record" ]] || fail "  … in the moru cache directory" "$out"
# `just fmt <file>` formats the one file named, read from the directory just
# was run in, in a repository without Rust too.
printf 'One.  \n' | tee "$p/docs/loose.md" >"$p/docs/other.md"
expect "plain: just fmt <file> from a subdirectory" 0 env -C "$p/docs" just fmt loose.md
[[ "$(cat "$p/docs/loose.md")" == "One." ]] || fail "  … formats it" "$(cat -A "$p/docs/loose.md")"
[[ "$(cat "$p/docs/other.md")" == "One.  " ]] || fail "  … and no other file" "$(cat -A "$p/docs/other.md")"
rm "$p/docs/loose.md" "$p/docs/other.md"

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
norust="$(path_without rustup cargo rustc gcc g++)"
# The tools it installs are there already.
mkdir -p "$HOME/.local/bin"
for c in just shellcheck shfmt; do ln -sf "$(command -v "$c")" "$HOME/.local/bin/$c"; done
expect "plain: setup without Rust tools" 0 env PATH="$norust" "$BASH" "$p/.moru/scripts/setup.sh"
[[ "$out" == *"shfmt "*" already installed"* && "$out" != *rustup* && "$out" != *cargo-* ]] || fail "  … checks the others and does not ask for them" "$out"

# A Python repository: a uv project at the root.
sed -i 's/^kind = plain$/kind = python/' "$p/moru.conf"
printf '[project]\nname = "notes"\nversion = "0.1.0"\nrequires-python = ">=3.8"\ndependencies = []\n' >"$p/pyproject.toml"
expect "python: check-structure without uv.lock" 1 bash -c "cd '$p' && .moru/scripts/check-structure.py"
[[ "$out" == *"missing uv.lock"* ]] || fail "  … names it" "$out"
(cd "$p" && uv lock -q --no-python-downloads)
expect "python: sync" 0 "$sync" "$p"
[[ -f "$p/.moru/scripts/moru-plain.just" && ! -e "$p/rustfmt.toml" ]] || fail "python: the plain recipes, no Rust copies"
expect "python: check-structure passes" 0 bash -c "cd '$p' && .moru/scripts/check-structure.py"
# Its tests need pytest, at a version whose limit per test ends a hanging one.
python_test() { env -C "$p" MORU_GUARDED=1 .moru/scripts/python-project.sh test; }
cp "$p/uv.lock" "$tmp/uv.lock"
expect "python: just test without pytest" 1 python_test
[[ "$out" == *"uv.lock has no pytest;"* ]] || fail "  … says so" "$out"
printf '\n[[package]]\nname = "pytest"\nversion = "8.4.2"\n' >>"$p/uv.lock"
expect "python: just test with a pytest before 9" 1 python_test
[[ "$out" == *"uv.lock has pytest 8.4.2;"* ]] || fail "  … names it" "$out"
# The limit per test: moru's, unless the one settings file pytest reads gives
# its own. uv is a stub that prints the pytest command.
sed -i 's/^version = "8.4.2"/version = "9.2.0"/' "$p/uv.lock"
mkdir "$tmp/uvstub"
# shellcheck disable=SC2016 # the stub's own variables
printf '#!/bin/sh\ncase "$*" in *bin/pytest*) echo "RAN $*" ;; *) exec %s "$@" ;; esac\n' "$(command -v uv)" >"$tmp/uvstub/uv"
chmod +x "$tmp/uvstub/uv"
limit_of() { PATH="$tmp/uvstub:$PATH" python_test | grep -o 'faulthandler_timeout=[0-9]*'; }
cp "$p/pyproject.toml" "$tmp/pyproject.toml"
expect "python: a test is limited by default" 0 limit_of
[[ "$out" == faulthandler_timeout=60 ]] || fail "  … to moru's limit" "$out"
printf '\n[tool.pytest]\n\n[tool.other]\nfaulthandler_timeout = 300\n' >>"$p/pyproject.toml"
expect "python: a limit in another tool's settings counts for nothing" 0 limit_of
cp "$tmp/pyproject.toml" "$p/pyproject.toml"
printf '\n[tool.pytest]\nx = [\n  ["a", "b"],\n  ["c"]\n]\nfaulthandler_timeout = 300\n' >>"$p/pyproject.toml"
expect "python: the repository's own limit after an array of arrays" 1 limit_of
cp "$tmp/pyproject.toml" "$p/pyproject.toml"
printf '\n[tool.pytest]\nfaulthandler_timeout = 300\n' >>"$p/pyproject.toml"
expect "python: the repository's own limit replaces moru's" 1 limit_of
printf '[pytest]\n' >"$p/pytest.ini"
expect "python: a limit in a settings file pytest does not read counts for nothing" 0 limit_of
rm "$p/pytest.ini"
mv "$tmp/pyproject.toml" "$p/pyproject.toml"
mv "$tmp/uv.lock" "$p/uv.lock"
# The release checks: verify, then the audit, which a private one may turn off.
mkdir "$tmp/gates"
# shellcheck disable=SC2016 # the stub's own lines, expanded when it runs
printf '#!/bin/sh\necho "RAN $1"\n[ "$1" != "${FAIL:-}" ]\n' >"$tmp/gates/just"
chmod +x "$tmp/gates/just"
release() { env -C "$p" PATH="$tmp/gates:$PATH" "$@" .moru/scripts/verify-release.sh; }
expect "python: verify-release fails with the audit" 1 release FAIL=audit
[[ "$out" == *"verify: ok"*"audit: FAILED (exit 1)"* && "$out" != *mutants* ]] || fail "  … and runs no Rust gate" "$out"
cp "$p/moru.conf" "$tmp/conf"
echo 'skip = audit  # package names stay here' >>"$p/moru.conf"
expect "python: skip = audit leaves the audit out" 0 release FAIL=audit
[[ "$out" == *"audit: skipped (moru.conf)"* ]] || fail "  … and says so" "$out"
mv "$tmp/conf" "$p/moru.conf"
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
stubs="$tmp/stubs"
mkdir "$stubs"
# `uv run` (moru_conf.py) goes to the real uv.
# shellcheck disable=SC2016 # the stub's own variables
printf '#!/bin/sh\n[ "$1" = run ] && exec %s "$@"\necho "uv $*" >>"%s"\n' "$(command -v uv)" "$tmp/uv-calls" >"$stubs/uv"
chmod +x "$stubs/uv"
expect "python: setup" 0 env PATH="$stubs:$norust" "$BASH" "$p/.moru/scripts/setup.sh"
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
# A copy under another directory name (a worktree) is named by its origin.
cp -R "$q" "$tmp/wt-plain"
git_ -C "$tmp/wt-plain" remote add origin https://github.com/example/moru-docs.git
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
git_ -C "$tmp/wt-plain" remote set-url origin https://github.com/example/moru-docs.git
mkdir "$tmp/wt-plain/sub"
expect "repo_name of a directory inside a repository" 0 bash -c "source '$tmp/wt-plain/.moru/scripts/moru-conf.sh' && repo_name '$tmp/wt-plain/sub'"
[[ "$out" == sub ]] || fail "  … is its own name, not the outer origin's" "$out"
sed -i 's/^kind = plain$/kind = python/' "$q/moru.conf"
printf '[project]\nname = "moru-docs"\nversion = "0.1.0"\ndescription = "A public documents repository."\nrequires-python = ">=3.8"\ndependencies = []\n\n[project.urls]\nRepository = "https://github.com/nanticj/moru-docs"\n' >"$q/pyproject.toml"
(cd "$q" && uv lock -q --no-python-downloads)
expect "public python: check-structure passes" 0 bash -c "cd '$q' && .moru/scripts/check-structure.py"
# A copy under another directory name keeps the name of its URL, in sync
# and in the checks alike.
cp -R "$q" "$tmp/wt-python"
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
cp "$q/pyproject.toml" "$tmp/pyproject.saved"
printf 'project = "moru-docs"\n' >"$q/pyproject.toml"
expect "public python: a [project] that is no table fails" 1 bash -c "cd '$q' && .moru/scripts/check-structure.py"
[[ "$out" == *"declares no requires-python"* && "$out" == *"[project] name must be"* && "$out" != *Traceback* ]] || fail "  … with findings, not a traceback" "$out"
cp "$tmp/pyproject.saved" "$q/pyproject.toml"
expect "public python: check-version with the same version" 0 bash -c "cd '$q' && .moru/scripts/check-version.py"
sed -i 's/^version = "0.1.0"/version = "0.2.0"/' "$q/pyproject.toml"
expect "public python: a version that differs from CHANGELOG.md" 1 bash -c "cd '$q' && .moru/scripts/check-version.py"
[[ "$out" == *"pyproject.toml [project] version is '0.2.0'"* ]] || fail "  … says so" "$out"

# Refused combinations.
conf "visibility = private" "kind = plain" "skip = docs  # no API"
expect "skip = docs with kind = plain is refused" 2 bash -c "cd '$p' && .moru/scripts/moru_conf.py shell ."
conf "visibility = private" "kind = plain" "skip = deps-default  # x"
expect "skip = deps-default with kind = plain is refused" 2 bash -c "cd '$p' && .moru/scripts/moru_conf.py shell ."
conf "visibility = private" "kind = plain" "skip = private  # a store of credentials"
expect "skip = private with kind = plain is accepted" 0 bash -c "cd '$p' && .moru/scripts/moru_conf.py shell ."
[[ "$out" == *"[private]='a store of credentials'"* ]] || fail "  … with its reason" "$out"
conf "visibility = private" "kind = python" "skip = docs  # no API"
expect "skip = docs with kind = python is refused" 2 bash -c "cd '$p' && .moru/scripts/moru_conf.py shell ."
conf "kind = python" "skip = audit  # x"
expect "skip = audit in a public repository is refused" 2 bash -c "cd '$p' && .moru/scripts/moru_conf.py shell ."
conf "visibility = private" "skip = audit  # x"
expect "skip = audit with kind = rust is refused" 2 bash -c "cd '$p' && .moru/scripts/moru_conf.py shell ."
conf "kind = go"
expect "an unknown kind is refused" 2 bash -c "cd '$p' && .moru/scripts/moru_conf.py shell ."

finish
