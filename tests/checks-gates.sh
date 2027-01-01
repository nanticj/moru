#!/usr/bin/env bash
# Regression tests of what the shared lints and the release gates refuse, on a
# member generated from this working tree by new-member.sh: the lints of the
# moru:lints region fire in `just lint`; cargo-deny's policy refuses a git
# source, which `just audit` relies on, a license it does not allow and two
# versions of a crate (`just semver`, which needs the network:
# tests/release/semver.sh).
# shellcheck source=shared/member.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/member.sh"

lib="crates/moru-test/src/lib.rs"

# One case per lint class: each is added to the library code of a fresh
# copy, documented, so the named lint is the only finding.
lint_case() { # <name> <lint> <code>
  fresh "lint-$2"
  printf '\n%s\n' "$3" >>"$m/$lib"
  expect "$1" nonzero run env MORU_GUARDED=1 just lint
  [[ "$out" == *"$2"* ]] || fail "  … names $2" "$out"
}
lint_case "lint: unwrap in library code" clippy::unwrap_used \
  $'/// First.\n#[must_use]\npub fn first(x: Option<u8>) -> u8 {\n    x.unwrap()\n}'
lint_case "lint: unreachable! in library code" clippy::unreachable \
  $'/// Half.\n#[must_use]\npub fn half(x: u8) -> u8 {\n    match x % 2 {\n        0 => x / 2,\n        _ => unreachable!("odd"),\n    }\n}'
lint_case "lint: a lossy as cast" clippy::cast_possible_truncation \
  $'/// Low.\n#[must_use]\npub fn low(x: u64) -> u32 {\n    x as u32\n}'
lint_case "lint: unsafe code" unsafe_code \
  $'/// Read.\n#[must_use]\npub fn read(x: &u8) -> u8 {\n    // SAFETY: a reference is valid.\n    unsafe { core::ptr::read(x) }\n}'
lint_case "lint: an undocumented public item" missing_docs \
  $'#[must_use]\npub fn bare() -> u8 {\n    1\n}'
fresh lint-default
sed -i 's/^default = \[\]$/&\nextra = []/' "$m/crates/moru-test/Cargo.toml"
printf '\n#[cfg(not(feature = "extra"))]\nfn idle() {}\n' >>"$m/$lib"
expect "lint: a warning only in the default build" nonzero run env MORU_GUARDED=1 just lint
[[ "$out" == *"function \`idle\` is never used"* ]] || fail "  … is an error" "$out"
fresh lint-clean
expect "lint: the skeleton passes" 0 run env MORU_GUARDED=1 just lint

# A git source: check-lock.py, run by `just audit` with cargo deny, lets a
# remote one through, and the moru:deny region refuses it
# (`unknown-git = "deny"`). The URL is a remote one, fetched from a local
# repository through `url.<base>.insteadOf`, so the test stays offline; the
# advisory check of `just audit` needs the network and is not run: cargo
# deny runs here directly, offline.
fresh gitsrc
mkdir -p "$tmp/gitdep/src"
printf '[package]\nname = "gitdep"\nversion = "1.0.0"\nedition = "2024"\n' >"$tmp/gitdep/Cargo.toml"
: >"$tmp/gitdep/src/lib.rs"
git_ -C "$tmp/gitdep" init -q && git_ -C "$tmp/gitdep" add -A && git_ -C "$tmp/gitdep" commit -qm "feat: gitdep"
printf '\n[dependencies.gitdep]\ngit = "https://git.example.invalid/gitdep"\noptional = true\n' >>"$m/crates/moru-test/Cargo.toml"
sed -i 's/^default = \[\]$/&\ngitdep = ["dep:gitdep"]/' "$m/crates/moru-test/Cargo.toml"
printf 'gitdep\n' >>"$m/scripts/allowed-deps.txt"
git_url=(env CARGO_NET_GIT_FETCH_WITH_CLI=true GIT_CONFIG_PARAMETERS="'url.file://$tmp/gitdep.insteadOf=https://git.example.invalid/gitdep'")
run "${git_url[@]}" cargo generate-lockfile --quiet
grep -q '^source = "git+https://git.example.invalid/gitdep' "$m/Cargo.lock" || fail "test setup: gitdep locked from its URL" "$(cat "$m/Cargo.lock")"
commit
expect "audit: check-lock --release lets a remote git source through" 0 run .moru/scripts/check-lock.py --release
expect "audit: cargo deny refuses a git source" nonzero run "${git_url[@]}" cargo deny --offline --locked check sources
[[ "$out" == *"source-not-allowed"*"git.example.invalid"* ]] || fail "  … names it as a source not allowed" "$out"

# The license and duplicate-version policies, which also run offline: a
# path crate outside the repository stands in for a registry one.
ext_dep() { # <dir> <name> <version> <license>
  mkdir -p "$1/src"
  printf '[package]\nname = "%s"\nversion = "%s"\nedition = "2024"\nlicense = "%s"\n' "$2" "$3" "$4" >"$1/Cargo.toml"
  : >"$1/src/lib.rs"
}
fresh license
ext_dep "$tmp/gpl" gpl 1.0.0 GPL-3.0-only
printf '\n[dependencies.gpl]\npath = "%s"\nversion = "1.0.0"\noptional = true\n' "$tmp/gpl" >>"$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "audit: cargo deny refuses a license the region does not allow" nonzero run cargo deny --offline --locked check licenses
[[ "$out" == *"rejected"*"GPL-3.0-only"*"gpl v1.0.0"* ]] || fail "  … names the crate" "$out"
fresh dup
ext_dep "$tmp/dup1" dup 1.0.0 MIT
ext_dep "$tmp/dup2" dup 2.0.0 MIT
printf '\n[dependencies.dup1]\npackage = "dup"\npath = "%s"\nversion = "1.0.0"\n\n[dependencies.dup2]\npackage = "dup"\npath = "%s"\nversion = "2.0.0"\n' \
  "$tmp/dup1" "$tmp/dup2" >>"$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "audit: cargo deny refuses two versions of a crate" nonzero run cargo deny --offline --locked check bans
[[ "$out" == *"duplicate"*"dup"* ]] || fail "  … names the crate" "$out"

# msrv: the MSRV's toolchain checks the workspace with default and with all
# features, since a feature can turn off code that needs a newer Rust.
fresh msrv
mkdir -p "$tmp/msrvbin"
for tool in rustup cargo; do
  printf '#!/bin/sh\necho "%s $*" >>%q\n' "$tool" "$tmp/msrv-calls" >"$tmp/msrvbin/$tool"
  chmod +x "$tmp/msrvbin/$tool"
done
expect "msrv checks with default and with all features" 0 run env MORU_GUARDED=1 PATH="$tmp/msrvbin:$PATH" .moru/scripts/msrv.sh
if ! grep -qE '^cargo \+[0-9.]+ check --workspace --locked$' "$tmp/msrv-calls" \
  || ! grep -qE '^cargo \+[0-9.]+ check --workspace --all-features --locked$' "$tmp/msrv-calls"; then
  fail "  … both checks run" "$(cat "$tmp/msrv-calls")"
fi

finish
