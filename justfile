# moru: common rules for every moru repository. The recipes every
# repository shares come from .moru/scripts/moru-common.just, as in a
# member; the recipes below with the same name replace those that act on a
# member's own files (its copy of .moru/, its structure and recipes), which
# here are moru's: .moru/ is the source.

set allow-duplicate-recipes

import '.moru/scripts/moru-common.just'

# List recipes
default:
    @just --list

# Write rules, tooling and regions into the repositories named (this checkout must be at the release they pin; a relative path is read from the directory just was run in) and into this one; options such as --check go to scripts/sync.py itself
[positional-arguments]
sync +repos:
    @for a in "$@"; do case "$a" in -*) echo "sync: takes repositories only, got '$a'; run scripts/sync.py with options (scripts/sync.py --check <repo>)" >&2; exit 2 ;; esac; done
    cd {{ quote(invocation_directory()) }} && {{ quote(justfile_directory() / "scripts/sync.py") }} "$@"
    scripts/sync.py --self

# Write what .moru/templates/ generates outside .moru/ into this repository (its regions, licenses, SECURITY.md, .gitignore, .gitattributes, .claude/settings.json)
sync-moru:
    scripts/sync.py --self

# What .moru/templates/ generates here is up to date
moru-check:
    scripts/sync.py --check --self

# The description: one sentence, word for word the same in README.md, CLAUDE.md and llms.txt (.moru/rules/style.md#description)
structure:
    scripts/check-description.py

# Recipes and scripts stay short: a shebang or [script] recipe of this justfile or the shared ones holds at most 5 lines; a script or test of this repository at most 500
recipes:
    scripts/check-recipes.py

# Fail if this repository is out of date, its version flow or description is wrong, a path or anchor it names does not exist, tests/checks.md or tests/scenarios.md cites what does not exist, a recipe or script is too long, or two copies of a fact differ
check: structure refs moru-check version recipes
    scripts/checks-table.py
    scripts/check-copies.py
    @.moru/scripts/moru_conf.py hooks . || echo "check: warning: the moru git hooks are not enabled; run 'just hooks'" >&2

# Install or update the machine's tools on Debian: all steps, or those named (apt, claude, rust, python, status)
[positional-arguments]
machine *steps:
    scripts/machine.sh "$@"

# moru.just's recipe, which moru, importing only moru-common.just, repeats:
# without a moru.conf, setup.sh takes moru for Rust and builds them.
# Also build the tools that have no official binary (disk-guarded, slow)
setup-source:
    .moru/scripts/setup.sh --source

# Create a new member repository in the common shape (nothing committed)
[positional-arguments]
new-member name description:
    scripts/new-member.sh "$1" "$2"

# Format every file in place (.moru/scripts/formats.sh)
fmt:
    .moru/scripts/formats.sh write

# Check formatting without writing (part of verify)
fmt-check:
    .moru/scripts/formats.sh check

# ty is pinned here and configured by ty.toml alone, not the user's ~/.config/ty.
# Lint every file (.moru/scripts/formats.sh) and type-check this repository's Python with ty
lint:
    .moru/scripts/formats.sh lint
    uvx --quiet --from ty@1.4.0 env XDG_CONFIG_HOME=/nonexistent ty check --error-on-warning --no-progress --output-format concise

# Regression tests of the scripts, each in its own temporary directory: tests/, or tests/release/
[positional-arguments]
test tier="tests":
    scripts/run-tests.sh "$1"

# The gate for "done" in this repository
verify: fmt-check lint test check private

# The gate before a release: verify, then the slow or networked tests of tests/release/
verify-release: verify (test "tests/release")
    .moru/scripts/release.sh checked
