# {{REPO}}

{{DESCRIPTION_WRAPPED}}

## Map

| Path | Purpose |
|---|---|
| `README.md` | What the repository is |
| `LICENSE-MIT` / `LICENSE-APACHE` | Licenses (generated) |
| `Cargo.toml` / `Cargo.lock` | Workspace manifest: explicit `members`, shared package metadata, `moru:lints` region (generated) / the locked dependencies |
| `crates/{{REPO}}/` | The published library crate |
| `justfile` | Verb interface; common recipes imported from `.moru/scripts/moru.just` (`just verify` is the gate for "done") |
| `scripts/` | This repository's lists `allowed-deps.txt`, `size-exceptions.txt`, read by the moru checks, and its own scripts |
| `moru.conf` | How the moru common rules apply here: the moru release followed (`just sync-moru` copies it in) |
| `CHANGELOG.md` / `SECURITY.md` | Changes per version (Keep a Changelog) / vulnerability reporting |
| `deny.toml` / `rustfmt.toml` | cargo-deny config (`moru:deny` region generated; this repository's exceptions after it) / rustfmt config (generated) |
| `llms.txt` | Compact map of the repository for automated readers |
| `docs/README.md` | Project knowledge index |
| `docs/rules.md` | This repository's own rules (tighten / extend the common rules) |
| `.moru/` | **moru common rules and tooling** — generated copy of the pinned moru release (`.moru/rules/`, `.moru/scripts/`, `.moru/templates/`, `.moru/MANIFEST`: `.moru/README.md`); never edited here: changed in the `moru` repository, updated by `just sync-moru` |
| `.claude/settings.json` | Claude Code project settings: moru's hooks (generated, `.moru/scripts/claude-hook.py`) and this repository's own settings |
| `.gitignore` / `.gitattributes` | moru's regions (generated) and this repository's own lines |
| `.local/` | Machine-local, gitignored scratch, not for work a later session resumes (`.moru/rules/documentation.md#repository-documents`) |

<!-- >>> moru:claude-rules -->
<!-- <<< moru:claude-rules -->

<!-- >>> moru:claude-assistant -->
<!-- <<< moru:claude-assistant -->
