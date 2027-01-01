#!/usr/bin/env bash
# Regression test of `just semver` (.moru/rules/releasing.md#distribution), on a
# member generated from this working tree by new-member.sh, against the real
# crates.io index: a published crate that is not there yet is its first
# publish, named and left out, and a test helper (`publish = false`) is not
# asked about. It queries the crates.io index: release tier (.moru/rules/testing.md,
# *Two tiers*), and it assumes no crate named `moru-test` is published.
# cargo-semver-checks, which `just setup` installs, is required.
# shellcheck source=../shared/member.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/../shared/member.sh"

cargo semver-checks --version >/dev/null 2>&1 || {
  echo "FAIL cargo-semver-checks is not installed; run 'just setup'"
  exit 1
}
fresh semver
crate_toml "$m/crates/helper" helper $'license = "MIT OR Apache-2.0"\n'
printf '//! Test helper.\n' >"$m/crates/helper/src/lib.rs"
member_add "$m" crates/helper
run cargo generate-lockfile --offline --quiet
commit
expect "semver: a crate's first publish, against crates.io" 0 run env MORU_GUARDED=1 just semver
[[ "$out" == *"moru-test: not on crates.io yet, its first publish"* && "$out" != *helper* ]] || fail "  … names moru-test, not the test helper" "$out"

finish
