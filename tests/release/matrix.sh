#!/usr/bin/env bash
# The setups of tests/scenarios.md that a test can build offline: a repository
# in each shape, created by new-member.sh from this working tree and
# committed, must pass `just verify`; a planted defect in two of them must
# fail it. The checks run nested (MORU_GUARDED=1: no memory cap, no queue) and
# share one cargo target directory.
# shellcheck source=../lib.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib.sh"

copy_moru "$tmp/moru"
new="$tmp/moru/scripts/new-member.sh"
sync="$tmp/moru/scripts/sync.py"
desc="A member built for the matrix test."
export CARGO_TARGET_DIR="$tmp/target"

# commit <dir>: everything in the repository, committed.
commit() { git_ -C "$1" add -A && git_ -C "$1" commit -qm "chore: shape"; }
# verify <name> <expected-rc> <dir>: `just verify` there, nested.
verify() { expect "$1" "$2" env -C "$3" MORU_GUARDED=1 just verify; }
# private <name>: a private Rust repository at $tmp/<name>, in $r.
private() {
  r="$tmp/$1"
  "$new" --private "$r" "A private $1 repository." >/dev/null
}
# crate_toml <dir> <name> [<lines>]: a private crate's manifest with the
# shared lints.
crate_toml() {
  mkdir -p "$1/src"
  printf '[package]\nname = "%s"\nversion = "0.1.0"\nedition = "2024"\npublish = false\n%s\n[lints]\nworkspace = true\n' \
    "$2" "${3:-}" >"$1/Cargo.toml"
}
# member_add <repo> <path>: a workspace member after the first.
member_add() { sed -i "s|^members = \\[\$|&\\n    \"$2\",|" "$1/Cargo.toml"; }
lock() { (cd "$1" && cargo generate-lockfile --offline --quiet); }

# Public Rust: the skeleton as new-member.sh writes it.
"$new" moru-lib "$desc" >/dev/null
commit "$tmp/moru-lib"
verify "public rust: just verify" 0 "$tmp/moru-lib"

# Private Rust: new-member.sh --private.
private svc
commit "$r"
verify "private rust: just verify" 0 "$r"

# The same under a directory whose name holds a space.
mkdir -p "$tmp/a dir"
r="$tmp/a dir/spaced"
"$new" --private "$r" "A private repository under a spaced path." >/dev/null
commit "$r"
verify "a path with a space: just verify" 0 "$r"

# crates = grouped: a crate in a group directory, used by the first.
private grouped
printf 'crates = grouped\n' >>"$r/moru.conf"
crate_toml "$r/crates/tools/inner" inner
printf '//! Inner.\n\n/// One.\n#[must_use]\npub fn one() -> u8 {\n    1\n}\n' >"$r/crates/tools/inner/src/lib.rs"
member_add "$r" crates/tools/inner
sed -i 's|^\[dependencies\]$|&\ninner = { path = "../tools/inner", version = "0.1.0" }|' "$r/crates/grouped/Cargo.toml"
printf '\n/// The inner one.\n#[must_use]\npub fn one() -> u8 {\n    inner::one()\n}\n' >>"$r/crates/grouped/src/lib.rs"
lock "$r"
commit "$r"
verify "grouped: just verify" 0 "$r"

# Binary-only: a private service whose one crate is a binary.
private bin
rm "$r/crates/bin/src/lib.rs"
printf '//! Service.\n\nfn main() {}\n\n#[cfg(test)]\nmod tests {\n    #[test]\n    fn test_main_runs() {\n        super::main();\n    }\n}\n' \
  >"$r/crates/bin/src/main.rs"
commit "$r"
verify "binary-only: just verify" 0 "$r"

# cdylib only: a plugin, whose unit tests run and which has no doctests.
private plugin
sed -i 's/^\[package\]$/[lib]\ncrate-type = ["cdylib"]\n\n&/' "$r/crates/plugin/Cargo.toml"
printf '\n#[cfg(test)]\nmod tests {\n    #[test]\n    fn test_plugin_unit() {\n        assert_eq!(1 + 1, 2);\n    }\n}\n' \
  >>"$r/crates/plugin/src/lib.rs"
commit "$r"
verify "cdylib-only: just verify" 0 "$r"
# Planted defect: a failing unit test, which only a run of the cdylib's
# tests finds.
sed -i 's/assert_eq!(1 + 1, 2)/assert_eq!(1 + 1, 3)/' "$r/crates/plugin/src/lib.rs"
commit "$r"
verify "cdylib-only: a failing unit test fails just verify" nonzero "$r"
[[ "$out" == *test_plugin_unit* ]] || fail "  … names the test" "$out"

# staticlib only: a library linked into a program in another language.
private archive
sed -i 's/^\[package\]$/[lib]\ncrate-type = ["staticlib"]\n\n&/' "$r/crates/archive/Cargo.toml"
printf '\n#[cfg(test)]\nmod tests {\n    #[test]\n    fn test_archive_unit() {}\n}\n' >>"$r/crates/archive/src/lib.rs"
commit "$r"
verify "staticlib-only: just verify" 0 "$r"
[[ "$out" == *test_archive_unit* && "$out" != *Doc-tests* ]] || fail "  … runs its unit test, no doctests" "$out"

# A test helper (unpublished, a dev-dependency only) with a dependency of
# its own that is external: a crate in vendor/, outside the workspace.
r="$tmp/moru-helper"
"$new" moru-helper "$desc" >/dev/null
mkdir -p "$r/vendor/bar/src"
printf '[package]\nname = "bar"\nversion = "0.1.0"\nedition = "2024"\n' >"$r/vendor/bar/Cargo.toml"
printf '//! Bar.\n\n/// Two.\n#[must_use]\npub fn two() -> u8 {\n    2\n}\n' >"$r/vendor/bar/src/lib.rs"
sed -i 's|^members = \[$|exclude = ["vendor"]\n&|' "$r/Cargo.toml"
crate_toml "$r/crates/helper" helper $'license = "MIT OR Apache-2.0"\n\n[dependencies]\nbar = { path = "../../vendor/bar", version = "0.1.0" }\n'
printf '//! Test helper.\n\n/// Two of bar.\n#[must_use]\npub fn two() -> u8 {\n    bar::two()\n}\n' >"$r/crates/helper/src/lib.rs"
member_add "$r" crates/helper
printf '\n[dev-dependencies]\nhelper = { path = "../helper" }\n' >>"$r/crates/moru-helper/Cargo.toml"
lock "$r"
commit "$r"
verify "test helper with an external dependency: just verify" 0 "$r"

# Several published crates, one a proc-macro: moru-mac and moru-mac-derive.
r="$tmp/moru-mac"
"$new" moru-mac "$desc" >/dev/null
d="$r/crates/moru-mac-derive"
mkdir -p "$d/src"
printf '[package]\nname = "moru-mac-derive"\ndescription = "Macros for the matrix test."\nversion.workspace = true\nedition.workspace = true\nrust-version.workspace = true\nlicense.workspace = true\nrepository.workspace = true\nhomepage.workspace = true\n\n[lib]\nproc-macro = true\n\n[lints]\nworkspace = true\n' >"$d/Cargo.toml"
printf '%s\n' '//! # moru-mac-derive' '//!' '//! Macros for the matrix test.' '' 'use proc_macro::TokenStream;' '' \
  '/// The input, unchanged.' '///' '/// ```' '/// moru_mac_derive::same!(let x = 1;);' '/// assert_eq!(x, 1);' '/// ```' \
  '#[proc_macro]' 'pub fn same(input: TokenStream) -> TokenStream {' '    input' '}' >"$d/src/lib.rs"
member_add "$r" crates/moru-mac-derive
lock "$r"
commit "$r"
verify "proc-macro and several published crates: just verify" 0 "$r"

# A benchmark (a `[[bench]]` with harness = false) and an example.
r="$tmp/moru-bench"
"$new" moru-bench "$desc" >/dev/null
mkdir -p "$r/crates/moru-bench/benches" "$r/crates/moru-bench/examples"
printf '\n[[bench]]\nname = "speed"\nharness = false\n' >>"$r/crates/moru-bench/Cargo.toml"
printf '%s\n' '//! Times nothing.' '#![expect(clippy::print_stdout, reason = "a benchmark prints its results")]' '' \
  'fn main() {' '    let start = std::time::Instant::now();' '    std::hint::black_box(1_u8);' \
  '    println!("{:?}", start.elapsed());' '}' >"$r/crates/moru-bench/benches/speed.rs"
printf '//! Shows nothing.\n\nfn main() {}\n' >"$r/crates/moru-bench/examples/demo.rs"
commit "$r"
verify "a benchmark and an example: just verify" 0 "$r"

# without_rust <repository>: takes the Rust parts out of one new-member.sh
# made, as its header says; of the map, only the rows a check refuses.
without_rust() {
  local r="$1" f
  rm -rf "$r/crates" "$r/Cargo.toml" "$r/Cargo.lock" "$r/deny.toml" "$r/scripts/allowed-deps.txt"
  sed -i "s|^import '.moru/scripts/moru.just'$|import '.moru/scripts/moru-plain.just'|" "$r/justfile"
  # The map and links drop the crates (check-refs.py).
  for f in "$r/CLAUDE.md" "$r/llms.txt"; do
    [[ ! -f "$f" ]] || sed -i -e '/crates\//d' -e 's|\.moru/scripts/moru\.just|.moru/scripts/moru-plain.just|' "$f"
  done
}

# plain: a private repository without Rust.
private notes
without_rust "$r"
printf 'kind = plain\n' >>"$r/moru.conf"
"$sync" "$r" >/dev/null
commit "$r"
verify "plain: just verify" 0 "$r"

# python: a public member whose root is a uv project.
r="$tmp/moru-py"
"$new" moru-py "$desc" >/dev/null
without_rust "$r"
printf 'kind = python\n' >>"$r/moru.conf"
printf '[project]\nname = "moru-py"\nversion = "0.1.0"\ndescription = "%s"\nrequires-python = ">=3.8"\ndependencies = []\n\n[project.urls]\nRepository = "https://github.com/nanticj/moru-py"\n' \
  "$desc" >"$r/pyproject.toml"
(cd "$r" && uv lock -q --offline --no-python-downloads)
"$sync" "$r" >/dev/null
commit "$r"
verify "python: just verify" 0 "$r"
# Planted defect: a uv.lock that does not match pyproject.toml.
sed -i 's/^version = "0.1.0"$/version = "0.1.1"/' "$r/pyproject.toml"
sed -i 's/^## \[0.1.0\]$/## [0.1.1]/' "$r/CHANGELOG.md"
commit "$r"
verify "python: a stale uv.lock fails just verify" nonzero "$r"
[[ "$out" == *"uv.lock does not match pyproject.toml"* ]] || fail "  … says so" "$out"

# rust,python: a private Rust repository with a Python project in lab/.
private lab
printf 'kind = rust,python\npython = lab\n' >>"$r/moru.conf"
mkdir -p "$r/lab"
printf '[project]\nname = "lab"\nversion = "0.1.0"\nrequires-python = ">=3.8"\ndependencies = []\n' >"$r/lab/pyproject.toml"
(cd "$r/lab" && uv lock -q --offline --no-python-downloads)
printf 'lab/.venv/\n' >>"$r/.gitignore"
"$sync" "$r" >/dev/null
commit "$r"
verify "rust,python: just verify" 0 "$r"

# rust,python, public: the Python project's name and description are its
# own.
r="$tmp/moru-mix"
"$new" moru-mix "$desc" >/dev/null
printf 'kind = rust,python\npython = lab\n' >>"$r/moru.conf"
mkdir -p "$r/lab"
printf '[project]\nname = "lab"\nversion = "0.0.1"\ndescription = "Research for the matrix test."\nrequires-python = ">=3.8"\ndependencies = []\n' \
  >"$r/lab/pyproject.toml"
(cd "$r/lab" && uv lock -q --offline --no-python-downloads)
printf 'lab/.venv/\n' >>"$r/.gitignore"
"$sync" "$r" >/dev/null
commit "$r"
verify "public rust,python: just verify" 0 "$r"

finish
