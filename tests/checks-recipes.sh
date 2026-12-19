#!/usr/bin/env bash
# Regression tests of the Rust recipes (test, doc, coverage, the gates that
# run a pinned tool, publish-dry and publish, the path arguments) and of
# sync-moru, on a member generated from this working tree by new-member.sh.
# shellcheck source=shared/member.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/member.sh"

# $stub/cargo: cargo, except that `cargo nextest` fails as when it is not
# installed (with NO_NEXTEST set), or answers its version and prints the
# arguments of any other call (FAKE_NEXTEST);
# a pinned gate tool reports $TOOL_VERSION; and `cargo publish`,
# `cargo llvm-cov`, `cargo semver-checks`, `cargo fuzz` and `cargo deny`
# only print their arguments (`cargo deny` then exits with $DENY_EXIT).
stub="$tmp/stub"
mkdir -p "$stub"
# shellcheck disable=SC2016 # the stub's own lines, expanded when it runs
{
  echo '#!/usr/bin/env bash'
  echo '[[ "$1" == nextest && -n "${NO_NEXTEST:-}" ]] && exit 101'
  echo '[[ "$1 ${2:-}" == "nextest --version" && -n "${FAKE_NEXTEST:-}" ]] && exit 0'
  echo '[[ "$1" == nextest && -n "${FAKE_NEXTEST:-}" ]] && { echo "RAN $*"; exit 0; }'
  echo 'case "$1 ${2:-}" in "deny --version" | "semver-checks --version" | "fuzz --version" | "mutants --version") echo "cargo-$1 $TOOL_VERSION"; exit 0 ;; esac'
  echo '[[ "$1" == deny ]] && { echo "RAN $*"; exit "${DENY_EXIT:-0}"; }'
  echo '[[ "$1" == publish || "$1" == llvm-cov || "$1" == semver-checks || "$1" == fuzz ]] && { echo "RAN $*"; exit 0; }'
  echo "exec $(printf %q "$(command -v cargo)") \"\$@\""
} >"$stub/cargo"
# $stub/curl: the crates.io index, offline. It names the address asked on
# standard error and answers 404 for one ending in a name $INDEX_404
# lists, 200 for any other; with $CURL_FAIL set, it fails as curl does
# when the host cannot be reached (status 000).
# shellcheck disable=SC2016 # the stub's own lines, expanded when it runs
{
  echo '#!/usr/bin/env bash'
  echo 'url="${*: -1}"; echo "ASKED $url" >&2'
  echo '[[ -n "${CURL_FAIL:-}" ]] && { printf 000; exit 6; }'
  echo 'for n in ${INDEX_404:-}; do [[ "$url" == */"$n" ]] && { printf 404; exit 0; }; done'
  echo 'printf 200'
} >"$stub/curl"
chmod +x "$stub/cargo" "$stub/curl"

# The version tools.txt pins for a gate tool.
pinned() { awk -v t="$1" '$1 == t { print $2; exit }' "$base/.moru/scripts/tools.txt"; }

# A private repository whose only crate is a binary (a deployed service):
# cargo refuses --lib and --doc without a library target, so `just test`
# leaves them out.
fresh binonly
echo 'visibility = private' >>"$m/moru.conf"
sed -i 's/^\[package\]$/&\npublish = false/' "$m/crates/moru-test/Cargo.toml"
rm "$m/crates/moru-test/src/lib.rs"
printf '//! Service.\n\nfn main() {}\n\n#[cfg(test)]\nmod tests {\n    #[test]\n    fn test_main_runs() {\n        super::main();\n    }\n}\n' \
  >"$m/crates/moru-test/src/main.rs"
commit
expect "a private binary-only member passes check-structure" 0 run .moru/scripts/check-structure.py
expect "test: a binary-only workspace, with cargo test" 0 run env MORU_GUARDED=1 NO_NEXTEST=1 PATH="$stub:$PATH" just test
[[ "$out" == *"test_main_runs"* ]] || fail "  … runs its test" "$out"
# Where nextest is installed, `just test` runs through it; the stub shows
# the call on every machine, the real run below only where it is.
expect "test: with nextest installed, through nextest" 0 run env MORU_GUARDED=1 FAKE_NEXTEST=1 PATH="$stub:$PATH" just test
[[ "$out" == *"RAN nextest run --workspace --all-features --locked --no-tests=pass"* ]] || fail "  … with the test flags" "$out"
if cargo nextest --version >/dev/null 2>&1; then
  expect "  … with nextest" 0 run env MORU_GUARDED=1 PATH="$stub:$PATH" just test
  [[ "$out" == *"test_main_runs"* ]] || fail "  … runs its test" "$out"
else
  skip "the nextest case" "cargo-nextest is not installed"
fi
# A cdylib (a plugin) or a dylib: cargo runs its unit tests with --lib but
# has no doctests for it, and refuses --doc.
# plugin_case <name> <crate-type>
plugin_case() {
  fresh "$2"
  echo 'visibility = private' >>"$m/moru.conf"
  sed -i "s/^\\[package\\]\$/[lib]\\ncrate-type = [\"$2\"]\\n\\n&\\npublish = false/" "$m/crates/moru-test/Cargo.toml"
  printf '\n#[cfg(test)]\nmod tests {\n    #[test]\n    fn test_plugin_unit() {}\n}\n' >>"$m/crates/moru-test/src/lib.rs"
  commit
  expect "$1" 0 run env MORU_GUARDED=1 NO_NEXTEST=1 PATH="$stub:$PATH" just test
  [[ "$out" == *"test_plugin_unit"* && "$out" != *"Doc-tests"* ]] || fail "  … runs the unit test and no doctest step" "$out"
}
plugin_case "test: a cdylib-only workspace runs its unit tests, no doctests" cdylib
plugin_case "test: a dylib-only workspace runs its unit tests, no doctests" dylib
# With a library, the doctests still run.
fresh withlib
fence='```'
printf '\n/// One.\n///\n/// %s\n/// assert_eq!(moru_test::one(), 1);\n/// %s\n#[must_use]\npub fn one() -> u8 {\n    1\n}\n' \
  "$fence" "$fence" >>"$m/crates/moru-test/src/lib.rs"
expect "test: a workspace with a library runs its doctests" 0 run env MORU_GUARDED=1 NO_NEXTEST=1 PATH="$stub:$PATH" just test
[[ "$out" == *"src/lib.rs - one (line "* ]] || fail "  … runs the doctest" "$out"

# A crate is published only from the annotated release tag of the workspace
# version (versioning.md#distribution).
fresh publish
version="$(sed -n 's/^version = "\(.*\)"$/\1/p' "$m/Cargo.toml" | head -n1)"
for recipe in publish-dry publish; do
  expect "$recipe: not at a release tag" 1 run env MORU_GUARDED=1 PATH="$stub:$PATH" just "$recipe" moru-test
  [[ "$out" == *"HEAD is not the release v$version (no tag v$version points at HEAD)"* && "$out" != *"RAN publish"* ]] \
    || fail "  … refuses before cargo publish" "$out"
done
git_ -C "$m" tag "v$version"
expect "publish-dry: at a lightweight tag" 1 run env MORU_GUARDED=1 PATH="$stub:$PATH" just publish-dry moru-test
[[ "$out" == *"is lightweight"* && "$out" != *"RAN publish"* ]] || fail "  … refuses before cargo publish" "$out"
git_ -C "$m" tag -d "v$version" >/dev/null
git_ -C "$m" tag -a "v$version" -m "moru-test v$version"
expect "publish-dry: at the annotated release tag" 0 run env MORU_GUARDED=1 PATH="$stub:$PATH" just publish-dry moru-test
[[ "$out" == *"RAN publish "*"-p moru-test"* ]] || fail "  … runs cargo publish" "$out"
# Published only once the release is pushed: the code matches a tag anyone
# can check (versioning.md#distribution).
git_ init -q --bare "$tmp/origin.git"
git_ -C "$m" remote add origin "$tmp/origin.git"
expect "publish: a release tag not on origin" 1 run env MORU_GUARDED=1 PATH="$stub:$PATH" just publish moru-test
[[ "$out" == *"is not on origin as it is here"* && "$out" != *"RAN publish"* ]] || fail "  … refuses before cargo publish" "$out"
git_ -C "$m" push -q origin "v$version"
expect "publish: at the annotated release tag, pushed" 0 run env MORU_GUARDED=1 PATH="$stub:$PATH" just publish moru-test
[[ "$out" == *"RAN publish "*"-p moru-test"* ]] || fail "  … runs cargo publish" "$out"
# Another tag at HEAD, listed in columns by the user's git config.
git_ -C "$m" tag v0.0.9 && git_ -C "$m" config column.ui always
expect "publish: another tag at HEAD, with column.ui" 0 run env MORU_GUARDED=1 PATH="$stub:$PATH" just publish moru-test
git_ -C "$m" tag -d v0.0.9 >/dev/null && git_ -C "$m" config --unset column.ui
git_ -C "$m" tag -d "v$version" >/dev/null
git_ -C "$m" tag -a "v$version" -m "moru-test v$version, again"
expect "publish: a release tag that differs from origin's" 1 run env MORU_GUARDED=1 PATH="$stub:$PATH" just publish moru-test
[[ "$out" == *"is not on origin as it is here"* ]] || fail "  … refuses" "$out"
# Only the release tag of the workspace version counts: another tag at
# HEAD that is on origin does not.
git_ -C "$m" tag -a v0.0.9 -m "moru-test v0.0.9" && git_ -C "$m" push -q origin v0.0.9
expect "publish: another tag at HEAD pushed, the release tag not" 1 run env MORU_GUARDED=1 PATH="$stub:$PATH" just publish moru-test
[[ "$out" == *"the release tag v$version is not on origin as it is here"* && "$out" != *"RAN publish"* ]] || fail "  … refuses before cargo publish" "$out"
git_ -C "$m" tag -d v0.0.9 >/dev/null
# Never published against a local path outside the repository (a local
# moru checkout or a dev-link override), even at the release tag.
mkdir -p "$tmp/ext/near/src"
printf '[package]\nname = "near"\nversion = "1.0.0"\nedition = "2024"\n' >"$tmp/ext/near/Cargo.toml"
: >"$tmp/ext/near/src/lib.rs"
printf '\n[dependencies.near]\npath = "%s"\nversion = "1.0.0"\noptional = true\n' "$tmp/ext/near" >>"$m/crates/moru-test/Cargo.toml"
sed -i 's/^default = \[\]$/&\nnear = ["dep:near"]/' "$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
commit
git_ -C "$m" tag -d "v$version" >/dev/null
git_ -C "$m" tag -a "v$version" -m "moru-test v$version"
expect "publish-dry: a path dependency outside the repository" 1 run env MORU_GUARDED=1 PATH="$stub:$PATH" just publish-dry moru-test
[[ "$out" == *"resolves 'near' from $tmp/ext/near"* && "$out" != *"RAN publish"* ]] || fail "  … refuses before cargo publish" "$out"
expect "publish: a path dependency outside the repository" 1 run env MORU_GUARDED=1 PATH="$stub:$PATH" just publish moru-test
[[ "$out" == *"resolves 'near' from $tmp/ext/near"* && "$out" != *"RAN publish"* ]] || fail "  … refuses before cargo publish" "$out"
# `just audit` runs cargo deny and the path check both, whichever fails,
# so cargo deny's findings show before the dependency is published.
expect "audit: a path dependency outside the repository" 1 run env MORU_GUARDED=1 TOOL_VERSION="$(pinned cargo-deny)" PATH="$stub:$PATH" just audit
[[ "$out" == *"RAN deny --locked check"*"resolves 'near' from $tmp/ext/near"* ]] || fail "  … runs cargo deny, then refuses the path" "$out"
expect "audit: cargo deny fails and a path dependency" 1 run env MORU_GUARDED=1 DENY_EXIT=1 TOOL_VERSION="$(pinned cargo-deny)" PATH="$stub:$PATH" just audit
[[ "$out" == *"RAN deny --locked check"*"resolves 'near' from $tmp/ext/near"* ]] || fail "  … still refuses the path" "$out"

# rustdoc's warnings fail `just doc` (.moru/rules/rust.md#code).
fresh doc
expect "doc: the skeleton's docs build" 0 run env MORU_GUARDED=1 just doc
# shellcheck disable=SC2016 # a Rust doc link, not a command
printf '\n/// See [`Missing`].\n#[must_use]\npub fn linked() -> u8 {\n    2\n}\n' >>"$m/crates/moru-test/src/lib.rs"
expect "doc: a broken intra-doc link fails" nonzero run env MORU_GUARDED=1 just doc
[[ "$out" == *"unresolved link"* ]] || fail "  … names it" "$out"

# coverage runs as `just test` does: under nextest, a run without tests
# passes.
fresh coverage
expect "coverage: with nextest, the test flags" 0 run env MORU_GUARDED=1 FAKE_NEXTEST=1 PATH="$stub:$PATH" just coverage
[[ "$out" == *"RAN llvm-cov nextest --workspace --all-features --locked --no-tests=pass"* ]] || fail "  … passes --no-tests=pass" "$out"

# A gate runs its pinned tool only at the version tools.txt pins, and
# otherwise names the setup that installs it.
fresh gates
mkdir -p "$m/fuzz/artifacts/t"
: >"$m/fuzz/Cargo.toml"
: >"$m/fuzz/artifacts/t/crash-1"
expect "semver: a gate tool at another version" 1 run env MORU_GUARDED=1 TOOL_VERSION=0.0.1 PATH="$stub:$PATH" just semver
[[ "$out" == *"needs cargo-semver-checks $(pinned cargo-semver-checks)"*"reports 'cargo-semver-checks 0.0.1'; run 'just setup'"* && "$out" != *RAN* ]] \
  || fail "  … names just setup, before the run" "$out"
semverv="$(pinned cargo-semver-checks)"
expect "semver: the gate tool at its pinned version, the crate on crates.io" 0 run env MORU_GUARDED=1 TOOL_VERSION="$semverv" PATH="$stub:$PATH" just semver
[[ "$out" == *"ASKED https://index.crates.io/mo/ru/moru-test"*"RAN semver-checks --workspace" && "$out" != *exclude* ]] \
  || fail "  … asks the index, then compares it" "$out"
# A crate's first publish has no earlier version to compare against
# (versioning.md#distribution): it is named and left out, never failed.
expect "semver: a crate's first publish" 0 run env MORU_GUARDED=1 INDEX_404=moru-test TOOL_VERSION="$semverv" PATH="$stub:$PATH" just semver
[[ "$out" == *"moru-test: not on crates.io yet, its first publish"*"no crate of the workspace is on crates.io yet"* && "$out" != *RAN* ]] \
  || fail "  … names it and compares nothing" "$out"
expect "semver: the index cannot be reached" 1 run env MORU_GUARDED=1 CURL_FAIL=1 TOOL_VERSION="$semverv" PATH="$stub:$PATH" just semver
[[ "$out" == *"cannot tell whether moru-test is on crates.io (the index answered '000')"* && "$out" != *RAN* ]] \
  || fail "  … names the crate and compares nothing" "$out"
expect "audit: a gate tool at another version" 1 run env MORU_GUARDED=1 TOOL_VERSION=0.0.1 PATH="$stub:$PATH" just audit
[[ "$out" == *"needs cargo-deny"*"run 'just setup'"* ]] || fail "  … names just setup" "$out"
expect "audit: cargo deny fails alone" 1 run env MORU_GUARDED=1 DENY_EXIT=1 TOOL_VERSION="$(pinned cargo-deny)" PATH="$stub:$PATH" just audit
expect "audit: both pass" 0 run env MORU_GUARDED=1 TOOL_VERSION="$(pinned cargo-deny)" PATH="$stub:$PATH" just audit
expect "mutants: a gate tool at another version" 1 run env MORU_GUARDED=1 TOOL_VERSION=0.0.1 PATH="$stub:$PATH" just mutants
[[ "$out" == *"needs cargo-mutants"*"run 'just setup-source'"* ]] || fail "  … names just setup-source" "$out"
expect "fuzz: a gate tool at another version" 1 run env MORU_GUARDED=1 TOOL_VERSION=0.0.1 PATH="$stub:$PATH" just fuzz t 1
[[ "$out" == *"needs cargo-fuzz"*"run 'just setup-source'"* && "$out" != *RAN* ]] || fail "  … names just setup-source" "$out"

# A path argument is read from the directory just runs in, not the root.
fuzzv="$(pinned cargo-fuzz)"
expect "fuzz-repro: a path from a subdirectory" 0 run env -C crates MORU_GUARDED=1 TOOL_VERSION="$fuzzv" PATH="$stub:$PATH" just fuzz-repro t ../fuzz/artifacts/t/crash-1
[[ "$out" == *"RAN fuzz run --sanitizer none t $m/crates/../fuzz/artifacts/t/crash-1"* ]] || fail "  … runs it" "$out"
expect "fuzz-repro: a missing file" 2 run env -C crates MORU_GUARDED=1 TOOL_VERSION="$fuzzv" PATH="$stub:$PATH" just fuzz-repro t ../fuzz/crash-2
[[ "$out" == *"fuzz-repro: no file '../fuzz/crash-2', read as '$m/crates/../fuzz/crash-2'"* ]] || fail "  … names it as typed" "$out"
printf '\npub fn  spaced( )->u8{3}\n' >>"$m/crates/moru-test/src/lib.rs"
expect "fmt: a file from a subdirectory" 0 run env -C crates/moru-test just fmt src/lib.rs
grep -q '^pub fn spaced() -> u8 {' "$m/crates/moru-test/src/lib.rs" || fail "  … formats it" "$(tail -n4 "$m/crates/moru-test/src/lib.rs")"
printf '\npub fn  loose( )->u8{4}\n' >>"$m/crates/moru-test/src/lib.rs"
printf 'disable_all_formatting = true\n' >"$m/crates/moru-test/rustfmt.toml"
expect "fmt: a file under a nested rustfmt.toml, with the root one" 0 run env -C crates/moru-test just fmt src/lib.rs
grep -q '^pub fn loose() -> u8 {' "$m/crates/moru-test/src/lib.rs" || fail "  … formats it" "$(tail -n4 "$m/crates/moru-test/src/lib.rs")"
rm "$m/crates/moru-test/rustfmt.toml"
expect "dev-link: a path from a subdirectory" 1 run env -C crates just dev-link ../.local/other
[[ "$out" == *"$m/.local/other is inside this repository"* ]] || fail "  … resolves it there" "$out"

# More crates: names of one to four letters, each at its own index path;
# a crate new to a published workspace is left out alone; a test helper
# (publish = false) and a binary are not asked about.
fresh semver
# lib_crate <name> <publish line or ''> [bin]
lib_crate() {
  mkdir -p "$m/crates/$1/src"
  printf '[package]\nname = "%s"\nversion = "0.1.0"\nedition = "2024"\n%s\n' "$1" "$2" >"$m/crates/$1/Cargo.toml"
  if [[ "${3:-}" == bin ]]; then
    printf 'fn main() {}\n' >"$m/crates/$1/src/main.rs"
  else
    printf '//! Crate.\n' >"$m/crates/$1/src/lib.rs"
  fi
  sed -i "s|^\\(    \"crates/moru-test\",\\)\$|\\1\\n    \"crates/$1\",|" "$m/Cargo.toml"
}
lib_crate q ''
lib_crate qr ''
lib_crate qrs 'publish = ["crates-io"]'
lib_crate helper 'publish = false'
lib_crate tool '' bin
expect "semver: one crate new to a published workspace" 0 run env MORU_GUARDED=1 INDEX_404=qrs TOOL_VERSION="$semverv" PATH="$stub:$PATH" just semver
for path in 1/q 2/qr 3/q/qrs mo/ru/moru-test; do
  [[ "$out" == *"ASKED https://index.crates.io/$path"$'\n'* ]] || fail "  … asks for $path" "$out"
done
for name in helper tool; do
  [[ "$out" != *"ASKED https://index.crates.io/"*"/$name"$'\n'* ]] || fail "  … asks nothing of $name" "$out"
done
[[ "$out" == *"qrs: not on crates.io yet"*"RAN semver-checks --workspace --exclude qrs" ]] \
  || fail "  … compares the others and leaves it out" "$out"
expect "semver.sh: an extra argument is refused" 2 run .moru/scripts/semver.sh extra

# sync-moru fetches over https only: plain http and git:// are refused, not
# tried. The URL is the one sync-moru reads, so the rewrite always applies
# and the test never reaches the network.
fresh http
# shellcheck disable=SC2016 # expanded by the inner shell
url="$(run bash -c 'source .moru/scripts/moru-conf.sh && moru_conf . && echo "$MORU_URL"')"
# plain_url <name> <scheme>: sync-moru with the URL rewritten to that scheme.
plain_url() {
  if [[ "$url" == https://* ]]; then
    expect "$1" 2 run env GIT_CONFIG_COUNT=1 \
      GIT_CONFIG_KEY_0="url.$2://127.0.0.1:9/moru.git.insteadOf" GIT_CONFIG_VALUE_0="$url" just sync-moru
  else
    fail "$1" "moru-conf.sh gave no https MORU_URL: '$url'"
  fi
  [[ "$out" == *"transport '$2' not allowed"* ]] || fail "  … by git, before any connection" "$out"
}
plain_url "sync-moru: a plain http URL is refused" http
plain_url "sync-moru: a git:// URL is refused" git

# A member's own recipes stay short too (.moru/rules/code.md#code): `just verify`
# runs the check on its justfile, with the files it imports.
fresh recipes
[[ " $(run just --show verify) " == *" recipes "* ]] || fail "verify runs recipes" "$(run just --show verify)"
printf '\nlong:\n    #!/usr/bin/env bash\n    set -euo pipefail\n    echo 1\n    echo 2\n    echo 3\n' >>"$m/justfile"
expect "recipes: a member's shebang recipe at the limit" 0 run just recipes
printf '    echo 4\n' >>"$m/justfile"
expect "recipes: a member's shebang recipe over the limit" 1 run just recipes
[[ "$out" == *"recipes: justfile: recipe 'long' has 6 lines"* ]] || fail "  … names the justfile and the recipe" "$out"
git_ -C "$m" checkout -q -- justfile
# Named by the file that defines it, two imports deep.
printf '\nlong:\n    #!/usr/bin/env bash\n    set -euo pipefail\n    echo 1\n    echo 2\n    echo 3\n    echo 4\n' \
  >>"$m/.moru/scripts/moru-common.just"
expect "recipes: a long recipe in a file imported by an import" 1 run just recipes
[[ "$out" == *"recipes: .moru/scripts/moru-common.just: recipe 'long' has 6 lines"* ]] || fail "  … names that file" "$out"
git_ -C "$m" checkout -q -- .moru/scripts/moru-common.just
# A recipe of a `mod` module, named by the module's file.
mkdir -p "$m/m"
printf 'long:\n    #!/usr/bin/env bash\n    set -euo pipefail\n    echo 1\n    echo 2\n    echo 3\n    echo 4\n' >"$m/m/mod.just"
printf '\nmod m\n' >>"$m/justfile"
expect "recipes: a long recipe in a module" 1 run just recipes
[[ "$out" == *"recipes: m/mod.just: recipe 'long' has 6 lines"* ]] || fail "  … names the module's file" "$out"
git_ -C "$m" checkout -q -- justfile
rm -r "$m/m"
# A module outside the repository, by an absolute path: named with `..`.
mkdir -p "$tmp/outside"
printf 'long:\n    #!/usr/bin/env bash\n    set -euo pipefail\n    echo 1\n    echo 2\n    echo 3\n    echo 4\n' >"$tmp/outside/o.just"
printf '\nmod o "%s/outside/o.just"\n' "$tmp" >>"$m/justfile"
expect "recipes: a long recipe in a module outside the repository" 1 run just recipes
[[ "$out" == *"recipes: ../"*"outside/o.just: recipe 'long' has 6 lines"* ]] || fail "  … names it by a relative path" "$out"
[[ "$out" != *Traceback* ]] || fail "  … with no traceback" "$out"
git_ -C "$m" checkout -q -- justfile
# A [script] recipe counts as a shebang one.
printf '\nset unstable\n\n[script("bash")]\nlong:\n    set -euo pipefail\n    echo 1\n    echo 2\n    echo 3\n    echo 4\n    echo 5\n' >>"$m/justfile"
expect "recipes: a [script] recipe over the limit" 1 run just recipes
[[ "$out" == *"recipes: justfile: recipe 'long' has 6 lines"* ]] || fail "  … names it" "$out"
git_ -C "$m" checkout -q -- justfile
# just's other names for the justfile.
git_ -C "$m" mv justfile Justfile
expect "recipes: a justfile named Justfile" 0 run just recipes
printf '\nlong:\n    #!/usr/bin/env bash\n    set -euo pipefail\n    echo 1\n    echo 2\n    echo 3\n    echo 4\n' >>"$m/Justfile"
expect "  … and it is read" 1 run just recipes
git_ -C "$m" checkout -q -- Justfile
git_ -C "$m" mv Justfile justfile
expect "recipes: takes no arguments" 2 run .moru/scripts/moru_recipes.py --all
[[ "$out" == *"usage: moru_recipes.py"* ]] || fail "  … says so" "$out"

finish
