#!/usr/bin/env bash
# Create a new moru member repository in the common shape.
#
#   scripts/new-member.sh <moru-name> "<one-sentence description>"
#   scripts/new-member.sh --private <path> "<one-sentence description>"
#
# --private creates a private repository at <path> instead: moru.conf
# `visibility = private`, no public documents or license, and crates never
# published.
#
# The repository follows the newest moru release: its moru.conf pins that
# tag, and its skeleton and copies come from a clone of it, not from this
# working tree. Builds the repository from skeleton/ in a
# temporary directory, syncs, initialises git on `develop` with the moru
# git hooks there, checks its structure (which also checks the
# description), and only then moves it to ../<moru-name>, beside the main
# checkout when run from a linked worktree. A failure before
# the move leaves nothing behind. Nothing is committed or pushed.
# The skeleton's placeholders are rendered by the release's
# scripts/skeleton.py.
#
# The repository is a Rust one (.moru/rules/README.md#using-moru-elsewhere). One
# without Rust is made from it, before its first commit: remove the crates,
# Cargo.toml, Cargo.lock, deny.toml and scripts/allowed-deps.txt; set `kind = python` or `kind = plain` in
# moru.conf; import .moru/scripts/moru-plain.just in the justfile; update
# the CLAUDE.md map (and in a member the llms.txt links, the README's
# status line and *Principles*, and the backlog's first item, which speak
# of a crate); for `kind = python` add pyproject.toml and uv.lock (`uv init
# --author-from none`, which leaves out git's name and address, `uv lock`;
# in a member, the project's name and description as .moru/rules/style.md
# gives them); commit (a sync refuses uncommitted
# changes to files it does not write), then sync with
# .moru/scripts/sync-moru.sh there, or <moru checkout>/scripts/sync.py for a
# release not pushed yet: the sync brings moru-plain.just, so until then no
# recipe runs, `just sync-moru` included.
#
# git's location variables are dropped first
# (.moru/scripts/git-net.sh, git_drop_location).
set -euo pipefail
# shellcheck source=../.moru/scripts/git-net.sh
source "$(dirname "${BASH_SOURCE[0]}")/../.moru/scripts/git-net.sh"
git_drop_location
# The name check is byte-wise: `[a-z]` must not admit accented letters.
export LC_ALL=C
unset CDPATH

moru="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# From a linked worktree (Claude Code's are inside the main checkout), a new
# repository goes beside the main checkout, and nothing goes inside either; a
# common directory not named .git (a bare repository) has no checkout, so the
# worktree stands for it.
if ! common="$(git -C "$moru" rev-parse --path-format=absolute --git-common-dir)"; then
  echo "new-member: cannot find the main checkout of $moru with git" >&2
  exit 2
fi
main="$moru"
[[ "$(basename -- "$common")" != .git ]] || main="$(cd "$common/.." && pwd -P)" || exit 2
private=0
if [[ "${1:-}" == --private ]]; then
  private=1
  shift
fi
(($# == 2)) || {
  echo "usage: $0 [--private] <name | path> \"<one-sentence description>\" (exactly two arguments, after an optional --private; got $#: quote the description)" >&2
  exit 2
}
name="$1" description="$2"
if ((private)); then
  parent="$(cd "$(dirname -- "$name")" 2>/dev/null && pwd -P)" \
    || {
      echo "new-member: the parent directory of '$name' does not exist" >&2
      exit 2
    }
  [[ "$parent/" != "$moru/"* && "$parent/" != "$main/"* ]] || {
    echo "new-member: '$name' is inside the moru checkout" >&2
    exit 2
  }
  name="$(basename -- "$name")"
  dest="$parent/$name"
  [[ "$name" =~ ^[a-z][a-z0-9-]*$ ]] || {
    echo "new-member: name must be lowercase letters, digits and '-', got '$name'" >&2
    exit 2
  }
else
  [[ "$name" =~ ^moru-[a-z][a-z0-9]*$ ]] || {
    echo "new-member: name must match moru-<area> (a lowercase letter, then lowercase letters or digits), got '$name'" >&2
    exit 2
  }
  dest="$(dirname "$main")/$name"
fi
# The description is written into TOML strings: no quotes or backslashes;
# and wrapped at spaces, which a tab or other control character would not be.
[[ -n "$description" && "$description" != *[[:cntrl:]]* && "$description" != *[\"\\]* ]] \
  || {
    echo "new-member: give a one-line description without double quotes, backslashes, tabs or other control characters" >&2
    exit 2
  }
[[ ! -e "$dest" ]] || {
  echo "new-member: $dest already exists" >&2
  exit 1
}

# for-each-ref, not `git tag -l`: column.ui would print the tags on one line.
# Annotated tags only, as a release is (versioning.md#terms): a lightweight
# one can never be pushed, so the member could never fetch its pin.
tags="$(git -C "$moru" for-each-ref --format='%(objecttype) %(refname:strip=2)' 'refs/tags/v[0-9]*')" || {
  echo "new-member: cannot list the moru tags" >&2
  exit 2
}
release_tag="$("$moru/.moru/scripts/moru_conf.py" release-tag)"
tag="$(grep -E "^tag $release_tag\$" <<<"$tags" | cut -d' ' -f2 | sort -V | tail -n1)" || true
[[ -n "$tag" ]] || {
  echo "new-member: moru has no annotated release tag v<x.y.z> to follow" >&2
  exit 1
}

work="$(mktemp -d "$(dirname "$dest")/.new-member.XXXXXX")"
trap 'rm -rf "$work"' EXIT
build="$work/$name"
# A name never starts with a dot, so the clone cannot collide with it.
src="$work/.moru"
# init.defaultBranch: without one, git prints a hint about the branch name
# when the moru checkout has no branch checked out.
git -c advice.detachedHead=false -c init.defaultBranch=main clone --quiet --branch "$tag" "$moru" "$src" \
  || {
    echo "new-member: cannot clone moru $tag" >&2
    exit 2
  }

"$src/scripts/skeleton.py" "$src" "$build" "$name" "$description" \
  || {
    echo "new-member: cannot render skeleton of moru $tag" >&2
    exit 2
  }
mkdir -p "$build/.local/notes"
if ((private)); then
  # No public documents or license; the crates are never published.
  rm "$build/llms.txt"
  # shellcheck disable=SC2016  # the backticks are Markdown, not shell
  sed -i '/^| `llms.txt` |/d
    /^| `LICENSE-MIT` /d
    s/^| `crates\/'"$name"'\/` | The published library crate |$/| `crates\/'"$name"'\/` | The crate (never published) |/
    s/^| `CHANGELOG.md` \/ `SECURITY.md` | Changes per version (Keep a Changelog) \/ vulnerability reporting |$/| `CHANGELOG.md` | Changes per version (Keep a Changelog) |/' \
    "$build/CLAUDE.md"
  # The edits above expect this moru's map rows; a release whose rows differ
  # must not leave public ones in place.
  # shellcheck disable=SC2016  # the backticks are Markdown, not shell
  if ! grep -qF '| The crate (never published) |' "$build/CLAUDE.md" \
    || grep -qE '`llms.txt`|`SECURITY.md`|`LICENSE-|published library' "$build/CLAUDE.md"; then
    echo "new-member: the CLAUDE.md map of moru $tag still lists public documents; update the --private edits" >&2
    exit 1
  fi
  # The title and the description: the README's first paragraph.
  awk 'NR > 2 && !NF { exit } { print }' "$build/README.md" >"$build/README.head"
  mv "$build/README.head" "$build/README.md"
  sed -i '/^license = /d; /^homepage = /d; /^repository = /d' "$build/Cargo.toml"
  sed -i '/^license.workspace = true$/d; /^homepage.workspace = true$/d; /^repository.workspace = true$/d; s/^readme = .*/publish = false/' "$build/crates/$name/Cargo.toml"
  echo "visibility = private" >>"$build/moru.conf"
else
  ln -s ../../LICENSE-MIT "$build/crates/$name/LICENSE-MIT"
  ln -s ../../LICENSE-APACHE "$build/crates/$name/LICENSE-APACHE"
fi

echo "moru = $tag" >>"$build/moru.conf"
"$src/scripts/sync.py" "$build"
(cd "$build" && cargo generate-lockfile --quiet)
git -C "$build" init -q -b develop
git -C "$build" config core.hooksPath .moru/scripts/hooks
(cd "$build" && .moru/scripts/check-structure.py >/dev/null)

# Everything succeeded: move into place.
mv "$build" "$dest"
# The path as a shell word, for the command printed below; quoted per
# character, so letters of any language stay readable.
qdest="$(LC_ALL=C.UTF-8 printf %q "$dest")"
if ((private)); then
  cat <<MSG
new-member: created $dest (private, branch develop, nothing committed; follows moru $tag)
'just sync-moru' there works once moru $tag is pushed.
Next: cd $qdest && git add -A && just verify   (the scans cover tracked files),
then commit develop.
MSG
  exit 0
fi

cat <<MSG
new-member: created $dest (branch develop, nothing committed; follows moru $tag)
'just sync-moru' there works once moru $tag is pushed.
Next:
  1. Add $name to the Members lists in moru/README.md and moru/llms.txt.
  2. cd $qdest && git add -A && just verify   (the scans cover tracked files)
  3. Commit develop. It is then ready for an empty public GitHub repository
     named $name; a push starts only from the maintainer's own request
     (.moru/rules/README.md#maintainer-decisions).
MSG
