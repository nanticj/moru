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
- **Prerequisites.** moru's own tests need, besides the machine
  prerequisites (`.moru/rules/dependencies.md#development-tools`),
  `ssh-keygen` (openssh-client) for the signed-commit case, which
  `just machine` installs (`scripts/machine/packages.txt`), and
  `cargo-deny` and `cargo-semver-checks`, which `just setup` installs.
- **Tests.** Each test file runs in its own temporary directory with its
  own `HOME` (`tests/lib.sh`), and the run through `.moru/scripts/guard.sh`
  (`scripts/run-tests.sh`), as one guarded run per tier, which holds the
  user's guard queue until it ends: the user's other guarded runs, in any
  repository, wait for it. The ones too slow for every change or needing
  the network go under `tests/release/` (`just verify-release`).
  A change that adds or changes a check adds or updates its row in
  `tests/checks.md`, and one that meets a setup or class of bug
  `tests/scenarios.md` does not list adds it there, with its test, in the
  same change.
