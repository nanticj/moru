#!/usr/bin/env bash
# The release checks of the branch checked out, in a fresh clone of it (just
# release-check; .moru/rules/releasing.md#release-procedure): `just
# verify-release` there, whose record names the commit, so `just release` here
# accepts it. The clone goes in `scratch_dir` of resources.conf (guard.sh's
# header) and is deleted however the run ends, a stopped one included; only
# SIGKILL leaves it, in the directory the first line names.
#
# In a repository that holds secrets (skip = private) the clone goes in its own
# .local/, closed to others (.moru/rules/versioning.md#review).
#
# A repository that depends on local checkouts by path needs them cloned beside
# it, which is done by hand (.moru/rules/releasing.md#release-procedure).
#
# Exit 2 when nothing could be run, else the exit code of verify-release.
set -uo pipefail
here="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
die() {
  echo "release-check: $*" >&2
  exit 2
}
(($# == 0)) || die "usage: $0"
# shellcheck source=moru-conf.sh
source "$here/moru-conf.sh"
# shellcheck source=scratch.sh
source "$here/scratch.sh" || exit 2
root="$(cd "$here/../.." && pwd -P)" && cd "$root" || exit 2
branch="$(git symbolic-ref -q --short HEAD)" || die "no branch is checked out; check out develop, or the hotfix branch"
changes="$(git status --porcelain --untracked-files=normal)" || die "git cannot read the working tree (above)"
[[ -z "$changes" ]] || die "the working tree has changes or untracked files, which a clone does not hold; commit or remove them first"
moru_conf "$root"
if [[ -n "${conf_skip[private]:-}" ]]; then
  umask 077
  parent="$root/.local"
  mkdir -p -- "$parent" || exit 2
else
  parent="$("$here/moru_resources.py" "$HOME/.config/moru/resources.conf" scratch_dir)" || exit 2
  [[ -d "$parent" && -w "$parent" ]] || die "scratch_dir ($parent) is not a directory you can write; create it, or set another in $HOME/.config/moru/resources.conf"
  parent="$(realpath -- "$parent")" || exit 2
  # A clone inside would read this tree's cargo and clippy settings.
  [[ "$parent/" != "$root/"* ]] || die "scratch_dir ($parent) is inside the repository; set one outside it in $HOME/.config/moru/resources.conf"
fi
scratch="$(mktemp -d -p "$parent" moru-release-check.XXXXXX)" || exit 2
# shellcheck disable=SC2317,SC2329 # called by the trap
clean_up() {
  cd / && delete_scratch release-check "$scratch" && echo "release-check: deleted $scratch" >&2
}
trap clean_up EXIT
trap 'exit 130' INT TERM HUP
echo "release-check: $branch at $(git rev-parse --short HEAD), cloned in $scratch" >&2
name="$(repo_name "$root")" || die "cannot tell the repository's name (above)"
clone="$scratch/$name"
# The checks take the name from the origin where no manifest gives it, and this
# one's directory can have another (a worktree): the clone is its own origin.
git clone -q -b "$branch" -- "$root" "$clone" || die "git clone failed (above)"
git -C "$clone" remote set-url origin "$clone" || die "git cannot set the clone's origin (above)"
# In braces, so bash has read the rest of this script before the checks run,
# which may be replaced (a sync, an edit) before they end.
{
  (cd "$clone" && just verify-release)
  exit
}
