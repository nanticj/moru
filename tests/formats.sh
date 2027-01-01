#!/usr/bin/env bash
# Regression tests of .moru/scripts/formats.sh, in a repository of its
# own; uvx is a stub that records its arguments, so no tool is downloaded.
# shellcheck disable=SC2016 # the single-quoted strings are file contents, written as they are
# shellcheck source=lib.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

r="$tmp/repo"
fresh() { # a repository with formatted files of every kind, all committed
  rm -rf "$r"
  mkdir -p "$r/scripts" "$r/docs" "$r/tools"
  cp "$moru"/.moru/scripts/{formats.sh,gate-tool.sh,tool-version.sh,tools.txt,rumdl.toml} "$r/scripts/"
  printf '#!/usr/bin/env bash\nif true; then\n  echo ok\nfi\n' >"$r/scripts/a.sh"
  printf '#!/usr/bin/env bash\necho hook\n' >"$r/scripts/hook"
  printf '# Title\n\nShort prose.\n' >"$r/docs/notes.md"
  printf 'print("ok")\n' >"$r/tools/gen.py"
  printf '/out/\n' >"$r/.gitignore"
  git_ -C "$r" init -q
  git_ -C "$r" add -A
  git_ -C "$r" commit -qm "test: start"
}
formats() { (cd "$r" && scripts/formats.sh "$@"); }

# uvx stub: logs its arguments; fails for the tool UVX_FAIL names (ruff or
# rumdl).
stub="$tmp/stub"
mkdir -p "$stub"
printf '#!/usr/bin/env bash\necho "$*" >>"%s/uvx.log"\n[[ -z "${UVX_FAIL:-}" || " $* " != *" $UVX_FAIL@"* ]]\n' "$tmp" >"$stub/uvx"
chmod +x "$stub/uvx"
export PATH="$stub:$PATH"

fresh
expect "clean repository passes check" 0 formats check
[[ "${out##*$'\n'}" == "formats: check: ok" ]] || fail "  … and says so last" "$out"
expect "clean repository passes lint" 0 formats lint
# --no-force-exclude: a ruff exclude of the repository's own, even with
# force-exclude, would be a skip outside moru.conf. ruff check's --quiet:
# no success line beside rustfmt's step; ruff format keeps its output, or
# a parse error would be hidden.
grep -q '^--quiet ruff@[0-9][0-9.]* format --no-force-exclude --isolated --no-cache --check --diff -- tools/gen.py$' "$tmp/uvx.log" \
  || fail "check runs the pinned ruff format on the Python files" "$(cat "$tmp/uvx.log")"
# --isolated: ruff reads none of the repository's settings files, so its
# own format settings (a line-length) do not change the format.
grep -q ' format .*--isolated' "$tmp/uvx.log" \
  || fail "check formats Python with ruff's defaults, not the repository's settings" "$(cat "$tmp/uvx.log")"
grep -q '^--quiet ruff@[0-9][0-9.]* check --no-force-exclude --quiet -- tools/gen.py$' "$tmp/uvx.log" \
  || fail "lint runs the pinned ruff check on the Python files" "$(cat "$tmp/uvx.log")"
: >"$tmp/uvx.log"
expect "clean repository passes write" 0 formats write
grep -q '^--quiet ruff@[0-9][0-9.]* format --no-force-exclude --isolated --no-cache -- tools/gen.py$' "$tmp/uvx.log" \
  || fail "write runs the pinned ruff format on the Python files" "$(cat "$tmp/uvx.log")"
expect "usage without a mode" 2 formats
expect "an extra argument is refused" 2 formats check extra
nouvx="$(path_without uvx)"
expect "Python files without uvx fail check" 1 env PATH="$nouvx" bash -c "cd '$r' && scripts/formats.sh check"
[[ "$out" == *"uvx (from uv, a machine prerequisite)"* ]] || fail "  … names uvx" "$out"
expect "ruff failure fails check" 1 env UVX_FAIL=ruff bash -c "cd '$r' && scripts/formats.sh check"
[[ "${out##*$'\n'}" == "formats: check: 1 problem(s) (above)" ]] || fail "  … and says so last" "$out"
expect "ruff check failure fails lint" 1 env UVX_FAIL=ruff bash -c "cd '$r' && scripts/formats.sh lint"
rm "$r/tools/gen.py"
: >"$tmp/uvx.log"
expect "no Python files: check passes" 0 formats check
! grep -q ruff "$tmp/uvx.log" || fail "  … without running ruff" "$(cat "$tmp/uvx.log")"
expect "a deleted tracked file is skipped" 0 formats lint
[[ "$out" == "formats: lint: ok" ]] || fail "  … without an error" "$out"

# Files shfmt -f leaves out: hidden ones, and the shebangs of other shells.
fresh
bad='if true; then\n    echo ok\nfi\n'
for f in .hidden.sh .hidden dash envi path ksh.ksh; do
  case "$f" in
    dash) line='#!/bin/dash' ;;
    envi) line='#!/usr/bin/env -i bash' ;;
    path) line='#!/usr/local/bin/bash' ;;
    *) line='#!/usr/bin/env bash' ;;
  esac
  printf '%s\n'"$bad" "$line" >"$r/scripts/$f"
  expect "a shell file shfmt -f leaves out: $f" 1 formats check
  [[ "$out" == *"scripts/$f"* ]] || fail "  … is named" "$out"
  rm "$r/scripts/$f"
done

# Shell: by extension and by shebang; untracked files count, ignored ones do not.
fresh
printf '#!/usr/bin/env bash\nif true; then\n    echo ok\nfi\n' >"$r/scripts/a.sh"
expect "unformatted shell fails check" 1 formats check
[[ "$out" == *"scripts/a.sh"* ]] || fail "  … names the file" "$out"
expect "write formats it" 0 formats write
expect "  … and check passes" 0 formats check
printf '#!/usr/bin/env bash\nif true; then\n    echo ok\nfi\n' >"$r/scripts/hook"
expect "a shell file found by its shebang" 1 formats check
# A shebang shfmt -f does not read as shell, and Python without `.py`, are
# told by the first line.
printf '#!/usr/bin/env -S bash -eu\nif true; then\n    echo ok\nfi\n' >"$r/scripts/hook"
expect "a shell file whose shebang is env -S bash is checked" 1 formats check
[[ "$out" == *"scripts/hook"* ]] || fail "  … names the file" "$out"
printf '#!/usr/bin/env -S bash -eu\necho $1\n' >"$r/scripts/hook"
expect "  … and linted" 1 formats lint
[[ "$out" == *SC2086* ]] || fail "  … shows the finding" "$out"
fresh
printf '#!/usr/bin/env python3\nprint("ok")\n' >"$r/tools/plain"
printf '#!/usr/bin/env -S uv run --offline --quiet python -S\nprint("ok")\n' >"$r/tools/uvrun"
printf '#!/usr/bin/env -S uv run --script\nprint("ok")\n' >"$r/tools/pep723"
printf '#!/usr/bin/env perl\nprint "ok";\n' >"$r/tools/other"
: >"$tmp/uvx.log"
expect "Python files without .py are formatted" 0 formats check
expect "  … and linted" 0 formats lint
for f in tools/plain tools/uvrun tools/pep723; do
  [[ "$(grep -c " -- .*$f" "$tmp/uvx.log")" == 2 ]] || fail "  … $f is given to ruff format and ruff check" "$(cat "$tmp/uvx.log")"
done
! grep -q tools/other "$tmp/uvx.log" || fail "  … a perl script is not" "$(cat "$tmp/uvx.log")"
fresh
printf '#!/usr/bin/env bash\nif true; then\n    echo ok\nfi\n' >"$r/scripts/new.sh"
expect "an untracked shell file is checked" 1 formats check
mkdir -p "$r/out"
mv "$r/scripts/new.sh" "$r/out/"
expect "an ignored shell file is not" 0 formats check
printf '#!/usr/bin/env bash\necho $1\n' >"$r/scripts/a.sh"
expect "a shellcheck finding fails lint" 1 formats lint
[[ "$out" == *SC2086* ]] || fail "  … shows it" "$out"
printf 'disable=all\n' >"$r/.shellcheckrc"
expect "  … a .shellcheckrc does not turn it off" 1 formats lint
rm "$r/.shellcheckrc"
# A shfmt that fails must not leave the shell files unchecked.
brokenshfmt="$tmp/brokenshfmt"
mkdir -p "$brokenshfmt"
printf '#!/bin/sh
[ "$1" = --version ] && echo "$FAKE_SHFMT" && exit 0
echo "shfmt: broken" >&2
exit 127
' >"$brokenshfmt/shfmt"
chmod +x "$brokenshfmt/shfmt"
expect "a missing shfmt stops check" 2 env PATH="$(path_without shfmt)" bash -c "cd '$r' && scripts/formats.sh check"
[[ "$out" == *"needs shfmt "*"shfmt is not installed; run 'just setup'"* ]] || fail "  … and names it" "$out"
expect "shfmt at another version stops check" 2 env FAKE_SHFMT=v3.8.0 PATH="$brokenshfmt:$PATH" bash -c "cd '$r' && scripts/formats.sh check"
[[ "$out" == *"needs shfmt "*"shfmt reports '3.8.0'"* ]] || fail "  … and names both" "$out"
for mode in check lint write; do
  expect "a failing shfmt stops $mode" 2 env FAKE_SHFMT="$(shfmt --version)" PATH="$brokenshfmt:$PATH" bash -c "cd '$r' && scripts/formats.sh $mode"
done
[[ "$out" == *"shfmt could not list the shell files"* ]] || fail "  … says so" "$out"

# Whitespace in every text file; binary and -text files are skipped.
fresh
printf 'key = 1 \n' >"$r/a.toml"
expect "trailing whitespace fails check" 1 formats check
[[ "$out" == *"a.toml: trailing whitespace on line 1"* ]] || fail "  … names the line" "$out"
printf 'key = 1' >"$r/a.toml"
expect "a missing final newline fails check" 1 formats check
[[ "$out" == *"a.toml: no newline at the end"* ]] || fail "  … says so" "$out"
printf 'key = 1 \na = 3\t\nb = 2' >"$r/a.toml"
expect "write fixes both" 0 formats write
[[ "$(cat "$r/a.toml")" == $'key = 1\na = 3\nb = 2' && "$(tail -c1 "$r/a.toml" | od -An -c)" == *'\n'* ]] \
  || fail "  … leaving the content" "$(od -c "$r/a.toml")"
printf 'key = 1 \n' >"$r/a.toml"
expect "write removes trailing whitespace" 0 env -C "$r" scripts/formats.sh write
[[ "$(cat "$r/a.toml")" == 'key = 1' ]] || fail "  … and the file is fixed" "$(od -c "$r/a.toml")"
# A symlink is skipped, and write leaves it a symlink.
printf 'outside \n' >"$tmp/outside.txt"
ln -s "$tmp/outside.txt" "$r/link.txt"
expect "a symlink is skipped by check" 0 formats check
formats write >/dev/null 2>&1
[[ -L "$r/link.txt" && "$(cat "$tmp/outside.txt")" == "outside " ]] || fail "  … and left as it is by write"
rm "$r/link.txt"
# Unusual names: a leading dash, a double quote.
printf 'x \n' >"$r/-dash.md"
expect "a name starting with a dash is checked" 1 formats check
[[ "$out" == *"-dash.md: trailing whitespace"* ]] || fail "  … and named" "$out"
rm -- "$r/-dash.md"
printf 'x \n' >"$r/quo\"te.txt"
expect "a name with a double quote is checked" 1 formats check
[[ "$out" == *'quo"te.txt: trailing whitespace'* ]] || fail "  … and named" "$out"
rm -- "$r/quo\"te.txt"
printf 'a \n%.0s' {1..7} >"$r/many.txt"
expect "many lines with trailing whitespace" 1 formats check
[[ "$out" == *"many.txt: trailing whitespace on line 1,2,3,4,5,… (7 lines)"* ]] || fail "  … names the first and counts" "$out"
rm "$r/many.txt"
# CRLF files are reported as such, and write leaves their bytes alone.
printf 'v = 1\r\nw = 2\r\n' >"$r/crlf.rsp"
expect "a CRLF file fails check" 1 formats check
[[ "$out" == *"crlf.rsp: CRLF line endings"*"-text"* && "$out" != *"crlf.rsp: trailing"* ]] || fail "  … pointing at -text" "$out"
expect "write refuses to strip it" 1 formats write
[[ "$(od -An -c "$r/crlf.rsp")" == *'\r'* ]] || fail "  … and keeps its bytes" "$(od -c "$r/crlf.rsp")"
printf 'v = 1\r\nw = 2' >"$r/crlf.rsp"
cp "$r/crlf.rsp" "$tmp/crlf.orig"
expect "a CRLF file without a final newline" 1 formats check
[[ "$out" != *"crlf.rsp: no newline"* ]] || fail "  … is not sent to 'just fmt'" "$out"
expect "write refuses a CRLF file without a final newline" 1 formats write
cmp -s "$r/crlf.rsp" "$tmp/crlf.orig" || fail "  … and keeps its bytes" "$(od -c "$r/crlf.rsp")"
rm "$r/crlf.rsp"
printf 'bin \x00 ' >"$r/blob.bin"
mkdir -p "$r/vectors"
printf '* -text\n' >"$r/vectors/.gitattributes"
printf 'kept \r\n' >"$r/vectors/v.txt"
expect "binary and -text files are skipped" 0 formats check
# A -text file is never read: a shell script that the formatters would
# show (a secret store's file, security.md) stays out of every output.
printf '#!/bin/sh\nTOKEN=zzsecretzz\n  if [ $x ];then echo $TOKEN; fi\n' >"$r/vectors/env.sh"
for mode in check lint; do
  expect "a -text shell file is skipped ($mode)" 0 formats "$mode"
  [[ "$out" != *zzsecretzz* ]] || fail "  … and its contents are not shown" "$out"
done
# A type stub (.pyi) is Python.
fresh
printf 'x: int\n' >"$r/tools/stub.pyi"
: >"$tmp/uvx.log"
expect "a .pyi file goes to ruff" 0 formats check
grep -qE 'ruff@[0-9.]+ format .* -- .*tools/stub\.pyi' "$tmp/uvx.log" || fail "  … to be formatted" "$(cat "$tmp/uvx.log")"
# Only the .gitattributes files a clone has count: `-text` in
# .git/info/attributes, a user's attributes file or a system one exempts
# nothing.
fresh
printf '# T\n\nx \n' >"$r/docs/local.md"
printf '# T\n\nx \n' >"$r/docs/user.md"
printf 'docs/local.md -text\n' >"$r/.git/info/attributes"
printf 'docs/user.md -text\n' >"$tmp/attributes"
printf '[core]\n\tattributesFile = %s\n' "$tmp/attributes" >"$tmp/attr-gitconfig"
GIT_CONFIG_GLOBAL="$tmp/attr-gitconfig" expect "-text outside the committed .gitattributes files exempts nothing" 1 formats check
[[ "$out" == *"docs/local.md: trailing whitespace"* && "$out" == *"docs/user.md: trailing whitespace"* ]] || fail "  … names both" "$out"

# Markdown and llms.txt: rumdl, pinned, with the rumdl.toml beside the
# script, given exactly the Markdown files -moru-width does not exempt, those
# moru-width=own marks without its width rule; its reading of Markdown is
# tested with the real rumdl in release/rumdl.sh.
fresh
printf '# T\n' >"$r/llms.txt"
mkdir -p "$r/note"
printf '# T\n' >"$r/note/page.md"
mkdir -p "$r/own"
printf '# T\n' >"$r/own/page.md"
printf 'note/** -moru-width\nown/** moru-width=own\n' >>"$r/.gitattributes"
: >"$tmp/uvx.log"
expect "check runs the pinned rumdl on the Markdown files" 0 formats check
args="$(grep rumdl "$tmp/uvx.log" | grep -v -e ' --disable ')"
call='^--quiet rumdl@[0-9.]+ check --quiet --config /.*/scripts/rumdl\.toml --no-cache --deny-config-warnings --output-format concise -- '
[[ "$args" =~ $call && " $args " == *" docs/notes.md "* && " $args " == *" llms.txt "* && "$args" != *note/page.md* && "$args" != *own/page.md* ]] \
  || fail "  … with its own rumdl.toml, -moru-width and moru-width=own paths left out" "$(cat "$tmp/uvx.log")"
grep -qE -e '^--quiet rumdl@[0-9.]+ check --quiet --config /.*/scripts/rumdl\.toml --no-cache --deny-config-warnings --output-format concise --disable MD013 -- own/page\.md$' "$tmp/uvx.log" \
  || fail "  … and the moru-width=own paths alone without the width rule" "$(cat "$tmp/uvx.log")"
rm "$r/tools/gen.py"
expect "a rumdl failure fails check" 1 env UVX_FAIL=rumdl bash -c "cd '$r' && scripts/formats.sh check"
[[ "$out" == *"rumdl found prose lines over 80 characters or headings"* ]] || fail "  … names rumdl" "$out"
printf '# T\n\nText.\n<!-- markdownlint-disable MD013 -->\n' >"$r/docs/notes.md"
expect "a markdownlint comment that turns rules off is refused" 1 formats check
[[ "$out" == *"docs/notes.md: line 4: a markdownlint, rumdl or prettier-ignore comment"* ]] || fail "  … names its line" "$out"
printf '# T\n\n<!--\n  rumdl-disable-file\n-->\n' >"$r/docs/notes.md"
expect "  … also a rumdl one that starts the line after <!--" 1 formats check
printf '# T\n\n<!-- prettier-ignore -->\nText.\n' >"$r/docs/notes.md"
expect "  … also a prettier-ignore one, which rumdl obeys" 1 formats check
printf '# T\n\nA markdownlint-disable comment is not used here.\n' >"$r/docs/notes.md"
expect "  … but prose that names one passes" 0 formats check
printf '# T\n\n<!-- rumdl-disable MD003 -->\n' >"$r/own/page.md"
expect "  … also in a moru-width=own page, which rumdl still checks" 1 formats check
printf '# T\n' >"$r/own/page.md"
printf '# T\n\nx \n' >"$r/note/page.md"
expect "-moru-width: trailing whitespace still fails" 1 formats check

# shfmt -f drops what a .editorconfig `ignore` matches; the key is refused.
fresh
printf '[tools/**]\nignore = true\n' >"$r/.editorconfig"
expect "an .editorconfig ignore key is refused" 1 formats check
[[ "$out" == *".editorconfig: line 2: an \`ignore\` key"* ]] || fail "  … names its line" "$out"
printf '[tools/**]\nIGNORE:true\n' >"$r/.editorconfig"
expect "  … in any case, with a colon" 1 formats check
printf '[*.ignore]\nignore = false\nignore_case = true\n' >"$r/.editorconfig"
expect "  … but not one that is false, or another key" 0 formats check
printf '[tools/**]\nignore = true\n' >"$r/.editorconfig"
for mode in lint write; do
  expect "  … also by $mode" 1 formats "$mode"
done

# Rust: every file, also one no crate reaches, with the edition of the
# root rustfmt.toml; without one (not a Rust repository), none.
fresh
mkdir -p "$r/fixtures"
# `async fn` parses only from the 2018 edition on.
printf 'async fn  f( ) {}\n' >"$r/fixtures/loose.rs"
expect "Rust: without rustfmt.toml, no file is formatted" 0 formats check
cp "$moru/.moru/templates/rustfmt.toml" "$r/"
expect "Rust: a file outside every crate fails check" 1 formats check
[[ "$out" == *"rustfmt failed"* ]] || fail "  … says so" "$out"
expect "  … write formats it" 0 formats write
expect "  … then check passes" 0 formats check
printf 'async fn  f( ) {}\n' >"$r/fixtures/loose.rs"
printf 'disable_all_formatting = true\n' >"$r/fixtures/.rustfmt.toml"
expect "Rust: a nested .rustfmt.toml does not replace the root one" 1 formats check
rm "$r/fixtures/.rustfmt.toml"
# `just fmt <file>` (formats.sh file <path>) leaves a -text file as it is.
printf 'async fn  f( ) {}\n' >"$r/fixtures/kept.rs"
printf 'kept.rs -text\n' >"$r/fixtures/.gitattributes"
cp "$r/fixtures/kept.rs" "$tmp/kept.rs"
expect "file: a -text Rust file is left as it is" 0 formats file fixtures/kept.rs
cmp -s "$r/fixtures/kept.rs" "$tmp/kept.rs" || fail "  … its bytes kept" "$(cat "$r/fixtures/kept.rs")"
expect "  … and another Rust file named is formatted" 0 formats file fixtures/loose.rs
grep -q '^async fn f() {}$' "$r/fixtures/loose.rs" || fail "  … formats it" "$(cat "$r/fixtures/loose.rs")"
expect "file: a path that is no file is refused" 2 formats file fixtures/no-such.rs
[[ "$out" == *"'fixtures/no-such.rs' is no file"* ]] || fail "  … says so" "$out"

# A repository without shell files (the script run from outside it).
rm -rf "$r"
mkdir -p "$r"
printf '# T\n' >"$r/a.md"
git_ -C "$r" init -q
for mode in check lint write; do
  expect "no shell files: $mode passes" 0 bash -c "cd '$r' && '$moru/.moru/scripts/formats.sh' $mode"
done
# A text file that is not UTF-8 is still checked for whitespace.
printf 'caf\xe9 \n' >"$r/latin1.txt"
expect "trailing whitespace in a non-UTF-8 file" 1 bash -c "cd '$r' && '$moru/.moru/scripts/formats.sh' check"

# A failed listing stops the run.
fresh
expect "a failed git ls-files" 2 env PATH="$failgit:$PATH" FAIL_GIT=ls-files bash -c "cd '$r' && scripts/formats.sh check"
[[ "$out" == *"cannot list the repository's files"* ]] || fail "  … says so" "$out"

finish
