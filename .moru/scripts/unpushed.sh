#!/usr/bin/env bash
# Shared by check-private.sh and check-commit-msg.sh (sourced) for their
# `--unpushed` mode (`just verify`): the local commits of HEAD, `main` and
# `develop` (the branches that are pushed, .moru/rules/versioning.md) that
# no remote holds, so commits made before the hooks were enabled fail the
# gate before review, not only at pre-push.
#
# A remote-tracking branch behind its remote only makes more commits checked;
# those of a deleted remote, or of a branch deleted there and not pruned, hide
# commits until removed
# (.moru/rules/versioning.md#what-goes-to-the-remote). Any
# remote counts, a local path included (a clone of a local tree checks
# nothing: .moru/rules/versioning.md#review). With no remote, the whole
# history is scanned on every run, and old commits with findings fail until
# rewritten, as pre-push would refuse them.

# unpushed_revs <the script's arguments>: sets the array `unpushed` to the
# `git rev-list` arguments naming the commits of HEAD, `main` and `develop`
# that no remote-tracking branch holds (every commit in a repository with no
# remote), HEAD first, whose moru.conf applies. It ends the script, under the
# script's name: with its `ok` line when none of them names a commit yet, and
# with status 2 for a further argument or when HEAD names no commit and is not
# an unborn branch.
# shellcheck disable=SC2034  # `unpushed` is read by the script that sources this
unpushed_revs() {
  unpushed=()
  local me head ref tip
  me="$(basename "$0" .sh)"
  (($# == 1)) || {
    echo "usage: $0 --unpushed" >&2
    exit 2
  }
  if head="$(git rev-parse -q --verify 'HEAD^{commit}')"; then
    unpushed=("$head")
  elif ! git symbolic-ref -q HEAD >/dev/null; then
    echo "$me: HEAD names no commit; nothing was checked" >&2
    exit 2
  fi
  for ref in refs/heads/main refs/heads/develop; do
    tip="$(git rev-parse -q --verify "$ref^{commit}")" && unpushed+=("$tip")
  done
  ((${#unpushed[@]})) || {
    echo "$me: ok, unpushed commits (none yet)"
    exit 0
  }
  unpushed+=(--not --remotes)
}
