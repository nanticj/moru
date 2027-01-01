# Changelog

All notable changes to the moru common rules and shared tooling are
documented here. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [0.1.0]

### Added

- Common rules for any language, with Rust and Python apart (`.moru/rules/`),
  written for Claude Code sessions, which do all work in moru and its members
  (`.moru/rules/README.md#how-these-rules-are-written`)
- The supported setup moru's checks and recipes are built for, which decides
  whether a finding is a bug (`.moru/rules/README.md#supported-setup`,
  `.moru/rules/versioning.md#review`)
- Release pins and sync: a repository pins a moru release in its `moru.conf`
  and copies it in with `just sync-moru`: `.moru/`, byte for byte the same but
  for the scripts of another kind, and the regions and root files its templates
  write (`.moru/rules/README.md#source-of-truth`)
- `just verify`, the gate of every change, for Rust (`.moru/scripts/moru.just`),
  Python (`.moru/scripts/moru-python.just`: format, lint, types with `ty`, tests
  with `pytest`) and a repository without either
  (`.moru/scripts/moru-plain.just`)
- `just verify-release`, the checks before a release
  (`.moru/rules/testing.md`, *Two tiers*), and `just release-check`, which runs
  them in a fresh clone and deletes it
- `just mutants`: mutation tests with `cargo-nextest`, and again with `cargo
  test` for what it missed (`.moru/rules/rust.md#testing`)
- `just audit`: known vulnerabilities, with `cargo deny` in Rust and `uv audit`
  in Python, which sends the packages' names and versions to osv.dev unless a
  private repository says `skip = audit` (`.moru/rules/python.md#dependencies`)
- `just setup`, which installs `just`, `shellcheck`, `shfmt` and Rust's gate
  tools at moru's pins (`.moru/rules/dependencies.md#development-tools`) and
  enables the git hooks
- `guard.sh`, which bounds the memory, parallelism and disk of builds and tests,
  with each machine's limits and scratch directories in its `resources.conf`
  (`.moru/rules/dependencies.md#machine-resources`)
- Git hooks for commits and pushes: private data and secrets, commit messages
  and identities, and what may go to the remote (`.moru/rules/security.md`,
  `.moru/rules/versioning.md#what-goes-to-the-remote`)
- Claude Code hooks in `.claude/settings.json`: no edit of a copy of `.moru/`,
  each edited file formatted, the release and the git hooks reported at session
  start (`.moru/scripts/claude-hook.py`)
- `just release`, `just hotfix` and `just abandon`: the release procedures, each
  checking its preconditions and pushing nothing (`.moru/scripts/release.sh`)
- `just refs`: every path and anchor a document or script comment names exists
  (`.moru/scripts/check-refs.py`)
- `just new-member` and `just machine` (`scripts/`)
- Regression tests of the scripts and hooks (`tests/`)
