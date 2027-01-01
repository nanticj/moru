#!/usr/bin/env bash
# Regression tests of the prose width and heading checks of
# .moru/scripts/formats.sh with the real rumdl and .moru/scripts/rumdl.toml
# (.moru/rules/style.md#formats). uvx downloads the pinned rumdl on first use:
# release tier (.moru/rules/testing.md, *Two tiers*). tests/formats.sh checks how
# rumdl is called, with a stub.
# shellcheck disable=SC2016 # the single-quoted strings are file contents, written as they are
# shellcheck source=../lib.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib.sh"

r="$tmp/repo"
formats() { (cd "$r" && scripts/formats.sh check); }
rm -rf "$r"
mkdir -p "$r/scripts" "$r/docs"
cp "$moru"/.moru/scripts/{formats.sh,gate-tool.sh,tool-version.sh,tools.txt,rumdl.toml} "$r/scripts/"
printf '# Title\n\nShort prose.\n' >"$r/docs/notes.md"
git_ -C "$r" init -q
git_ -C "$r" add -A
git_ -C "$r" commit -qm "test: start"
page() { { printf '# T\n\n' && printf '%s\n' "$@"; } >"$r/docs/notes.md"; }
words() { # <word> <count>: the word that many times, spaced
  local w="" i
  for ((i = 0; i < $2; i++)); do w+="$1 "; done
  echo "${w% }"
}

long="$(words word 16) x" # 81 characters
page "$long"
expect "a long prose line fails check" 1 formats
[[ "$out" == *"docs/notes.md:3:"*"Line length 81 exceeds 80"* ]] || fail "  … names it" "$out"
# The last word alone crossing the limit still counts (stern).
page "$(words word 15) longerword"
expect "a line whose last word crosses the limit fails" 1 formats
printf '# T\n\n%s\n' "$long" >"$r/llms.txt"
page "Short."
expect "llms.txt is checked" 1 formats
rm "$r/llms.txt"
url="https://example.com/$(printf 'y%.0s' {1..80})"
page "| $long |" "|---|" "" "See [the guide]($url) for more." "" "[x]: $url" "" "$url" "" \
  "<!-- $long -->" "" "<!--" "$long" "-->" "" '```text' "$long" '```' "" \
  "$(words 한국어 19)"
expect "tables, links, link definitions, a URL alone, comments, code and Hangul pass" 0 formats
# The other lines the rule lets run long (.moru/rules/style.md#formats).
page "Text." "" "    $long" "" "<div>" "$long" "</div>" "" "[$long]($url)" "" "$url $long" "" \
  "- [$long](b)" "" "- <$url>" "" "$(printf 'z%.0s' {1..90})"
expect "indented code, HTML blocks, a link line, a URL-led line and one word pass" 0 formats
printf -- '---\ntitle: %s\n---\n\n# T\n' "$long" >"$r/docs/notes.md"
expect "front matter passes" 0 formats
page "See $url"
expect "text before a URL fails" 1 formats
page "- $url"
expect "a bare URL in a list item fails" 1 formats
page "See [$(words word 16)](b)"
expect "text beside a link fails" 1 formats
page "Text." "" "# $long"
expect "a long heading fails" 1 formats
page "$(words 한국어 21)"
expect "a Hangul line is counted in characters" 1 formats
page "[^1]: $long"
expect "a footnote definition is prose" 1 formats
# Fences as CommonMark reads them: one in a nested list item is code; a
# fence line shown inside a fence does not close it.
page "- a" "  - b" "" '    ```sh' "    $long" '    ```'
expect "a fence in a nested list item is code" 0 formats
page '```md' "- a" "" '    ```sh' "    x" '    ```' '```' "" "$long"
expect "a fence line indented inside a fence does not close it" 1 formats
[[ "$out" == *"docs/notes.md:11:"* ]] || fail "  … prose after the fence is checked" "$out"
page '````md' '```' '````' "$long"
expect "a four-backtick fence ends only on four" 1 formats
[[ "$out" == *"docs/notes.md:6:"* ]] || fail "  … prose after it is checked" "$out"
# A heading is an ATX line (.moru/rules/style.md#formats): an underlined
# one, in a list item too, or one with closing `#`s is refused.
page "Title" "-----"
expect "an underlined heading is refused" 1 formats
[[ "$out" == *"docs/notes.md:3:"*"[MD003]"* ]] || fail "  … names it" "$out"
page "Title" "====="
expect "  … also with =" 1 formats
page "- a" "" "  Title" "  -----"
expect "  … also in a list item" 1 formats
page "## Title ##"
expect "a heading with closing #s is refused" 1 formats
page "Text." "" "---" "" "## Title"
expect "a thematic break and an ATX heading pass" 0 formats
mkdir -p "$r/own"
printf '# T\n\n%s\n\nTitle\n-----\n' "$long" >"$r/own/page.md"
printf 'own/** moru-width=own\n' >"$r/.gitattributes"
expect "moru-width=own: an underlined heading is refused" 1 formats
[[ "$out" == *"own/page.md:5:"*"[MD003]"* && "$out" != *"own/page.md:3:"* ]] || fail "  … and a long line is not" "$out"
printf '# T\n\n%s\n' "$long" >"$r/own/page.md"
page "Short."
expect "  … which passes without it" 0 formats
rm -r "$r/own" "$r/.gitattributes"
# A repository's own rumdl configuration exempts nothing.
printf '[MD013]\nline-length = 200\n' >"$r/.rumdl.toml"
page "$long"
expect "a repository's own rumdl.toml is not read" 1 formats
rm "$r/.rumdl.toml"
[[ ! -e "$r/.rumdl_cache" ]] || fail "rumdl leaves no cache in the repository" "$(ls -a "$r")"

finish
