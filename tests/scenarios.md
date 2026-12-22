# Setups and bug classes

The setups a check must hold across (in the supported setup:
`.moru/rules/README.md#supported-setup`), with the tests that cover each, and
the bug classes to check for, for a reviewer or an audit to go through
for the code it reads; when one is added: `docs/rules.md`. The table from
each rule to its check is `tests/checks.md`.

`tests/release/matrix.sh` (`just verify-release`) builds a repository in
each shape marked *matrix* below with `scripts/new-member.sh` and runs
`just verify` in it (nested, offline, one shared cargo target directory;
about 60 s with cargo, just and uv installed); a planted defect fails two
of them: a failing unit test in a cdylib-only crate, and a `uv.lock` that
does not match `pyproject.toml`. Tests are named `<file>`: "<case>",
files under `tests/`.

## Repository kind and visibility

| Setup | Tests |
|---|---|
| `kind = rust`, public (*matrix*) | `release/matrix.sh`: "public rust: just verify"; every `checks-*.sh` |
| `kind = rust`, private (*matrix*) | `release/matrix.sh`: "private rust: just verify"; `consumers.sh` |
| `kind = python`, public (*matrix*) | `release/matrix.sh`: "python: just verify"; `plain.sh`: "public python: check-structure passes" |
| `kind = python`, private | `plain.sh`: "python: check-structure passes", "python: setup" |
| `kind = plain`, private (*matrix*) | `release/matrix.sh`: "plain: just verify"; `plain.sh`: "plain: just verify" |
| `kind = plain`, public | `plain.sh`: "public plain: check-structure passes" |
| `kind = rust,python`, private (*matrix*) | `release/matrix.sh`: "rust,python: just verify"; `consumers.sh`: "python = <dir>: check-structure passes" |
| `kind = rust,python`, public (*matrix*) | `release/matrix.sh`: "public rust,python: just verify" |
| `skip = private` (a store of secrets) | `private-files.sh`: "skip = private: the file scan is off"; `secrets.sh` |
| Converted from Rust to plain, and back | `plain.sh`: "plain: sync", "rust without Cargo.toml is refused"; `sync-check-moru.sh`: "check-moru: kind changed without a sync" |

## Crate shapes

| Setup | Tests |
|---|---|
| Library (the skeleton) | `release/matrix.sh`: "public rust: just verify" |
| Binary only (*matrix*) | `release/matrix.sh`: "binary-only: just verify"; `checks-recipes.sh`: "test: a binary-only workspace, with cargo test"; `checks-min-versions.sh`: "min-versions on a binary-only workspace" |
| `cdylib` only (*matrix*) | `release/matrix.sh`: "cdylib-only: a failing unit test fails just verify"; `checks-recipes.sh`: "test: a cdylib-only workspace runs its unit tests, no doctests" |
| `staticlib` only (*matrix*) | `release/matrix.sh`: "staticlib-only: just verify" |
| `proc-macro` (*matrix*) | `release/matrix.sh`: "proc-macro and several published crates: just verify"; `checks-crates.sh`: "  … a proc-macro crate's root is checked too" |
| Test helper with an external dependency (*matrix*) | `release/matrix.sh`: "test helper with an external dependency: just verify"; `checks-crates.sh`: "check-deps: a test helper's dependency needs no allow-list" |
| Test helper with a binary, or as a normal dependency | `checks-crates.sh`: "  … unless the helper has a binary", "  … unless a crate depends on it as a normal dependency" |
| An unpublished crate taken for a test helper: a `cdylib` a sibling tests with, one with a dev-dependency on itself, any crate of a private repository | `checks-crates.sh`: "check-deps: an unpublished cdylib used as a dev-dependency is shipped", "check-deps: an unpublished crate with a dev-dependency on itself is checked", "check-deps: in a private repository a library a sibling tests with is checked" |
| A build dependency | `checks-crates.sh`: "check-deps: a build-dependency in the default build" |
| `crates = grouped` (*matrix*) | `release/matrix.sh`: "grouped: just verify"; `checks-crates.sh`: "crates = grouped: a crate in a group is not external" |
| Several published crates (*matrix*) | `release/matrix.sh`: "proc-macro and several published crates: just verify"; `checks-crates.sh`: "a second published crate moru-test-io" |
| A feature one crate asks for and another uses | `checks-crates.sh`: "lint: a crate that uses a feature it does not ask for" |
| A crate whose dependencies hold another version of it | `checks-crates.sh`: "lint: a crate that depends on an older version of itself", "crates.sh: names that crate unambiguously" |
| A crate vendored or excluded under the repository | `checks-crates.sh`: "vendored crate not on the allow-list", "excluded crate under crates/ not on the allow-list" |
| A dependency only one target builds | `checks-crates.sh`: "aarch64-only dependency in the default build", "musl-only dependency in the default build" |
| Fuzz targets (cargo-fuzz's own workspace) | `checks-crates.sh`: "lint: a clippy warning in a fuzz target" |
| A test with `test = false`, a benchmark with `bench = false`, one with `required-features` | `checks-crates.sh`: "lint: a test with test = false", "lint: a benchmark with bench = false", "lint: a test with test = false and required-features" |
| Benchmarks and examples (*matrix*) | `release/matrix.sh`: "a benchmark and an example: just verify"; `checks-min-versions.sh`: "min-versions stops at a benchmark that does not build" |

## Git settings and history

| Setup | Tests |
|---|---|
| User-level settings in both `~/.gitconfig` and `~/.config/git/config`, in recipes and hooks | `git-shield.sh`: "git-shield: reads both default files" |
| System-level git settings (`/etc/gitconfig`), in recipes and hooks | `git-shield.sh`: "the hooks' git calls read no system settings", "a recipe reads no system settings" |
| User-level settings that decide what a commit records (`i18n.commitEncoding`, `committer.email`, `core.commentChar`), in the commit-msg hook | `git-shield.sh`: "commit-msg refuses a user-level i18n.commitEncoding", "commit-msg refuses a user-level committer.email", "commit-msg drops the comments of a user-level core.commentChar" |
| `i18n.logOutputEncoding` | `private-push.sh`: "pre-push refuses a Hangul trailer under logOutputEncoding EUC-KR" |
| `i18n.commitEncoding`, a message or identity not in UTF-8 | `private-commit.sh`: "--commits: a term in an identity not in UTF-8", "--commits: a message recorded in EUC-KR", "--commits: a term in a message recorded in Latin-1", "--commits: a message recorded in Utf8", "--commits: a recorded message not in UTF-8", "tag: a message not in UTF-8", "tag: a message recorded in Latin-1", "tag: check-private, a Latin-1 message recorded as such", "commit-msg hook refuses i18n.commitEncoding=ISO-8859-1", "commit-msg hook accepts i18n.commitEncoding=utf8" |
| `color.ui`, `column.ui` | `private-commit.sh`: "pre-commit: a -diff attribute and colour hide nothing"; `checks-version.sh`: "releases seen under column.ui=always"; `checks-recipes.sh`: "publish: another tag at HEAD, with column.ui" |
| `log.showSignature`, `log.showRoot` | `private-push.sh`: "pre-push accepts signed commits under log.showSignature", "pre-push scans a root commit (log.showRoot=false)" |
| `diff.interHunkContext`, `GIT_DIFF_OPTS`, textconv | `private-commit.sh`: "pre-commit under diff.interHunkContext"; `private-files.sh`: "GIT_DIFF_OPTS set", "--commits ignores textconv" |
| `status.showUntrackedFiles`, `core.autocrlf` | `checks-version.sh`: "  … whatever status.showUntrackedFiles says"; `sync.sh`: "new-member under core.autocrlf=true" |
| `diff.ignoreSubmodules`, `diff.submodule` | `private-commit.sh`: "--commits: diff.submodule=diff reads the gitlink, not the submodule's lines", "pre-commit: diff.ignoreSubmodules=all hides no submodule path", "--unpushed: diff.ignoreSubmodules=all hides no submodule path"; `consumers.sh`: "sync refuses a moved submodule under diff.ignoreSubmodules=all"; `sync.sh`: "sync refuses a moru with a moved submodule under diff.ignoreSubmodules=all"; `checks-lock.sh`: "check-lock --release, private: a moved submodule under diff.ignoreSubmodules=all" |
| Attributes: `-diff`, `-text`, `.git/info/attributes` | `private-commit.sh`: "pre-commit: .git/info/attributes hides nothing"; `formats.sh`: "binary and -text files are skipped" |
| `core.hooksPath`: off, relative (as `just hooks` sets it), absolute, from `~/`, absolute naming the main checkout's in a linked worktree | `consumers.sh`: "hooks off: check-moru warns", "hooks on: check-moru is quiet", "hooks on by an absolute path: quiet"; `plain.sh`: "plain: hooks on by a path from ~/"; `claude-hooks.sh`: "session-start: in a worktree, the main checkout's hooks by an absolute path are enabled" |
| Merges | `private-commit.sh`: "pre-merge-commit refuses a merge that adds a term"; `private-push.sh`: "pre-push scans lines a merge resolution adds"; `procedures.sh`: "a hotfix: its release and develop's merge of main pushed" |
| Tags: lightweight, leading zero, pre-release, moved, a tag of a tag | `private-push.sh`: "pre-push refuses a lightweight tag", "pre-push refuses a leading-zero tag", "pre-push follows a tag to the tag it points at"; `checks-version.sh`: "a pre-release tag on an unreleased commit"; `procedures.sh`: "an abandoned release cut again at the same version", "a release's push names an earlier release left local" |
| Sparse checkout, skip-worktree, assume-unchanged | `sync.sh`: "sync refuses a moru with a skip-worktree file", "sync refuses a moru with an assume-unchanged file", "sync refuses a moru with an assume-unchanged script" |
| SHA-256 object format | `private-push.sh`: "pre-push (SHA-256) accepts new refs" |
| Replace refs | `private-push.sh`: "pre-push scans the real commit, not its replacement", "check-private --commits reads the real commit, not its replacement", "check-commit-msg --commits reads the real commit, not its replacement" |
| Local branches other than HEAD, `main` and `develop` | `private-push.sh`: "--unpushed checks develop from another branch", "--unpushed checks main from another branch", "--unpushed leaves another local branch alone" |
| Linked worktrees, a renamed clone | `secrets.sh`: "post-checkout: worktree add"; `plain.sh`: "public plain: a renamed copy, named by its origin", "public plain: a linked worktree, named by its main checkout", "repo_name of a worktree of a bare repository"; `procedures.sh`: "hotfix refuses while develop is checked out in another worktree", "release refuses while main is checked out in a worktree", "abandon refuses while main is checked out in a worktree"; `layout.sh`: "new-member from a linked worktree" |
| A remote deleted and made again for a history that exists (its remote-tracking refs removed; the history starting with GitHub's initial commit) | `private-push.sh`: "check-commit-msg --unpushed: GitHub's initial commit, once the remote is gone", "a history starting with GitHub's initial commit, pushed to a remote made again"; `procedures.sh`: "abandon goes on once a deleted remote's remote-tracking refs are removed" |
| Push URL rewritten or changed | `private-push.sh`: "pre-push to a rewritten URL that cannot be listed", "pre-push scans commits the push URL lacks (pushurl)" |
| Shallow and partial clones | `shallow.sh`: "shallow clone: a version not above the release", "shallow clone: --unpushed finds a local commit's address", "shallow clone: --unpushed finds a local commit's subject", "partial clone: --unpushed finds a local commit's address" |

## File kinds

| Setup | Tests |
|---|---|
| Binary content | `private-commit.sh`: "pre-commit scans binary files as text", "pre-commit: an e-mail shape in binary data commits"; `formats.sh`: "binary and -text files are skipped" |
| UTF-16, with and without a byte-order mark | `private-commit.sh`: "pre-commit refuses UTF-16 with a byte-order mark", "pre-commit reads ASCII in UTF-16 without a byte-order mark" |
| Not UTF-8 (file contents are matched as bytes, home paths and private terms per character: `.moru/scripts/check-private.sh`) | `formats.sh`: "trailing whitespace in a non-UTF-8 file"; `refs.sh`: "check-refs: an anchor on a file not in UTF-8 is a finding", "check-refs: an exceptions file not in UTF-8 fails"; `consumers.sh`: "a byte-order mark is refused" |
| CRLF, no final newline | `formats.sh`: "a CRLF file fails check"; `checks-structure.sh`: "last line without newline counts" |
| A script told by its first line (`env -S bash`, Python without `.py`) | `formats.sh`: "a shell file whose shebang is env -S bash is checked", "Python files without .py are formatted" |
| Symlinks | `formats.sh`: "a symlink is skipped by check"; `sync.sh`: "check-moru: a copy replaced by a symlink"; `sync-check-moru.sh`: "symlinked copy refused", "--check: a symlinked copy", "sync refuses a copy reached through a symlinked directory", "--check: a copy reached through a symlinked directory", "check-moru: a directory of .moru/ linked to one of the repository", "sync refuses .claude linked to a directory of the repository", "check-moru: .claude linked to a directory of the repository", "sync writes nothing through .claude linked out of the repository"; `secrets.sh`: "a directory replaced by a link" |
| Submodules (a gitlink) | `private-commit.sh`: "pre-commit: a submodule commits", "pre-commit: a submodule path holding a term is refused"; `consumers.sh`: "sync takes a submodule holding only an untracked file", "sync refuses a submodule with a tracked file changed" |
| Names with spaces, quotes, newlines, non-ASCII or a leading dash | `private-files.sh`: "file scan: a backslash and a newline in names"; `private-push.sh`: "pre-push scans a file git quotes", "  … and names the path as written"; `formats.sh`: "a name starting with a dash is checked"; `secrets.sh`: "names with a leading dash or a newline are closed" |
| Untracked, ignored and deleted files | `checks-structure.sh`: "check-size: an untracked file counts", "check-size: an ignored file does not", "check-structure: a required document git ignores", "check-structure: a Cargo.lock git ignores", "check-structure: an empty docs/references/ fails"; `formats.sh`: "a deleted tracked file is skipped"; `refs.sh`: "check-refs: a deleted document named alone fails before the deletion is staged" |
| A file moru shares with the repository's own content (`.claude/settings.json`: settings and hooks of its own, one wrapping moru's hook script, malformed, missing) | `claude-hooks.sh`: "sync keeps the repository's own settings", "sync keeps a hook of its own wrapping moru's hook script", "sync refuses settings that are not JSON", "sync writes missing settings again" |
| Large files and long lines | `private-commit.sh`: "pre-commit passes a large binary file within 30 s"; `private-push.sh`: "pre-commit accepts a 2 MB line within 10 s"; `private-files.sh`: "a line of 9 MB of local-part characters is scanned" |

## Environment

| Setup | Tests |
|---|---|
| An optional tool installed or not (`cargo-nextest`): its call is shown through a stub on every machine, and the real run is skipped, with a `skip:` line, where it is missing; a tool a test needs (`ssh-keygen`) fails the test where it is missing | `checks-recipes.sh`: "test: a binary-only workspace, with cargo test", "test: with nextest installed, through nextest"; `private-push.sh`: "pre-push accepts signed commits under log.showSignature" |
| Locale (the tests run under `C.UTF-8`) | `sync.sh`: "--check under another locale" |
| `POSIXLY_CORRECT` | `release/guard.sh`: "memory cap under POSIXLY_CORRECT"; `private-commit.sh`: "body: a tab and CR line is blank under POSIXLY_CORRECT" |
| `OMP_*` variables | `release/guard.sh`: "  … not by OMP_NUM_THREADS" |
| Another repository: an untrusted clone, reached through a symlink, a directory whose `.git` file points at the session's git directory (relative or absolute) or at an attacker's, a nested repository | `claude-hooks.sh`: "post-edit: a file of another repository is left alone", "post-edit: a relative .git file pointing at the session's runs none of its code", "post-edit: a directory with a .git file pointing at the session's runs none of its code (", "post-edit: a directory whose .git file names an attacker's git directory runs nothing", "post-edit: a nested repository's file is left alone", "post-edit: a symlink into another repository runs none of its code", "session-start: a session in another repository reports its own" |
| A git worktree inside the repository (`.claude/worktrees/<name>`, a session's own; one deleted and its path reused, or replaced by a symlink) | `claude-hooks.sh`: "pre-edit: an edit under a worktree's .moru/ is refused", "post-edit: a worktree's file is left alone and nothing runs there", "session-start: a session in a worktree reads only the main checkout", "post-edit: a deleted worktree's path reused by another repository runs nothing", "post-edit: a worktree replaced by a symlink to another repository runs nothing" |
| The session's current directory, where Claude Code runs a hook, holding a `.venv` (in it or above it); a `PYTHONPATH`, or a variable uv reads naming an environment or a directory elsewhere (`VIRTUAL_ENV`, `CONDA_PREFIX`, `UV_WORKING_DIRECTORY`, `UV_INTERNAL__PARENT_INTERPRETER`), or an activated venv's `bin/` first on `PATH` where uv has installed no Python, in the session's environment | `claude-hooks.sh`: "hooks: a .venv where the session is runs nothing (", "hooks: a PYTHONPATH of the session loads nothing", "hooks: an exported variable naming the environment of another directory runs nothing (", "hooks: a venv first on PATH runs nothing when uv has installed no Python" |
| git's location variables (`GIT_DIR` exported, as inside a git hook) | `sync.sh`: "sync with GIT_DIR exported, as inside a hook", "new-member under another repository's GIT_DIR, as in a git hook"; `consumers.sh`: "pinned: sync-moru under GIT_DIR, as in a git hook, syncs the root"; `claude-hooks.sh`: "pre-edit: with GIT_DIR exported, as inside a git hook" |
| `HOME` unset or relative | `private-files.sh`: "HOME unset: the check stops", "HOME relative: the check stops"; `release/guard.sh`: "HOME unset stops guard, with no lock under /" |
| `CDPATH`, `VIRTUAL_ENV`, `GIT_*` pathspec variables | `consumers.sh`: "a CDPATH set in the shell"; `machine.sh`: "machine.sh with an exported CDPATH"; `self-check.sh`: "run-tests: an exported CDPATH"; `python.sh`: "moru_conf.py runs with VIRTUAL_ENV set"; `checks-structure.sh`: "last line without newline counts" (again with each `GIT_*` pathspec variable set); `claude-hooks.sh`: "post-edit: with GIT_LITERAL_PATHSPECS set" |
| `PATH` order: another copy of a tool first | `install.sh`: "an older copy first on PATH is not reinstalled over" |
| A tool missing from `PATH` | `formats.sh`: "a missing shfmt stops check"; `private-push.sh`: "pre-push without just refuses a pre-push-local recipe"; `checks-crates.sh`: "check-deps without cargo"; `release/guard.sh`: "without pgrep, a run with a disk floor is refused" |
| `CARGO_HOME`, `CARGO_INSTALL_ROOT` | `install.sh`: "the copy under CARGO_INSTALL_ROOT counts as installed", "a relative CARGO_HOME counts from where it runs", "  … a warning when cargo runs another copy than CARGO_INSTALL_ROOT's"; `machine.sh`: "rust step with CARGO_HOME set" |
| `XDG_CONFIG_HOME`, `XDG_CACHE_HOME`, `XDG_BIN_HOME`, `UV_INSTALL_DIR` | `release/guard.sh`: "a relative XDG_CONFIG_HOME or XDG_CACHE_HOME is ignored"; `install.sh`: "setup with a relative XDG_CONFIG_HOME and XDG_CACHE_HOME"; `private-files.sh`: "a relative XDG_CONFIG_HOME is ignored"; `machine.sh`: "python step with XDG_BIN_HOME set"; `self-check.sh`: "run-tests: a test file's guard does not wait on the tier's queue lock under an exported XDG_CACHE_HOME" |
| `CARGO_TARGET_DIR`, `CARGO_BUILD_TARGET_DIR`, `TMPDIR` | `release/guard.sh`: "TMPDIR follows CARGO_BUILD_TARGET_DIR", "caller's TMPDIR is kept", "  … nested, refused on another file system"; `self-check.sh`: "run-tests: a TMPDIR of the caller's is kept"; `release/matrix.sh` (a shared `CARGO_TARGET_DIR`); `checks-structure.sh`: "mutants: builds outside the caller's target directory" |
| No systemd user manager (no memory cap) | `release/guard.sh`: "exit code of the command (no cap)", "without a systemd user manager, the tests run and skip the cap cases" |
| A path with a space, a quote or non-ASCII (*matrix*; each test file also passes under a `TMPDIR` with a space) | `release/matrix.sh`: "a path with a space: just verify"; `checks-crates.sh`: "check-deps under a directory whose name holds a quote"; `sync-check-moru.sh`: "check-moru: a crate [lints] table under a non-ASCII path"; `checks-lock.sh`: "dev-link: a path with a character beyond the BMP"; `sync.sh`: "new-member --private under a path with a space"; `machine.sh`: "python step with a quote and a dollar sign in XDG_BIN_HOME" |
| A relative path | `self-check.sh`: "run-tests: a relative TMPDIR is read from the caller's directory"; `install.sh`: "setup with a relative Python directory", "setup with a relative XDG_CONFIG_HOME and XDG_CACHE_HOME"; `private-files.sh`: "a relative XDG_CONFIG_HOME is ignored" |
| Extra arguments | `install.sh`: "setup refuses an extra argument", "install-tools refuses an extra argument"; `machine.sh`: "a step name holding a space is refused"; `checks-structure.sh`: "check-structure: takes no arguments"; `self-check.sh`: "check-recipes: takes no arguments", "check-copies: takes no arguments", "check-description: takes no arguments"; `refs.sh`: "check-refs: takes no arguments"; `checks-table.sh`: "checks-table: takes no arguments"; `checks-recipes.sh`: "recipes: takes no arguments"; `checks-min-versions.sh`: "has-lib: an extra argument is refused", "check-size.py: an extra argument is refused", "crates.sh: an extra argument is refused", "secret-modes.sh: an extra argument is refused", "min-versions --plan refuses an extra argument"; `checks-recipes.sh`: "semver.sh: an extra argument is refused"; `sync.sh`: "new-member refuses an unquoted description", "new-member --private refuses an extra argument", "just sync refuses an option"; `private-commit.sh`: "check-private refuses an argument after --staged", "check-private refuses an empty mode with an argument" |
| A mutation run scoped by a shard, or in a repository with no mutants yet | `checks-structure.sh`: "mutants: an empty shard passes", "mutants: an option on a repository with no mutants yet passes", "mutants: a filter and a shard that find none fail" |
| The working tree edited, or the guard queue timing out, during a mutation run in parts | `checks-structure.sh`: "mutants: a tree changed between parts stops the run", "mutants: a new untracked file between parts stops the run", "mutants: a part that does not finish stops the run" |
| Two mutation runs in one tree, the second started while the first runs or waits | `checks-structure.sh`: "mutants: a second run in one tree is refused" |
| A check run from a subdirectory | `refs.sh`: "check-refs: run from a subdirectory, the whole repository is read"; `checks-structure.sh`: "check-structure: run from a subdirectory, the whole repository is checked", "check-size: run from a subdirectory, the whole repository is counted"; `checks-recipes.sh`: "recipes: run from a subdirectory, the repository's justfile is read" |
| A path argument given from a subdirectory | `checks-recipes.sh`: "fmt: a file from a subdirectory", "fuzz-repro: a path from a subdirectory", "fuzz-repro: a missing file", "dev-link: a path from a subdirectory"; `sync.sh`: "just sync: a relative path from a subdirectory"; `checks-structure.sh`: "mutants: a scoped run that finds no mutant fails" |
| A machine's own ignore rules (`core.excludesFile`, `.git/info/exclude`, a `.gitignore` that ignores itself, a global `init.templateDir`, `core.ignoreCase`) | `refs.sh`: "check-refs: a path a global excludes file named .gitignore ignores fails", "check-refs: a path a global init.templateDir's exclude ignores fails", "check-refs: a global core.ignoreCase does not make another case ignored", "check-refs: a .gitignore path under a directory .git/info/exclude ignores passes", "check-refs: an untracked .gitignore .git/info/exclude hides is read", "check-refs: a path only a .gitignore that ignores itself ignores fails"; `checks-structure.sh`: "check-structure: tracked documents the machine's own ignore rules match pass", "check-structure: untracked documents only the machine's own ignore rules match fail"; `sync-check-moru.sh`: "check-moru: untracked copies the machine's own ignore rules match fail", "check-moru: a tracked copy an ignore rule matches passes" |
| A remote URL rewritten to plain http or `git://` (`url.<base>.insteadOf`) | `checks-recipes.sh`: "sync-moru: a plain http URL is refused", "sync-moru: a git:// URL is refused", "sync-moru: an ftp URL is refused" |
| The real GitHub fetch of `just sync-moru` | not covered: needs a pushed moru release; the tests fetch from a local copy (`consumers.sh`) |
| A signal ignored by the command | `release/guard.sh`: "  … and kills what ignores SIGTERM ($mode)" |
| A stop signal to the run's process group (Ctrl-C, a closed terminal, `timeout`) | `self-check.sh`: "run-tests: Ctrl-C stops the run", "run-tests: a TERM stops the run and the file's own jobs"; `checks-recipes.sh`: "verify-release: Ctrl-C stops the run", "fuzz-all: Ctrl-C stops the run"; `checks-structure.sh`: "mutants: Ctrl-C stops a run in parts" |

A setup outside the supported one (`.moru/rules/README.md#supported-setup`),
such as a SHA-256 repository, an unset `HOME` or a user-level git setting it
does not list, keeps its row and its tests, which a change keeps passing
(`.moru/rules/testing.md`), but a new finding there is a nit
(`.moru/rules/versioning.md#review`).

## Bug classes

Each class is a way a check goes wrong, with the tests that cover it. A
change that reads one of these inputs is checked against its class, within
the supported setup: a class about settings or variables, for those it lists.

- **A character class narrower than the names it must match.** A pattern of
  ASCII letters misses a user name or an address in another script, or one
  that starts with a digit. `private-files.sh`: "a home of a Korean user
  name", "a home of a user name that starts with a digit", "an e-mail with a
  Korean local part", "an e-mail at a Korean domain". Python's `\w` holds no
  combining mark, which GitHub keeps in an anchor (an accent written
  decomposed, Devanagari and Thai signs); a word ends at an unspaced em dash
  or CJK punctuation too. `refs.sh`: "a heading's combining marks stay
  in its anchor", "check-refs: an unspaced em dash or a CJK full
  stop is not part of a path".
- **A file's kind told by a word in it.** A script is Python by its
  extension or a shebang that runs python, not by the word anywhere on its
  first line; its first line is skipped only when it is a shebang.
  `refs.sh`: "check-refs: a comment on a Python file's first line, and a
  shell script whose shebang names python, are read"; `formats.sh`: "a .pyi
  file goes to ruff".
- **An inline construct read line by line.** A Markdown code span or link
  may wrap over a line's end; read per line, its backquotes pair wrongly and
  hide what follows. `refs.sh`: "check-refs: references after a wrapped code
  span are read", "check-refs: an unpaired backquote ends with its block".
- **A warning of another tool layer.** `-D warnings` reaches rustc's and
  clippy's lints, not cargo's own of a manifest. `checks-crates.sh`: "lint: a
  dependency no code uses".
- **A check made strict where another tool builds.** A lint denied in the
  manifest also stops a mutant's build, which cargo-mutants then leaves out as
  unviable: a missed mutant passes. `checks-crates.sh`: "a dependency no code
  uses still builds".
- **The user's own settings deciding a check.** A tool falls back to the
  user's configuration (`~/.config/ruff`, `~/.config/ty`) or reads its
  variable (`SHELLCHECK_OPTS`). `formats.sh`: "lint: SHELLCHECK_OPTS turns no
  check off", "lint runs the pinned ruff check on the Python files".
- **A build left for the next run.** Two versions of one crate built into a
  shared target directory: cargo takes the later build for the other's.
  `checks-structure.sh`: "mutants: builds outside the caller's target
  directory".
- **A test file that cannot fail.** Without `finish` it exits 0 whatever its
  cases found. `self-check.sh`: "every test file ends with finish".
- **A test's own setup caught by a check.** A fixture trips a check it
  does not test: a scratch path under a home directory, written into a
  scanned file (`.gitmodules`), matches the home-path pattern; a networked
  step inside `just verify` breaks the offline tier. Fixtures hold no
  machine path, and networked cases live in `tests/release/`.
  `private-commit.sh`: "  … with no scratch path in .gitmodules";
  `release/semver.sh`: "semver: a crate's first publish, against
  crates.io".
- **Binary content scanned as text.** A pattern matches bytes in a binary
  file (an e-mail-shaped run); each scan states how it treats binary data.
  `private-commit.sh`: "pre-commit: an e-mail shape in binary data
  commits".
- **User git config changing command output.** `i18n.logOutputEncoding`
  re-encodes a message before the check reads it; `column.ui`, `color.ui`,
  `log.showSignature` and `log.showRoot` change what a listing prints
  (`column.ui` puts every tag on one line, which hides the release tags from
  `new-member.sh` and the tag at HEAD from `check-pushed.sh`);
  `diff.ignoreSubmodules` and `diff.submodule` hide or expand a gitlink. Scripts
  read git output in a format they fix, and moru's recipes and hooks give git
  only the user-level settings of the supported setup
  (`.moru/scripts/git-shield.sh`), which a script run on its own does not.
  `private-push.sh`: "pre-push refuses a Hangul trailer under logOutputEncoding
  EUC-KR"; `consumers.sh`: "new-member --private: column.ui does not hide the
  release tags"; `checks-recipes.sh`: "publish: another tag at HEAD, with
  column.ui"; `private-commit.sh`: "pre-commit: diff.ignoreSubmodules=all hides
  no submodule path", "--commits: diff.submodule=diff reads the gitlink, not the
  submodule's lines"; `procedures.sh`: "release refuses a version below the
  latest release, whatever skip = version says" (under column.ui).
- **A pattern that backtracks over a long line.** A repeat that may have to
  give back characters (`[…]+` before what may not follow) costs a step per
  character at each start: on a run of megabytes (hex or base64 data) grep -P
  stops at PCRE's backtracking limit, and the scan fails. Such a repeat is
  bounded. `private-files.sh`: "a line of 9 MB of local-part characters is
  scanned".
- **A recorded path trusted as written.** A path read back from a file the
  repository holds (`.moru/MANIFEST`) that is absolute or holds `..` leads a
  removal out of the repository; such a file is refused unless each path is
  a plain relative one. `sync-check-moru.sh`: "sync refuses a MANIFEST path
  outside the repository".
- **Crate types cargo treats differently.** cargo refuses `--lib` and
  `--doc` without a library and runs no doctests for a `cdylib`; a test
  helper's own dependencies are not shipped. Each cargo call is checked
  across the *Crate shapes*. `checks-recipes.sh`: "test: a binary-only
  workspace, with cargo test", "test: a cdylib-only workspace runs its
  unit tests, no doctests"; `checks-crates.sh`: "check-deps: a test
  helper's dependency needs no allow-list".
- **A signal ignored.** A command that ignores SIGTERM runs past its
  bound (the disk floor); the bound ends with KILL after a grace period.
  `release/guard.sh`: "  … and kills what ignores SIGTERM ($mode)".
- **A child in a process group of its own.** `timeout` runs its command
  in a new process group, which a Ctrl-C or a TERM to the run does not
  reach; the runner forwards the signal to it. `self-check.sh`:
  "run-tests: Ctrl-C stops the run", "run-tests: a TERM stops the run and
  the file's own jobs".
- **A test that waits a fixed time.** A case that acts after a `sleep`
  depends on how long start-up takes; it waits for a marker the process
  writes. `self-check.sh`: "run-tests: Ctrl-C stops the run", "run-tests:
  a TERM stops the run and the file's own jobs".
- **git's location variables.** `GIT_DIR` exported, as inside a git hook,
  points a script's git calls at another repository; scripts clear these
  variables. `sync.sh`: "sync with GIT_DIR exported, as inside a hook".
- **A `file:line` read as a path.** `<path>:<line>` (or a range) names
  `<path>`; a reference reader drops the line first. `refs.sh`:
  "check-refs: a file:line of a file that exists passes".
- **The repository taken from the script's own place.** A script run from
  the main checkout for a file in a worktree (the Claude Code hooks)
  judges the repository the file is in. `claude-hooks.sh`: "pre-edit: an
  edit under a worktree's .moru/ is refused".
- **A worktree's directory taken for the repository.** A linked
  worktree's directory is named for its branch or session; where the
  repository's name comes from its directory, it is the main checkout's,
  or for a bare repository or a separate git directory, which know no
  checkout, that directory's. `plain.sh`: "public plain: a linked
  worktree, named by its main checkout", "repo_name of a worktree of a
  bare repository", "repo_name of a worktree of a separate git
  directory"; `layout.sh`: "new-member from a linked worktree".
- **The repository root taken from the working directory.** A check run
  from a subdirectory reads the whole repository from its top directory
  (`git rev-parse --show-toplevel`), not the directory it runs in.
  `refs.sh`: "check-refs: run from a subdirectory, the whole repository
  is read".
- **A path read as a pattern.** A path given to git as a pathspec matches
  as a glob (`g[ab].md`); it is passed as `:(literal)`. `claude-hooks.sh`:
  "post-edit: a name with glob characters formats that file alone".
- **A reference read more loosely than its reader reads it.** A link
  resolves as GitHub resolves it: from the linking file, `../`, `./` and
  one-part targets included, never from the root; a `./` path outside a
  link is read from its file alone too. `refs.sh`: "check-refs: a ../
  link to a missing file fails", "check-refs: a link read from the root,
  not the file, fails", "check-refs: a ./ path names the file's own
  directory alone". crates.io is a second reader, which resolves a
  README's link from the crate's directory. `layout.sh`: "a new member's
  README links resolve on crates.io".
- **Correct work refused: another project's file read as a local path.**
  Evidence cites a dependency's file as `<project>:<path>`
  (`serde_json:src/read.rs`), which check-refs does not read; a local
  `file:line` is still read. `refs.sh`: "check-refs: a file of another
  project passes", "check-refs: a local file:line that is gone still
  fails".
- **Correct work refused: a machine-local path the rules require.**
  Outside a link, a path the repository's `.gitignore` files ignore
  (`.local/out/`, `.claude/settings.local.json`) is not reported; a
  missing tracked file still is. `refs.sh`: "check-refs: a code span
  naming an ignored path that is absent passes", "check-refs: a tracked
  file an ignore pattern matches, missing, fails".
- **Correct work refused: a plan naming the files it will create.** In
  `docs/plans/backlog.md` and `docs/plans/active/<slug>.md` a missing
  path is not reported; an anchor on an existing file, and a missing path
  elsewhere under the plans directory, are. `refs.sh`: "check-refs: a
  missing path in the backlog or a plan passes", "check-refs: a missing
  path in another file under docs/plans/ fails".
- **Correct work refused: an exception that a document's normal life
  makes stale.** An entry of `scripts/ref-exceptions.txt` names a path
  the repository never holds; one it holds at times (a plan, while it is
  open) is written so the check reads no path. `refs.sh`: "check-refs:
  moru with a plan open passes".
- **A judgement that reads the machine's own files.** git's ignore
  answer also reads the user's excludes file and `.git/info/exclude`
  (which decides a path below a directory it ignores, ahead of any
  `.gitignore`), so a check that must agree on every machine judges in an
  empty repository holding only the repository's own `.gitignore` files
  (tracked, or untracked and left by those files alone),
  and counts a tracked file as committed whatever they say. `refs.sh`:
  "check-refs: a path a global excludes file named .gitignore ignores
  fails", "check-refs: a .gitignore path under a directory
  .git/info/exclude ignores passes", "check-refs: an untracked .gitignore
  .git/info/exclude hides is read", "check-refs: a path only a .gitignore
  that ignores itself ignores fails"; `checks-structure.sh`:
  "check-structure: tracked documents the machine's own ignore rules match
  pass". git's attributes, likewise, come also from
  `.git/info/attributes` and the user's and system's attributes files, which
  no clone has, so a `-text` there must exempt nothing: formats.sh and
  moru_repo.attributes read them with an empty git directory. `formats.sh`:
  "-text outside the committed .gitattributes files exempts nothing";
  `refs.sh`: "check-refs: -moru-width in .git/info/attributes exempts
  nothing".
  Whether a commit made here holds an untracked file is the opposite
  case: `git add` obeys every rule git reads here, so a required document
  that only the machine's own rules ignore is left out of the commit, and
  is a finding there, and so is such a copy of moru's. `checks-structure.sh`:
  "check-structure: untracked documents only the machine's own ignore rules
  match fail"; `sync-check-moru.sh`: "check-moru: untracked copies the
  machine's own ignore rules match fail".
- **Code of another repository run without its trust.** Running a tool
  in a directory runs that directory's code and config (`formats.sh`,
  `core.fsmonitor`), and a worktree path can be deleted and reused,
  replaced by a symlink, or hold a `.git` file naming an attacker's git
  directory. post-edit formats only the trusted checkout's own files,
  with git and the formatter run there; a worktree's files are left to
  `just fmt`. `claude-hooks.sh`: "post-edit: a file of another repository
  is left alone", "post-edit: a deleted worktree's path reused by another
  repository runs nothing", "post-edit: a directory whose .git file names
  an attacker's git directory runs nothing".
- **An interpreter found from the working directory or the environment.**
  uv finds a `.venv` in or above the current directory, where Claude Code
  runs a hook, and takes an exported `VIRTUAL_ENV` or `CONDA_PREFIX` before
  it, and more of its variables move that search (`UV_WORKING_DIRECTORY`,
  `UV_INTERNAL__PARENT_INTERPRETER`): the hooks' Python comes from none of
  them, since the hook passes on only the variables it lists rather than
  dropping those known to matter, a list a later uv would outgrow; and uv
  would try the interpreters on `PATH` last, so the scripts take only a
  Python uv installed (`--managed-python`).
  `claude-hooks.sh`: "hooks: a .venv where the session is runs nothing (",
  "hooks: an exported variable naming the environment of another directory
  runs nothing (".
- **An empty result read as a wrong filter.** Arguments that select no
  work (an empty shard, a repository with no mutants yet) pass.
  `checks-structure.sh`: "mutants: an empty shard passes", "mutants: an
  option on a repository with no mutants yet passes".
- **Environment variables changing tool output.** `OMP_NUM_THREADS`,
  `POSIXLY_CORRECT`, `GIT_DIFF_OPTS` and the `GIT_*` pathspec variables
  change what a tool prints or how it counts; an exported `CDPATH` makes
  `cd` print the directory and resolve a relative one elsewhere. Scripts
  unset or override them. `release/guard.sh`: "  … not by
  OMP_NUM_THREADS"; `machine.sh`: "machine.sh with an exported CDPATH";
  `self-check.sh`: "run-tests: an exported CDPATH".
- **A tool copy elsewhere on `PATH`.** A pinned tool under
  `CARGO_INSTALL_ROOT`, or one shadowed by an older copy first on `PATH`,
  counts as installed; install-tools warns when cargo runs another copy.
  `install.sh`: "the copy under CARGO_INSTALL_ROOT counts as installed",
  "  … and is named in a warning", "  … a warning when cargo runs another
  copy than CARGO_INSTALL_ROOT's".
- **One path spelled two ways.** Two spellings of one directory are
  compared as the tool that uses them compares them: cargo looks in
  `CARGO_HOME`'s `bin` first unless `PATH` names it as written (a symlink
  to it does not count); run-tests.sh reads a tier in any spelling (a
  leading `./`). `install.sh`: "  … no warning when PATH names
  CARGO_HOME's bin through a symlink"; `self-check.sh`: "run-tests: a
  tier spelled another way skips lib.sh".
- **A stub that resolves differently from the tool it stands for.** A
  stub built on the script's model of a tool confirms a wrong model, so
  the cases about a lookup run the real tool too. `install.sh`: "  … no
  warning when PATH names CARGO_HOME's bin through a symlink".
- **A wrapper changing what the wrapped tool does.** Under a test runner,
  rustdoc runs the merged doctests of edition 2024 in one process, where
  one doctest's `exit(0)` hides the failures after it and two that set
  the same static fail; the runner keeps one process per doctest.
  `release/guard-runner.sh`: "doctests under the test runner: an exit(0)
  hides no failure", "doctests under the test runner: one process each,
  under the limit".
- **An install location moved by an environment variable.** Tools honour
  `CARGO_HOME`, `XDG_BIN_HOME` and `UV_INSTALL_DIR`, and a relative
  `XDG_*` value is ignored, as the XDG Base Directory spec says; a script
  reads each place as the tool does. `release/guard.sh`: "a relative
  XDG_CONFIG_HOME or XDG_CACHE_HOME is ignored"; `machine.sh`: "rust step
  with CARGO_HOME set", "python step with XDG_BIN_HOME set".
- **Extra arguments ignored.** A script refuses any argument outside its
  usage, and takes a quoted argument whole (an unquoted description, an
  option to `just sync`). `install.sh`: "setup refuses an extra
  argument"; `machine.sh`: "a step name holding a space is refused";
  `checks-structure.sh`: "check-structure: takes no arguments";
  `self-check.sh`: "check-recipes: takes no arguments";
  `checks-min-versions.sh`: "has-lib: an extra argument is refused",
  "check-size.py: an extra argument is refused", "crates.sh: an extra
  argument is refused", "secret-modes.sh: an extra argument is refused";
  `sync.sh`: "new-member refuses an unquoted description", "just sync
  refuses an option"; `private-commit.sh`: "check-private refuses an
  argument after --staged".
- **A prerequisite a script uses that setup does not check.** `just
  setup` checks, for each kind, every command a script needs (`pgrep` for
  guard.sh's disk floor), and `just machine` status lists the same set; a
  tool counts as installed only when it works as required (a Python of
  the required version, a rustup proxy with its component).
  `release/guard.sh`: "without pgrep, a run with a disk floor is refused";
  `install.sh`: "setup without Rust and with prerequisites missing";
  `machine.sh`: "machine status lists every prerequisite setup checks",
  "  … a Python below 3.15 is missing", "  … a rustup proxy without its
  component is missing".
- **A lightweight tag taken for a release.** Every place that picks a
  release (the publish recipes, sync, new-member, check-version) takes
  only an annotated `v<x.y.z>` tag. `checks-recipes.sh`: "publish-dry: at
  a lightweight tag"; `sync.sh`: "sync refuses a lightweight tag",
  "new-member skips a newer lightweight tag"; `checks-version.sh`:
  "check-version: a lightweight tag is no release".
- **Any of several accepted where one is meant.** check-pushed.sh takes
  the tag of the workspace version, not any `v*` tag at HEAD;
  check-recipes.py takes a recipe by its name, not one whose name starts
  with it. `checks-recipes.sh`: "publish: another tag at HEAD pushed, the
  release tag not"; `self-check.sh`: "check-recipes: a recipe whose name
  another starts with".
- **A failed read compared as an empty value.** Two failed reads give
  equal empty values (`stat` on two directories); a comparison checks that
  each read succeeded. A read that fails after part of its output gives a
  value that looks whole, so its status is checked, not its text.
  `release/guard.sh`: "  … nested, refused when stat fails";
  `private-commit.sh`: "tag: a read of the tag's object that fails partway
  stops the check"; `procedures.sh`: "abandon stops when the release tags
  cannot be listed" (a failed listing is not an empty one).
- **Fences or comments parsed differently by two readers.** Readers agree
  on where fenced code begins and ends (a four-backtick fence holding a
  three-backtick line), and every check that reads a document's
  headings, tables or region markers skips fenced code and HTML blocks,
  but for a block's first line (a region marker is a one-line comment),
  through one reader (`moru_markdown.blocks`). `checks-structure.sh`:
  "  … in a four-backtick fence holding a three-backtick line",
  "check-structure: a heading and a marker in fenced code",
  "check-structure: a heading in a multi-line HTML comment, and the region
  markers", "a docs index in an HTML comment is refused";
  `checks-version.sh`: "check-version: a heading in fenced code is not the
  newest section", "check-version: a heading in an HTML comment is not the
  newest section"; the push hook reads a tag's version through
  check-version.py, `push-version.sh`: "pre-push reads a tag's version as
  check-version.py does, past a fenced heading"; one pass reads fences and
  HTML blocks together, so a fence line inside an HTML block opens no fence
  (`refs.sh`: "a fence line inside an HTML comment opens no fence");
  `release/rumdl.sh`: "a four-backtick fence ends only on four"; `refs.sh`:
  "check-refs: an underlined or indented heading has an anchor".
- **A fence line taken at the wrong indentation.** `moru_markdown.py` takes
  fences at 0–3 spaces, in a list item too, and no deeper, so a fence line
  shown indented inside a fence does not close it; the width check uses
  `rumdl`, which parses lists. `release/rumdl.sh`: "a fence line indented
  inside a fence does not close it"; `checks-structure.sh`: "check-structure: a
  section after a fence holding an indented fence line".
- **A tool obeying settings in the repository it checks.** A tool reads files
  the repository may hold, beside or inside the files it is given, and some of
  them exempt files or turn checks off: `rumdl` obeys a markdownlint or `rumdl`
  comment in the Markdown file itself; `shfmt -f`, which lists the shell files,
  leaves out what an `.editorconfig` `ignore = true` matches; `rustfmt` takes
  the `rustfmt.toml` nearest each file, which can turn formatting off; `ruff`
  applies its `exclude` to named files under `force-exclude`, and formats with
  the settings nearest each file; `shellcheck` reads a `.shellcheckrc`, which
  can disable every check. `rumdl` also obeys a `prettier-ignore` one.
  `formats.sh` refuses the comments and the `ignore` key, and runs the tools
  with moru's settings only (`--config-path`, `--no-force-exclude`, ruff's
  defaults with `--isolated`, `--norc`). `formats.sh`: "a markdownlint comment
  that turns rules off is refused", "an .editorconfig ignore key is refused",
  "Rust: a nested .rustfmt.toml does not replace the root one", "check runs the
  pinned ruff format on the Python files", "check formats Python with ruff's
  defaults, not the repository's settings", "  … a .shellcheckrc does not turn
  it off". A switch for one site of code (`# fmt: off`, `#[rustfmt::skip]`, `#
  noqa`, `# shellcheck disable=`) silences it as `#[expect]` does, and is judged
  in review.
- **History a clone does not hold.** A shallow clone holds no release tag
  on a commit below its depth, so the release a version must be above can
  be missing; check-version refuses a shallow clone until its history is
  fetched. `shallow.sh`:
  "shallow clone: a version not above the release".
- **Tracked files absent from the working tree.** A sparse checkout, or
  skip-worktree and assume-unchanged entries, leave out files that `git
  status` does not report; a sync refuses a moru checkout with such
  entries, whose copies it would otherwise remove from the member.
  `sync.sh`: "sync refuses a moru with a skip-worktree file", "sync
  refuses a moru with an assume-unchanged file".
- **A file the repository ignores counted as committed.** A generated
  copy, the MANIFEST, `moru.conf` or a required document that the
  repository's own ignore rules match, and is not tracked, is absent from
  a commit and a clone; so is a `docs/references/` with no file a commit
  keeps. `sync-check-moru.sh`: "check-moru: a copy git ignores",
  "check-moru: a directory of copies git ignores", "check-moru: the
  MANIFEST git ignores"; `checks-structure.sh`: "check-structure: a
  required document git ignores", "check-structure: an empty
  docs/references/ fails".
- **A check covering less than the rule names.** A check reads every
  place its rule names: `--unpushed` reads the local commits of HEAD,
  `main` and `develop`, every one a push could send; check-paths reads every
  way a committed manifest takes code from a path or a git repository on
  the machine. `private-push.sh`: "--unpushed checks develop from another
  branch"; `push-paths.sh`: "check-paths: a git source on the machine",
  "check-paths: a workspace member outside", "check-paths: a target's
  source file outside", "check-paths: a build script outside".
- **The working tree checked for what a push sends.** The pre-push hook
  reads the commit each pushed ref points at, not the working tree, for
  local paths: a
  release tag deployed against local checkouts goes out with a newer
  release, and a branch is pushed while another is checked out.
  `push-paths.sh`: "check-paths: a deployed release pushed with a newer
  one", "check-paths: develop pushed from another branch".
- **Text in an encoding the check does not decode.** Messages and
  identities are checked as UTF-8 and refused otherwise, in recorded
  objects (a message in EUC-KR, one recorded in Latin-1 under
  `i18n.commitEncoding`, an identity in Latin-1) and in the commit-msg
  hook, whatever `i18n.commitEncoding` says; a file a check must read as
  UTF-8 and cannot is a finding, not a traceback. `private-commit.sh`:
  "--commits: a recorded message not in UTF-8", "tag: a message not in
  UTF-8", "--commits: a term in a message recorded in Latin-1", "tag: a
  message recorded in Latin-1", "--commits: a term in an identity not in
  UTF-8", "commit-msg: check-private refuses an identity not in UTF-8",
  "commit-msg hook refuses i18n.commitEncoding=ISO-8859-1"; `refs.sh`:
  "check-refs: an anchor on a file not in UTF-8 is a finding",
  "check-refs: an exceptions file not in UTF-8 fails"; JSON that escapes
  half of a UTF-16 pair decodes to text UTF-8 cannot write, refused as such:
  `claude-hooks.sh`: "sync refuses settings with a lone surrogate escape".
- **A stale generated region or copy.** A region with no template, or a
  copy moru does not generate, is reported, and refused when edited.
  `sync.sh`: "sync refuses an edited stale copy in .moru/", "--check
  reports a stale region".
- **An exception counted as used whenever it matches.** An exception list
  entry is used only when it excuses what would otherwise be a finding; one
  consulted before the check (a directory entry matching paths that all
  exist) is never reported stale. Use is recorded per entry, not per path,
  or an entry listed twice passes for one that is needed. `refs.sh`:
  "check-refs: a directory exception whose paths all resolve fails",
  "check-refs: an exception listed twice fails", "check-refs: an exception
  under a directory listed above it fails"; `checks-structure.sh`:
  "check-size: a file listed twice fails".
- **Shape checked by landmarks only.** A shape check refuses anything
  between its landmarks where the shape allows nothing else (a paragraph
  between the headings and regions of `README.md`, `CLAUDE.md` and
  `llms.txt`). `checks-structure.sh`: "a README paragraph before the
  status line is refused", "a CLAUDE.md paragraph before the map is
  refused", "an llms.txt paragraph before Start here is refused".
- **A rule applied outside its scope.** A rule for public repositories
  (the backlog's headings) is not required of a private one. `plain.sh`:
  "plain: a private backlog of its own shape passes".
- **A checks.md row claims more than its check does.** Each row's *Rule*
  words match what its check reads (check-version reads the newest
  changelog heading only, not one section per version). No test: a
  document's claim, which `checks-table.py` cannot judge (it reads
  citations).
- **A lockfile that keeps what it locked.** cargo uses a patch only at a
  version `Cargo.lock` takes, so dev-link moves each linked crate, and the
  requirements of its siblings, to the newer compatible version.
  `checks-lock.sh`: "dev-link: a newer compatible version than
  Cargo.lock's", "dev-link: a crate requiring its sibling's newer
  version".
- **Reachability judged one edge deep.** Whether a crate is shipped
  follows normal and build dependencies from the shipped crates at any
  depth, so a helper used only by another helper is not shipped.
  `checks-crates.sh`: "check-deps: a helper only another test helper
  depends on is not shipped".
- **Structured output matched as text.** cargo's JSON is parsed, not
  matched with patterns, which a package's own `metadata` table can also
  match. `checks-min-versions.sh`: "has-lib: a metadata table is not a
  library target", "min-versions --plan: a metadata table is not a
  dependency".
- **A file the tool's own walk does not reach.** `cargo fmt` formats only the
  files a crate's module tree reaches, and `shfmt -f` takes no `env -S bash` or
  `dash` shebang for shell and lists no hidden file; formats.sh gives each tool
  every file of its language: rustfmt every Rust file, shell by its first line,
  Python without `.py` by its first line. `formats.sh`: "Rust: a file outside
  every crate fails check", "a shell file whose shebang is env -S bash is
  checked", "a shell file shfmt -f leaves out: $f", "Python files without .py
  are formatted".
- **A malformed reference read as plain text.** Text that looks like a
  citation (a `.sh` span followed by a case in curly quotes, without a
  colon or after a dash) is read as one or reported. `checks-table.sh`:
  "checks-table: a citation with curly quotes", "checks-table: a citation
  without a colon", "checks-table: a citation with a dash". So is a line of a
  list that is no name (`bar# reason`): `checks-crates.sh`: "check-deps: an
  allow-list line with '#' against the name is malformed".
- **Values equal in the language but not as written.** Python takes `30`
  and `30.0` (or `1` and `true`) as equal, where the text a hash is made of
  differs: what is compared is the text. `claude-hooks.sh`: "check-moru: a
  moru hook's timeout written 30.0 is an edit", "  … which sync refuses to
  overwrite".
- **Text as written read without what the language drops.** A reader of
  the lines as written (a docstring's, for its line numbers) drops first
  what the language reads past: a string's prefix (`r"""`) and a byte order
  mark. `refs.sh`: "check-refs: a raw docstring, a file with a byte order
  mark, and a comment after a docstring are read".
- **A language read by a pattern, not as its tool parses it.** The recipe
  check reads a justfile's headers by pattern: a column-0 line of a
  multi-line string is no header, a recipe only for another platform is no
  second definition, and a module's file is read too; the shapes a pattern
  cannot tell are stated in `moru_recipes.py`'s header. `checks-recipes.sh`:
  "recipes: a line of a multi-line string, and a recipe for macOS, are no
  second definition", "recipes: a recipe for Linux and one for Unix are two
  definitions", "recipes: a recipe defined twice in a module".
- **Two copies of one invocation with different flags.** Shared flags
  live in one place (`test-flags.sh` for `just test` and `just
  coverage`). `checks-recipes.sh`: "coverage: with nextest, the test
  flags".
- **An expected failure that passes for another reason.** `expect … 1`
  and `nonzero` refuse a command not found (127) and a Python traceback,
  and each table-driven row names its one finding, so a row cannot pass
  through another. `self-check.sh`: "expect: 127 is not a nonzero
  failure", "expect: a Python traceback fails"; `checks-structure.sh`: "a
  README with its parts out of order is refused", "a README section of
  its own is refused", "a status label outside the list is refused".
- **A check that passes without testing.** A check whose expected value
  the setup already gives (a priority the run inherits at or above the one
  tested, which guard cannot lower) passes whatever the code does; the
  test reports it skipped, with its reason (`skip` in `tests/lib.sh`),
  instead. Whether the machine allows a case is read from the machine, not
  from the script under test, whose failure would otherwise skip it.
  `release/guard.sh`: "  … to the command", "  … with the cap applied".
- **A gate tool at another version.** A gate refuses its pinned tool at
  another version and names the setup that installs the pin.
  `checks-recipes.sh`: "semver: a gate tool at another version", "mutants:
  a gate tool at another version".
- **A path argument read from another directory.** just runs a recipe in
  the justfile's directory, so a recipe reads a relative path argument
  from the directory just was run in. `checks-recipes.sh`: "fmt: a file
  from a subdirectory", "fuzz-repro: a path from a subdirectory",
  "dev-link: a path from a subdirectory"; `sync.sh`: "just sync: a
  relative path from a subdirectory". cargo-mutants reads `--file` from
  the root and passes when it matches nothing, so a scoped run that finds
  nothing fails. `checks-structure.sh`: "mutants: a scoped run that finds
  no mutant fails".
- **Temporary files on a RAM-backed /tmp.** The tests keep their
  temporary directories on disk (`/var/tmp` when TMPDIR is unset) and
  keep a caller's TMPDIR. `self-check.sh`: "run-tests: a tier spelled
  another way skips lib.sh" (in /var/tmp), "run-tests: a TMPDIR of the
  caller's is kept".
- **A path written into a shell line unescaped.** A path written into a
  shell line (`XDG_BIN_HOME` or `CARGO_HOME` in a `~/.bashrc` line) is
  quoted for the shell, so a quote or `$` in it is kept. `machine.sh`:
  "python step with a quote and a dollar sign in XDG_BIN_HOME", "rust step
  with a quote and a dollar sign in CARGO_HOME".
- **A refused commit message printed.** A commit or tag message may hold a
  secret that check-private refuses beside it, so check-commit-msg names
  the commit and what is expected, never the text. `private-commit.sh`:
  "commit-msg hook refuses a secret in a bad subject".
- **A document of the tooling that copies another.** A fact a script
  states twice (guard.sh's defaults in its header, which setup.sh copies
  into resources.conf, and as constants; the first line of every Python
  script) is checked to agree. `install.sh`: "guard.sh: the defaults its
  header lists are its DEFAULT_ constants"; `self-check.sh`: "every Python
  script starts with the one offline first line".
- **Output its own next run rewrites.** A generator's output, read back,
  is a fixed point, or the next sync or `--check` finds it out of date: a
  sync followed by `--check` passes from each starting shape of the file
  (a missing marker, no final newline). `sync.sh`:
  "  … and sync --check, as the sync wrote what it would write again".
- **An older release's output judged by the new release's definition.**
  Content an earlier release wrote (moru's hook groups in
  `.claude/settings.json`) is recognised by what stays the same across
  releases (the start of moru's command), not by the current full text, or
  a release that changes the text takes it for the repository's own; and
  not by a looser mark that also takes the repository's own content (a
  hook of its own wrapping moru's script). `claude-hooks.sh`: "sync --self:
  a changed hook command replaces moru's older groups", "sync: a release
  with a changed hook command replaces the older groups", "sync keeps a
  hook of its own wrapping moru's hook script".
- **Per-run state left in a shared directory.** A link, lock or file one
  run leaves where the next run writes is taken over when it is the
  script's own kind, and refused only when it is something else.
  `checks-lock.sh`: "check-lock --link: replaces a link another run
  left", "check-lock --link: a link to what is no checkout is refused",
  "  … a name taken by something else".
- **An unguarded build or test run.** A script that builds or runs tests
  goes through `guard.sh`, its own tests included. `self-check.sh`:
  "run-tests: an unguarded run goes through guard".
- **A limit turned off with another.** A run nested in a guarded one takes
  each limit the enclosing run cannot hold for it from that limit's own
  setting: with the running disk floor off, the start floor still holds on
  a disk the enclosing run does not watch. `release/guard.sh`:
  "min_free_disk_running = 0: a nested run on another file system is held
  to min_free_disk", "  … not on the file system the enclosing run
  watches".
- **A test sharing the caller's state.** A test that moves `HOME` but
  inherits a variable naming the caller's places (an XDG base directory)
  reads the caller's config, or waits on the caller's lock: the tier's
  guard holds the queue lock under `XDG_CACHE_HOME`, and a guard a test
  starts would queue behind it until the file's time limit.
  `tests/lib.sh` drops them, and sets disk floors of the tests' own, or a
  small disk under `TMPDIR` fails the tests by the user's.
  `self-check.sh`: "run-tests: a test file's guard does not wait on the
  tier's queue lock under an exported XDG_CACHE_HOME", "run-tests: a test
  file's nested guard is not held to the user's min_free_disk".
- **A stub missing where the real tool is installed.** A test that takes a
  stub away, to show an installer running, finds the machine's own tool in
  `/usr/bin` and runs it for real. `tests/machine.sh` leaves `rustup` and
  `uv` out of the system directories (`path_without` in `tests/lib.sh`).
- **A reader that stops early under `pipefail`.** `grep -q` or `head` ends at
  its first match and the command writing to it dies of SIGPIPE once its
  output passes one write, so under `set -o pipefail` the pipe fails only on
  longer input (a longer history, more worktrees). `procedures.sh`: "abandoning
  the first release deletes main" (after a history of 60 commits), "release
  refuses while main is checked out in a worktree" (among 150).
- **A procedure's starting states not all handled.** A procedure that merges
  or moves refs meets each state its branches can be in: a hotfix merged into a
  `develop` with no task since the release, one carrying the hotfix's version,
  and one above it; each is named and tried. `procedures.sh`: "hotfix right
  after a release", "hotfix while develop carries its version", "hotfix: main
  at its commit, tagged, merged into develop uncommitted".
- **A step that undoes work before a check that may refuse.** A procedure
  that discards state (`git merge --abort`) before its precondition checks
  loses that state when a check then refuses; every check comes first.
  `procedures.sh`: "abandon refuses an untracked file before it aborts a
  hotfix's merge".
- **The tip read where every commit of a range counts.** A check that reads a
  setting from the commit a ref points at, when what it guards is each commit
  sent with it, lets an earlier one out once a later commit changes the
  setting. `private-files.sh`: "skip = private: a later commit that drops it
  does not let the earlier ones out".
