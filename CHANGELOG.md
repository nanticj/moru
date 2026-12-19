# Changelog

All notable changes to the moru common rules and shared tooling are
documented here. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [0.1.0]

### Added

- Common rules for any language, with Rust and Python apart (`.moru/rules/`),
  written for Claude Code sessions, which do all work in moru and its
  members (`.moru/rules/README.md#how-these-rules-are-written`)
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
- `just refs`: every path and anchor a document or script comment names
  exists (`.moru/scripts/check-refs.py`)
- `just new-member` and `just machine` (`scripts/`)
- Regression tests of the scripts and hooks (`tests/`)
