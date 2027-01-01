# shellcheck shell=bash disable=SC2034 # desc and base are used by the test files
# Shared setup of the tests of a member's checks (sourced, not run): a member
# generated from this working tree by new-member.sh and committed, with
# helpers to check copies of it and to add crates to a workspace.
# shellcheck source-path=SCRIPTDIR/.. source=lib.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib.sh"

copy_moru "$tmp/moru"

desc="A member whose one-sentence description is long enough that every prose copy of it must wrap."
"$tmp/moru/scripts/new-member.sh" moru-test "$desc" >/dev/null
base="$tmp/moru-test"
git_ -C "$base" add -A
git_ -C "$base" commit -qm "chore: start"

# fresh <name>: a scratch copy of the generated member, in $m.
fresh() {
  m="$tmp/$1"
  cp -a "$base" "$m"
}
commit() { git_ -C "$m" add -A && git_ -C "$m" commit -qm "test: change"; }
run() { (cd "$m" && "$@"); }
# crate_toml <dir> <name> [<lines>]: the manifest of an unpublished crate
# there, with the shared lints, <lines> (each ending in \n) after the
# package's own; src/ is made, and its files are the caller's.
crate_toml() {
  mkdir -p "$1/src"
  printf '[package]\nname = "%s"\nversion = "0.1.0"\nedition = "2024"\npublish = false\n%s\n[lints]\nworkspace = true\n' \
    "$2" "${3:-}" >"$1/Cargo.toml"
}
# member_add <repo> <path>: the workspace there gains that member.
member_add() { sed -i "s|^members = \\[\$|&\\n    \"$2\",|" "$1/Cargo.toml"; }
