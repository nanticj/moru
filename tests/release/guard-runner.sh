#!/usr/bin/env bash
# Regression tests of the test-process limit of .moru/scripts/guard.sh:
# its --test-runner mode, and when a guarded run sets it. Every run is
# bounded by `timeout`; the doctest cases build a crate with the real cargo.
# shellcheck source=../shared/guard.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/../shared/guard.sh"

# Test-runner mode: the virtual-memory limit applies and stdin reaches the
# test; a test killed under the limit is told where to raise it, a test that
# fails on its own gets no such message.
out="$(echo input | MORU_TEST_MEMORY_KIB=123456 "${limit[@]}" "$guard" --test-runner bash -c 'ulimit -v; cat' 2>&1)" || true
if [[ "$out" == $'123456\ninput' ]]; then
  pass "test runner applies the limit, keeps stdin"
else fail "test runner applies the limit, keeps stdin" "$out"; fi
# shellcheck disable=SC2016 # expanded by the test's shell
expect "test killed under the limit keeps its status" 134 \
  env MORU_TEST_MEMORY_KIB=123456 "${limit[@]}" "$guard" --test-runner bash -c 'kill -ABRT $$'
[[ "$out" == "guard: bash ended with status 134 (SIGABRT) under the 120M virtual-memory limit per test process;"*"raise test_memory_max in $conf" ]] \
  || fail "test killed under the limit names test_memory_max" "$out"
expect "failing test keeps its status" 3 env MORU_TEST_MEMORY_KIB=123456 "${limit[@]}" "$guard" --test-runner bash -c 'exit 3'
[[ -z "$out" ]] || fail "failing test: no limit message" "$out"

# The test-process limit is set for cargo's runs, and left off for
# cargo fuzz (libFuzzer bounds memory itself; see guard.sh).
if command -v rustc >/dev/null; then
  fakecargo="$tmp/fakecargo"
  mkdir -p "$fakecargo"
  printf '#!/bin/sh\nenv | grep -q "^CARGO_TARGET_.*_RUNNER=.*--test-runner$" && echo runner-set || echo runner-unset\n' >"$fakecargo/cargo"
  cp "$fakecargo/cargo" "$fakecargo/cargo-fuzz"
  chmod +x "$fakecargo/cargo" "$fakecargo/cargo-fuzz"
  expect "cargo test gets the test runner" 0 "${limit[@]}" env PATH="$fakecargo:$nocap:$PATH" "$guard" cargo test
  [[ "$out" == *runner-set* && "$out" == *"test memory 4G each"* ]] || fail "cargo test gets the test runner: output" "$out"
  expect "cargo fuzz runs without the test runner" 0 "${limit[@]}" env PATH="$fakecargo:$nocap:$PATH" "$guard" cargo fuzz run --sanitizer none t
  [[ "$out" == *runner-unset* && "$out" == *"test memory unlimited (cargo fuzz"* ]] || fail "cargo fuzz: output" "$out"
  expect "cargo-fuzz by path runs without the test runner" 0 "${limit[@]}" env PATH="$fakecargo:$nocap:$PATH" "$guard" env "$fakecargo/cargo-fuzz"
  [[ "$out" == *runner-unset* && "$out" == *"test memory unlimited (cargo fuzz"* ]] || fail "cargo-fuzz by path: output" "$out"
  expect "a test filter fuzz keeps the test runner" 0 "${limit[@]}" env PATH="$fakecargo:$nocap:$PATH" "$guard" cargo test fuzz
  [[ "$out" == *runner-set* && "$out" == *"test memory 4G each"* ]] || fail "test filter fuzz: output" "$out"
  # A build for another target keeps its own runner (e.g. qemu from
  # .cargo/config.toml): guard sets none and says why.
  host="$(rustc -vV | sed -n 's/^host: //p')"
  other=aarch64-unknown-linux-gnu
  [[ "$host" != "$other" ]] || other=x86_64-unknown-linux-gnu
  for how in "--target $other" "--target=$other" "--target $host --target $other"; do
    # shellcheck disable=SC2086 # split on purpose: the flags and values
    expect "no test runner for $how" 0 "${limit[@]}" env PATH="$fakecargo:$nocap:$PATH" "$guard" cargo test $how
    [[ "$out" == *runner-unset* && "$out" == *"test memory unlimited (built for $other, not the host"* ]] \
      || fail "no test runner for $how: output" "$out"
  done
  expect "no test runner for CARGO_BUILD_TARGET" 0 "${limit[@]}" \
    env CARGO_BUILD_TARGET="$other" PATH="$fakecargo:$nocap:$PATH" "$guard" cargo test
  [[ "$out" == *runner-unset* ]] || fail "no test runner for CARGO_BUILD_TARGET: output" "$out"
  expect "test runner for --target <host>" 0 "${limit[@]}" \
    env CARGO_BUILD_TARGET="$other" PATH="$fakecargo:$nocap:$PATH" "$guard" cargo test --target "$host"
  [[ "$out" == *runner-set* ]] || fail "test runner for --target <host>: output" "$out"
  # cargo mutants passes the arguments after `--` to cargo test.
  expect "no test runner for --target after --" 0 "${limit[@]}" \
    env PATH="$fakecargo:$nocap:$PATH" "$guard" cargo mutants -- --target "$other"
  [[ "$out" == *runner-unset* ]] || fail "no test runner for --target after --: output" "$out"
  expect "cargo install cargo-fuzz keeps the test runner" 0 "${limit[@]}" \
    env PATH="$fakecargo:$nocap:$PATH" "$guard" cargo install --locked --version 0.13.2 cargo-fuzz
  [[ "$out" == *runner-set* && "$out" != *"(cargo fuzz"* ]] || fail "  … and is no fuzz run" "$out"
  # A command other than cargo gets no limit of its own.
  expect "a command other than cargo: the limit is named for cargo's tests" 0 "${limit[@]}" env PATH="$nocap:$PATH" "$guard" true
  [[ "$out" == *"test memory 4G each for cargo's test processes, none for true"* ]] || fail "  … says so" "$out"
else
  skip "test-runner setup" "no rustc"
fi

# Merged doctests (edition 2024) under guard's runner still run one process
# each, under the test memory limit: one doctest's exit(0) hides no failure,
# and two that set the same static both pass.
crate="$tmp/doctests"
mkdir -p "$crate/src"
printf '[package]\nname = "dt"\nversion = "0.1.0"\nedition = "2024"\n' >"$crate/Cargo.toml"
printf '%s\n' '//! ```' '//! std::process::exit(0);' '//! ```' '//!' '//! ```' '//! assert_eq!(1, 2);' '//! ```' >"$crate/src/lib.rs"
expect "doctests under the test runner: an exit(0) hides no failure" 101 timeout -k 2 120 \
  env -C "$crate" PATH="$nocap:$PATH" "$guard" cargo test --offline --doc
printf '%s\n' '//! ```' '//! dt::NAME.set(1).unwrap();' '//! ```' '//!' '//! ```' '//! dt::NAME.set(2).unwrap();' '//! ```' \
  '//!' '//! ```' '//! let limits = std::fs::read_to_string("/proc/self/limits").unwrap();' \
  '//! assert!(limits.lines().any(|l| l.starts_with("Max address space") && l.contains(" 4294967296 ")), "{limits}");' \
  '//! ```' 'pub static NAME: std::sync::OnceLock<u32> = std::sync::OnceLock::new();' >"$crate/src/lib.rs"
expect "doctests under the test runner: one process each, under the limit" 0 timeout -k 2 120 \
  env -C "$crate" PATH="$nocap:$PATH" "$guard" cargo test --offline --doc

finish
