# shellcheck shell=bash disable=SC2034 # desc and base are used by the test files
# Shared setup of tests/checks-*.sh (sourced, not run): a member generated
# from this working tree by new-member.sh and committed, with helpers to
# check copies of it.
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
