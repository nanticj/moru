# moru common recipes for a Python repository (kind = python in moru.conf).
# Imported by the repository justfile with
# `import '.moru/scripts/moru-python.just'`; repository-specific recipes live
# there, its further checks in `verify-local`. A repository that keeps recipes of
# its own named as these (`test`, `types`, `audit`) imports moru-plain.just instead,
# runs its tests and type check from `verify-local`, and has no audit.

import 'moru-common.just'

# Lint with .moru/scripts/formats.sh (shellcheck, ruff)
lint:
    .moru/scripts/formats.sh lint

# Type-check the project with ty (.moru/scripts/python-project.sh)
types:
    .moru/scripts/python-project.sh types

# Tests with pytest, each within a time limit; args go to pytest (.moru/scripts/python-project.sh)
[positional-arguments]
test *args:
    .moru/scripts/python-project.sh test "$@"

# Aggregate gate, cheapest first (formatting is checked, not applied: run `just fmt`; secret files are first closed to the group and others); then this repository's own `verify-local` recipe, if its justfile has one
verify: secret-modes fmt-check size structure refs recipes version private moru-check lint types test
    @just verify-local-if-any

# Known vulnerabilities of the packages uv.lock pins, asked of osv.dev, which gets their names and versions (.moru/scripts/python-project.sh; part of verify-release)
audit:
    .moru/scripts/python-project.sh audit

# The checks of a release: verify, then the audit, with one result line each (.moru/scripts/verify-release.sh; needs the network)
verify-release:
    .moru/scripts/verify-release.sh
    .moru/scripts/release.sh checked
