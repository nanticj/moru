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
expect "skip = private: commit-msg still checks the subject" nonzero git -C "$d" commit -q --allow-empty -m 'bad subject'
expect "skip = private: commit-msg still checks the message" nonzero git -C "$d" commit -q --allow-empty -m 'feat: x' -m "see $mail"
expect "skip = private: pre-push lets the commits out" 0 git -C "$d" push -q origin develop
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
