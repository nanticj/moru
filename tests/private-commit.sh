#!/usr/bin/env bash
# Regression tests of the commit hooks and of check-commit-msg.sh.
# Private-looking values are assembled at run time, so this file itself passes
# the private-data check.
# shellcheck source=shared/private.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/private.sh"

# --- Commit hooks ----------------------------------------------------------
r="$tmp/commit"
repo "$r"
commit_file "$r" base.txt base 'chore: base'
printf '%s\n' "$mail" >"$r/a.txt"
git -C "$r" add a.txt
expect "pre-commit refuses an added e-mail" nonzero git -C "$r" commit -qm 'feat: a'
has "  … names the finding" "a.txt:1"
git -C "$r" reset -q
printf 'x %s\n' zorblax | iconv -t UTF-16LE >"$r/u.txt"
git -C "$r" add u.txt
expect "pre-commit reads ASCII in UTF-16 without a byte-order mark" nonzero git -C "$r" commit -qm 'feat: u'
has "  … names the finding" "u.txt:1"
git -C "$r" reset -q
rm -f "$r/a.txt" "$r/u.txt"
# An added line that starts with `++ ` is a line, not a file header.
printf '++ zorblax\n' >"$r/p.txt"
git -C "$r" add p.txt
expect "pre-commit scans an added line starting with '++ '" nonzero git -C "$r" commit -qm 'feat: p'
git -C "$r" reset -q
rm -f "$r/p.txt"
# The commit-msg hook runs both message checks.
expect "commit-msg hook refuses a bad subject" nonzero git -C "$r" commit -q --allow-empty -m 'bad subject'
has "  … names it" "is not '<type>: <summary>'"
expect "commit-msg hook refuses a secret in a bad subject" nonzero git -C "$r" commit -q --allow-empty -m "add $mail"
[[ "$out" == *"is not '<type>: <summary>'"* && "$out" != *"$mail"* ]] || fail "  … without printing it" "$out"
expect "commit-msg hook scans the message" nonzero git -C "$r" commit -q --allow-empty -m 'feat: x' -m "see $mail"
has "  … names it" "commit message"
# pre-merge-commit scans what a merge brings in.
git_ -C "$r" switch -q -c side
commit_file "$r" side.txt zorblax 'feat: side'
git_ -C "$r" switch -q develop
expect "pre-merge-commit refuses a merge that adds a term" nonzero git -C "$r" merge -q --no-ff --no-edit side
git_ -C "$r" merge --abort 2>/dev/null || true
git_ -C "$r" reset -q --hard
git_ -C "$r" branch -D -q side
{
  printf '\xfe\xff'
  printf 'clean\n' | iconv -t UTF-16BE
} >"$r/k.txt"
git -C "$r" add k.txt
expect "pre-commit refuses UTF-16 with a byte-order mark" nonzero git -C "$r" commit -qm 'feat: k'
has "  … says so" "k.txt starts with a UTF-16 byte-order mark"
git -C "$r" reset -q
rm -f "$r/k.txt"
# Binary files are scanned as text in the hooks, for every pattern but the
# e-mail one.
{
  printf '\x89PNG\r\n\x1a\n\0\0\0\rIHDR'
  printf 'x%scorp.io /%s/alice/\n' "$at" "$h"
} >"$r/logo.png"
git -C "$r" add logo.png
expect "pre-commit scans binary files as text" nonzero git -C "$r" commit -qm 'feat: logo'
has "  … for a home path" "logo.png:3 matches"
[[ "$out" != *"contains an e-mail"* ]] || fail "  … but not for an e-mail address" "$out"
git -C "$r" reset -q
rm -f "$r/logo.png"
# Compressed data (gzip: NUL bytes in its header) around an e-mail-shaped
# run, as such data holds one by chance; the same address in text is refused.
{
  seq 1 3000 | gzip -n
  printf '%s\n' "$mail"
  seq 1 3000 | gzip -n
} >"$r/data.gz"
git -C "$r" add data.gz
expect "pre-commit: an e-mail shape in binary data commits" 0 git -C "$r" commit -qm 'feat: data'
cp "$r/data.gz" "$r/data2.gz"
git_ -C "$r" add data2.gz
git_ -C "$r" commit -qm 'feat: data2'
expect "  … and passes the push check" 0 bash -c "cd '$r' && '$scripts/check-private.sh' --commits HEAD"
printf 'x\n%s\n' "$mail" >>"$r/data.gz"
git -C "$r" add data.gz
expect "  … and a change to it beyond its first 8000 bytes" 0 git -C "$r" commit -qm 'feat: more'
printf '%s\n' "$mail" >"$r/mail.txt"
git -C "$r" add mail.txt
expect "pre-commit: the same address in a text file is refused" nonzero git -C "$r" commit -qm 'feat: mail'
has "  … names it" "mail.txt:1 contains an e-mail"
git -C "$r" reset -q
rm -f "$r/mail.txt"
git -C "$r" rm -q data.gz data2.gz
git_ -C "$r" commit -qm 'chore: drop data'
# A large binary file is streamed, not written out whole: one 30 MB line.
head -c 30000000 /dev/zero | tr '\0' '\001' >"$r/big.bin"
git -C "$r" add big.bin
expect "pre-commit passes a large binary file within 30 s" 0 timeout 30 git -C "$r" commit -qm 'feat: big'
git -C "$r" rm -q big.bin
git_ -C "$r" commit -qm 'chore: drop big'
printf 'ok\n' >"$r/zorblax.txt"
git -C "$r" add zorblax.txt
expect "pre-commit reads staged paths" nonzero git -C "$r" commit -qm 'feat: path'
git -C "$r" reset -q
rm -f "$r/zorblax.txt"
printf '*.txt -diff\n' >"$r/.gitattributes"
printf '%s\n' "$mail" >"$r/a.txt"
git -C "$r" add .gitattributes a.txt
expect "pre-commit: a -diff attribute hides nothing" nonzero git -C "$r" commit -qm 'feat: a'
has "  … names the line" "a.txt:1"
git -C "$r" reset -q
rm -f "$r/.gitattributes"
# An attribute file outside the tree; a commit that gets through is undone.
base="$(git -C "$r" rev-parse HEAD)"
git -C "$r" add a.txt
printf '*.txt binary\n' >"$r/.git/info/attributes"
expect "pre-commit: .git/info/attributes hides nothing" nonzero git -C "$r" commit -qm 'feat: a'
has "  … names the line" "a.txt:1"
git -C "$r" reset -q --soft "$base"
git -C "$r" reset -q
rm -f "$r/.git/info/attributes" "$r/a.txt"
printf 'feat: ok\n\nsee %s\n' "$mail" >"$msg"
expect "check-private refuses an argument after --staged" 2 bash -c "cd '$r' && '$scripts/check-private.sh' --staged extra"
[[ "$out" == *"no further argument after [--staged]; got: --staged extra"* ]] || fail "  … says so" "$out"
expect "check-private refuses an empty mode with an argument" 2 bash -c "cd '$r' && '$scripts/check-private.sh' '' extra"
expect "commit-msg: scans the message" 1 bash -c "cd '$r' && '$scripts/check-private.sh' --message '$msg'"
printf 'feat: ok\n# untracked: zorblax.txt\n; ------------------------ >8 ------------------------\ndiff --git a/x b/x\n+%s\n' "$mail" >"$msg"
expect "commit-msg: comment lines and the diff below scissors are skipped" 0 bash -c "cd '$r' && '$scripts/check-private.sh' --message '$msg'"
printf 'feat: ok\n' >"$msg"
expect "commit-msg: scans the author identity" 1 bash -c "cd '$r' && GIT_AUTHOR_EMAIL='$mail' '$scripts/check-private.sh' --message '$msg'"
has "  … names it" "commit identity"
expect "commit-msg: scans the committer identity" 1 bash -c "cd '$r' && GIT_COMMITTER_NAME=zorblax '$scripts/check-private.sh' --message '$msg'"

outcome() { if [[ "$1" == 0 ]]; then echo passes; else echo "is refused"; fi; }
sub() { # <name> <rc> <subject>: the case is "subject: <name> passes" or "… is refused"
  printf '%s\n' "$3" >"$msg"
  expect "subject: $1 $(outcome "$2")" "$2" "$scripts/check-commit-msg.sh" "$msg"
}
sub "typed" 0 "feat: add a thing"
sub "git's merge" 0 "Merge branch 'feature/x' into develop"
sub "git's revert" 0 'Revert "feat: add a thing"'
sub "git's reapply of a revert" 0 'Reapply "feat: add a thing"'
sub "commit --fixup" 0 'fixup! feat: add a thing'
sub "commit --squash" 0 'squash! feat: add a thing'
sub "commit --fixup=amend" 0 'amend! feat: add a thing'
sub "git's merge with Hangul" 1 "Merge branch 'feature/한' into develop"
has "  … says it is not English" "message is not English (Hangul found)"
sub "hand-written Merge" 1 "Merge anything at all goes here"
sub "a hosting site's merge" 1 "Merge pull request #1 from someone/branch"
sub "too long" 1 "feat: $(printf 'x%.0s' {1..80})"
sub "72 characters" 0 "feat: $(printf 'x%.0s' {1..66})"
sub "a subject of 73 characters" 1 "feat: $(printf 'x%.0s' {1..67})"
sub "72 non-ASCII characters" 0 "feat: $(printf 'é%.0s' {1..66})"
sub "a Hangul subject" 1 "feat: 한국어 subject"
has "  … says it is not English" "message is not English (Hangul found)"
if [[ "$out" != *한국어* ]]; then pass "  … without the text"; else fail "  … without the text" "$out"; fi
sub "a Hangul compatibility jamo" 1 "feat: ㄱ"
sub "Hangul in a body the commit hook leaves to the push" 1 $'feat: x\n\nCo-Authored-By: 홍길동'
# git commit -v: the diff below the scissors line is not the message, and
# Korean is allowed in files (.moru/rules/language.md).
printf '# Please enter the commit message.\n# ------------------------ >8 ------------------------\n# Do not modify or remove the line above.\ndiff --git a/t.md b/t.md\n+| 영업일 | business day |\n' >"$msg"
sed -i '1i feat: add a term' "$msg"
expect "subject: Hangul in the diff of git commit -v" 0 "$scripts/check-commit-msg.sh" "$msg"
r="$tmp/verbose"
repo "$r"
commit_file "$r" a.txt ok 'chore: base'
printf '| 영업일 | business day |\n' >"$r/t.md"
git -C "$r" add t.md
expect "git commit -v with Hangul in the diff" 0 env GIT_EDITOR="sed -i '1s/^/feat: add a term/'" git -C "$r" commit -q -v
expect "  … and a Hangul subject is still refused" 1 env GIT_EDITOR="sed -i '1s/^/feat: 용어/'" git -C "$r" commit -q -v --allow-empty
sub "an unknown type" 1 "wip: x"
sub "two spaces after the colon" 1 "feat:  x"
sub "an exempt phrase inside the subject" 1 'wip x Revert "y"'
sub "a subject over two lines" 1 "feat: x
$(printf 'y%.0s' {1..70})"
sub "empty" 1 ""
sub "the commit hook leaves the body to the push" 0 $'feat: x\n\n'"$(printf 'b%s\n' 1 2 3 4 5 6 7)"
sub "a whitespace-only line ends the subject" 0 $'feat: x\n  \nwhy'
# The body is checked on the recorded message, at push time.
b="$tmp/body"
repo "$b"
body() { # <name> <rc> <message> [cleanup]
  printf '%s' "$3" >"$msg"
  git_ -C "$b" commit -q --allow-empty --cleanup="${4:-strip}" -F "$msg"
  expect "body: $1 $(outcome "$2")" "$2" bash -c "cd '$b' && '$scripts/check-commit-msg.sh' --commits HEAD~..HEAD"
}
git_ -C "$b" commit -q --allow-empty -m "chore: base"
five=$'l1\nl2\nl3\n\nl4\nl5'
body "trailers only" 0 $'feat: x\n\nCo-Authored-By: A\nCo-Authored-By: B'
body "a Signed-off-by trailer is body" 1 $'feat: x\n\nSigned-off-by: A'
body "a BREAKING CHANGE footer is body" 1 $'feat!: x\n\nBREAKING CHANGE: y\nCo-Authored-By: A'
has "  … says how a breaking change is marked" "'<type>!:'"
body "a body of one line" 1 $'feat: x\n\nwhy\n\nCo-Authored-By: A'
has "  … says where the reason goes" "has a body (1 lines)"
body "trailers among the body count" 1 $'feat: x\n\nl1\nSee: also'
body "a trailer-like line with a space is body" 1 $'feat: x\n\nSee also: y'
body "a reason shaped like a trailer is body" 1 $'feat: x\n\nWhy: the old one leaked\nCo-Authored-By: A'
has "  … counted" "has a body (1 lines)"
body "a folded trailer is a trailer" 0 $'feat: x\n\nCo-Authored-By: A long\n  name <a>'
body "a trailer whose value starts on the next line is a trailer" 0 $'feat: x\n\nCo-Authored-By:\n  A'
body "an indented line after body is body" 1 $'feat: x\n\nwhy\n  more'
has "  … both lines counted" "has a body (2 lines)"
body "Hangul in a trailer" 1 $'feat: x\n\nCo-Authored-By: 홍길동'
has "  … says it is not English" "message is not English"
git_ -C "$b" tag -a vh1 -m "릴리스" HEAD
expect "tag: a Hangul message" 1 bash -c "cd '$b' && '$scripts/check-commit-msg.sh' --tag vh1"
git_ -C "$b" tag -a vh2 -m "outer" vh1
expect "tag: a Hangul message in the tag it points at" 1 bash -c "cd '$b' && '$scripts/check-commit-msg.sh' --tag vh2"
git_ -C "$b" tag -a ve1 -m "moru v0.1.0 — café" HEAD
expect "tag: an English message" 0 bash -c "cd '$b' && '$scripts/check-commit-msg.sh' --tag ve1"
expect "tag: not an annotated tag" 2 bash -c "cd '$b' && '$scripts/check-commit-msg.sh' --tag HEAD"
# git failing after the tag's type is read (its `cat-file tag`) stops
# both readers of the chain, rather than checking part of it.
expect "tag: a failed read of the tag's object stops check-commit-msg" 2 env PATH="$failgit:$PATH" FAIL_GIT=tag bash -c "cd '$b' && '$scripts/check-commit-msg.sh' --tag ve1"
has "  … says so" "check-commit-msg: reading tag 've1' failed; nothing was checked"
expect "tag: a failed read of the tag's object stops check-private" 2 env PATH="$failgit:$PATH" FAIL_GIT=tag bash -c "cd '$b' && '$scripts/check-private.sh' --tag ve1"
has "  … says so" "check-private: reading tag 've1' failed; nothing was checked"
# … also when git fails after writing part of that object (once here, so a
# second read of the tag would pass).
partgit="$tmp/partgit"
mkdir -p "$partgit"
{
  echo '#!/usr/bin/env bash'
  printf 'git=%q once=%q\n' "$(command -v git)" "$tmp/partgit.once"
  cat <<'EOF'
"$git" "$@" || exit
[[ " $* " != *" cat-file tag "* || ! -e "$once" ]] || { rm "$once"; exit 128; }
EOF
} >"$partgit/git"
chmod +x "$partgit/git"
: >"$tmp/partgit.once"
expect "tag: a read of the tag's object that fails partway stops the check" 2 env PATH="$partgit:$PATH" bash -c "cd '$b' && '$scripts/check-commit-msg.sh' --tag ve1"
has "  … says so" "check-commit-msg: reading tag 've1' failed; nothing was checked"
# … and so does git failing to read the type of the object the tag points
# at, which would otherwise end the chain as if it held no more tags.
pointed="$(git_ -C "$b" rev-parse 've1^{}')"
expect "tag: a failed read of the pointed-at object's type stops check-commit-msg" 2 env PATH="$failgit:$PATH" FAIL_GIT="$pointed" bash -c "cd '$b' && '$scripts/check-commit-msg.sh' --tag ve1"
has "  … says so" "check-commit-msg: reading tag 've1' failed; nothing was checked"
expect "tag: a failed read of the pointed-at object's type stops check-private" 2 env PATH="$failgit:$PATH" FAIL_GIT="$pointed" bash -c "cd '$b' && '$scripts/check-private.sh' --tag ve1"
has "  … says so" "check-private: reading tag 've1' failed; nothing was checked"
git_ -C "$b" push -q origin develop 2>/dev/null || true
# A release tag, which the ref rule lets through, so the message is what refuses.
git_ -C "$b" tag -a v9.0.0 -m "릴리스" HEAD
expect "pre-push refuses a Hangul tag message" 1 git -C "$b" push -q origin v9.0.0
has "  … names it" "message is not English (Hangul found)"
# Messages are UTF-8 (.moru/rules/language.md): Hangul in EUC-KR (김: B1 E8)
# would pass a check that reads UTF-8. check-private refuses such a message;
# check-commit-msg, which cannot read it per character, leaves it to that.
euckr=$'feat: \xb1\xe8'
sub "not in UTF-8, left to check-private," 0 "$euckr"
expect "commit-msg: check-private refuses a message not in UTF-8" 1 bash -c "cd '$b' && '$scripts/check-private.sh' --message '$msg'"
has "  … says so" "commit message is not valid UTF-8"
# git commit re-encodes such a message as Latin-1, so the commit is written
# by hand, as another tool could.
printf 'tree %s\nparent %s\nauthor A <a@example.com> 0 +0000\ncommitter A <a@example.com> 0 +0000\n\n%s\n' \
  "$(git -C "$b" rev-parse 'HEAD^{tree}')" "$(git -C "$b" rev-parse HEAD)" "$euckr" >"$tmp/raw-commit"
git_ -C "$b" reset -q --hard "$(git -C "$b" hash-object -t commit -w "$tmp/raw-commit")"
expect "--commits: a recorded message not in UTF-8" 1 bash -c "cd '$b' && '$scripts/check-private.sh' --commits HEAD --not HEAD~"
has "  … names the commit" "commit $(git -C "$b" rev-parse --short=12 HEAD) (message/identity) is not valid UTF-8"
expect "  … which check-commit-msg leaves to it" 0 bash -c "cd '$b' && '$scripts/check-commit-msg.sh' --commits HEAD~..HEAD"
# An identity in Latin-1 would hide a term from a check that reads UTF-8.
cp "$HOME/.config/moru/private-terms.txt" "$tmp/terms"
echo 'José' >>"$HOME/.config/moru/private-terms.txt"
printf 'tree %s\nparent %s\nauthor Jos\xe9 <a@example.com> 0 +0000\ncommitter A <a@example.com> 0 +0000\n\nfeat: x\n' \
  "$(git -C "$b" rev-parse 'HEAD^{tree}')" "$(git -C "$b" rev-parse HEAD)" >"$tmp/raw-commit"
git_ -C "$b" reset -q --hard "$(git -C "$b" hash-object -t commit -w "$tmp/raw-commit")"
expect "--commits: a term in an identity not in UTF-8" 1 bash -c "cd '$b' && '$scripts/check-private.sh' --commits HEAD --not HEAD~"
has "  … says so" "commit $(git -C "$b" rev-parse --short=12 HEAD) (message/identity) is not valid UTF-8"
expect "--unpushed: a term in an identity not in UTF-8" 1 bash -c "cd '$b' && '$scripts/check-private.sh' --unpushed"
has "  … says so" "commit $(git -C "$b" rev-parse --short=12 HEAD) (message/identity) is not valid UTF-8"
printf 'feat: x\n' >"$msg"
expect "commit-msg: check-private refuses an identity not in UTF-8" 1 \
  env GIT_AUTHOR_NAME=$'Jos\xe9' bash -c "cd '$b' && '$scripts/check-private.sh' --message '$msg'"
has "  … says so" "commit identity is not valid UTF-8"
cp "$tmp/terms" "$HOME/.config/moru/private-terms.txt"
git_ -C "$b" tag -a vu1 -m "$euckr" HEAD
expect "tag: a message not in UTF-8" 1 bash -c "cd '$b' && '$scripts/check-private.sh' --tag vu1"
has "  … says so" "(message/tagger) is not valid UTF-8"
expect "  … which check-commit-msg leaves to it" 0 bash -c "cd '$b' && '$scripts/check-commit-msg.sh' --tag vu1"
git_ -C "$b" reset -q --hard HEAD~2
body "two paragraphs of trailers" 0 $'feat!: x\n\nCo-Authored-By: A\n\nCo-authored-by: B'
body "spacing around a trailer's colon" 0 $'feat!: x\n\nCo-Authored-By:A\nco-authored-by:  B\nCo-authored-by :\tC'
body "a whitespace-only line is blank" 1 $'feat: x\n \r\n'"$five"$'\nl6' verbatim
[[ "$out" == *"has a body (6 lines)"* ]] || fail "  … the body is counted, not joined to the subject" "$out"
body "trailing spaces are not subject" 0 $'feat: '"$(printf 'x%.0s' {1..64})"$'   \t' verbatim
# git blanks only spaces, tabs and CRs: a \v or U+3000 line joins the subject.
for ws in vertical-tab:$'\v' U+3000:$'\u3000'; do
  body "a ${ws%%:*} line is not blank" 1 \
    $'feat: '"$(printf 'x%.0s' {1..60})"$'\n'"${ws#*:}"$'\n'"$(printf 'y%.0s' {1..20})" verbatim
  [[ "$out" == *"subject is"* ]] || fail "  … it joins the subject" "$out"
done

# The repository's own `just pre-commit-local`, when its justfile has one: it
# reads what is staged, after check-private.sh.
r="$tmp/local"
repo "$r"
commit_file "$r" justfile $'[private]\npre-commit-local:\n    @! git diff --cached | grep -q "^+own-value"' 'chore: base'
git_ -C "$r" switch -q -c side
commit_file "$r" side.txt own-value 'feat: side'
git_ -C "$r" switch -q develop
echo own-value >"$r/a.txt"
git -C "$r" add a.txt
expect "pre-commit runs a failing pre-commit-local" nonzero git -C "$r" commit -qm 'feat: a'
has "  … says so" "pre-commit: the repository's 'just pre-commit-local' failed"
echo other >"$r/a.txt"
git -C "$r" add a.txt
expect "pre-commit runs a passing pre-commit-local" 0 git -C "$r" commit -qm 'feat: a'
echo 'x := (' >>"$r/justfile"
git -C "$r" add justfile
expect "pre-commit refuses a justfile that does not parse and shows pre-commit-local" nonzero git -C "$r" commit -qm 'feat: b'
git_ -C "$r" checkout -q HEAD -- justfile
expect "pre-merge-commit runs pre-commit-local" nonzero git -C "$r" merge -q --no-ff --no-edit side
has "  … says so" "pre-merge-commit: the repository's 'just pre-commit-local' failed"
git_ -C "$r" merge --abort
# A commit may hold a justfile whose import a later sync brings.
echo "import 'later.just'" >"$r/justfile"
git -C "$r" add justfile
expect "pre-commit warns of a justfile whose import is missing" 0 git -C "$r" commit -qm 'feat: b'
has "  … says so" "warning: the repository's justfile does not parse"

finish
