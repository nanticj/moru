#!/usr/bin/env bash
# `just mutants` with the real cargo-mutants and nextest on a small crate: its
# stubbed cases (tests/checks-mutants.sh) cannot show how the tools combine
# options and settings. It builds each mutant twice: release tier
# (.moru/rules/testing.md, *Two tiers*). cargo-mutants, which `just
# setup-source` builds, is required.
# shellcheck source=../shared/member.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/../shared/member.sh"

cargo mutants --version >/dev/null 2>&1 || {
  echo "FAIL cargo-mutants is not installed; run 'just setup-source'"
  exit 1
}
fresh mutated
# The repository's own limit per test, over the one of mutants.sh.
mkdir -p "$m/.config"
printf '[profile.default]\nslow-timeout = { period = "3s", terminate-after = 1 }\n' >"$m/.config/nextest.toml"
fence='```'
cat >>"$m/crates/moru-test/src/lib.rs" <<RUST

/// Only its example checks it.
///
/// $fence
/// assert_eq!(moru_test::example(2), 3);
/// $fence
#[must_use]
pub fn example(x: u32) -> u32 {
    x.wrapping_add(1) | 1
}

/// Loops when its step is mutated.
#[must_use]
pub fn count(n: u32) -> u32 {
    let mut i = 0;
    while i < n {
        i += 1;
    }
    i
}

/// Nothing checks it.
#[must_use]
pub fn gap() -> bool {
    true
}

#[cfg(test)]
mod tests {
    #[test]
    fn test_count_up() {
        assert_eq!(super::count(5), 5);
    }
}
RUST
commit
mutants() { run env MORU_GUARDED=1 just mutants "$@"; }
# missed: the functions with a mutant listed as missed.
missed() { sed -E 's/.*(replace|in) (gap|count|example).*/\2/' "$m/mutants.out/missed.txt" | sort -u | tr '\n' ' '; }
expect "mutants: a real gap fails, by the real tools" 2 mutants
[[ "$(missed)" == "gap " ]] || fail "  … and is all that is missed" "$(cat "$m/mutants.out/missed.txt")"
if [[ "$out" == *"TIMEOUT"* ]] || ! grep -q 'replace += with \*= in count' "$m/mutants.out/caught.txt"; then
  fail "  … a loop is stopped by the limit per test" "$out"
fi
expect "mutants: what only a doctest catches is caught, by the real tools" 0 mutants --re example
mkdir -p "$m/.cargo"
echo 'test_tool = "nextest"' >"$m/.cargo/mutants.toml"
expect "mutants: nextest as the repository's own test tool" 0 mutants --re example

finish
