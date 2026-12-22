# shellcheck shell=bash disable=SC2034 # src, sync and m are used by the test files
# Shared setup of tests/sync.sh and tests/sync-check-moru.sh (sourced, not
# run): a copy of this working tree, released as v0.0.1, the path of the
# member they create from it, and reset_member.
# shellcheck source-path=SCRIPTDIR/.. source=lib.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib.sh"

src="$tmp/moru"
copy_moru "$src"
sync="$src/scripts/sync.py"
m="$tmp/moru-demo"

# reset_member: the synced member restored from its clean copy, which the
# test file saves in $tmp/clean.
reset_member() { rm -rf "$m" && cp -a "$tmp/clean" "$m"; }
