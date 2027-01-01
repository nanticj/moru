# moru common recipes for a repository without Rust (kind = plain in moru.conf,
# or python where it runs its own type check and tests: moru-python.just).
# Imported by the repository justfile with
# `import '.moru/scripts/moru-plain.just'`; repository-specific recipes, its own
# tests among them, live there (`verify-local`).

import 'moru-common.just'

# Lint with .moru/scripts/formats.sh (shellcheck, ruff)
lint:
    .moru/scripts/formats.sh lint

# Aggregate gate, cheapest first (formatting is checked, not applied: run `just fmt`; secret files are first closed to the group and others); then this repository's own `verify-local` recipe, if its justfile has one
verify: secret-modes fmt-check size structure refs recipes version private moru-check lint
    @just verify-local-if-any

# The checks of a release: without Rust there is no gate beyond verify (a Python project's audit comes with moru-python.just)
verify-release: verify
    .moru/scripts/release.sh checked
