# Changelog

All notable changes to the moru common rules and shared tooling are
documented here. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [0.1.0]

### Added

- Common rules for any language, with Rust and Python apart (`.moru/rules/`),
  written for Claude Code sessions, which do all work in moru and its
  members (`.moru/rules/README.md#how-these-rules-are-written`)
- The supported setup moru's checks and recipes are built for, which decides
  whether a finding is a bug (`.moru/rules/README.md#supported-setup`,
  `.moru/rules/versioning.md#review`)
- Release pins and sync: a repository pins a moru release in its
  `moru.conf` and copies it in with `just sync-moru`: `.moru/`, the source
  in moru and in every repository the same bytes, file for file, but for
  the scripts of another kind, and the regions and root files its
  templates write; `CLAUDE.md` imports the rules
  (`.moru/rules/README.md#source-of-truth`)
- Shared tooling: `just verify` and the other shared recipes, the release
  gates, `just setup` and `guard.sh` (`.moru/scripts/`)
- Claude Code hooks in `.claude/settings.json`: no edit of a copy of `.moru/`,
  each edited file of the checkout `CLAUDE_PROJECT_DIR` names formatted, the
  release and git hooks reported at session start
  (`.moru/scripts/claude-hook.py`)
- Git hooks for commits and pushes (`.moru/rules/security.md`,
  `.moru/rules/versioning.md#what-goes-to-the-remote`)
- `just release`, `just hotfix` and `just abandon`: the release procedures, each
  checking its preconditions and pushing nothing (`.moru/scripts/release.sh`)
- Recipes and git hooks give git only the user-level settings of the supported
  setup (`.moru/scripts/git-shield.sh`)
- `just refs`: every path and anchor a document or script comment names
  exists (`.moru/scripts/check-refs.py`)
- `just new-member` and `just machine` (`scripts/`)
- Regression tests of the scripts and hooks (`tests/`)
