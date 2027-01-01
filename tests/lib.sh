# shellcheck shell=bash disable=SC2034 # moru, tmp and out are used by the test files
# Shared helpers for tests/*.sh (sourced, not run).
# Each test file runs in its own temporary directory with its own HOME, so
# the machine's moru config and guard queue lock are never read or written,
# and git uses no global or system configuration.
set -euo pipefail
# git's location variables (set for hooks, among others) would point every
# `git init` and `git -C` here at another repository.
# shellcheck disable=SC2046
unset $(git rev-parse --local-env-vars)
export LC_ALL=C.UTF-8
# A push approval left in the shell would let pre-push pass the refusals
# the tests expect.
unset MORU_PUSH_DELETE MORU_PUSH_FORCE MORU_PUSH_SECRETS

# The tools the tests run, which moru's `just setup` installs: a test that
# skipped a case without one would pass having checked less.
for cmd in just uv cargo rustfmt cargo-deny cargo-nextest; do
  command -v "$cmd" >/dev/null || {
    echo "FAIL $cmd is not installed; run 'just setup' (.moru/rules/dependencies.md#development-tools)"
    exit 1
  }
done

moru="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
# An interrupted run can leave it behind, rarely: timeout signals the file
# and then its process group, and the second signal can end bash or the rm.
# Nothing reads it again; delete it by hand.
trap 'rm -rf "$tmp"' EXIT
# The toolchains, uv's cache and its Pythons stay where they are when HOME
# moves.
export RUSTUP_HOME="${RUSTUP_HOME:-$HOME/.rustup}" CARGO_HOME="${CARGO_HOME:-$HOME/.cargo}"
UV_CACHE_DIR="${UV_CACHE_DIR:-$(uv cache dir)}"
UV_PYTHON_INSTALL_DIR="${UV_PYTHON_INSTALL_DIR:-$(uv python dir)}"
export UV_CACHE_DIR UV_PYTHON_INSTALL_DIR
export HOME="$tmp/home"
# git and the tools read these before HOME: an exported one names the
# caller's directories.
unset XDG_CONFIG_HOME XDG_CACHE_HOME XDG_DATA_HOME XDG_STATE_HOME
mkdir -p "$HOME/.config/moru"
: >"$HOME/.config/moru/private-terms.txt"
# The disk floors are the tests' own, small ones, not the default or the
# user's, which a small TMPDIR may not have free: for a guard a test starts
# on its own, and, where its disk is another one than the tier's, for one
# nested in the tier's guard, which passes the user's on (guard-nested.sh).
echo 'min_free_disk = 1M' >"$HOME/.config/moru/resources.conf"
export MORU_GUARD_DISK_START=1
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.com

failures=0

# pass <name>
pass() { echo "ok   $1"; }

# skip <name> <reason>: a case not run on this machine, and why; it
# neither passes nor fails.
skip() { echo "skip $1: $2"; }

# fail <name> [detail]
fail() {
  echo "FAIL $1${2:+: $2}"
  failures=$((failures + 1))
}

# expect <name> <expected-rc|nonzero> <command...>: runs the command; its
# combined output is left in $out for further checks. A command not found
# or not executable (126, 127) passes only when that status is named, and
# a Python traceback never does: an expected failure must not pass for
# another reason.
expect() {
  local name="$1" want="$2" rc=0
  shift 2
  out="$("$@" 2>&1)" || rc=$?
  if [[ "$out" == *"Traceback (most recent call last)"* ]]; then
    fail "$name" "a Python traceback (rc $rc, expected $want); output: $out"
  elif [[ "$rc" == "$want" || ("$want" == nonzero && "$rc" != 0 && "$rc" != 126 && "$rc" != 127) ]]; then
    pass "$name"
  else
    fail "$name" "rc $rc, expected $want; output: $out"
  fi
}

# has <name> <text>: the output of the last `expect` contains the text.
has() { if [[ "$out" == *"$2"* ]]; then pass "$1"; else fail "$1" "$out"; fi; }

# $failgit/git: git, except that it fails when one of its arguments equals
# $FAIL_GIT (`PATH="$failgit:$PATH" FAIL_GIT=ls-files …`), so a test can
# check that a failed listing is reported, not read as an empty one.
failgit="$tmp/failgit"
mkdir -p "$failgit"
{
  cat <<'EOF'
#!/usr/bin/env bash
for a in "$@"; do
  [[ "$a" == "$FAIL_GIT" ]] && { echo "fatal: test failure" >&2; exit 128; }
done
EOF
  echo "exec $(printf %q "$(command -v git)") \"\$@\""
} >"$failgit/git"
chmod +x "$failgit/git"

# finish: the exit status of the test file.
finish() {
  ((failures == 0)) || {
    echo "$failures failed"
    exit 1
  }
}

# git without any repository's hooks: a test repository sets them up
# itself where it means to.
git_() { git -c core.hooksPath=/dev/null "$@"; }

# copy_moru <dest>: the working tree (tracked and new files, not ignored
# ones) as its own committed repository, released as v0.0.1, so the real
# one is never written.
copy_moru() {
  mkdir -p "$1"
  git -C "$moru" ls-files -z --cached --others --exclude-standard \
    | while IFS= read -r -d '' f; do [[ -e "$moru/$f" || -L "$moru/$f" ]] && printf '%s\0' "$f"; done \
    | tar -C "$moru" --null -T - -cf - | tar -C "$1" -xf -
  git_ -C "$1" init -q -b develop
  git_ -C "$1" add -A
  git_ -C "$1" commit -q -m "chore: test copy"
  git_ -C "$1" tag -a v0.0.1 -m "test release"
}

# conf <line>...: the moru.conf of the repository at $p holds these lines.
# shellcheck disable=SC2154 # p is set by the test file that calls it
conf() { printf '%s\n' "$@" >"$p/moru.conf"; }

# path_without <command>...: PATH without those commands. A directory that
# holds one is replaced, in its place, by a copy linking its other commands;
# the others stay as they are, so a command that finds another by PATH (a
# wrapper Claude Code puts first, which runs the real one) still finds it.
path_without() {
  local without=" $* " names="$*" d c n i=0 mirror out=""
  local -a dirs
  IFS=: read -ra dirs <<<"$PATH"
  for d in "${dirs[@]}"; do
    mirror=""
    for c in "$d"/*; do
      n="${c##*/}"
      [[ "$without" == *" $n "* && -x "$c" ]] && {
        mirror="$tmp/without-${names// /-}-$i"
        break
      }
    done
    if [[ -n "$mirror" ]]; then
      mkdir -p "$mirror"
      for c in "$d"/*; do
        n="${c##*/}"
        [[ "$without" != *" $n "* && -x "$c" ]] && ln -sfn "$c" "$mirror/$n"
      done
      d="$mirror" i=$((i + 1))
    fi
    out+="${out:+:}$d"
  done
  echo "$out"
}
