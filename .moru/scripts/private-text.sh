# shellcheck shell=bash disable=SC2154 # root, work, lines, where and blobs are set by check-private.sh
# The text check-private.sh scans, collected (sourced by it, not run): each
# function appends lines to its parallel work files, where line N of `lines`
# was found at the place line N of `where` names, in the blob line N of
# `blobs` names (empty for text that is no added line, `identity` for an
# identity). It uses check-private.sh's root, work, lines, where, blobs and
# write_failed.

# add_text <where> <text> [identity]: every line of the text; `identity`
# marks a line that is an identity's address, in the blob column (no blob is
# named `identity`): identity_allowed judges it (check-private.sh), not the
# e-mail pattern.
add_text() {
  [[ -z "$2" ]] && return 0
  printf '%s\n' "$2" >>"$lines" || write_failed
  printf '%s\n' "$2" | w="$1" awk -v blobs="$blobs" -v mark="${3:-}" '
    { print ENVIRON["w"]; print mark >> blobs }' >>"$where" || write_failed
}

# add_identities <label> <file>: identity lines (`Name <address> time zone`,
# with or without an `author ` or other header word): the address, between
# the last `<` and the `>` after it, as an identity, and the rest as text, so
# an address in the name is scanned as any other. A line without one gives
# an empty address, which identity_allowed refuses.
add_identities() {
  local id rest addr
  while IFS= read -r id; do
    rest="${id%<*}" addr=""
    if [[ "$id" == *"<"*">"* ]]; then
      addr="${id##*<}" && addr="${addr%%>*}"
      rest+="<>${id##*>}"
    fi
    add_text "$1" "$rest"
    printf '%s\t%s\n' "$1" "$addr" >>"$work/identities" || write_failed
    add_text "$1" "$addr" identity
  done <"$2"
}

# add_object <label> <file>: a raw commit or tag object. Its identity lines
# are the header's (up to the first empty line) `author`, `committer` and
# `tagger` lines, and the ` tagger` line in the header of a tag a merge
# embeds (`mergetag`, whose own header ends at a line of one space): a line
# of a message never is one.
add_object() {
  awk -v id="$work/object-id" -v rest="$work/object-rest" '
    BEGIN { head = 1; printf "" > id; printf "" > rest }
    head && $0 == "" { head = 0 }
    head && /^[^ ]/ { tag = /^mergetag / }
    head && tag && $0 == " " { tag = 0 }
    head && (/^(author|committer|tagger) / || (tag && /^ tagger /)) { print > id; next }
    { print > rest }' "$2" || write_failed
  add_identities "$1" "$work/object-id"
  add_text "$1" "$(<"$work/object-rest")"
}

# add_paths <label>: NUL-separated paths on stdin, named by their position in
# the list (the path itself is not printed here: it may hold the finding;
# a finding inside that file still names it).
add_paths() {
  tr '\0' '\n' | awk -v w="$1" -v lines="$lines" -v where="$where" -v blobs="$blobs" '
    { print >> lines; print w " path " NR >> where; print "" >> blobs }' || write_failed
}

# add_diff <label> <git args...>: the added lines of the patch git prints,
# streamed (never held in the shell's memory), each named by file and
# line, and by the blob it was added to (`index <old>..<new>`). Lines are
# taken only inside hunks, so an added line that begins with `++ ` is not
# taken for a `+++` header. NUL bytes are dropped; a first line that starts
# with a UTF-16 byte-order mark is refused.
add_diff() {
  local label="$1" s
  shift
  git -C "$root" "$@" | tr -d '\000' | awk -v label="$label" -v lines="$lines" \
    -v where="$where" -v blobs="$blobs" -v bom="$work/bom" -v le=$'\xff\xfe' -v be=$'\xfe\xff' '
    /^diff / { hunk = 0; file = ""; blob = ""; next }
    !hunk && /^index / { blob = $2; sub(/^.*\.\./, "", blob); next }
    !hunk && /^\+\+\+ / { file = substr($0, 5); sub(/^b\//, "", file); next }
    /^@@/ { hunk = 1; n = $3; sub(/^\+/, "", n); sub(/,.*/, "", n); next }
    hunk && /^\+/ {
      if (n == 1 && (index($0, "+" le) == 1 || index($0, "+" be) == 1)) print label " " file >> bom
      print substr($0, 2) >> lines; print label " " file ":" n++ >> where; print blob >> blobs
    }'
  s=("${PIPESTATUS[@]}")
  ((s[0] == 0)) || {
    echo "check-private: 'git $*' failed; nothing was checked" >&2
    exit 2
  }
  ((s[2] == 0)) || exit 2
}
