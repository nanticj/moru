#!/usr/bin/env bash
# Shared by check-commit-msg.sh and check-private.sh (sourced): the message
# a commit-msg hook is given, as git will record it, the tags a pushed tag
# brings, and the text that is not valid UTF-8 (.moru/rules/language.md),
# which neither script could match per character and which
# check-commit-msg.sh leaves to check-private.sh.

# commit_message <file>: the message up to the scissors line of
# `git commit -v` (any comment character), so the diff below it is not
# taken for the message, with comment lines dropped as git drops them from
# an edited message. The hook cannot tell how git will clean the message up:
# what `-m`, `-F` or `--cleanup` keeps in the commit (comment lines, text
# below a scissors line) is checked again at push.
commit_message() {
  local cut
  cut="$(awk -v cut='------------------------ >8 ------------------------' '
    { t = $0; sub(/^[^[:space:]]+ /, "", t) } t != $0 && t == cut { exit } { print }' "$1")" || return 2
  git stripspace --strip-comments <<<"$cut"
}

# tag_chain <object> [dir]: the annotated tag, then each tag it points at
# in turn (pushing a tag that points at a tag pushes both), one per line,
# the first as given and the others by ID, in the repository at dir
# (default: the current one); returns 1, saying so under the script's name,
# when the object is not an annotated tag or git fails.
tag_chain() {
  local obj="$1" dir="${2:-.}" me type tag
  me="$(basename "$0" .sh)"
  if type="$(git -C "$dir" cat-file -t "$obj")" && [[ "$type" != tag ]]; then
    echo "$me: '$1' is not an annotated tag" >&2
    return 1
  fi
  while [[ "$type" == tag ]]; do
    echo "$obj"
    tag="$(git -C "$dir" cat-file tag "$obj")" \
      && obj="$(sed -n '1s/^object //p' <<<"$tag")" \
      && type="$(git -C "$dir" cat-file -t "$obj")" || type=""
  done
  [[ -n "$type" ]] || {
    echo "$me: reading tag '$1' failed; nothing was checked" >&2
    return 1
  }
}

# not_utf8: the NUL-separated records on stdin that are not valid UTF-8 (a
# byte `.` cannot match under a UTF-8 locale); grep's exit status: 0 when
# one is found, 1 when none is, 2 on an error.
not_utf8() { LC_ALL=C.UTF-8 grep -zaxv '.*'; }

# commit_log <git log args...>: each commit as `<id>\n<message>`, ended by
# a NUL, which no message holds.
commit_log() {
  git log -z --encoding=UTF-8 --no-show-signature --no-color --format='%H%n%B' "$@"
}
