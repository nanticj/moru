#!/usr/bin/env bash
# Regression tests of the file scan of check-private.sh. Private-looking
# values are assembled at run time, so this file itself passes the
# private-data check.
# shellcheck source=shared/private.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/private.sh"

# --- File scan -------------------------------------------------------------
r="$tmp/files"
repo "$r"
commit_file "$r" ok.txt 'nothing to see'
expect "file scan: clean repository" 0 bash -c "cd '$r' && '$scripts/check-private.sh'"

n=0       # a unique directory per case
finds() { # <name> <content>: the file scan reports the content
  n=$((n + 1))
  local d="$tmp/files-$n"
  repo "$d"
  printf '%s\n' "$2" >"$d/f.txt"
  git_ -C "$d" add f.txt
  expect "file scan finds $1" 1 bash -c "cd '$d' && '$scripts/check-private.sh'"
}
passes() { # <name> <content>: the file scan accepts the content
  n=$((n + 1))
  local d="$tmp/files-$n"
  repo "$d"
  printf '%s\n' "$2" >"$d/f.txt"
  git_ -C "$d" add f.txt
  expect "file scan accepts $1" 0 bash -c "cd '$d' && '$scripts/check-private.sh'"
}
finds "a home path" "see $home_path"
finds "an e-mail" "mail $mail"
finds "a private term" "about zorblax"
finds "a Korean term matched per character" "홍길동"
finds "a WSL path" "\\\\wsl.localhost\\Ubuntu\\$h\\alice\\x"
finds "a WSL\$ path" "\\\\wsl\$\\Ubuntu\\$h\\alice\\x"
finds "a Windows home" "C:\\\\$u\\\\alice"
finds "a JSON-escaped home" "\"\\/$h\\/alice\\/x\""
finds "a URL-encoded home" "%2F$h%2Falice%2Fx"
finds "a file:// home" "file://$home_path"
finds "a session link" "claude.ai/code/${s}_x"
finds "a URL-encoded session link" "claude.ai%2Fcode%2F${s}_x"
finds "a JSON-escaped session link" "\"https:\\/\\/claude.ai\\/code\\/${s}_x\""
finds "a URL-encoded e-mail" "https://docs.example.org/d/1?authuser=alice%${at40}corp.io"
finds "a JSON-escaped e-mail" "\"alice\\u00${at40}corp.io\""
passes "reserved and image names" "a${at}mail.example.com, b${at}host.test, icon${at}2x.png"
passes "a REST route" '"/users/me" and "/api/users/7/"'
passes "a GitHub API URL" "https://api.github.com/users/octocat/repos"
passes "allowed addresses" "noreply${at}github.com, a${at}example.com"
passes "ordinary words" 'risk-free task-something'
# Every built-in pattern, with values assembled here.
x36="$(printf 'a%.0s' {1..36})" x40="$(printf 'b%.0s' {1..40})"
finds "a private key header" "-----BEGIN OPENSSH PRIVATE"" KEY-----"
finds "a PGP private key block" "-----BEGIN PGP PRIVATE"" KEY BLOCK-----"
finds "a GitHub token" "gh""p_$x36"
finds "a fine-grained GitHub token" "github""_pat_$x40"
finds "an AWS key id" "AKIA""ABCDEFGHIJKLMNOP"
finds "an AWS temporary key id" "ASIA""ABCDEFGHIJKLMNOP"
finds "a Google API key" "AIza""${x36:1}"
finds "a Slack token" "xox""b-1234567890"
finds "an API secret key" "key sk-""${x36:0:20}"
finds "an Anthropic key" "key sk-ant-""${x36:0:20}"
finds "a Stripe key" "sk""_live_${x36:0:24}"
finds "a GitLab token" "glpat""-${x36:0:20}"
finds "an npm token" "npm""_$x36"
finds "a PyPI token" "pypi""-AgE${x36:0:30}"
finds "a Slack app token" "xapp""-1-${x36:0:20}"
finds "a Slack webhook" "https://hooks.slack"".com/services/T0AAAA/B0AAAA/${x36:0:24}"
finds "a SendGrid key" "SG"".${x36:0:22}.${x40}aaa"
finds "a Hugging Face token" "hf""_${x36:0:34}"
finds "a DigitalOcean token" "dop""_v1_${x40}${x40:0:24}"
finds "a cio token" "cio""${x36:0:30}"
# Korean registration numbers (made up): YYMMDD, a hyphen or en dash, then
# seven digits starting with 1-8.
rd="990101" rn="1000000"
finds "a registration number with a hyphen" "id $rd-$rn"
finds "a registration number with an en dash" "id $rd–$rn"
finds "an alien registration number" "id $rd-5${rn:1}"
passes "13 digits with no valid month" "id 991301-$rn"
passes "a millisecond timestamp" '{"ts": 1710123456789}'
passes "two numbers separated by a space" "price $rd $rn"
passes "13 digits whose seventh is 9" "id $rd-9${rn:1}"
passes "a registration-shaped run inside a longer number" "id 1$rd-$rn"
passes "a registration-shaped run inside a hex hash" "sha256:ab$rd-$rn""cd"
finds "a home path inside a word" "x/$h/alice/y"
finds "a home path without a slash after it" "see /$h/alice"
finds "a macOS home" "see /$u/alice"
finds "a Windows home with slashes" "C:/$u/alice"
finds "a WSL Windows home" "/mnt/c/$u/alice"
finds "a home of a Korean user name" "/$h/김철수/work/x"
finds "a home of a user name that starts with a digit" "see /$h/1234user/x"
finds "a Windows home of a Korean user name" "C:\\$u\\김철수\\x"
finds "a WSL home of a Korean user name" "/mnt/c/$u/김철수/x"
finds "a macOS home of a Korean user name" "/$u/김철수/Documents"
finds "a URL-encoded home of a Korean user name" "%2F$h%2F%EA%B9%80%2Fx"
finds "a JSON-escaped Korean user name" "\"/$h/\\uae40\\ucca0/x\""
# A pattern that retries from every digit would take minutes on this line.
repo "$tmp/digits"
{ printf '/%s/' "$h" && head -c 1000000 /dev/zero | tr '\0' 1; } >"$tmp/digits/f.txt"
git_ -C "$tmp/digits" add f.txt
expect "a long run of digits after a home directory is scanned in time" 0 bash -c "cd '$tmp/digits' && timeout 30 '$scripts/check-private.sh'"
# grep -P stops at its backtracking limit on a long run of local-part
# characters (hex or base64 data) unless the pattern is bounded.
repo "$tmp/run"
{ head -c 9000000 /dev/zero | tr '\0' a && printf '\n%s\n' "$mail"; } >"$tmp/run/f.txt"
git_ -C "$tmp/run" add f.txt
expect "a line of 9 MB of local-part characters is scanned" 1 bash -c "cd '$tmp/run' && timeout 60 '$scripts/check-private.sh'"
has "  … as an e-mail" "e-mail address outside the allow-list"
passes "a subdomain of a reserved name in another script" "user${at}bücher.example.com"
passes "a web route with a numeric id" "\"\\/users\\/42\" %2Fapi%2Fusers%2F42 /$u/42/x"
passes "a JSON-escaped placeholder" "\"/$h/\\u003cuser\\u003e/x\""
passes "punctuation of another script beside an allowed address" "user${at}example.com、foo.bar icon${at}2x.png、b.png 「${at}foo.bar」"
passes "a placeholder for the user" "/$h/<user>/x and /$h/\$USER/x and /$h/…/x"
finds "an e-mail with a Korean local part" "김철수${at}corp.io"
finds "an e-mail with an accented local part" "rené${at}corp.io"
finds "an e-mail at a Korean domain" "alice${at}회사.kr"
finds "an e-mail at a Korean top-level domain" "alice${at}corp.한국"
passes "Korean text touching an allowed address" "주소는noreply${at}github.com으로, 「noreply${at}anthropic.com」"
finds "an upper-case private term" "ZORBLAX"
finds "an upper-case Windows home" "C:\\\\${u^^}\\\\ALICE"
finds "an allowed domain as a prefix" "a${at}example.com.evil.io"
finds "an address ending in noreply" "xnoreply${at}github.com"
# A terms file that cannot be read fails every mode, not only the hooks.
mv "$HOME/.config/moru/private-terms.txt" "$tmp/terms.keep"
mkdir "$HOME/.config/moru/private-terms.txt"
expect "a directory in place of the terms file fails" 2 bash -c "cd '$r' && '$scripts/check-private.sh'"
rmdir "$HOME/.config/moru/private-terms.txt"
mv "$tmp/terms.keep" "$HOME/.config/moru/private-terms.txt"
chmod 000 "$HOME/.config/moru/private-terms.txt"
if [[ -r "$HOME/.config/moru/private-terms.txt" ]]; then
  skip "unreadable terms file" "running as a user who reads it anyway"
else
  expect "an unreadable terms file fails" 2 bash -c "cd '$r' && '$scripts/check-private.sh'"
fi
chmod 644 "$HOME/.config/moru/private-terms.txt"

cp "$HOME/.config/moru/private-terms.txt" "$tmp/terms"
echo '(' >>"$HOME/.config/moru/private-terms.txt"
expect "an invalid term regex fails" 2 bash -c "cd '$r' && '$scripts/check-private.sh'"
printf 'zorblax  # a side project\n' >"$HOME/.config/moru/private-terms.txt"
expect "a term with a trailing comment fails" 2 bash -c "cd '$r' && '$scripts/check-private.sh'"
has "  … says so" "a comment takes a line of its own"
cp "$tmp/terms" "$HOME/.config/moru/private-terms.txt"
printf 'zorblax\r\n' >"$HOME/.config/moru/private-terms.txt"
finds "a term from a CRLF terms file" "zorblax"
printf ' zorblax \n' >"$HOME/.config/moru/private-terms.txt"
finds "a term with spaces around it" "by zorblax."
printf '\xef\xbb\xbfzorblax\r\n' >"$HOME/.config/moru/private-terms.txt"
finds "the first term of a file with a byte-order mark" "by zorblax."
n=$((n + 1))
repo "$tmp/files-$n"
printf 'by zorblax.\n' >"$tmp/files-$n/f.txt"
git_ -C "$tmp/files-$n" add f.txt
expect "file scan under POSIXLY_CORRECT (BOM terms file)" 1 \
  bash -c "cd '$tmp/files-$n' && POSIXLY_CORRECT=1 '$scripts/check-private.sh'"
cp "$tmp/terms" "$HOME/.config/moru/private-terms.txt"
# $failgrep/grep: grep, except that it fails (exit 2) when one of its
# arguments equals $FAIL_GREP, as an out-of-memory grep would.
failgrep="$tmp/failgrep"
mkdir -p "$failgrep"
{
  echo '#!/usr/bin/env bash'
  # shellcheck disable=SC2016 # written into the script as is
  echo 'for a in "$@"; do [[ "$a" == "$FAIL_GREP" ]] && { echo "grep: memory exhausted" >&2; exit 2; }; done'
  echo "exec $(printf %q "$(command -v grep)") \"\$@\""
} >"$failgrep/grep"
chmod +x "$failgrep/grep"
for flag in -naE -naiE -noaP -IlZ; do
  expect "a failed grep ($flag) stops the file scan" 2 \
    bash -c "cd '$r' && PATH='$failgrep':\"\$PATH\" FAIL_GREP=$flag '$scripts/check-private.sh'"
done
mv "$HOME/.config/moru/private-terms.txt" "$tmp/terms.away"
expect "the hooks fail without a terms file" 2 bash -c "cd '$r' && '$scripts/check-private.sh' --commits HEAD"
has "  … says it is missing" "is missing"
cp "$tmp/terms" "$HOME/.config/moru/private-terms.txt"
rm "$tmp/terms.away"
# A relative XDG_CONFIG_HOME is ignored (XDG Base Directory specification):
# the terms come from ~/.config, not from a directory under the one the
# check runs in.
mkdir -p "$r/cfg/moru" && : >"$r/cfg/moru/private-terms.txt"
printf 'about zorblax\n' >"$r/t.txt"
git_ -C "$r" add t.txt
expect "a relative XDG_CONFIG_HOME is ignored" 1 bash -c "cd '$r' && XDG_CONFIG_HOME=cfg '$scripts/check-private.sh' --staged"
has "  … the terms of ~/.config apply" "matches 'zorblax'"
# Without HOME (unset or relative) the terms cannot be found: the check
# stops, rather than read them from /.config.
expect "HOME unset: the check stops" 2 env -C "$r" -u HOME "$scripts/check-private.sh" --staged
has "  … and says why" "HOME is unset"
expect "HOME relative: the check stops" 2 env -C "$r" HOME=rel "$scripts/check-private.sh" --staged
has "  … and says why" "HOME is not an absolute path ('rel')"
git_ -C "$r" rm -q --cached t.txt
rm -r "$r/cfg" "$r/t.txt"

# A file the scan cannot read stops it instead of passing unread.
d="$tmp/unreadable"
repo "$d"
printf 'see %s\n' "$home_path" >"$d/f.txt"
git_ -C "$d" add f.txt
chmod 000 "$d/f.txt"
expect "the file scan fails on an unreadable file" 2 bash -c "cd '$d' && '$scripts/check-private.sh'"
chmod 644 "$d/f.txt"

# A diff driver's textconv must not hide what a commit adds.
d="$tmp/textconv"
repo "$d"
echo '*.dat diff=clean' >"$d/.gitattributes"
git_ -C "$d" config diff.clean.textconv "sh -c 'echo clean' --"
printf 'see %s\n' "$home_path" >"$d/x.dat"
git_ -C "$d" add .gitattributes x.dat
git_ -C "$d" commit -qm "chore: dat"
expect "--commits ignores textconv" 1 bash -c "cd '$d' && '$scripts/check-private.sh' --commits HEAD"

# A tag is checked with the moru.conf of what it tags, not the index's.
d="$tmp/tagconf"
repo "$d"
git_ -C "$d" commit -q --allow-empty -m "chore: base"
git_ -C "$d" tag -a v0.1.0 -m "zorblax release"
echo "visibility = private" >"$d/moru.conf"
git_ -C "$d" add moru.conf
expect "--tag ignores a staged moru.conf" 1 bash -c "cd '$d' && '$scripts/check-private.sh' --tag v0.1.0"

# Adopting moru: a moru.conf not yet staged does not apply, and the scan
# says so.
d="$tmp/unstagedconf"
repo "$d"
commit_file "$d" key.txt "$mail"
printf 'visibility = private\nskip = private  # holds credentials\n' >"$d/moru.conf"
expect "an unstaged moru.conf does not apply" 1 bash -c "cd '$d' && '$scripts/check-private.sh'"
has "  … and says so" "moru.conf differs from the staged one or is not staged"
git_ -C "$d" add moru.conf
expect "  … until it is staged" 0 bash -c "cd '$d' && '$scripts/check-private.sh'"
if [[ "$out" != *"is not staged"* ]]; then pass "  … then quiet"; else fail "  … then quiet" "$out"; fi

# skip = private: a private repository that holds secrets on purpose.
d="$tmp/skipprivate"
repo "$d"
printf 'visibility = private\nskip = private  # holds credentials\n' >"$d/moru.conf"
commit_file "$d" moru.conf "$(cat "$d/moru.conf")"
commit_file "$d" key.txt "$mail"
expect "skip = private: the file scan is off" 0 bash -c "cd '$d' && '$scripts/check-private.sh'"
has "  … and says so" "file paths and contents not scanned (moru.conf: skip = private, holds credentials)"
expect "--commits refuses a range first: its moru.conf is not read" 2 bash -c "cd '$d' && '$scripts/check-private.sh' --commits HEAD~1..HEAD"
has "  … and names the form" "--commits takes the tip commit first"
expect "--commits refuses an exclusion first" 2 bash -c "cd '$d' && '$scripts/check-private.sh' --commits ^HEAD~1 HEAD"
expect "--commits reads the tip's moru.conf" 0 bash -c "cd '$d' && '$scripts/check-private.sh' --commits HEAD --not HEAD~1"
printf '%s\n' "$home_path" >"$d/more.txt"
git -C "$d" add more.txt
expect "skip = private: pre-commit lets it in" 0 git -C "$d" commit -qm 'feat: more'
[[ "$(grep -c "not scanned" <<<"$out")" == 1 ]] || fail "  … and the commit says once that contents are not scanned" "$out"
expect "skip = private: commit-msg still checks the subject" nonzero git -C "$d" commit -q --allow-empty -m 'bad subject'
expect "skip = private: commit-msg still checks the message" nonzero git -C "$d" commit -q --allow-empty -m 'feat: x' -m "see $mail"
expect "skip = private: pre-push refuses the push" nonzero git -C "$d" push -q origin develop
has "  … and says why" "its moru.conf says skip = private"
# The working tree's moru.conf does not decide what a pushed commit holds.
printf 'visibility = private\n' >"$d/moru.conf"
expect "  … whatever the working tree's moru.conf says" nonzero git -C "$d" push -q origin develop
has "  … for the same reason" "its moru.conf says skip = private"
git_ -C "$d" checkout -q -- moru.conf
# A later commit that drops the line lets out none of the earlier ones: here a
# credential no pattern finds.
git_ -C "$d" checkout -q -b drop HEAD~2
commit_file "$d" key.txt "db password hunter2"
printf 'visibility = private\n' >"$d/moru.conf"
git_ -C "$d" commit -qam 'chore: no longer a store'
expect "skip = private: a later commit that drops it does not let the earlier ones out" 1 git -C "$d" push -q origin drop:refs/heads/develop
has "  … naming the commit that says it" "the moru.conf of its commit $(git -C "$d" rev-parse --short=12 HEAD~1), which the remote lacks, says skip = private"
# A failing git read is no answer: the push is refused, not let out.
mkdir -p "$tmp/failcat"
# shellcheck disable=SC2016 # the stub's own lines, expanded when it runs
printf '#!/bin/sh\n[ "$1 $2" = "cat-file --batch-check" ] && exit 1\nexec %q "$@"\n' "$(command -v git)" >"$tmp/failcat/git"
chmod +x "$tmp/failcat/git"
# Run directly, as git puts its own directory first on a hook's PATH.
expect "skip = private: a failing git read refuses the push" 1 bash -c "cd '$d' && printf 'refs/heads/drop %s refs/heads/develop %040d\\n' \"\$(git rev-parse drop)\" 0 | PATH='$tmp/failcat':\"\$PATH\" '$scripts/hooks/pre-push' origin '$d.remote'"
has "  … saying it cannot tell" "it cannot tell whether a commit it sends"
git_ -C "$d" reset -q --hard HEAD~2
printf 'colour = red\n' >"$d/moru.conf"
git_ -C "$d" commit -qam 'chore: unreadable'
printf 'visibility = private\n' >"$d/moru.conf"
git_ -C "$d" commit -qam 'chore: readable again'
expect "skip = private: an earlier moru.conf that cannot be read refuses the push" 1 git -C "$d" push -q origin drop:refs/heads/develop
has "  … naming the commit" "the moru.conf of commit $(git -C "$d" rev-parse --short=12 HEAD~1) cannot be read"
git_ -C "$d" checkout -q develop
git_ -C "$d" branch -q -D drop
export MORU_PUSH_SECRETS=yes
expect "skip = private: pre-push lets the commits out when asked" 0 git -C "$d" push -q origin develop
git_ -C "$d" commit -q --allow-empty -m 'bad subject'
expect "skip = private: pre-push still checks the subjects" nonzero git -C "$d" push -q origin develop
git_ -C "$d" reset -q --hard HEAD~1
# A commit that never ran commit-msg (a cherry-pick, a fetched branch).
git_ -C "$d" commit -q --allow-empty -m 'feat: y' -m "see $mail"
expect "skip = private: pre-push still scans commit messages" nonzero git -C "$d" push -q origin develop
has "  … naming the finding" "contains an e-mail address outside the allow-list"
if [[ "$out" != *alice* && "$out" != *corp.io* ]]; then pass "  … but not the address"; else fail "  … but not the address" "$out"; fi
git_ -C "$d" reset -q --hard HEAD~1
git_ -C "$d" tag -a v9.9.9 -m "see $mail"
expect "skip = private: pre-push still scans tag messages" nonzero git -C "$d" push -q origin v9.9.9
git_ -C "$d" tag -d v9.9.9 >/dev/null
unset MORU_PUSH_SECRETS
# What the remote holds is out already: a commit that drops the line is then
# pushed as any other.
printf 'visibility = private\n' >"$d/moru.conf"
git_ -C "$d" commit -qam 'chore: no longer a store'
expect "skip = private: once the remote holds those commits, one that drops it is pushed" 0 git -C "$d" push -q origin develop
expect "skip = private: a bad mode still fails" 2 bash -c "cd '$d' && '$scripts/check-private.sh' --bogus"
printf 'visibility = private\n' >"$d/moru.conf"
printf '%s\n' "$mail" >"$d/staged.txt"
git -C "$d" add moru.conf staged.txt
printf 'visibility = private\nskip = private  # x\n' >"$d/moru.conf"
expect "skip = private in an unstaged moru.conf turns nothing off" 1 bash -c "cd '$d' && '$scripts/check-private.sh' --staged"
printf 'skip = private  # holds credentials\n' >"$d/moru.conf"
git -C "$d" add moru.conf
expect "skip = private in a public repository is refused" 2 bash -c "cd '$d' && '$scripts/check-private.sh'"
has "  … saying why" "skip = private needs visibility = private"

# A moru.conf that is a directory is named as such, not read as a file.
d="$tmp/dirconf"
repo "$d"
mkdir "$d/moru.conf"
commit_file "$d" moru.conf/x "x"
expect "pre-push: a moru.conf that is a directory refuses the push" 1 git -C "$d" push -q origin develop
has "  … saying so" "is a tree, not a file"

# GIT_DIFF_OPTS must not shift the line a finding names.
d="$tmp/diffopts"
repo "$d"
seq 1 20 >"$d/f.txt"
git_ -C "$d" add f.txt
git_ -C "$d" commit -qm "chore: lines"
sed -i "10s/.*/$mail/" "$d/f.txt"
git -C "$d" add f.txt
expect "GIT_DIFF_OPTS set" 1 env GIT_DIFF_OPTS=--unified=3 bash -c "cd '$d' && '$scripts/check-private.sh' --staged"
has "  … names the changed line" "f.txt:10"

d="$tmp/license"
repo "$d"
printf 'MIT License\nCopyright %s\n' "$mail" >"$d/LICENSE-MIT"
git_ -C "$d" add LICENSE-MIT
expect "file scan reads license files" 1 bash -c "cd '$d' && '$scripts/check-private.sh'"

d="$tmp/utf16"
repo "$d"
{
  printf '\xff\xfe'
  printf 'clean\n' | iconv -t UTF-16LE
} >"$d/le.txt"
{
  printf '\xfe\xff'
  printf 'clean\n' | iconv -t UTF-16BE
} >"$d/be.txt"
git_ -C "$d" add .
expect "file scan refuses UTF-16 with a byte-order mark" 1 bash -c "cd '$d' && '$scripts/check-private.sh'"
has "  … little-endian" "le.txt starts with a UTF-16 byte-order mark"
has "  … big-endian" "be.txt starts with a UTF-16 byte-order mark"

d="$tmp/odd-names"
repo "$d"
printf 'clean\n' >"$d/a\\nb.txt"
printf 'clean\n' >"$d/a"$'\n'"b.txt"
printf 'ok\nzorblax\n' >"$d/z.txt"
ln -s target "$d/c"$'\n'"d"
ln -s zorblax "$d/zz"
git_ -C "$d" add .
expect "file scan: a backslash and a newline in names" 1 bash -c "cd '$d' && '$scripts/check-private.sh'"
has "  … names the file and line" "z.txt:2 matches 'zorblax'"
has "  … names the symlink" "zz (symlink)"

passes "a git address" "git${at}github.com:owner/repo.git"

d="$tmp/path-name"
repo "$d"
: >"$d/zorblax.txt"
git_ -C "$d" add .
expect "file scan reads paths" 1 bash -c "cd '$d' && '$scripts/check-private.sh'"
has "  … names the path by position" "tracked path 1"

finish
