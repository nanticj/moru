# shellcheck shell=bash disable=SC2034 # the values are used by the test files
# Shared setup of tests/private-*.sh (sourced, not run): private-looking
# values assembled at run time, the private terms file, and helpers that
# make repositories and commit without the hooks.
# shellcheck source-path=SCRIPTDIR/.. source=lib.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib.sh"

scripts="$moru/.moru/scripts"
at=@ h=home u=Users s=session at40=40
home_path="/$h/alice/x"
mail="alice${at}corp.io"
printf '%s\n' zorblax '홍.동' >"$HOME/.config/moru/private-terms.txt"

# has <name> <text>: the output of the last `expect` contains the text.
has() { if [[ "$out" == *"$2"* ]]; then pass "$1"; else fail "$1" "$out"; fi; }

# repo <dir>: a repository on `develop` with the hooks enabled and a bare
# remote `origin`.
repo() {
  git init -q -b develop "$1"
  git init -q --bare "$1.remote"
  git -C "$1" remote add origin "$1.remote"
  git -C "$1" config core.hooksPath "$scripts/hooks"
}
# commit_file <dir> <file> <content> [message]: commit without the hooks.
commit_file() {
  printf '%s\n' "$3" >"$1/$2"
  git_ -C "$1" add -- "$2"
  git_ -C "$1" commit -qm "${4:-feat: add $2}"
}
# msg: a commit message file.
msg="$tmp/msg"
