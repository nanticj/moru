#!/usr/bin/env bash
# Regression tests of the identity check (check-private.sh,
# identity_allowed in private-patterns.sh): a commit or tag identity's whole
# address must be on the allow-list or at a domain of a private repository's
# identity_domains (moru.conf), while messages and files are still scanned.
# Private-looking values are assembled at run time, so this file itself passes
# the private-data check.
# shellcheck source=shared/private.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/private.sh"

domain="${mail#*@}"
r="$tmp/identity"
repo "$r"
printf 'visibility = private\nidentity_domains = example.net,%s  # its team\n' "$domain" >"$r/moru.conf"
git_ -C "$r" add moru.conf
git_ -C "$r" commit -qm 'chore: conf'
printf 'feat: x\n' >"$msg"
# check_message <name> <rc> <author address> [committer address]
check_message() {
  expect "$1" "$2" env -C "$r" GIT_AUTHOR_EMAIL="$3" GIT_COMMITTER_EMAIL="${4:-$3}" \
    "$scripts/check-private.sh" --message "$msg"
}

# --- commit-msg ------------------------------------------------------------
check_message "--message: an identity of identity_domains passes" 0 "$mail"
check_message "--message: the domain in another case passes" 0 "${mail^^}"
check_message "--message: a subdomain is another domain" 1 "alice@x.$domain"
has "  … names the identity" "commit identity"
check_message "--message: a domain that only starts the same is refused" 1 "alice@${domain}x"
check_message "--message: a committer of another domain is refused" 1 "$mail" "bob${at}elsewhere.io"
# The address is judged whole, not by the part the e-mail pattern finds.
check_message "--message: an address that only starts with an allowed one is refused" 1 "${mail}_x.io"
check_message "--message: an address with a space is refused" 1 "x${at}y.io $mail"
check_message "--message: an address with no dot is refused" 1 "alice@devbox"
noreply="users.noreply.github.com"
check_message "--message: an address with a space before an allowed one is refused" 1 "a b${at}$noreply"
check_message "--message: an address with two @ is refused" 1 "x${at}y${at}$noreply"
check_message "--message: GitHub's SSH user is no identity" 1 "git${at}github.com"
check_message "--message: an image name is no identity" 1 "icon${at}2x.png"
check_message "--message: an empty address is refused" 1 ""
expect "--message: an address in the name is scanned as any other" 1 env -C "$r" \
  GIT_AUTHOR_NAME="bob${at}elsewhere.io" GIT_AUTHOR_EMAIL="$mail" GIT_COMMITTER_EMAIL="$mail" \
  "$scripts/check-private.sh" --message "$msg"
has "  … as an address outside the allow-list" "contains an e-mail address outside the allow-list"
printf 'feat: x\n\nask %s\n' "$mail" >"$msg"
check_message "--message: the address in the message is still refused" 1 "$mail"
has "  … names the message" "commit message"
printf 'feat: x\n' >"$msg"

# --- moru.conf -------------------------------------------------------------
cp "$r/moru.conf" "$tmp/conf.good"
printf 'visibility = public\nidentity_domains = %s  # its team\n' "$domain" >"$r/moru.conf"
git_ -C "$r" add moru.conf
check_message "identity_domains in a public repository is refused" 2 "$mail"
has "  … says it needs a private one" "identity_domains needs visibility = private"
printf 'visibility = private\nidentity_domains = %s  # its team\n' "${domain^^}" >"$r/moru.conf"
git_ -C "$r" add moru.conf
check_message "identity_domains in upper case is refused" 2 "$mail"
has "  … names the form" "must list lowercase domain names"
printf 'visibility = private\nidentity_domains = %s\n' "$domain" >"$r/moru.conf"
git_ -C "$r" add moru.conf
check_message "identity_domains without its reason is refused" 2 "$mail"
has "  … asks for it" "identity_domains needs its reason"
cp "$tmp/conf.good" "$r/moru.conf"
git_ -C "$r" add moru.conf

# --- files -----------------------------------------------------------------
printf '%s\n' "$mail" >"$r/a.txt"
git_ -C "$r" add a.txt
expect "--staged: an address of identity_domains in a file is still refused" 1 \
  env -C "$r" "$scripts/check-private.sh" --staged
has "  … names the file" "a.txt:1"
git_ -C "$r" rm -q --cached a.txt
rm "$r/a.txt"

# --- pushed commits and tags -----------------------------------------------
GIT_AUTHOR_EMAIL="$mail" GIT_COMMITTER_EMAIL="$mail" git_ -C "$r" commit -q --allow-empty -m 'feat: y'
expect "--commits: an identity of identity_domains passes" 0 env -C "$r" "$scripts/check-private.sh" --commits HEAD
GIT_AUTHOR_EMAIL="$mail" git_ -C "$r" commit -q --allow-empty -m 'feat: z' -m "ask $mail"
expect "--commits: the address in the message is still refused" 1 env -C "$r" "$scripts/check-private.sh" --commits HEAD
git_ -C "$r" reset -q --hard HEAD~1
# A line of a message is never an identity, however it starts.
GIT_AUTHOR_EMAIL="$mail" git_ -C "$r" commit -q --allow-empty -m 'feat: v' -m "tagger T <$mail> 1700000000 +0000"
expect "--commits: a message line shaped as an identity is refused" 1 env -C "$r" "$scripts/check-private.sh" --commits HEAD
git_ -C "$r" reset -q --hard HEAD~1
GIT_COMMITTER_EMAIL="$mail" git_ -C "$r" tag -a t1 -m 'release'
expect "--tag: a tagger of identity_domains passes" 0 env -C "$r" "$scripts/check-private.sh" --tag t1
GIT_COMMITTER_EMAIL="$mail" git_ -C "$r" tag -a t2 -m "ask $mail"
expect "--tag: the address in the tag message is still refused" 1 env -C "$r" "$scripts/check-private.sh" --tag t2
GIT_COMMITTER_EMAIL="$mail" git_ -C "$r" tag -a t3 -m "author A <$mail> 1700000000 +0000"
expect "--tag: a tag message line shaped as an identity is refused" 1 env -C "$r" "$scripts/check-private.sh" --tag t3

# A merge of a signed tag embeds the tag (`mergetag`): its tagger is an
# identity, a line of its message is not, however it starts.
tree="$(git -C "$r" rev-parse 'HEAD^{tree}')" head="$(git -C "$r" rev-parse HEAD)"
merge_commit() { # <line of the embedded tag's message>: a commit object id
  printf '%s\n' "tree $tree" "parent $head" "author A <$mail> 1700000000 +0000" \
    "committer A <$mail> 1700000000 +0000" "mergetag object $head" " type commit" " tag t" \
    " tagger T <$mail> 1700000000 +0000" " " " $1" "" "feat: merge" \
    | git -C "$r" hash-object -t commit -w --literally --stdin
}
expect "--commits: a merged tag's tagger of identity_domains passes" 0 \
  env -C "$r" "$scripts/check-private.sh" --commits "$(merge_commit 'release')"
expect "--commits: a merged tag's message line shaped as a tagger is refused" 1 \
  env -C "$r" "$scripts/check-private.sh" --commits "$(merge_commit "tagger T <$mail> 1700000000 +0000")"

# Every repository refuses an identity outside the allow-list, a public one
# included, and one with no dot in its domain.
p2="$tmp/public"
repo "$p2"
GIT_AUTHOR_EMAIL="alice${at}devbox" git_ -C "$p2" commit -q --allow-empty -m 'feat: a'
expect "--commits: a public repository refuses an identity with no dot" 1 env -C "$p2" "$scripts/check-private.sh" --commits HEAD

# Without identity_domains the same identity is refused, as in any repository.
printf 'visibility = private\n' >"$r/moru.conf"
git_ -C "$r" commit -qam 'chore: no domains'
GIT_AUTHOR_EMAIL="$mail" git_ -C "$r" commit -q --allow-empty -m 'feat: w'
expect "--commits: without identity_domains the identity is refused" 1 env -C "$r" "$scripts/check-private.sh" --commits HEAD
has "  … names it" "(message/identity) has an identity whose address is not allowed"

finish
