# Repository rules

Rules specific to the moru repository. They extend the moru common rules
(`.moru/rules/`), which apply here in full.

- **`.moru/` is the source.** In this repository `.moru/` is edited
  directly (`.moru/README.md`, `.moru/rules/README.md#source-of-truth`);
  what it generates here (the files the `CLAUDE.md` map marks generated)
  is written by `just sync-moru`, with the code that syncs a member, and
  `just moru-check` (in `just verify`) fails when it drifts.
- **Only moru.** A session working in this repository changes only this
  repository. A member's checkout is read, or copied for a test into a
  directory on disk outside the repository
  (`.moru/rules/versioning.md#review`), never edited from here; members
  take a change through a release and their own sync.
- **Changelog for members.** Members read moru's `CHANGELOG.md` before they
  sync (`.moru/rules/README.md#changing-a-rule`), so each version's section
  also names, against the previous release, what a member must look for in its
  own files: each section or anchor moved, renamed or removed (old → new, or
  what replaces it), each check that now covers what a member may have done
  itself, and each change to `skeleton/` a member copies by hand.
- **Prerequisites.** moru's own tests need, besides the machine
  prerequisites (`.moru/rules/dependencies.md#development-tools`),
  `ssh-keygen` (openssh-client) for the signed-commit case, which
  `just machine` installs (`scripts/machine/packages.txt`), and
  `cargo-deny`, `cargo-nextest` and `cargo-semver-checks`, which `just setup`
  installs, and for `tests/release/` `cargo-mutants` (`just setup-source`).
- **Tests.** Each test file runs in its own temporary directory with its
  own `HOME` (`tests/lib.sh`), and the run through `.moru/scripts/guard.sh`
  (`scripts/run-tests.sh`), as one guarded run per tier, which holds the
  user's guard queue until it ends: the user's other guarded runs, in any
  repository, wait for it. The ones too slow for every change or needing
  the network go under `tests/release/` (`just verify-release`).
  A change that adds or changes a check adds or updates its row in
  `tests/checks.md`, and one that meets a setup or class of bug
  `tests/scenarios.md` does not list adds it there, with its test, in the
  same change; a setup outside the supported one
  (`.moru/rules/README.md#supported-setup`) is not added.
- **No new options without a user.** moru adds no `moru.conf` key or value,
  `skip` name or recipe option unless a repository that follows moru needs it
  now; the author states that need, a fact the reviewer checks, to the
  reviewer and the maintainer, never in the repository (a private one is never
  named here).
- **Findings log.** Each bug and nit found in moru by a review, an audit, a
  member or the maintainer is recorded at once, by the session that works on the
  change (a review's findings by the change's author) or, for an audit or a
  report, the session that receives it, in `findings.tsv` in the moru config
  directory, `~/.config/moru/`, never
  committed: the date, the moru version, who found it (author, review round,
  audit, member, maintainer), bug or nit, its class in `tests/scenarios.md`,
  whether a fix brought it, and one line on what it was. The count that tells
  whether moru improves is bugs found after a release; review rounds per change
  and fixes that brought a bug come next.
