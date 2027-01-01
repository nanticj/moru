# Checks and their tests

Every rule statement under `.moru/rules/` that a script enforces
(`.moru/rules/README.md#how-these-rules-are-written`, *Mechanical first*), the
check that enforces it, and one moru test case that shows the check at
work. Judgment rules, checked in review, are not listed.

- **Rule**: the section of `.moru/rules/` and a few words. A detail the rule
  leaves to the script it points to (`.moru/rules/documentation.md#principles`,
  *What, why and where; not how*) has no row: the script's tests show it.
- **Check**: the script, recipe or hook, at its path in this repository
  (a script of `.moru/scripts/` has the same path in a member).
- **Test**: the test file and the name of one of its cases, or
  `none: <reason>` when no test shows the check.

`scripts/checks-table.py` (in `just check`) checks the table; what it refuses is
in its header; when a row is added: `docs/rules.md`. The setups the checks must
hold across (those in the supported setup:
`.moru/rules/README.md#supported-setup`), and the bug classes to check for, are
in `tests/scenarios.md`.

| Rule | Check | Test |
|---|---|---|
| `.moru/rules/README.md#how-these-rules-are-written` only the checks `moru.conf` can name are turned off | `.moru/scripts/moru_conf.py` | `tests/consumers.sh`: "a check that cannot be skipped is refused" |
| `.moru/rules/README.md#how-these-rules-are-written` each skip with its reason | `.moru/scripts/moru_conf.py` | `tests/consumers.sh`: "skip without a reason is refused" |
| `.moru/rules/README.md#how-these-rules-are-written` … and `identity_domains` with its reason | `.moru/scripts/moru_conf.py` | `tests/private-identity.sh`: "identity_domains without its reason is refused" |
| `.moru/rules/README.md#supported-setup` a recipe's git reads only the listed user-level settings | `.moru/scripts/moru-common.just`, `.moru/scripts/git-shield.sh` | `tests/git-shield.sh`: "a recipe reads only the supported user settings" |
| `.moru/rules/README.md#supported-setup` … and the commit hooks' git calls | `.moru/scripts/hooks/pre-commit`, `.moru/scripts/hooks/commit-msg`, `.moru/scripts/git-user.sh` | `tests/git-shield.sh`: "the hooks' git calls read only the supported user settings" |
| `.moru/rules/README.md#supported-setup` … and the push hook's, its listing of the remote included | `.moru/scripts/hooks/pre-push`, `.moru/scripts/git-user.sh` | `tests/git-shield.sh`: "pre-push: its git calls read only the supported user settings" |
| `.moru/rules/README.md#source-of-truth` a copy edited in a member fails | `.moru/scripts/check-moru.py`, `just moru-check` | `tests/sync.sh`: "check-moru fails on an edited copy" |
| `.moru/rules/README.md#source-of-truth` an edited `moru:*` region fails | `.moru/scripts/check-moru.py` | `tests/sync.sh`: "check-moru fails on an edited README region" |
| `.moru/rules/README.md#source-of-truth` `.moru/` holds no file of its own | `.moru/scripts/check-moru.py` | `tests/sync.sh`: "check-moru: a file of the member's own in .moru/" |
| `.moru/rules/README.md#source-of-truth` the copies are the scripts of the repository's kind | `.moru/scripts/check-moru.py` | `tests/sync-check-moru.sh`: "check-moru: kind changed without a sync" |
| `.moru/rules/README.md#source-of-truth` the MANIFEST names the pinned release | `.moru/scripts/check-moru.py` | `tests/consumers.sh`: "pinned: check-moru fails before a sync from the tag" |
| `.moru/rules/README.md#source-of-truth` a release is pinned | `.moru/scripts/check-moru.py`, `scripts/sync.py` | `tests/sync.sh`: "check-moru refuses a repository without a pin" |
| `.moru/rules/README.md#source-of-truth` each file of a member's `.moru/` is moru's, byte for byte, all but the scripts of another kind | `scripts/sync.py` | `tests/layout.sh`: "a member's .moru/ is moru's byte for byte" |
| `.moru/rules/README.md#source-of-truth` `CLAUDE.md` imports `rust.md` only where `kind` lists rust | `scripts/sync.py` | `tests/layout.sh`: "without Rust, CLAUDE.md imports python.md, not rust.md: kind = $kind" |
| `.moru/rules/README.md#source-of-truth` moru, their source, imports every rule file but `releasing.md`, which each names | `scripts/sync.py` | `tests/layout.sh`: "moru imports every rule file but releasing.md, and docs/rules.md" |
| `.moru/rules/README.md#source-of-truth` moru's own generated files come from `.moru/templates/` | `scripts/sync.py`, `just moru-check` | `tests/layout.sh`: "sync --check --self: an edited SECURITY.md" |
| `.moru/rules/README.md#source-of-truth` Claude Code refuses an edit under a member's `.moru/` | `.moru/scripts/claude-hook.py` | `tests/claude-hooks.sh`: "pre-edit: an edit under .moru/ in a member is refused" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` the Claude Code hooks run code only of the checkout `CLAUDE_PROJECT_DIR` names and only in it (not in another checkout or worktree) | `.moru/scripts/claude-hook.py` | `tests/claude-hooks.sh`: "post-edit: a file of another repository is left alone" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` … nor an interpreter found where the session is | `.moru/templates/claude-settings.json`, `.moru/scripts/moru_settings.py` | `tests/claude-hooks.sh`: "hooks: a .venv where the session is runs nothing (" |
| `.moru/rules/README.md#source-of-truth` an edited moru hook in `.claude/settings.json` fails; the repository's own settings stay | `.moru/scripts/check-moru.py`, `scripts/sync.py` | `tests/claude-hooks.sh`: "check-moru: an edited moru hook fails" |
| `.moru/rules/README.md#source-of-truth` the release and the git hooks reported at session start | `.moru/scripts/claude-hook.py` | `tests/claude-hooks.sh`: "session-start: names the release followed" |
| `.moru/rules/code.md#code` an edited file is formatted by its tool | `.moru/scripts/claude-hook.py`, `.moru/scripts/formats.sh` | `tests/claude-hooks.sh`: "post-edit: formats the edited Python file" |
| `.moru/rules/README.md#changing-a-rule` a sync comes from a checkout at the pinned release | `scripts/sync.py` | `tests/consumers.sh`: "pinned: sync from another moru is refused" |
| `.moru/rules/versioning.md#terms` a sync's release is an annotated tag | `scripts/sync.py` | `tests/sync.sh`: "sync refuses a lightweight tag" |
| `.moru/rules/README.md#changing-a-rule` `just sync-moru` fetches the pinned release | `just sync-moru` | `tests/consumers.sh`: "pinned: just sync-moru fetches the tag" |
| `.moru/rules/README.md#changing-a-rule` a new member starts from the newest release | `scripts/new-member.sh`, `just new-member` | `tests/consumers.sh`: "  … and pins the newest release" |
| `.moru/rules/versioning.md#terms` new-member's release is an annotated tag | `scripts/new-member.sh` | `tests/sync.sh`: "new-member skips a newer lightweight tag" |
| `.moru/rules/README.md#using-moru-elsewhere` a private repository from the skeleton | `scripts/new-member.sh` | `tests/consumers.sh`: "new-member --private creates a repository" |
| `.moru/rules/README.md#using-moru-elsewhere` a sync refuses uncommitted changes to files it does not write | `scripts/sync.py` | `tests/consumers.sh`: "sync refuses uncommitted changes" |
| `.moru/rules/python.md#projects` a Python repository's types and tests | `.moru/scripts/python-project.sh`, `.moru/scripts/moru-python.just` | `tests/release/python.sh`: "python: a type error fails just types" |
| `.moru/rules/python.md#dependencies` a known vulnerability fails a Python release | `.moru/scripts/python-project.sh`, `.moru/scripts/verify-release.sh` | `tests/release/python.sh`: "python: a known vulnerability fails just audit" |
| `.moru/rules/python.md#dependencies` `skip = audit` leaves the audit out, in a private Python repository only | `.moru/scripts/moru_conf.py`, `.moru/scripts/verify-release.sh` | `tests/plain.sh`: "python: skip = audit leaves the audit out" |
| `.moru/rules/python.md#projects` … every test has a limit: moru's, or the one in the settings file pytest reads | `.moru/scripts/python-project.sh` | `tests/plain.sh`: "python: a limit in a settings file pytest does not read counts for nothing" |
| `.moru/rules/python.md#projects` … a hanging test ends the run | `.moru/scripts/python-project.sh` | `tests/release/python.sh`: "python: a hanging test ends at the repository's own limit" |
| `.moru/rules/python.md#projects` … with a pytest that has the limit | `.moru/scripts/python-project.sh` | `tests/plain.sh`: "python: just test without pytest" |
| `.moru/rules/README.md#using-moru-elsewhere` a repository without Rust gets every check not about Rust | `.moru/scripts/moru-plain.just` | `tests/plain.sh`: "plain: just verify" |
| `.moru/rules/README.md#using-moru-elsewhere` a private repository publishes no crate: each says `publish = false` | `.moru/scripts/check-structure.py` | `tests/consumers.sh`: "private: a publishable crate is refused" |
| `.moru/rules/README.md#using-moru-elsewhere` a private repository is not checked for the private terms | `.moru/scripts/check-private.sh` | `tests/consumers.sh`: "private: a private term passes" |
| `.moru/rules/README.md#using-moru-elsewhere` `just verify` runs `verify-local` last | `just verify` | `tests/checks-structure.sh`: "verify runs verify-local after every other check" |
| `.moru/rules/README.md#using-moru-elsewhere` the `pre-push` hook runs `pre-push-local` | `.moru/scripts/hooks/pre-push`, `.moru/scripts/local-recipe.sh` | `tests/private-push.sh`: "pre-push runs a failing pre-push-local" |
| `.moru/rules/README.md#using-moru-elsewhere` the `pre-commit` hook runs `pre-commit-local` | `.moru/scripts/hooks/pre-commit`, `.moru/scripts/local-recipe.sh` | `tests/private-commit.sh`: "pre-commit runs a failing pre-commit-local" |
| `.moru/rules/README.md#using-moru-elsewhere` the `pre-merge-commit` hook runs `pre-commit-local` | `.moru/scripts/hooks/pre-merge-commit`, `.moru/scripts/local-recipe.sh` | `tests/private-commit.sh`: "pre-merge-commit runs pre-commit-local" |
| `.moru/rules/style.md#style` a private repository's documents | `.moru/scripts/check-structure.py` | `tests/consumers.sh`: "private: check-structure passes" |
| `.moru/rules/style.md#style` `crates = grouped` in a private repository only | `.moru/scripts/moru_conf.py` | `tests/checks-crates.sh`: "crates = grouped in a public repository is refused" |
| `.moru/rules/style.md#style` a crate in a group is the repository's own | `.moru/scripts/check-structure.py`, `.moru/scripts/check-deps.py` | `tests/checks-crates.sh`: "crates = grouped: a crate in a group is not external" |
| `.moru/rules/style.md#style` a Rust repository has `Cargo.toml` and `Cargo.lock` at the root | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "check-structure: a Cargo.lock git ignores" |
| `.moru/rules/style.md#style` a Python repository has `pyproject.toml` and `uv.lock` | `.moru/scripts/check-structure.py` | `tests/plain.sh`: "python: check-structure without uv.lock" |
| `.moru/rules/style.md#style` in moru, `just check`: the description | `scripts/check-description.py`, `just structure` | `tests/self-check.sh`: "check-description: CLAUDE.md differs" |
| `.moru/rules/style.md#description` in moru, one sentence | `just structure` | `tests/self-check.sh`: "check-description: two sentences in README.md" |
| `.moru/rules/style.md#description` in moru, … ending in a period | `just structure` | `tests/self-check.sh`: "check-description: no final period" |
| `.moru/rules/style.md#style` in moru, `just moru-check`: the generated regions | `scripts/sync.py`, `just moru-check` | `tests/sync.sh`: "sync --check --self reports a drifted .gitignore region" |
| `.moru/rules/style.md#names` a repository is `moru-<area>` | `scripts/new-member.sh` | `tests/sync.sh`: "new-member refuses an area starting with a digit" |
| `.moru/rules/style.md#names` a published crate is `moru-<area>-<part>` | `.moru/scripts/check-structure.py` | `tests/checks-crates.sh`: "  … named outside moru-test-<part>" |
| `.moru/rules/style.md#names` a published crate lives at `crates/<name>/` | `.moru/scripts/check-structure.py` | `tests/checks-crates.sh`: "  … in a directory of another name" |
| `.moru/rules/style.md#names` every crate is under `crates/` | `.moru/scripts/check-structure.py` | `tests/checks-crates.sh`: "member nested under crates/" |
| `.moru/rules/style.md#names` crates take the workspace version | `.moru/scripts/check-structure.py` | `tests/checks-crates.sh`: "  … with a version of its own" |
| `.moru/rules/style.md#names` the Python project has the repository's name | `.moru/scripts/check-structure.py` | `tests/plain.sh`: "public python: the project name is checked" |
| `.moru/rules/style.md#document-set` the required documents | `.moru/scripts/check-structure.py`, `just structure` | `tests/checks-structure.sh`: "check-structure: a missing required file" |
| `.moru/rules/style.md#style` no required document ignored by git | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "check-structure: a required document git ignores" |
| `.moru/rules/style.md#document-set` `docs/references/` | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "check-structure: docs/references/ is required" |
| `.moru/rules/style.md#document-set` `docs/references/` holds a file a commit keeps | `.moru/scripts/check-structure.py`, `.moru/scripts/moru_repo.py` | `tests/checks-structure.sh`: "check-structure: an empty docs/references/ fails" |
| `.moru/rules/style.md#document-set` the table headers of `docs/README.md` and `terminology.md`; `architecture.md` ends with `## Open questions` | `.moru/scripts/check-structure.py`, `.moru/scripts/moru_shapes.py` | `tests/checks-structure.sh`: "check-structure: the design documents' shapes" |
| `.moru/rules/style.md#document-set` `CLAUDE.md`: title, description, map, regions | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "a CLAUDE.md section of its own is refused" |
| `.moru/rules/style.md#document-set` `CLAUDE.md`: the title | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "a CLAUDE.md with another title is refused" |
| `.moru/rules/style.md#style` a private repository's `CLAUDE.md` has a title of any name | `.moru/scripts/check-structure.py` | `tests/consumers.sh`: "private: a CLAUDE.md without its title is refused" |
| `.moru/rules/style.md#document-set` `CLAUDE.md`: nothing else before the map or among the closing regions | `.moru/scripts/check-structure.py`, `.moru/scripts/moru_shapes.py` | `tests/checks-structure.sh`: "a CLAUDE.md paragraph before the map is refused" |
| `.moru/rules/style.md#document-set` the backlog's headings, in a public repository | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "a backlog heading renamed is refused" |
| `.moru/rules/style.md#document-set` the backlog's headings in their order | `.moru/scripts/check-structure.py`, `.moru/scripts/moru_structure.py` | `tests/checks-structure.sh`: "backlog headings out of order are refused" |
| `.moru/rules/style.md#document-set` the backlog has no section but its four | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "check-structure: a backlog section of its own is refused" |
| `.moru/rules/style.md#style` a private repository's backlog has no prescribed headings | `.moru/scripts/check-structure.py` | `tests/plain.sh`: "plain: a private backlog of its own shape passes" |
| `.moru/rules/style.md#document-set` `CHANGELOG.md`: the newest section is `## [<x.y.z>]` | `.moru/scripts/check-version.py` | `tests/checks-version.sh`: "check-version: a malformed newest heading" |
| `.moru/rules/style.md#description` the same in `CLAUDE.md` | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "a CLAUDE.md description that differs is refused" |
| `.moru/rules/style.md#description` one sentence ending in a period | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "a description without its final period is refused" |
| `.moru/rules/style.md#description` the same in `llms.txt` | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "an llms.txt description that differs is refused" |
| `.moru/rules/style.md#description` the same in the core crate's `description` | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "a crate manifest description that differs is refused" |
| `.moru/rules/style.md#description` the same in the crate root | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "a lib.rs description that differs is refused" |
| `.moru/rules/style.md#description` the same in `pyproject.toml` | `.moru/scripts/check-structure.py` | `tests/plain.sh`: "public python: the description in pyproject.toml is checked" |
| `.moru/rules/style.md#description` another published crate's own, one sentence ending in a period | `.moru/scripts/check-structure.py` | `tests/checks-crates.sh`: "  … without its final period" |
| `.moru/rules/style.md#readme` the title | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "a README with another title is refused" |
| `.moru/rules/style.md#readme` links that resolve on crates.io, in what moru generates (a member's own: review) | `.moru/templates/regions/README.md/` | `tests/layout.sh`: "a new member's README links resolve on crates.io" |
| `.moru/rules/style.md#readme` the status label | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "a status label outside the list is refused" |
| `.moru/rules/style.md#readme` the status line has its sentence | `.moru/scripts/check-structure.py`, `.moru/scripts/moru_shapes.py` | `tests/checks-structure.sh`: "check-structure: a status line without its sentence is refused" |
| `.moru/rules/style.md#readme` in moru, the label `active` and the sections `## Members`, `## Contents`, `## Setup` | `scripts/check-description.py`, `just structure` | `tests/self-check.sh`: "check-description: a status label other than active" |
| `.moru/rules/style.md#readme` the sections and their order | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "a README with its parts out of order is refused" |
| `.moru/rules/style.md#readme` nothing else at the top level | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "a README section of its own is refused" |
| `.moru/rules/style.md#readme` nothing else before the first section or among the closing regions | `.moru/scripts/check-structure.py`, `.moru/scripts/moru_shapes.py` | `tests/checks-structure.sh`: "a README paragraph before the status line is refused" |
| `.moru/rules/style.md#readme` *Scope* is a list; no plans | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "a Scope with a Planned list is refused" |
| `.moru/rules/style.md#readme` *Scope* ends with one `Out of scope` paragraph | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "a Scope with two Out of scope paragraphs is refused" |
| `.moru/rules/style.md#llmstxt` the title | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "an llms.txt with another title is refused" |
| `.moru/rules/style.md#llmstxt` its parts in order | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "check-structure: an llms.txt with its parts out of order is refused" |
| `.moru/rules/style.md#llmstxt` the status label is the README's | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "an llms.txt status label other than the README's is refused" |
| `.moru/rules/style.md#llmstxt` the status label is the README's, in moru | `scripts/check-description.py` | `tests/self-check.sh`: "check-description: llms.txt status label differs" |
| `.moru/rules/style.md#llmstxt` nothing else before `## Start here` or among the closing regions | `.moru/scripts/check-structure.py`, `.moru/scripts/moru_shapes.py` | `tests/checks-structure.sh`: "an llms.txt paragraph before Start here is refused" |
| `.moru/rules/style.md#formats` one `#` heading in `README.md`, `CLAUDE.md` and `llms.txt` | `.moru/scripts/check-structure.py` | `tests/checks-crates.sh`: "second level-1 heading" |
| `.moru/rules/style.md#formats` a heading is an ATX line, not underlined | `.moru/scripts/formats.sh`, `.moru/scripts/rumdl.toml` | `tests/release/rumdl.sh`: "an underlined heading is refused" |
| `.moru/rules/style.md#formats` … with no closing `#`s | `.moru/scripts/rumdl.toml` | `tests/release/rumdl.sh`: "a heading with closing #s is refused" |
| `.moru/rules/style.md#formats` prose within 80 characters | `.moru/scripts/formats.sh`, `.moru/scripts/rumdl.toml`, `just fmt-check` | `tests/release/rumdl.sh`: "a long prose line fails check" |
| `.moru/rules/style.md#formats` a markdownlint, rumdl or prettier-ignore comment that turns rules off is refused | `.moru/scripts/formats.sh` | `tests/formats.sh`: "a markdownlint comment that turns rules off is refused" |
| `.moru/rules/style.md#formats` the width is moru's: a repository's own rumdl settings exempt nothing | `.moru/scripts/formats.sh` | `tests/release/rumdl.sh`: "a repository's own rumdl.toml is not read" |
| `.moru/rules/style.md#formats` rumdl pinned, given every Markdown file whose width `moru-width` does not exempt | `.moru/scripts/formats.sh` | `tests/formats.sh`: "check runs the pinned rumdl on the Markdown files" |
| `.moru/rules/style.md#formats` a rumdl finding fails the check | `.moru/scripts/formats.sh` | `tests/formats.sh`: "a rumdl failure fails check" |
| `.moru/rules/style.md#formats` `-moru-width` turns off the width and the reference check, not the whitespace checks | `.moru/scripts/formats.sh` | `tests/formats.sh`: "-moru-width: trailing whitespace still fails" |
| `.moru/rules/style.md#formats` … a `-moru-width` page's paths are not read | `.moru/scripts/check-refs.py` | `tests/refs.sh`: "check-refs: history, placeholders, URLs and a lone directory are not references" |
| `.moru/rules/style.md#formats` `moru-width=own` in a private repository only | `.moru/scripts/check-structure.py` | `tests/checks-structure.sh`: "check-structure: moru-width=own in a public repository" |
| `.moru/rules/style.md#formats` … a `moru-width=own` page's paths are read | `.moru/scripts/check-refs.py` | `tests/consumers.sh`: "private: a moru-width=own page's paths are read" |
| `.moru/rules/language.md#language` no Hangul in a commit message | `.moru/scripts/check-commit-msg.sh`, `.moru/scripts/hooks/commit-msg` | `tests/private-commit.sh`: "a Hangul subject" |
| `.moru/rules/language.md#language` no Hangul in a trailer | `.moru/scripts/check-commit-msg.sh`, `.moru/scripts/hooks/pre-push` | `tests/private-push.sh`: "pre-push refuses a Hangul trailer" |
| `.moru/rules/language.md#language` no Hangul in a tag message | `.moru/scripts/check-commit-msg.sh`, `.moru/scripts/hooks/pre-push` | `tests/private-commit.sh`: "pre-push refuses a Hangul tag message" |
| `.moru/rules/language.md#language` commit and tag messages are UTF-8 | `.moru/scripts/check-private.sh`, `.moru/scripts/commit-message.sh` | `tests/private-commit.sh`: "--commits: a recorded message not in UTF-8" |
| `.moru/rules/documentation.md#api-documentation` examples are doctests that run | `just test`, `.moru/scripts/has-lib.sh` | `tests/checks-recipes.sh`: "test: a workspace with a library runs its doctests" |
| `.moru/rules/rust.md#code` deps checked for both Linux targets | `.moru/scripts/check-deps.py` | `tests/checks-crates.sh`: "aarch64-only dependency in the default build" |
| `.moru/rules/rust.md#code` … with musl as well as gnu | `.moru/scripts/check-deps.py` | `tests/checks-crates.sh`: "musl-only dependency in the default build" |
| `.moru/rules/code.md#code` a source file within 500 lines | `.moru/scripts/check-size.py`, `just size` | `tests/checks-structure.sh`: "last line without newline counts" |
| `.moru/rules/code.md#code` a size exception has a reason | `.moru/scripts/check-size.py`, `.moru/scripts/moru_exceptions.py` | `tests/checks-structure.sh`: "check-size: an exception without a reason" |
| `.moru/rules/code.md#code` in moru, a script of `scripts/`, `.moru/scripts/` or `tests/` within 500 lines | `scripts/check-recipes.py`, `just check` | `tests/self-check.sh`: "check-recipes: a script over 500 lines" |
| `.moru/rules/code.md#code` shell formatted with `shfmt` | `.moru/scripts/formats.sh` | `tests/formats.sh`: "unformatted shell fails check" |
| `.moru/rules/code.md#code` shell linted with `shellcheck` | `.moru/scripts/formats.sh`, `just lint` | `tests/formats.sh`: "a shellcheck finding fails lint" |
| `.moru/rules/code.md#code` a tool's own exclude setting exempts no file: an `.editorconfig` `ignore` key is refused | `.moru/scripts/formats.sh` | `tests/formats.sh`: "an .editorconfig ignore key is refused" |
| `.moru/rules/code.md#code` every Rust file formatted with `rustfmt` | `.moru/scripts/formats.sh` | `tests/formats.sh`: "Rust: a file outside every crate fails check" |
| `.moru/rules/rust.md#code` every Rust file formatted with the shared `rustfmt.toml` | `.moru/scripts/formats.sh` | `tests/formats.sh`: "Rust: a nested .rustfmt.toml does not replace the root one" |
| `.moru/rules/documentation.md#principles` a path or anchor a document or script comment names exists | `.moru/scripts/check-refs.py`, `.moru/scripts/moru_references.py`, `just refs` | `tests/refs.sh`: "check-refs: a renamed script fails" |
| `.moru/rules/documentation.md#principles` … a command with arguments names its script | `.moru/scripts/moru_references.py` | `tests/refs.sh`: "check-refs: a command with arguments whose script is gone fails" |
| `.moru/rules/documentation.md#principles` … an anchor names a heading as CommonMark reads it (underlined, indented), none in an HTML comment | `.moru/scripts/check-refs.py`, `.moru/scripts/moru_markdown.py` | `tests/refs.sh`: "check-refs: an underlined or indented heading has an anchor" |
| `.moru/rules/documentation.md#principles` … a path git ignores is not held, absent or not | `.moru/scripts/check-refs.py` | `tests/refs.sh`: "check-refs: a code span or a comment naming an ignored path that is absent fails" |
| `.moru/rules/documentation.md#principles` … and is listed in `scripts/ref-exceptions.txt` | `.moru/scripts/check-refs.py` | `tests/refs.sh`: "check-refs: an ignored path that exists, listed in scripts/ref-exceptions.txt, passes" |
| `.moru/rules/documentation.md#principles` in the backlog and plans (`docs/plans/backlog.md`, `docs/plans/active/<slug>.md`) a missing path, in a code span or a link, is not reported; an anchor on a file that exists is | `.moru/scripts/check-refs.py` | `tests/refs.sh`: "check-refs: a missing path in the backlog or a plan passes" |
| `.moru/rules/documentation.md#principles` a path a repository names but does not hold on purpose is listed with its reason | `.moru/scripts/check-refs.py` | `tests/refs.sh`: "check-refs: a path in scripts/ref-exceptions.txt passes" |
| `.moru/rules/documentation.md#principles` … the reason is required | `.moru/scripts/check-refs.py`, `.moru/scripts/moru_exceptions.py` | `tests/refs.sh`: "check-refs: an exception without a reason fails" |
| `.moru/rules/documentation.md#evidence` a file of another project is cited as `<project>:<path>` and not read; a local `file:line` still is | `.moru/scripts/check-refs.py`, `.moru/scripts/moru_references.py` | `tests/refs.sh`: "check-refs: a file of another project passes" |
| `.moru/rules/documentation.md#principles` one fact, one place: in moru, the copies a file's shape needs (the Members lists of `README.md` and `llms.txt`, the Python version of every script and tool config, the length limits `just --list` shows) agree | `scripts/check-copies.py`, `just check` | `tests/self-check.sh`: "check-copies: a member missing from llms.txt" |
| `.moru/rules/rust.md#toolchain` a gate tool is pinned at one version on all its lines of `tools.txt`, the one `gate-tool.sh` reads | `scripts/check-copies.py`, `just check` | `tests/self-check.sh`: "check-copies: a tool pinned at two versions" |
| `.moru/rules/code.md#code` recipes stay short: in moru, a shebang or `[script]` recipe of its own justfile or of `.moru/scripts/*.just` holds at most `moru_recipes.MAX_SHEBANG_LINES` lines | `scripts/check-recipes.py`, `just check` | `tests/self-check.sh`: "check-recipes: a shebang recipe over the limit" |
| `.moru/rules/code.md#code` recipes stay short: a shebang or `[script]` recipe of a repository's justfile, a file it imports or a module holds at most `MAX_SHEBANG_LINES` lines (`.moru/scripts/moru_recipes.py`) | `.moru/scripts/moru_recipes.py`, `just recipes`, `just verify` | `tests/checks-recipes.sh`: "recipes: a member's shebang recipe over the limit" |
| `.moru/rules/code.md#code` recipes stay short, in a repository without Rust | `.moru/scripts/moru_recipes.py`, `just verify` | `tests/plain.sh`: "plain: just verify fails a shebang recipe over the limit" |
| `.moru/rules/code.md#code` whitespace of every text file | `.moru/scripts/formats.sh` | `tests/formats.sh`: "trailing whitespace fails check" |
| `.moru/rules/code.md#code` … applied by `just fmt` | `.moru/scripts/formats.sh` | `tests/formats.sh`: "write removes trailing whitespace" |
| `.moru/rules/code.md#code` a `-text` file is skipped | `.moru/scripts/formats.sh` | `tests/formats.sh`: "binary and -text files are skipped" |
| `.moru/rules/dependencies.md#development-tools` `just setup` checks the prerequisites | `.moru/scripts/setup.sh`, `just setup` | `tests/install.sh`: "setup with prerequisites missing fails" |
| `.moru/rules/dependencies.md#development-tools` fewer prerequisites without Rust | `.moru/scripts/setup.sh` | `tests/install.sh`: "setup without Rust and with prerequisites missing" |
| `.moru/rules/dependencies.md#development-tools` the Python of moru's scripts, named when missing | `.moru/scripts/setup.sh` | `tests/install.sh`: "setup without a Python for moru's scripts names it" |
| `.moru/rules/dependencies.md#development-tools` moru's scripts keep no environment | `.moru/scripts/moru_conf.py` (the first line of every Python script) | `tests/python.sh`: "the scripts keep no environment in uv's cache" |
| `.moru/rules/dependencies.md#development-tools` `just machine` installs every prerequisite | `scripts/machine.sh`, `just machine` | none: which apt package provides each command is checked in review (scripts/machine/packages.txt) |
| `.moru/rules/dependencies.md#machine-resources` a memory cap for all runs | `.moru/scripts/guard.sh` | `tests/release/guard.sh`: "command over the cap is stopped" |
| `.moru/rules/dependencies.md#machine-resources` a memory cap per test process cargo starts | `.moru/scripts/guard.sh` | `tests/release/guard-runner.sh`: "test runner applies the limit, keeps stdin" |
| `.moru/rules/dependencies.md#machine-resources` parallelism sized to the memory | `.moru/scripts/guard.sh` | `tests/release/guard.sh`: "jobs follow the memory available" |
| `.moru/rules/dependencies.md#machine-resources` temporary files off `/tmp` | `.moru/scripts/guard.sh` | `tests/release/guard.sh`: "TMPDIR moves to target/tmp" |
| `.moru/rules/dependencies.md#machine-resources` a free-disk floor to start | `.moru/scripts/guard.sh`, `.moru/scripts/guard-disk.sh` | `tests/release/guard.sh`: "below the disk floor is refused" |
| `.moru/rules/dependencies.md#machine-resources` a lower floor stops the run | `.moru/scripts/guard-disk.sh` | `tests/release/guard.sh`: "a run stopped below the floor fails even if its command exits 0" |
| `.moru/rules/dependencies.md#machine-resources` lower CPU and out-of-memory priority | `.moru/scripts/guard.sh` | `tests/release/guard.sh`: "nice and oom_score_adj apply" |
| `.moru/rules/dependencies.md#machine-resources` one run at a time | `.moru/scripts/guard-queue.sh` | `tests/release/guard.sh`: "queue: a run waits for the lock" |
| `.moru/rules/dependencies.md#machine-resources` mutation runs build where `mutants_tmp` says and leave nothing there | `.moru/scripts/mutants.sh`, `.moru/scripts/moru_resources.py` | `tests/checks-mutants.sh`: "mutants: this machine's place for its builds" |
| `.moru/rules/releasing.md#release-procedure` the release checks run in a fresh clone, deleted however the run ends | `.moru/scripts/release-check.sh`, `just release-check` | `tests/release-check.sh`: "release-check: a stopped run" |
| `.moru/rules/dependencies.md#machine-resources` limits from `resources.conf` | `.moru/scripts/guard.sh`, `.moru/scripts/moru_resources.py` | `tests/release/guard.sh`: "invalid value is refused" |
| `.moru/rules/dependencies.md#machine-resources` `just setup` writes a commented-out copy | `.moru/scripts/setup.sh` | `tests/install.sh`: "setup writes the limits file first" |
| `.moru/rules/dependencies.md#machine-resources` the stricter of `moru.conf` and the machine | `.moru/scripts/guard.sh`, `.moru/scripts/moru_conf.py` | `tests/release/guard.sh`: "moru.conf minimums above the user's" |
| `.moru/rules/dependencies.md#machine-resources` a minimum that cannot be applied refuses | `.moru/scripts/guard.sh` | `tests/release/guard.sh`: "moru.conf minimums refuse without a cap" |
| `.moru/rules/dependencies.md#machine-resources` the limits hold in a nested run | `.moru/scripts/guard-nested.sh` | `tests/release/guard.sh`: "nested run inside a capped run meets the required cap" |
| `.moru/rules/dependencies.md#machine-resources` in moru, the regression tests run through `guard.sh` | `scripts/run-tests.sh` | `tests/self-check.sh`: "run-tests: an unguarded run goes through guard" |
| `.moru/rules/dependencies.md#machine-resources` a limit that is hit names the limit and where to change it | `.moru/scripts/guard.sh` | `tests/release/guard-runner.sh`: "test killed under the limit names test_memory_max" |
| `.moru/rules/testing.md#live-checks` `just live` fails with `live-local` | `just live` | `tests/checks-structure.sh`: "live runs live-local and fails with it" |
| `.moru/rules/testing.md#live-checks` no `live-local`: `just live` fails | `just live` | `tests/checks-structure.sh`: "live without a live-local recipe fails" |
| `.moru/rules/rust.md#toolchain` the MSRV builds | `.moru/scripts/msrv.sh`, `just msrv` | `tests/install.sh`: "just msrv runs with the stubs" |
| `.moru/rules/rust.md#toolchain` toolchain components on the active toolchain | `.moru/scripts/setup.sh`, `just setup` | `tests/install.sh`: "setup adds the toolchain components" |
| `.moru/rules/dependencies.md#development-tools` `shellcheck` and `shfmt` run only at the pinned version | `.moru/scripts/formats.sh`, `.moru/scripts/gate-tool.sh` | `tests/formats.sh`: "shfmt at another version stops check" |
| `.moru/rules/dependencies.md#development-tools` every repository's setup installs them, a cargo subcommand only with Rust | `.moru/scripts/install-tools.sh`, `just setup`, `just machine` | `tests/install.sh`: "install-tools --common installs into ~/.local/bin" |
| `.moru/rules/rust.md#toolchain` gate tools pinned and hash-checked | `.moru/scripts/install-tools.sh`, `.moru/scripts/tools.txt` | `tests/install.sh`: "SHA-256 mismatch fails" |
| `.moru/rules/rust.md#toolchain` a gate runs its pinned tool only at the pinned version | `.moru/scripts/gate-tool.sh`, `just semver`, `just audit`, `just mutants`, `just fuzz`, `just test` | `tests/checks-recipes.sh`: "semver: a gate tool at another version" |
| `.moru/rules/rust.md#toolchain` a source-built gate tool is built with `--locked` | `.moru/scripts/install-tools.sh`, `just setup-source` | none: a build from source takes minutes and the network; the flag is read in review |
| `.moru/rules/rust.md#toolchain` optional tools named when missing | `.moru/scripts/test-target.sh`, `just test-target` | `tests/install.sh`: "just test-target without the target installed" |
| `.moru/rules/rust.md#toolchain` `just test-target` on a Linux target only | `just test-target` | `tests/install.sh`: "just test-target with an unknown target" |
| `.moru/rules/rust.md#code` each crate linted alone | `just lint`, `.moru/scripts/crates.sh` | `tests/checks-crates.sh`: "lint: a crate that uses a feature it does not ask for" |
| `.moru/rules/rust.md#code` each crate tested alone with its default features | `just test`, `.moru/scripts/crates.sh` | `tests/checks-crates.sh`: "test: each crate also runs with its default features" |
| `.moru/rules/rust.md#code` … also in a workspace of one crate | `just test` | `tests/checks-crates.sh`: "test: a single crate also runs with its default features" |
| `.moru/rules/rust.md#code` a `clippy.toml` entry clippy cannot use, which blocks nothing, is an error | `.moru/scripts/lint.sh`, `just lint` | `tests/checks-crates.sh`: "lint: a clippy.toml entry that names no function" |
| `.moru/rules/rust.md#code` a dependency no code uses is an error | `.moru/scripts/lint.sh`, `just lint` | `tests/checks-crates.sh`: "lint: a dependency no code uses" |
| `.moru/rules/versioning.md#msrv` each published crate takes the workspace's `rust-version` | `.moru/scripts/check-structure.py` | `tests/checks-crates.sh`: "  … with an MSRV of its own" |
| `.moru/rules/rust.md#dependencies` the benchmarks build at the dependencies' minimums | `.moru/scripts/min-versions.sh` | `tests/checks-min-versions.sh`: "min-versions stops at a benchmark that does not build" |
| `.moru/rules/rust.md#code` `just verify` tests every crate, a cdylib-only one included | `just test`, `.moru/scripts/has-lib.sh` | `tests/checks-recipes.sh`: "test: a cdylib-only workspace runs its unit tests, no doctests" |
| `.moru/rules/rust.md#code` `unwrap` / `expect` / `panic!` denied in library code | `.moru/templates/lints.toml`, `just lint` | `tests/checks-gates.sh`: "lint: unwrap in library code" |
| `.moru/rules/rust.md#code` `unreachable!` denied in library code | `.moru/templates/lints.toml`, `just lint` | `tests/checks-gates.sh`: "lint: unreachable! in library code" |
| `.moru/rules/rust.md#code` lossy casts denied | `.moru/templates/lints.toml`, `just lint` | `tests/checks-gates.sh`: "lint: a lossy as cast" |
| `.moru/rules/rust.md#code` `unsafe` forbidden | `.moru/templates/lints.toml`, `just lint` | `tests/checks-gates.sh`: "lint: unsafe code" |
| `.moru/rules/rust.md#code` public items documented (`missing_docs`) | `.moru/templates/lints.toml`, `just lint` | `tests/checks-gates.sh`: "lint: an undocumented public item" |
| `.moru/rules/rust.md#code` rustdoc warnings fail `just doc` | `just doc` | `tests/checks-recipes.sh`: "doc: a broken intra-doc link fails" |
| `.moru/rules/rust.md#code` the shared lints are not lowered outside the region | `.moru/scripts/check-moru.py` | `tests/sync-check-moru.sh`: "allow after the region" |
| `.moru/rules/rust.md#code` a crate's `[lints]` only inherits | `.moru/scripts/check-moru.py` | `tests/sync-check-moru.sh`: "crate [lints] table" |
| `.moru/rules/rust.md#code` every crate inherits the shared lints | `.moru/scripts/check-structure.py` | `tests/checks-crates.sh`: "crate without [lints] workspace = true" |
| `.moru/rules/rust.md#code` no `rustflags` | `.moru/scripts/check-moru.py` | `tests/sync-check-moru.sh`: "check-moru: rustflags in a cargo config" |
| `.moru/rules/rust.md#code` no `.clippy.toml`, and no `clippy.toml` but at the root and in `fuzz/` | `.moru/scripts/check-moru.py` | `tests/sync-check-moru.sh`: "check-moru: a $f beside clippy.toml" |
| `.moru/rules/rust.md#code` no `allow-…` key in a `clippy.toml` | `.moru/scripts/check-moru.py` | `tests/sync-check-moru.sh`: "check-moru: allow-… = true in a clippy.toml" |
| `.moru/rules/rust.md#code` `overflow-checks = true` in release builds | `.moru/scripts/check-moru.py` | `tests/sync-check-moru.sh`: "no overflow-checks in [profile.release]" |
| `.moru/rules/rust.md#code` `skip = docs` in a private repository only | `.moru/scripts/moru_conf.py` | `tests/consumers.sh`: "skip docs in a public repository is refused" |
| `.moru/rules/rust.md#testing` fuzzing runs on stable without a sanitizer | `.moru/scripts/fuzz.sh`, `just fuzz`, `just fuzz-repro` | `tests/checks-recipes.sh`: "fuzz-repro: a path from a subdirectory" |
| `.moru/rules/rust.md#testing` `just fuzz-all` fuzzes every target, also after one failed | `.moru/scripts/fuzz.sh`, `just fuzz-all` | `tests/checks-recipes.sh`: "fuzz-all: a failing target does not stop the next" |
| `.moru/rules/rust.md#code` the targets `just test` leaves out linted | `just lint`, `.moru/scripts/cargo-metadata.py` | `tests/checks-crates.sh`: "lint: a test with test = false" |
| `.moru/rules/rust.md#code` the fuzz targets formatted | `just fmt-check` | `tests/checks-crates.sh`: "fmt-check: an unformatted fuzz target" |
| `.moru/rules/rust.md#code` the fuzz targets linted | `just lint` | `tests/checks-crates.sh`: "lint: a clippy warning in a fuzz target" |
| `.moru/rules/rust.md#code` `fuzz/Cargo.lock` kept current | `just lint` | `tests/checks-crates.sh`: "lint: an out-of-date fuzz/Cargo.lock" |
| `.moru/rules/rust.md#dependencies` no external crate in the default build | `.moru/scripts/check-deps.py`, `just deps` | `tests/checks-crates.sh`: "allow-listed crate in the default build" |
| `.moru/rules/rust.md#dependencies` every shipped external crate allow-listed | `.moru/scripts/check-deps.py` | `tests/checks-crates.sh`: "vendored crate not on the allow-list" |
| `.moru/rules/rust.md#dependencies` … build dependencies too | `.moru/scripts/check-deps.py` | `tests/checks-crates.sh`: "check-deps: a build-dependency in the default build" |
| `.moru/rules/rust.md#dependencies` … a listed crate that reaches no shipped build is refused | `.moru/scripts/check-deps.py` | `tests/checks-crates.sh`: "check-deps: an allow-listed crate no build reaches" |
| `.moru/rules/rust.md#dependencies` a test helper's dependencies are not shipped | `.moru/scripts/check-deps.py` | `tests/checks-crates.sh`: "check-deps: a test helper's dependency needs no allow-list" |
| `.moru/rules/rust.md#dependencies` a test helper is shipped when a shipped crate reaches it | `.moru/scripts/check-deps.py` | `tests/checks-crates.sh`: "  … unless a shipped crate reaches it through another member" |
| `.moru/rules/rust.md#dependencies` a private repository has no test helper | `.moru/scripts/check-deps.py` | `tests/checks-crates.sh`: "check-deps: in a private repository a library a sibling tests with is checked" |
| `.moru/rules/rust.md#dependencies` a moru member's crate marked `default` | `.moru/scripts/check-deps.py` | `tests/checks-crates.sh`: "a moru member's crate in the default build, not marked" |
| `.moru/rules/rust.md#dependencies` `skip = deps-default` | `.moru/scripts/check-deps.py` | `tests/checks-crates.sh`: "skip = deps-default lets an allow-listed crate into the default build" |
| `.moru/rules/rust.md#dependencies` each direct dependency at its minimum | `.moru/scripts/min-versions.sh`, `just min-versions` | `tests/checks-min-versions.sh`: "min-versions checks each crate ends at its minimum" |
| `.moru/rules/rust.md#dependencies` … refused where two requirements of one crate have different minimums | `.moru/scripts/min-versions.sh`, `just min-versions` | `tests/checks-min-versions.sh`: "min-versions --plan refuses requirements of one series that disagree" |
| `.moru/rules/rust.md#dependencies` … and a requirement that spans two release series | `.moru/scripts/min-versions.sh`, `just min-versions` | `tests/checks-min-versions.sh`: "min-versions --plan refuses a requirement that spans two series" |
| `.moru/rules/rust.md#dependencies` `skip = min-versions` in a private repository only | `.moru/scripts/moru_conf.py` | `tests/checks-min-versions.sh`: "skip = min-versions needs a private repository" |
| `.moru/rules/rust.md#dependencies` `just dev-link` patches a member's crates | `.moru/scripts/dev-link.py`, `just dev-link` | `tests/checks-lock.sh`: "dev-link: a member this one uses" |
| `.moru/rules/rust.md#dependencies` an active link fails `just verify` | `.moru/scripts/check-lock.py` | `tests/checks-lock.sh`: "  … check-lock fails while it is active" |
| `.moru/rules/rust.md#dependencies` no dev-link over a committed `.cargo/config.toml` | `.moru/scripts/dev-link.py` | `tests/checks-lock.sh`: "dev-link: a tracked config, though it starts with dev-link's mark" |
| `.moru/rules/rust.md#dependencies` a path outside the repository refused | `.moru/scripts/check-lock.py` | `tests/checks-lock.sh`: "check-lock: a crate from a path outside" |
| `.moru/rules/rust.md#dependencies` a git source on the machine refused | `.moru/scripts/check-lock.py` | `tests/checks-lock.sh`: "check-lock: a file:// git source" |
| `.moru/rules/rust.md#dependencies` a local moru checkout accepted with a warning | `.moru/scripts/check-lock.py` | `tests/checks-lock.sh`: "check-lock: a local moru checkout" |
| `.moru/rules/rust.md#dependencies` never pushed against a local checkout | `.moru/scripts/check-lock.py`, `.moru/scripts/hooks/pre-push` | `tests/private-push.sh`: "pre-push: a local moru checkout" |
| `.moru/rules/rust.md#dependencies` never pushed against a local checkout: what each pushed branch and tag points at | `.moru/scripts/check-paths.py`, `.moru/scripts/hooks/pre-push` | `tests/push-paths.sh`: "check-paths: develop pushed from another branch" |
| `.moru/rules/rust.md#dependencies` never pushed against a git source on the machine: what each pushed branch and tag points at | `.moru/scripts/check-paths.py`, `.moru/scripts/hooks/pre-push` | `tests/push-paths.sh`: "check-paths: a git source on the machine" |
| `.moru/rules/releasing.md#release-procedure` a release only after the release checks passed at its commit, in a tree with no uncommitted file (that it is a fresh clone: in review) | `.moru/scripts/release.sh`, `just release`, `just verify-release` | `tests/procedures.sh`: "release refuses a commit the release checks have not passed at" |
| `.moru/rules/releasing.md#release-procedure` … a hotfix too | `.moru/scripts/release.sh`, `just hotfix` | `tests/procedures.sh`: "hotfix refuses a commit the release checks have not passed at" |
| `.moru/rules/releasing.md#release-procedure` `just verify-release` records the release checks | `.moru/scripts/moru.just`, `just verify-release` | `tests/checks-recipes.sh`: "verify-release: the recipe records the release checks at HEAD" |
| `.moru/rules/releasing.md#release-procedure` a hotfix leaves `develop` merging `main` with the version it must take | `.moru/scripts/release.sh`, `just hotfix` | `tests/procedures.sh`: "hotfix right after a release" |
| `.moru/rules/releasing.md#release-procedure` abandoning a hotfix keeps a merge into `develop` that is not committed | `.moru/scripts/release.sh`, `just abandon` | `tests/procedures.sh`: "abandon refuses while a hotfix's merge is not committed" |
| `.moru/rules/releasing.md#release-procedure` abandon takes only a release's version | `.moru/scripts/release.sh`, `just abandon` | `tests/procedures.sh`: "abandon refuses a tag that is no release's version" |
| `.moru/rules/releasing.md#release-procedure` the release checks recorded only in a tree with no change or untracked file | `.moru/scripts/release.sh` | `tests/procedures.sh`: "the release checks are not recorded in a tree with an untracked file" |
| `.moru/rules/releasing.md#release-procedure` `main` only fast-forwarded | `.moru/scripts/release.sh`, `just release` | `tests/procedures.sh`: "release refuses while develop does not hold main's release" |
| `.moru/rules/releasing.md#release-procedure` a release from `develop` | `.moru/scripts/release.sh`, `just release` | `tests/procedures.sh`: "release refuses a branch other than develop" |
| `.moru/rules/releasing.md#release-procedure` a hotfix is one commit on `main` | `.moru/scripts/release.sh`, `just hotfix` | `tests/procedures.sh`: "hotfix refuses a branch of more than one commit on main" |
| `.moru/rules/releasing.md#release-procedure` … not a merge | `.moru/scripts/release.sh`, `just hotfix` | `tests/procedures.sh`: "hotfix refuses a merge commit on main" |
| `.moru/rules/releasing.md#release-procedure` a hotfix needs a `develop`, local or on origin, checked before the cut | `.moru/scripts/release.sh`, `just hotfix` | `tests/procedures.sh`: "hotfix refuses without a develop, before the cut" |
| `.moru/rules/releasing.md#release-procedure` a hotfix from `hotfix/<slug>` | `.moru/scripts/release.sh`, `just hotfix` | `tests/procedures.sh`: "hotfix refuses a branch other than hotfix/<slug>" |
| `.moru/rules/releasing.md#release-procedure` a hotfix released, then merged into `develop` | `.moru/scripts/release.sh`, `just hotfix` | `tests/procedures.sh`: "hotfix: main at its commit, tagged, merged into develop uncommitted" |
| `.moru/rules/releasing.md#release-procedure` the push names the earlier releases still local | `.moru/scripts/release.sh` | `tests/procedures.sh`: "a release's push names an earlier release left local" |
| `.moru/rules/releasing.md#release-procedure` a pushed release is never abandoned | `.moru/scripts/release.sh`, `just abandon` | `tests/procedures.sh`: "abandon refuses a release origin holds" |
| `.moru/rules/releasing.md#release-procedure` a released version is not cut again while origin holds its tag | `.moru/scripts/release.sh`, `just release` | `tests/procedures.sh`: "release refuses a version origin holds" |
| `.moru/rules/releasing.md#release-procedure` `main` is not moved under a worktree that has it checked out | `.moru/scripts/release.sh`, `just release`, `just abandon` | `tests/procedures.sh`: "abandon refuses while main is checked out in a worktree" |
| `.moru/rules/releasing.md#release-procedure` a release is above the latest one | `.moru/scripts/release.sh`, `.moru/scripts/check-version.py`, `just release` | `tests/procedures.sh`: "release refuses a version below the latest release" |
| `.moru/rules/releasing.md#release-procedure` a hotfix is merged into `develop` where it is checked out | `.moru/scripts/release.sh`, `just hotfix` | `tests/procedures.sh`: "hotfix refuses while develop is checked out in another worktree" |
| `.moru/rules/releasing.md#release-procedure` a pushed release is never abandoned: a hotfix whose merge origin's `develop` holds | `.moru/scripts/release.sh`, `just abandon` | `tests/procedures.sh`: "abandon refuses a hotfix whose merge origin's develop holds" |
| `.moru/rules/releasing.md#release-procedure` abandoning a hotfix leaves it out of `develop` | `.moru/scripts/release.sh`, `just abandon` | `tests/procedures.sh`: "abandon refuses a hotfix develop has moved past" |
| `.moru/rules/releasing.md#release-procedure` an abandoned release leaves `main` at the newest release tag left | `.moru/scripts/release.sh`, `just abandon` | `tests/procedures.sh`: "  … main back to the hotfix it merged" |
| `.moru/rules/releasing.md#release-procedure` only the newest release is abandoned | `.moru/scripts/release.sh` | `tests/procedures.sh`: "abandon refuses a release main has moved past" |
| `.moru/rules/releasing.md#release-procedure` abandoning a hotfix undoes its merge into `develop` | `.moru/scripts/release.sh` | `tests/procedures.sh`: "abandoning a hotfix undoes develop's merge" |
| `.moru/rules/releasing.md#distribution` a release deployed against local checkouts is refused on any remote | `.moru/scripts/check-paths.py`, `.moru/scripts/hooks/pre-push` | `tests/push-paths.sh`: "check-paths: a deployed release pushed with a newer one" |
| `.moru/rules/rust.md#dependencies` never published against a local path | `just publish-dry`, `just publish`, `.moru/scripts/check-lock.py` | `tests/checks-recipes.sh`: "publish-dry: a path dependency outside the repository" |
| `.moru/rules/rust.md#dependencies` a public release refuses a path | `.moru/scripts/check-lock.py`, `just audit` | `tests/checks-lock.sh`: "check-lock --release, public: refused at its release tag" |
| `.moru/rules/rust.md#dependencies` a private release only at the checkout's release tag | `.moru/scripts/check-lock.py` | `tests/checks-lock.sh`: "check-lock --release, private: past its release tag" |
| `.moru/rules/rust.md#dependencies` a release refuses a git source (cargo-deny run directly, offline) | `.moru/templates/deny.toml`, `just audit` | `tests/checks-gates.sh`: "audit: cargo deny refuses a git source" |
| `.moru/rules/rust.md#dependencies` only the licenses the region allows (cargo-deny run directly) | `.moru/templates/deny.toml`, `just audit` | `tests/checks-gates.sh`: "audit: cargo deny refuses a license the region does not allow" |
| `.moru/rules/rust.md#dependencies` no duplicate versions (cargo-deny run directly) | `.moru/templates/deny.toml`, `just audit` | `tests/checks-gates.sh`: "audit: cargo deny refuses two versions of a crate" |
| `.moru/rules/rust.md#dependencies` advisories | `.moru/templates/deny.toml`, `just audit` | none: the advisory database needs the network |
| `.moru/rules/rust.md#dependencies` a cargo-deny skip has its reason | `.moru/scripts/check-moru.py` | `tests/sync-check-moru.sh`: "check-moru: a deny skip without a reason" |
| `.moru/rules/rust.md#dependencies` an advisory ignore has its reason | `.moru/scripts/check-moru.py` | `tests/sync-check-moru.sh`: "check-moru: an advisory ignore without a reason" |
| `.moru/rules/rust.md#dependencies` a license exception in a private repository only | `.moru/scripts/check-moru.py` | `tests/sync-check-moru.sh`: "check-moru: a license exception in a public repository" |
| `.moru/rules/rust.md#dependencies` the shared license allow-list stays | `.moru/scripts/check-moru.py` | `tests/sync-check-moru.sh`: "check-moru: a private repository still cannot widen the shared allow-list" |
| `.moru/rules/rust.md#testing` a surviving mutant fails | `just mutants` | `tests/checks-mutants.sh`: "mutants: a missed one alone fails" |
| `.moru/rules/rust.md#testing` a mutant is missed only when `cargo test`, doctests included, misses it too | `.moru/scripts/mutants.sh`, `just mutants` | `tests/checks-mutants.sh`: "mutants: one both runs miss fails beside one that is caught" |
| `.moru/rules/rust.md#testing` … a doctest included, with the real cargo-mutants and nextest | `.moru/scripts/mutants.sh`, `just mutants` | `tests/release/mutants.sh`: "mutants: what only a doctest catches is caught, by the real tools" |
| `.moru/rules/rust.md#testing` `skip = mutants` leaves the gate out of `just verify-release`, in a private repository only | `.moru/scripts/moru_conf.py`, `.moru/scripts/verify-release.sh` | `tests/checks-recipes.sh`: "verify-release: skip = mutants leaves the gate out" |
| `.moru/rules/rust.md#testing` `skip = mutants` still runs a `just mutants` asked for | `.moru/scripts/mutants-parts.sh` | `tests/checks-mutants.sh`: "mutants: skip = mutants still runs a run asked for" |
| `.moru/rules/rust.md#testing` a timeout counts as caught | `just mutants` | `tests/checks-mutants.sh`: "mutants: timeouts only count as caught" |
| `.moru/rules/rust.md#testing` … after at least a floor `just mutants` sets, unless the run or `.cargo/mutants.toml` sets its own | `.moru/scripts/mutants.sh`, `just mutants` | `tests/checks-mutants.sh`: "mutants: a run's own timeout" |
| `.moru/rules/rust.md#testing` many mutants run in parts, a missed one in any of them fails | `.moru/scripts/mutants-parts.sh`, `just mutants` | `tests/checks-mutants.sh`: "mutants: a missed one in an early part fails after the last" |
| `.moru/rules/dependencies.md#machine-resources` a tree changed while `just mutants` runs in parts stops the run | `.moru/scripts/mutants-parts.sh` | `tests/checks-mutants.sh`: "mutants: a tree changed between parts stops the run" |
| `.moru/rules/testing.md#testing` `just verify-release` runs every gate, also after one failed | `.moru/scripts/verify-release.sh`, `just verify-release` | `tests/checks-recipes.sh`: "verify-release: a failing gate does not stop the next" |
| `.moru/rules/testing.md#testing` `just semver` a release gate in a public repository | `.moru/scripts/verify-release.sh`, `just verify-release` | `tests/checks-recipes.sh`: "verify-release: a breaking change semver finds fails the release" |
| `.moru/rules/python.md#toolchain` Python linted with `ruff` | `.moru/scripts/formats.sh` | `tests/formats.sh`: "ruff check failure fails lint" |
| `.moru/rules/python.md#toolchain` every Python file formatted with ruff's defaults | `.moru/scripts/formats.sh` | `tests/formats.sh`: "check formats Python with ruff's defaults, not the repository's settings" |
| `.moru/rules/python.md#toolchain` moru's scripts have the types of every function signature | `.moru/scripts/ruff.toml`, `just lint` | none: ruff's own `ANN` rules, which the shared settings select; moru's scripts pass them in its own `just verify` |
| `.moru/rules/python.md#toolchain` moru's own scripts type-checked with `ty` | `ty.toml`, `just lint` | none: it checks moru itself, so a type error fails moru's own `just verify` |
| `.moru/rules/python.md#projects` `uv.lock` matches `pyproject.toml` | `.moru/scripts/check-structure.py` | `tests/plain.sh`: "python: a stale uv.lock fails" |
| `.moru/rules/python.md#projects` `requires-python` is set | `.moru/scripts/check-structure.py` | `tests/plain.sh`: "python: no requires-python fails" |
| `.moru/rules/python.md#projects` `just setup` runs `uv sync --locked` | `.moru/scripts/setup.sh` | `tests/plain.sh`: "python: setup" |
| `.moru/rules/python.md#projects` the version is the newest changelog section | `.moru/scripts/check-version.py` | `tests/plain.sh`: "public python: a version that differs from CHANGELOG.md" |
| `.moru/rules/python.md#python-in-a-rust-repository` `kind = rust,python` names its directory | `.moru/scripts/moru_conf.py` | `tests/consumers.sh`: "kind = rust,python without python = <dir> is refused" |
| `.moru/rules/python.md#python-in-a-rust-repository` the directory is checked as a project | `.moru/scripts/check-structure.py` | `tests/consumers.sh`: "python = <dir>: a stale uv.lock fails" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` secrets | `.moru/scripts/check-private.sh`, `.moru/scripts/private-patterns.sh`, `just private` | `tests/private-files.sh`: "a GitHub token" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` absolute home paths | `.moru/scripts/check-private.sh` | `tests/private-files.sh`: "a home path" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` … of a user name in any script or starting with a digit | `.moru/scripts/check-private.sh`, `.moru/scripts/private-patterns.sh` | `tests/private-files.sh`: "a home of a Korean user name" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` session links | `.moru/scripts/check-private.sh` | `tests/private-files.sh`: "a session link" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` registration numbers | `.moru/scripts/check-private.sh` | `tests/private-files.sh`: "a registration number with an en dash" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` e-mail addresses outside the allow-list | `.moru/scripts/check-private.sh` | `tests/private-files.sh`: "an e-mail" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` … with letters of any script | `.moru/scripts/check-private.sh`, `.moru/scripts/private-patterns.sh` | `tests/private-files.sh`: "an e-mail at a Korean domain" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` the local commits of HEAD no remote holds | `.moru/scripts/check-private.sh`, `.moru/scripts/unpushed.sh` | `tests/private-unpushed.sh`: "--unpushed finds an identity committed with the hooks off" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` the local commits of `main` and `develop` no remote holds | `.moru/scripts/check-private.sh`, `.moru/scripts/unpushed.sh` | `tests/private-unpushed.sh`: "--unpushed checks develop from another branch" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` staged paths and added lines | `.moru/scripts/hooks/pre-commit` | `tests/private-commit.sh`: "pre-commit refuses an added e-mail" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` a merge's added lines | `.moru/scripts/hooks/pre-merge-commit` | `tests/private-commit.sh`: "pre-merge-commit refuses a merge that adds a term" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` the message and identities | `.moru/scripts/hooks/commit-msg` | `tests/private-commit.sh`: "commit-msg: scans the author identity" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` every commit and tag pushed | `.moru/scripts/hooks/pre-push` | `tests/private-push.sh`: "pre-push scans a tag message" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` a finding does not show what matched | `.moru/scripts/check-private.sh` | `tests/private-files.sh`: "  … but not the address" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` `just verify` warns while the hooks are off | `.moru/scripts/check-moru.py` | `tests/consumers.sh`: "hooks off: check-moru warns" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` in moru, `just check` warns while its own hooks are off | `.moru/scripts/moru_conf.py`, `just check` | `tests/self-check.sh`: "check: another hooks directory" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` the hooks fail without `private-terms.txt` | `.moru/scripts/check-private.sh` | `tests/private-files.sh`: "the hooks fail without a terms file" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` file paths are scanned as well as text | `.moru/scripts/check-private.sh` | `tests/private-commit.sh`: "pre-commit reads staged paths" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` `skip = private` in a private repository only | `.moru/scripts/moru_conf.py` | `tests/private-files.sh`: "skip = private in a public repository is refused" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` `skip = private` pushed only when `MORU_PUSH_SECRETS=yes` is set | `.moru/scripts/hooks/pre-push` | `tests/private-files.sh`: "skip = private: pre-push refuses the push" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` a commit with `skip = private` is not let out by a later one that drops it | `.moru/scripts/hooks/pre-push` | `tests/private-files.sh`: "skip = private: a later commit that drops it does not let the earlier ones out" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` a pushed commit whose `moru.conf` is not `key = value` lines refuses the push | `.moru/scripts/hooks/pre-push` | `tests/private-files.sh`: "skip = private: an earlier moru.conf that is not key = value lines refuses the push" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` `skip = private` still checks messages | `.moru/scripts/check-private.sh`, `.moru/scripts/hooks/commit-msg` | `tests/private-files.sh`: "skip = private: commit-msg still checks the message" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` secret files closed to others | `.moru/scripts/secret-modes.sh`, `just secret-modes` | `tests/secrets.sh`: "skip = private: closes the secrets" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` closed again after a checkout, merge or rebase | `.moru/scripts/hooks/post-checkout`, `.moru/scripts/hooks/post-merge`, `.moru/scripts/hooks/post-rewrite` | `tests/secrets.sh`: "post-rewrite: rebase of a branch that adds a secret" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` a commit or tag identity's whole address is on the allow-list, in every repository | `.moru/scripts/check-private.sh`, `.moru/scripts/private-patterns.sh`, `.moru/scripts/hooks/commit-msg`, `.moru/scripts/hooks/pre-push` | `tests/private-identity.sh`: "--message: an address that only starts with an allowed one is refused" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` … which `just hooks` warns about | `.moru/scripts/setup.sh`, `just hooks` | `tests/install.sh`: "setup --hooks with a personal address" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` … or at a domain of a private repository's `identity_domains`, a subdomain refused | `.moru/scripts/check-private.sh`, `.moru/scripts/hooks/commit-msg`, `.moru/scripts/hooks/pre-push` | `tests/private-identity.sh`: "--commits: an identity of identity_domains passes" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` … which `just hooks` does not warn about | `.moru/scripts/setup.sh`, `just hooks` | `tests/install.sh`: "setup --hooks with an address of identity_domains" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` `identity_domains` only in a private repository | `.moru/scripts/moru_conf.py` | `tests/private-identity.sh`: "identity_domains in a public repository is refused" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` messages and files still checked for those addresses | `.moru/scripts/check-private.sh` | `tests/private-identity.sh`: "--commits: the address in the message is still refused" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` `.local/` and `.env*` ignored | `.moru/templates/.gitignore`, `.moru/scripts/check-moru.py` | `tests/sync.sh`: "an edited .gitignore region fails check-moru" |
| `.moru/rules/security.md#security-and-public-repository-hygiene` scripts fetch over HTTPS only | `.moru/scripts/git-net.sh`, `.moru/scripts/sync-moru.sh`, `just sync-moru` | `tests/checks-recipes.sh`: "sync-moru: a plain http URL is refused" |
| `.moru/rules/versioning.md#version-numbers` the version is the newest changelog section | `.moru/scripts/check-version.py`, `just version` | `tests/checks-version.sh`: "check-version: Cargo.toml and CHANGELOG.md differ" |
| `.moru/rules/versioning.md#branches` a commit carries a version above the highest release | `.moru/scripts/check-version.py` | `tests/checks-version.sh`: "check-version: a version below the highest release" |
| `.moru/rules/versioning.md#branches` only an annotated tag is a release | `.moru/scripts/check-version.py` | `tests/checks-version.sh`: "check-version: a lightweight tag is no release" |
| `.moru/rules/versioning.md#branches` `develop` pushed only at a version above the latest release | `.moru/scripts/hooks/pre-push`, `.moru/scripts/check-version.py` | `tests/push-version.sh`: "pre-push refuses develop at a version not above the latest release" |
| `.moru/rules/versioning.md#branches` … after a hotfix, `develop` too | `.moru/scripts/hooks/pre-push`, `.moru/scripts/release.sh` | `tests/procedures.sh`: "  … develop left at the hotfix's version: its push is refused" |
| `.moru/rules/versioning.md#commit-messages` the subject's form | `.moru/scripts/check-commit-msg.sh`, `.moru/scripts/commit-message.sh`, `.moru/scripts/hooks/commit-msg` | `tests/private-commit.sh`: "commit-msg hook refuses a bad subject" |
| `.moru/rules/versioning.md#commit-messages` at most 72 characters | `.moru/scripts/check-commit-msg.sh` | `tests/private-commit.sh`: "a subject of 73 characters" |
| `.moru/rules/versioning.md#commit-messages` no body, only trailers | `.moru/scripts/check-commit-msg.sh` | `tests/private-commit.sh`: "a body of one line" |
| `.moru/rules/versioning.md#commit-messages` … `Co-Authored-By:` alone | `.moru/scripts/check-commit-msg.sh` | `tests/private-commit.sh`: "a Signed-off-by trailer is body" |
| `.moru/rules/versioning.md#commit-messages` the recorded subjects pushed | `.moru/scripts/hooks/pre-push` | `tests/private-push.sh`: "pre-push refuses a recorded '#' subject" |
| `.moru/rules/versioning.md#commit-messages` the local subjects no remote holds | `.moru/scripts/check-commit-msg.sh`, `just private` | `tests/private-unpushed.sh`: "--unpushed finds a subject committed with the hooks off" |
| `.moru/rules/versioning.md#what-goes-to-the-remote` only `main`, `develop` and release tags | `.moru/scripts/hooks/pre-push` | `tests/private-push.sh`: "pre-push refuses a feature branch" |
| `.moru/rules/versioning.md#what-goes-to-the-remote` `main` only at a commit a release tag points at | `.moru/scripts/hooks/pre-push` | `tests/private-push.sh`: "pre-push refuses main at a commit no release tag points at" |
| `.moru/rules/versioning.md#what-goes-to-the-remote` a release tag names its commit's version | `.moru/scripts/hooks/pre-push` | `tests/private-push.sh`: "pre-push refuses a release tag of another version" |
| `.moru/rules/versioning.md#what-goes-to-the-remote` an annotated tag only | `.moru/scripts/hooks/pre-push` | `tests/private-push.sh`: "pre-push refuses a lightweight tag" |
| `.moru/rules/versioning.md#what-goes-to-the-remote` a rewrite only when `MORU_PUSH_FORCE` names it | `.moru/scripts/hooks/pre-push` | `tests/private-push.sh`: "pre-push refuses a force push" |
| `.moru/rules/versioning.md#what-goes-to-the-remote` a deletion only when `MORU_PUSH_DELETE` names it | `.moru/scripts/hooks/pre-push` | `tests/private-push.sh`: "pre-push refuses a deletion" |
| `.moru/rules/releasing.md#distribution` publish only at the annotated release tag | `.moru/scripts/check-version.py`, `just publish-dry`, `just publish` | `tests/checks-recipes.sh`: "publish-dry: at a lightweight tag" |
| `.moru/rules/releasing.md#distribution` publish only once the release tag is on origin | `.moru/scripts/check-pushed.sh`, `just publish` | `tests/checks-recipes.sh`: "publish: a release tag not on origin" |
| `.moru/rules/releasing.md#distribution` the semver check before a publish | `.moru/scripts/semver.sh`, `just semver` | `tests/checks-recipes.sh`: "semver: the gate tool at its pinned version, the crate on crates.io" |
| `.moru/rules/releasing.md#distribution` a crate's first publish is named and left out of the semver check | `.moru/scripts/semver.sh` | `tests/checks-recipes.sh`: "semver: a crate's first publish" |
| `.moru/rules/releasing.md#distribution` a crate's first publish is named and left out of the semver check: against crates.io | `.moru/scripts/semver.sh`, `just semver` | `tests/release/semver.sh`: "semver: a crate's first publish, against crates.io" |
