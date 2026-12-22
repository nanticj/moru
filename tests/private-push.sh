#!/usr/bin/env bash
# Regression tests of the pre-push hook and of check-private.sh --unpushed.
# Private-looking values are assembled at run time, so this file itself passes
# the private-data check.
# shellcheck source=shared/private.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/private.sh"

# --- Push ------------------------------------------------------------------
r="$tmp/push"
repo "$r"
git_ -C "$r" -c log.showRoot=false commit -q --allow-empty -m 'chore: root'
printf '%s\n' "$mail" >"$r/root.txt"
git_ -C "$r" add root.txt
git_ -C "$r" commit -q --amend -m 'chore: root'
git_ -C "$r" config log.showRoot false
expect "pre-push scans a root commit (log.showRoot=false)" nonzero git -C "$r" push -q origin develop
has "  … names the finding" "contains an e-mail address"

r="$tmp/push3"
repo "$r"
commit_file "$r" old.txt "$(seq 1 20)" 'chore: base'
git_ -C "$r" push -q origin develop
git_ -C "$r" mv old.txt new.txt
printf '%s\n' "$mail" >>"$r/new.txt"
git_ -C "$r" commit -qam 'feat: rename'
expect "pre-push scans a renamed and changed file" nonzero git -C "$r" push -q origin develop
has "  … names the finding" "new.txt:21"

r="$tmp/push4"
repo "$r"
commit_file "$r" "naïve \"q\".txt" "$mail" 'feat: quoted name'
expect "pre-push scans a file git quotes" nonzero git -C "$r" push -q origin develop
has "  … names the finding" "contains an e-mail address"

r="$tmp/push5"
repo "$r"
commit_file "$r" a.txt ok 'chore: base'
git_ -C "$r" commit -q --allow-empty -m '# wip' -m 'feat: hidden'
expect "pre-push refuses a recorded '#' subject" nonzero git -C "$r" push -q origin develop
has "  … names the finding" "subject is not '<type>: <summary>'"

r="$tmp/push6"
repo "$r"
commit_file "$r" a.txt ok 'chore: base'
git_ -C "$r" tag -a v0.01.0 -m 'push6 v0.01.0'
expect "pre-push refuses a leading-zero tag" nonzero git -C "$r" push -q origin v0.01.0
has "  … names the finding" "refusing to push"
git_ -C "$r" tag v0.1.0
expect "pre-push refuses a lightweight tag" nonzero git -C "$r" push -q origin v0.1.0
git_ -C "$r" tag -d v0.1.0 >/dev/null
git_ -C "$r" tag -a v0.1.0 -m 'push6 v0.1.0'
expect "pre-push accepts an annotated release tag" 0 git -C "$r" push -q origin develop v0.1.0

# A SHA-256 repository's all-zero id (new ref, deletion) is 64 characters.
r="$tmp/push-sha256"
git init -q -b develop --object-format=sha256 "$r"
git init -q --bare --object-format=sha256 "$r.remote"
git -C "$r" remote add origin "$r.remote"
git -C "$r" config core.hooksPath "$scripts/hooks"
commit_file "$r" a.txt ok 'chore: base'
git_ -C "$r" tag -a v0.1.0 -m 'push-sha256 v0.1.0'
expect "pre-push (SHA-256) accepts new refs" 0 git -C "$r" push -q origin develop v0.1.0
git_ -C "$r" branch stray
git_ -C "$r" push -q origin stray
expect "  … refuses a deletion" nonzero git -C "$r" push -q origin :develop
has "  … names it" "refusing to delete"
expect "  … accepts a deletion MORU_PUSH_DELETE names" 0 \
  env MORU_PUSH_DELETE=refs/heads/stray git -C "$r" push -q origin :stray

# ssh-keygen (openssh-client, scripts/machine/packages.txt) is required,
# so the case is never skipped.
if ! command -v ssh-keygen >/dev/null; then
  fail "pre-push accepts signed commits under log.showSignature" "ssh-keygen is not installed; install openssh-client (just machine)"
else
  r="$tmp/signed"
  repo "$r"
  ssh-keygen -q -t ed25519 -N '' -C test -f "$tmp/key"
  echo "$mail $(cat "$tmp/key.pub")" >"$tmp/signers"
  git_ -C "$r" config gpg.format ssh
  git_ -C "$r" config user.signingkey "$tmp/key"
  git_ -C "$r" config gpg.ssh.allowedSignersFile "$tmp/signers"
  git_ -C "$r" config log.showSignature true
  commit_file "$r" a.txt ok 'chore: base'
  git_ -C "$r" commit -q -S --allow-empty -m 'feat: signed'
  expect "pre-push accepts signed commits under log.showSignature" 0 git -C "$r" push -q origin develop
fi

r="$tmp/push7"
repo "$r"
commit_file "$r" a.txt ok 'chore: base'
c="$(printf '\n\nwhatever I like\n' | git_ -C "$r" commit-tree 'HEAD^{tree}' -p HEAD)"
git_ -C "$r" update-ref refs/heads/develop "$c"
expect "pre-push refuses a subject after blank lines" nonzero git -C "$r" push -q origin develop
has "  … names the finding" "subject is not '<type>: <summary>'"

r="$tmp/push9"
repo "$r"
commit_file "$r" a.txt ok 'chore: base'
git_ -C "$r" push -q origin develop
git_ -C "$r" switch -qc side
git_ -C "$r" commit -q --allow-empty -m 'feat: side'
git_ -C "$r" tag -a side-tag -m "a
-----BEGIN PGP SIGNATURE-----
hidden zorblax
-----END PGP SIGNATURE-----
more notes"
git_ -C "$r" switch -q develop
git_ -C "$r" merge -q --no-ff -m "Merge tag 'side-tag' into develop" side-tag
expect "pre-push: a signature block inside a merged tag's message hides nothing" nonzero git -C "$r" push -q origin develop
has "  … names the term" "zorblax"

r="$tmp/push11"
repo "$r"
commit_file "$r" a.txt ok 'chore: base'
git_ -C "$r" push -q origin develop
git_ -C "$r" commit -q --allow-empty --allow-empty-message -m ''
expect "pre-push refuses an empty message" nonzero git -C "$r" push -q origin develop
has "  … names it" "subject is empty"

r="$tmp/push-scissors"
repo "$r"
commit_file "$r" a.txt ok 'chore: base'
git_ -C "$r" push -q origin develop
printf 'feat: ok\n# ------------------------ >8 ------------------------\n# x\ndiff --git a/x b/x\n+%s\n' "$mail" >"$msg"
expect "commit-msg passes a hand-written scissors block with a diff line" 0 git -C "$r" commit -q --allow-empty --cleanup=verbatim -F "$msg"
expect "  … and pre-push refuses it" nonzero git -C "$r" push -q origin develop
has "  … names the finding" "contains an e-mail address"

r="$tmp/push12"
repo "$r"
commit_file "$r" a.txt ok 'chore: base'
git_ -C "$r" push -q origin develop
commit_file "$r" z.txt zorblax 'feat: z'
expect "pre-push refuses when the target cannot be listed" 1 bash -c "cd '$r' && '$scripts/hooks/pre-push' origin '$tmp/missing' </dev/null"
has "  … says so" "cannot list the refs of the push URL of remote 'origin'"
if [[ "$out" != *missing* ]]; then pass "  … without its URL"; else fail "  … without its URL" "$out"; fi
expect "pre-push to a bare URL that cannot be listed" 1 bash -c "cd '$r' && '$scripts/hooks/pre-push' '$tmp/missing' '$tmp/missing' </dev/null"
if [[ "$out" != *missing* ]]; then pass "  … without the URL"; else fail "  … without the URL" "$out"; fi
# url.<base>.pushInsteadOf: git passes the typed URL as $1, the rewritten one as $2.
expect "pre-push to a rewritten URL that cannot be listed" 1 bash -c "cd '$r' && '$scripts/hooks/pre-push' '$tmp/typed' '$tmp/missing' </dev/null"
if [[ "$out" != *typed* && "$out" != *missing* ]]; then pass "  … without either URL"; else fail "  … without either URL" "$out"; fi
# Tracking refs of an old URL are not what the push target holds: a commit
# the old remote has (pushed without the hooks) is new to the target.
r2="$tmp/pushurl"
repo "$r2"
commit_file "$r2" z.txt zorblax 'feat: z'
git_ -C "$r2" push -q origin develop
git init -q --bare "$r2.new"
git_ -C "$r2" remote set-url origin "$r2.new"
expect "pre-push scans commits the new URL lacks (set-url)" nonzero git -C "$r2" push -q origin develop
has "  … the private term" "zorblax"
git_ -C "$r2" remote set-url origin "$r2.remote"
git_ -C "$r2" remote set-url --push origin "$r2.new"
expect "pre-push scans commits the push URL lacks (pushurl)" nonzero git -C "$r2" push -q origin develop
has "  … the private term" "zorblax"
git_ -C "$r" commit -q --allow-empty -m "feat: long" -m "$(printf 'b%s\n' 1 2 3 4 5 6)"
git_ -C "$r" commit -q --allow-empty -m "fix: short" -m "why"
expect "check-commit-msg --commits reads each recorded body" 1 bash -c "cd '$r' && '$scripts/check-commit-msg.sh' --commits HEAD~2..HEAD"
has "  … names the commit" "commit $(git -C "$r" rev-parse --short=12 HEAD~)"
git_ -C "$r" commit -q --allow-empty -m "fix: split" -m "$(printf 'b%s\n' 1 2 3 $'\036x' 4 5 6)"
expect "check-commit-msg --commits keeps a message whole" 1 bash -c "cd '$r' && '$scripts/check-commit-msg.sh' --commits HEAD~1..HEAD"
has "  … counts its whole body" "has a body (7 lines)"
# Messages are read in UTF-8 whatever the log output encoding.
r4="$tmp/euckr"
repo "$r4"
git_ -C "$r4" commit -q --allow-empty -m 'feat: x' -m 'Co-Authored-By: 김철수'
expect "pre-push refuses a Hangul trailer under logOutputEncoding EUC-KR" 1 \
  git -C "$r4" -c i18n.logOutputEncoding=EUC-KR push -q origin develop
has "  … says it is not English" "message is not English"
# A work file that cannot be written stops the check: a file-size limit
# makes the writes fail as a full disk would.
r3="$tmp/fullwork"
repo "$r3"
git_ -C "$r3" commit -q --allow-empty -m "feat: first" -m "contact $mail"
for i in $(seq 10); do git_ -C "$r3" commit -q --allow-empty -m "chore: c$i"; done
expect "check-private finds the oldest commit's address" 1 bash -c "cd '$r3' && '$scripts/check-private.sh' --commits HEAD"
expect "a failed work-file write stops the check" 2 bash -c "cd '$r3' && trap '' XFSZ && ulimit -f 2 && '$scripts/check-private.sh' --commits HEAD"
has "  … says so" "cannot write the scan's work files"
# A refs/replace/ substitute must not stand in for what the push sends.
git_ -C "$r" reset -q --hard origin/develop
commit_file "$r" y.txt zorblax 'feat: y'
bad="$(git -C "$r" rev-parse HEAD)"
git_ -C "$r" reset -q --hard HEAD~
commit_file "$r" y.txt clean 'feat: y'
git_ -C "$r" replace "$bad" HEAD
git_ -C "$r" reset -q --hard "$bad"
expect "pre-push scans the real commit, not its replacement" nonzero git -C "$r" push -q origin develop
has "  … finds the term" "zorblax"
expect "check-private --commits reads the real commit, not its replacement" 1 \
  bash -c "cd '$r' && '$scripts/check-private.sh' --commits HEAD --not origin/develop"
git_ -C "$r" replace -d "$bad"
# The same for a message: the replacement has a valid subject.
git_ -C "$r" reset -q --hard origin/develop
git_ -C "$r" commit -q --allow-empty -m 'bad subject'
bad="$(git -C "$r" rev-parse HEAD)"
git_ -C "$r" commit -q --amend --allow-empty -m 'feat: good subject'
git_ -C "$r" replace "$bad" HEAD
git_ -C "$r" reset -q --hard "$bad"
expect "check-commit-msg --commits reads the real commit, not its replacement" 1 \
  bash -c "cd '$r' && '$scripts/check-commit-msg.sh' --commits HEAD --not origin/develop"
git_ -C "$r" replace -d "$bad"
git_ -C "$r" reset -q --hard origin/develop
# A non-ASCII path is named as written, not as git quotes it.
commit_file "$r" 'é.txt' zorblax 'feat: e'
expect "check-private --commits finds a term in a non-ASCII path" 1 \
  bash -c "cd '$r' && '$scripts/check-private.sh' --commits HEAD --not origin/develop"
has "  … and names the path as written" "commit $(git -C "$r" rev-parse --short=12 HEAD) é.txt:1 matches"
git_ -C "$r" reset -q --hard origin/develop
expect "check-commit-msg --commits on a bad revision fails" 2 bash -c "cd '$r' && '$scripts/check-commit-msg.sh' --commits no-such-rev"
expect "check-private --tag on a commit fails" 2 bash -c "cd '$r' && '$scripts/check-private.sh' --tag HEAD"

r="$tmp/push13"
repo "$r"
commit_file "$r" a.txt ok 'chore: base'
git_ -C "$r" push -q origin develop
expect "pre-push refuses a deletion" nonzero git -C "$r" push -q origin :develop
has "  … names it" "refusing to delete"
expect "pre-push refuses a deletion when MORU_PUSH_DELETE names another ref" nonzero \
  env MORU_PUSH_DELETE=refs/heads/main git -C "$r" push -q origin :develop
git_ -C "$r" branch stray
git_ -C "$r" push -q origin stray
expect "pre-push accepts a deletion MORU_PUSH_DELETE names" 0 \
  env MORU_PUSH_DELETE=refs/heads/stray git -C "$r" push -q origin :stray
if git -C "$r.remote" rev-parse -q --verify refs/heads/stray >/dev/null; then fail "  … the branch is gone"; else pass "  … the branch is gone"; fi
# A rewrite of what the remote holds needs MORU_PUSH_FORCE for that ref.
commit_file "$r" b.txt ok 'chore: b'
git_ -C "$r" push -q origin develop
git_ -C "$r" reset -q --hard HEAD~
commit_file "$r" c.txt ok 'chore: c'
expect "pre-push refuses a force push" nonzero git -C "$r" push -q --force origin develop
has "  … names it" "refusing to rewrite 'refs/heads/develop'"
expect "pre-push accepts an approved force push" 0 \
  env MORU_PUSH_FORCE=refs/heads/develop git -C "$r" push -q --force origin develop
git_ -C "$r" tag -a v0.1.0 -m "r"
git_ -C "$r" push -q origin v0.1.0
git_ -C "$r" tag -fa v0.1.0 -m "moved" HEAD~
expect "pre-push refuses a moved release tag" nonzero git -C "$r" push -q --force origin v0.1.0
git clone -q -b develop "$r.remote" "$r.other"
commit_file "$r.other" e.txt ok 'chore: e'
git_ -C "$r.other" push -q origin develop
commit_file "$r" f.txt ok 'chore: f'
expect "pre-push refuses when the remote is ahead" nonzero git -C "$r" push -q origin develop
has "  … says to fetch first" "lacks; fetch it first"
git_ -C "$r" fetch -q origin
git_ -C "$r" reset -q --hard origin/develop
expect "pre-push accepts an ordinary fast-forward" 0 bash -c "cd '$r' && printf 'd\n' >d.txt && git -c core.hooksPath=/dev/null add d.txt && git -c core.hooksPath=/dev/null commit -qm 'chore: d' && git push -q origin develop"
git_ -C "$r" branch feature/x
expect "pre-push refuses a feature branch" nonzero git -C "$r" push -q origin feature/x
has "  … names it" "refusing to push 'refs/heads/feature/x'"
# Only exactly main, develop and v<x.y.z> tags.
git_ -C "$r" branch develop2
expect "pre-push refuses a branch named like develop" nonzero git -C "$r" push -q origin develop2
git_ -C "$r" tag -a v0.1.1-rc -m r
expect "pre-push refuses a pre-release tag" nonzero git -C "$r" push -q origin v0.1.1-rc
git_ -C "$r" tag -a v01.0.0 -m r
expect "pre-push refuses a leading zero in the first component" nonzero git -C "$r" push -q origin v01.0.0
# A force approval names one ref.
git_ -C "$r" branch -f main HEAD
git_ -C "$r" push -q origin main
git_ -C "$r" branch -f main HEAD~
expect "pre-push refuses a force push another ref was approved for" nonzero \
  env MORU_PUSH_FORCE=refs/heads/develop git -C "$r" push -q --force origin main
# A pushed tag never moves, forward included.
git_ -C "$r" tag -a v0.4.0 -m r HEAD~
git_ -C "$r" push -q origin v0.4.0
git_ -C "$r" tag -fa v0.4.0 -m moved HEAD
expect "pre-push refuses a release tag moved forward" nonzero git -C "$r" push -q --force origin v0.4.0
# main moves only to a released commit, and a release tag names its
# commit's version: neither can be taken back once pushed.
git_ -C "$r" reset -q --hard origin/develop
git_ -C "$r" branch -f main origin/main
commit_file "$r" CHANGELOG.md $'# Changelog\n\n## [0.5.0]\n\n## [0.4.0]' 'feat: five'
git_ -C "$r" branch -f main HEAD
expect "pre-push refuses main at a commit no release tag points at" nonzero git -C "$r" push -q origin develop main
has "  … says so" "no release tag, in this push or on the remote"
git_ -C "$r" tag -a v0.5.1 -m r
expect "pre-push refuses a release tag of another version" nonzero git -C "$r" push -q origin v0.5.1
has "  … names both" "refusing to push 'refs/tags/v0.5.1': its commit $(git -C "$r" rev-parse --short=12 HEAD) is version 0.5.0"
git_ -C "$r" tag -a v0.5.0 -m r
expect "pre-push accepts main with its release tag" 0 git -C "$r" push -q --atomic origin develop main v0.5.0
commit_file "$r" CHANGELOG.md $'# Changelog\n\n## [0.6.0]' 'feat: six'
git_ -C "$r" branch -f main HEAD
git_ -C "$r" tag -a v0.6.0 -m r
git_ -C "$r" push -q origin v0.6.0
expect "pre-push accepts main at a release tag the remote holds" 0 git -C "$r" push -q origin develop main
commit_file "$r" moru.conf 'skip = version  # files only' 'chore: conf'
git_ -C "$r" branch -f main HEAD
expect "pre-push: skip = version ties main to no tag" 0 git -C "$r" push -q origin develop main
commit_file "$r" zorblax.txt ok 'feat: path'
expect "pre-push reads paths" nonzero git -C "$r" push -q origin develop
has "  … names the path" "path 1"
git_ -C "$r" reset -q --hard HEAD~1
printf '*.txt -diff\n' >"$r/.gitattributes"
commit_file "$r" a.txt "$mail" 'feat: a'
git_ -C "$r" config color.ui always
expect "pre-push: a -diff attribute and colour hide nothing" nonzero git -C "$r" push -q origin develop
has "  … names the line" "a.txt:1"

# Lines added while resolving a merge are scanned.
r="$tmp/push-merge"
repo "$r"
commit_file "$r" a.txt 'one' 'chore: base'
git_ -C "$r" push -q origin develop
git_ -C "$r" switch -q -c side
commit_file "$r" b.txt 'two' 'feat: b'
git_ -C "$r" switch -q develop
commit_file "$r" c.txt 'three' 'feat: c'
git_ -C "$r" merge -q --no-ff --no-commit side
printf 'zorblax\n' >"$r/a.txt"
git_ -C "$r" add a.txt
git_ -C "$r" commit -q --no-edit
expect "pre-push scans lines a merge resolution adds" nonzero git -C "$r" push -q origin develop
has "  … names the term" "zorblax"

r="$tmp/push14"
repo "$r"
commit_file "$r" a.txt "$mail" 'chore: base'
url="$r.remote"
git_ -C "$r" push -q "$url" develop
commit_file "$r" b.txt ok 'feat: b'
expect "pre-push to a URL skips what the remote has" 0 git -C "$r" push -q "$url" develop

r="$tmp/push15"
repo "$r"
commit_file "$r" a.txt ok 'chore: base'
git_ -C "$r" push -q origin develop
git_ -C "$r" tag -a v0.1.0 -m 'notes zorblax'
expect "pre-push scans a tag message" nonzero git -C "$r" push -q origin v0.1.0
has "  … names the tag" "(message/tagger)"
GIT_COMMITTER_EMAIL="$mail" git_ -C "$r" tag -a v0.2.0 -m 'clean'
expect "pre-push scans the tagger" nonzero git -C "$r" push -q origin v0.2.0
git_ -C "$r" tag -a inner -m 'inner zorblax'
git_ -C "$r" -c advice.nestedTag=false tag -a v0.3.0 -m 'outer' inner
expect "pre-push follows a tag to the tag it points at" nonzero git -C "$r" push -q origin v0.3.0
has "  … names the term" "zorblax"

# --- Performance -----------------------------------------------------------
r="$tmp/long"
repo "$r"
head -c 2000000 /dev/zero | tr '\0' 'a' >"$r/long.txt"
printf '%s\n' "-${at}x" >>"$r/long.txt"
git -C "$r" add long.txt
expect "pre-commit accepts a 2 MB line within 10 s" 0 timeout 10 git -C "$r" commit -qm 'feat: long'
# The work files go under .git, not $TMPDIR (a RAM-backed /tmp), and are
# removed afterwards.
echo "plain" >"$r/plain.txt"
git -C "$r" add plain.txt
expect "the scan does not use \$TMPDIR" 0 env TMPDIR=/nonexistent git -C "$r" commit -qm 'feat: plain'
compgen -G "$r/.git/moru-private.*" >/dev/null && fail "work directory left in .git"
git -C "$r" reset -q
rm "$r/long.txt"
for i in $(seq 1 2000); do echo "line $i zorblax"; done >"$r/many.txt"
git -C "$r" add many.txt
expect "pre-commit refuses 2,000 lines with findings within 10 s" 1 timeout 10 git -C "$r" commit -qm 'feat: many'
has "  … names the last one" "many.txt:2000 matches"

# --unpushed (just verify): the local commits no remote holds, made with the
# hooks off, are checked as pre-push checks them.
r="$tmp/unpushed"
repo "$r"
expect "--unpushed: no commit yet (private)" 0 bash -c "cd '$r' && '$scripts/check-private.sh' --unpushed"
expect "--unpushed: no commit yet (message)" 0 bash -c "cd '$r' && '$scripts/check-commit-msg.sh' --unpushed"
[[ "$out" == "check-commit-msg: ok, unpushed commits (none yet)" ]] || fail "  … says so" "$out"
expect "--unpushed takes no arguments" 2 bash -c "cd '$r' && '$scripts/check-private.sh' --unpushed HEAD"
commit_file "$r" a.txt ok 'chore: base'
git_ -C "$r" push -q origin develop
GIT_AUTHOR_EMAIL="$mail" git_ -C "$r" commit -q --allow-empty -m 'feat: identity'
expect "--unpushed finds an identity committed with the hooks off" 1 bash -c "cd '$r' && '$scripts/check-private.sh' --unpushed"
has "  … names the commit" "(message/identity)"
expect "  … also without private-terms.txt" 1 bash -c "cd '$r' && XDG_CONFIG_HOME='$tmp/none' '$scripts/check-private.sh' --unpushed"
git_ -C "$r" push -q origin develop
expect "--unpushed: a pushed commit is not checked again" 0 bash -c "cd '$r' && '$scripts/check-private.sh' --unpushed"
expect "--unpushed: clean, without private-terms.txt" 0 bash -c "cd '$r' && XDG_CONFIG_HOME='$tmp/none' '$scripts/check-private.sh' --unpushed"
git_ -C "$r" commit -q --allow-empty -m 'bad subject'
expect "--unpushed finds a subject committed with the hooks off" 1 bash -c "cd '$r' && '$scripts/check-commit-msg.sh' --unpushed"
git_ -C "$r" checkout -q --detach
expect "  … also on a detached HEAD" 1 bash -c "cd '$r' && '$scripts/check-commit-msg.sh' --unpushed"
git_ -C "$r" checkout -q develop
git_ -C "$r" push -q origin develop
expect "--unpushed: a pushed subject is not checked again" 0 bash -c "cd '$r' && '$scripts/check-commit-msg.sh' --unpushed"
[[ "$out" == "check-commit-msg: ok, unpushed commits"* ]] || fail "  … says so" "$out"
# develop and main are pushed whatever HEAD is; another local branch is not.
git_ -C "$r" branch -q feature/x
GIT_AUTHOR_EMAIL="$mail" git_ -C "$r" commit -q --allow-empty -m 'bad develop subject'
git_ -C "$r" checkout -q feature/x
expect "--unpushed checks develop from another branch" 1 bash -c "cd '$r' && '$scripts/check-commit-msg.sh' --unpushed"
has "  … names its commit" "commit $(git -C "$r" rev-parse --short=12 develop) "
expect "  … for private data too" 1 bash -c "cd '$r' && '$scripts/check-private.sh' --unpushed"
git_ -C "$r" checkout -q -b main develop
git_ -C "$r" branch -q -f develop origin/develop
git_ -C "$r" checkout -q feature/x
expect "--unpushed checks main from another branch" 1 bash -c "cd '$r' && '$scripts/check-commit-msg.sh' --unpushed"
git_ -C "$r" branch -q -f main origin/develop
git_ -C "$r" checkout -q -b feature/y
GIT_AUTHOR_EMAIL="$mail" git_ -C "$r" commit -q --allow-empty -m 'feat: on y'
git_ -C "$r" checkout -q feature/x
expect "--unpushed leaves another local branch alone" 0 bash -c "cd '$r' && '$scripts/check-private.sh' --unpushed"
git_ -C "$r" checkout -q develop

# The repository's own `just pre-push-local`, when its justfile has one.
r="$tmp/pushlocal"
repo "$r"
commit_file "$r" a.txt ok 'chore: base'
printf '[private]\npre-push-local:\n    @echo local-ran; exit 1\n' >"$r/justfile"
commit_file "$r" justfile "$(cat "$r/justfile")" 'chore: justfile'
expect "pre-push runs a failing pre-push-local" 1 git -C "$r" push -q origin develop
has "  … says so" "the repository's 'just pre-push-local' failed"
has "  … and ran it" "local-ran"
printf 'pre-push-local:\n    @echo local-ran\n' >"$r/justfile"
git_ -C "$r" commit -qam 'chore: pass'
expect "pre-push runs a passing pre-push-local" 0 git -C "$r" push -q origin develop
git_ -C "$r" mv justfile Justfile
sed -i 's/local-ran$/local-ran; exit 1/' "$r/Justfile"
git_ -C "$r" commit -qam 'chore: Justfile'
expect "pre-push runs pre-push-local from a Justfile" 1 git -C "$r" push -q origin develop
has "  … and ran it" "local-ran"
git_ -C "$r" rm -q Justfile
git_ -C "$r" commit -qm 'chore: no justfile'
expect "pre-push without a justfile" 0 git -C "$r" push -q origin develop
printf 'x := (\npre-push-local:\n    true\n' >"$r/justfile"
git_ -C "$r" add justfile
git_ -C "$r" commit -qm 'chore: broken justfile'
expect "pre-push with a justfile that does not parse" 1 git -C "$r" push -q origin develop
has "  … says so" "does not parse"
# Without just, a pre-push-local recipe the justfile shows refuses the push.
r="$tmp/nojust"
repo "$r"
commit_file "$r" justfile $'set shell := ["bash", "-c"]\n\n[private]\n@pre-push-local arg="x":\n    exit 1' 'chore: justfile'
nojust="$(path_without just)"
expect "pre-push without just refuses a pre-push-local recipe" 1 env PATH="$nojust" git -C "$r" push -q origin develop
has "  … says why" "has a pre-push-local recipe, but just is not on PATH"
commit_file "$r" justfile $'x := "pre-push-local:"\nother:\n    true' 'chore: no recipe'
expect "pre-push without just warns when no recipe shows" 0 env PATH="$nojust" git -C "$r" push -q origin develop
has "  … with a warning" "warning: just is not installed"

# In Rust, no crate from a local path outside the repository (a dev-link
# override) is pushed.
r="$tmp/pushlock"
repo "$r"
mkdir -p "$r/src" "$tmp/outside/src"
printf '[package]\nname = "outside"\nversion = "1.0.0"\nedition = "2024"\n' >"$tmp/outside/Cargo.toml"
: >"$tmp/outside/src/lib.rs"
printf '[package]\nname = "pushlock"\nversion = "0.1.0"\nedition = "2024"\n' >"$r/Cargo.toml"
: >"$r/src/lib.rs"
git_ -C "$r" add -A
git_ -C "$r" commit -qm 'chore: crate'
(cd "$r" && cargo generate-lockfile --offline --quiet)
expect "pre-push: a lock from a registry or the repository" 0 git -C "$r" push -q origin develop
printf '\n[dependencies.outside]\npath = "%s"\n' "$tmp/outside" >>"$r/Cargo.toml"
(cd "$r" && cargo generate-lockfile --offline --quiet)
git_ -C "$r" commit -qam 'chore: outside'
expect "pre-push: a crate from a local path outside" 1 git -C "$r" push -q origin develop
# Even a local checkout of a repository that follows moru.
mkdir -p "$tmp/outside/.git" "$tmp/outside/.moru" && : >"$tmp/outside/.moru/MANIFEST"
expect "pre-push: a local moru checkout" 1 git -C "$r" push -q origin develop
rm -r "$tmp/outside/.git" "$tmp/outside/.moru"
has "  … names it" "resolves 'outside' from $tmp/outside"

# --- A remote made again (.moru/rules/versioning.md#what-goes-to-the-remote) --
# The history starts with the commit GitHub made with the first remote.
r="$tmp/remade"
repo "$r"
github=(env GIT_COMMITTER_NAME=GitHub GIT_COMMITTER_EMAIL="noreply${at}github.com")
"${github[@]}" git -c core.hooksPath=/dev/null -C "$r" commit -q --allow-empty -m 'Initial commit'
commit_file "$r" a.txt 1 'feat: a'
git_ -C "$r" push -q origin develop
# Deleted, its remote-tracking refs removed, and made again empty.
git -C "$r" update-ref --no-deref -d refs/remotes/origin/develop
rm -rf "$r.remote"
git init -q --bare "$r.remote"
expect "check-commit-msg --unpushed: GitHub's initial commit, once the remote is gone" 0 bash -c "cd '$r' && '$scripts/check-commit-msg.sh' --unpushed"
expect "a history starting with GitHub's initial commit, pushed to a remote made again" 0 git -C "$r" push -q origin develop

finish
