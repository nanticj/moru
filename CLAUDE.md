# moru

Common rules and shared tooling for the moru libraries and any repository
that follows them.

## Map

| Path | Purpose |
|---|---|
| `.moru/` | The source of what every repository that follows moru carries in its `.moru/`, edited here (`.moru/README.md`; where each file goes: `.moru/rules/README.md#source-of-truth` and the header of `scripts/sync.py`) |
| `.moru/rules/` | Common rules (index and change process: `.moru/rules/README.md`) |
| `.moru/scripts/` | Shared tooling: checks, git hooks, recipes (`*.just`), shared Python and shell modules |
| `.moru/templates/` | What a sync writes outside `.moru/`: the regions (`regions/<file>/<name>.md`, `lints.toml`, `deny.toml`, `.gitignore`, `.gitattributes`, `claude-settings.json`) and the root files (`LICENSE-*`, `SECURITY.md`, `rustfmt.toml`) |
| `skeleton/` | The starting point of a new member (`just new-member`) |
| `docs/rules.md` | This repository's own rules |
| `docs/plans/active/<slug>.md` | A plan, while it is open (`.moru/rules/documentation.md#repository-documents`) |
| `CHANGELOG.md` | Changes to the rules and tooling (Keep a Changelog) |
| `SECURITY.md`, `LICENSE-*`, `.gitignore`, `.gitattributes`, `.claude/settings.json` | Generated from `.moru/templates/` (`just sync-moru`; `.gitignore` and `.gitattributes`: their `moru:gitignore` / `moru:gitattributes` regions; `.claude/settings.json`: moru's Claude Code hooks) |
| `scripts/ref-exceptions.txt` | The paths moru names but does not hold on purpose: a member's files and git's own (read by `.moru/scripts/check-refs.py`) |
| `scripts/` | moru's own tooling, each script's header saying what it does: `sync.py` with `sync_*.py` (sync of members and, with `--self`, of this repository; `--check` detects drift), `new-member.sh` with `skeleton.py`, `machine.sh` and `machine/` (`just machine`), the checks of `just check` (`checks-table.py`, `check-recipes.py`, `check-description.py`, `check-copies.py`), `run-tests.sh` (`just test`) |
| `tests/` | Regression tests of `scripts/` and `.moru/scripts/`, one file per area (`just test`; setup in `lib.sh` and `shared/`); `release/`: the slow or networked ones (`just verify-release`), `tests/release/matrix.sh` among them |
| `tests/checks.md` | Each rule a script enforces, its check and the test case that shows it |
| `tests/scenarios.md` | The setups a check must hold across, with their tests, and the bug classes to check for (in the supported setup: `.moru/rules/README.md#supported-setup`) |
| `.editorconfig` | Editor settings matching the formatters |
| `ruff.toml` | ruff settings for this repository's Python: the shared rule set of `.moru/scripts/ruff.toml`, with its source paths |
| `ty.toml` | ty settings for this repository's Python (type checks in `just lint`): its Python version and import paths |
| `README.md` | The public page: members, contents in brief, setup commands |
| `llms.txt` | Links for automated readers; this map is the full one |
| `justfile` | The shared recipes of `.moru/scripts/moru-common.just`, some replaced by moru's own; `just verify` (`fmt-check`, `lint`, `test`, `check`, `private`), `just verify-release` (`verify` and `tests/release/`, then the record `just release` needs), `just sync <repo>...`, `just sync-moru`, `just new-member`, `just machine` |

<!-- >>> moru:claude-rules — generated from the moru repository; do not edit here. -->
## Rules

The moru common rules imported below apply in full (which are imported
where: `.moru/rules/README.md#source-of-truth`). Generated files are never
edited by hand; `just verify` fails if they drift. Repository-specific
rules come last. `.moru/rules/releasing.md` is not imported: read it before
a release, a push, a distribution, or abandoning a release.

@.moru/rules/README.md
@.moru/rules/principles.md
@.moru/rules/style.md
@.moru/rules/language.md
@.moru/rules/documentation.md
@.moru/rules/code.md
@.moru/rules/dependencies.md
@.moru/rules/testing.md
@.moru/rules/rust.md
@.moru/rules/python.md
@.moru/rules/security.md
@.moru/rules/versioning.md
@docs/rules.md
<!-- <<< moru:claude-rules -->

<!-- >>> moru:claude-assistant — generated from the moru repository; do not edit here. -->
## Claude Code

The imported files and `.moru/rules/releasing.md` are the source of every rule.

- Work that needs no approval (`.moru/rules/README.md#maintainer-decisions`),
  such as squash-merging a reviewed feature branch into `develop` and
  deleting it, goes ahead without asking, unless the repository's own
  rules make it a maintainer decision.
- Commit messages carry no session links (`check-private.sh` rejects
  them); a `Co-Authored-By: … <noreply@anthropic.com>` trailer is allowed.
<!-- <<< moru:claude-assistant -->
