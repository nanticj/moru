#!/usr/bin/env bash
# Regression tests of the member checks on crates and dependencies
# (check-structure, check-deps, the per-crate lint and test runs) and the
# shared cargo-deny policy, on a member generated from this working tree by
# new-member.sh.
# shellcheck source=shared/member.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/member.sh"

fresh plain
expect "skeleton passes check-structure" 0 run .moru/scripts/check-structure.py
expect "skeleton passes check-version" 0 run .moru/scripts/check-version.py
expect "skeleton passes check-size" 0 run .moru/scripts/check-size.py
expect "skeleton passes check-deps" 0 run .moru/scripts/check-deps.py
fresh depserr
mv "$m/scripts/allowed-deps.txt" "$tmp/allowed-deps.txt.saved" && mkdir "$m/scripts/allowed-deps.txt"
expect "check-deps: an allow-list that cannot be read" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"scripts/allowed-deps.txt: cannot be read (Is a directory)"* && "$out" != *Traceback* ]] \
  || fail "  … says so in one line" "$out"
rmdir "$m/scripts/allowed-deps.txt" && mv "$tmp/allowed-deps.txt.saved" "$m/scripts/allowed-deps.txt"
# Without cargo on PATH: uv, which runs the script, and the system tools
# (git, and a system Python uv may use). A cargo installed there (a
# distribution's package) cannot be left out, so the cases are skipped.
no_cargo="$tmp/no-cargo-bin:/usr/bin:/bin"
mkdir -p "$tmp/no-cargo-bin" && ln -sf "$(command -v uv)" "$tmp/no-cargo-bin/uv"
if PATH="$no_cargo" command -v cargo >/dev/null; then
  skip "the checks without cargo" "cargo is installed in /usr/bin or /bin"
else
  expect "check-deps without cargo" 1 run env PATH="$no_cargo" .moru/scripts/check-deps.py
  [[ "$out" == *"cannot run cargo"* && "$out" == *"cargo metadata failed"* && "$out" != *Traceback* ]] \
    || fail "  … says so" "$out"
  expect "check-structure without cargo" 1 run env PATH="$no_cargo" .moru/scripts/check-structure.py
  [[ "$out" == *"cannot run cargo"* && "$out" != *Traceback* ]] || fail "  … says so" "$out"
fi
expect "skeleton passes cargo deny (bans, licenses, sources)" 0 \
  run cargo deny --offline --locked check bans licenses sources

# The llms.txt description may wrap over several '> ' lines.
fresh wrapped
W="$(fold -s -w 40 <<<"$desc" | sed 's/ *$//; s/^/> /')" \
  awk '/^> / { if (!state) { print ENVIRON["W"]; state = 1 } if (state == 1) next } state == 1 { state = 2 } { print }' \
  "$m/llms.txt" >"$m/llms.new" && mv "$m/llms.new" "$m/llms.txt"
(($(grep -c '^> ' "$m/llms.txt") > 2)) || fail "test setup: llms.txt description did not wrap"
expect "wrapped llms.txt description" 0 run .moru/scripts/check-structure.py

fresh dotgit
sed -i -E 's|^(repository = "[^"]*)"$|\1.git"|' "$m/Cargo.toml"
expect "repository URL ending in .git" 0 run .moru/scripts/check-structure.py

fresh nolints
sed -i '/^\[lints\]$/,/^workspace = true$/d' "$m/crates/moru-test/Cargo.toml"
expect "crate without [lints] workspace = true" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"needs 'workspace = true' under '[lints]'"* ]] || fail "missing lints message" "$out"

# A trailing comment is allowed; other spellings are refused.
fresh lintsforms
sed -i 's/^workspace = true$/workspace = true # shared/' "$m/crates/moru-test/Cargo.toml"
expect "[lints] workspace = true with a comment" 0 run .moru/scripts/check-structure.py

# crates/ itself is not a crate directory.
fresh cratesroot
crate_toml "$m/crates" cratesroot
: >"$m/crates/src/lib.rs"
member_add "$m" crates
run cargo generate-lockfile --offline --quiet
expect "a crate at crates/Cargo.toml" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"workspace member crates/Cargo.toml must be a crate at crates/<name>/Cargo.toml"* ]] || fail "  … names it" "$out"

# A vendored crate inside the repository joins the workspace on its own; it
# is neither a crate of this repository nor exempt from the allow-list.
fresh vendored
mkdir -p "$m/vendor/foo/src"
printf '[package]\nname = "foo"\nversion = "1.0.0"\nedition = "2024"\n' >"$m/vendor/foo/Cargo.toml"
: >"$m/vendor/foo/src/lib.rs"
sed -i 's|^\[dependencies\]$|[dependencies]\nfoo = { path = "../../vendor/foo", version = "1.0.0" }|' \
  "$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "vendored crate not on the allow-list" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"'foo' (all-features) is not in scripts/allowed-deps.txt"* ]] || fail "vendored crate named" "$out"
expect "vendored crate outside crates/" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"vendor/foo/Cargo.toml must be a crate at crates/"* ]] || fail "member outside crates/ named" "$out"

# A path crate under crates/ that the workspace excludes is not one of the
# repository's crates: it needs the allow-list.
fresh excluded
mkdir -p "$m/crates/vendor/foo/src"
printf '[package]\nname = "foo"\nversion = "1.0.0"\nedition = "2024"\n' >"$m/crates/vendor/foo/Cargo.toml"
: >"$m/crates/vendor/foo/src/lib.rs"
sed -i 's|^members = \[$|exclude = ["crates/vendor"]\nmembers = [|' "$m/Cargo.toml"
sed -i 's|^\[dependencies\]$|[dependencies]\nfoo = { path = "../vendor/foo", version = "1.0.0", optional = true }|' \
  "$m/crates/moru-test/Cargo.toml"
sed -i 's/^default = \[\]$/&\nfoo = ["dep:foo"]/' "$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "excluded crate under crates/ not on the allow-list" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"'foo' (all-features) is not in"* ]] || fail "excluded crate named" "$out"

# A member nested deeper than crates/<name>/.
fresh nested
mkdir -p "$m/crates/group/inner/src"
printf '[package]\nname = "inner"\nversion = "0.1.0"\nedition = "2024"\n\n[lints]\nworkspace = true\n' \
  >"$m/crates/group/inner/Cargo.toml"
printf '//! Inner.\n' >"$m/crates/group/inner/src/lib.rs"
member_add "$m" crates/group/inner
run cargo generate-lockfile --offline --quiet
expect "member nested under crates/" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"crates/group/inner/Cargo.toml must be a crate at crates/<name>/"* ]] || fail "nested member named" "$out"
# crates = grouped (private Rust repositories): one group directory is the
# repository's own crate, for check-structure and check-deps alike.
expect "crates = grouped in a public repository is refused" 2 bash -c "cd '$m' && printf 'crates = grouped\n' >>moru.conf && .moru/scripts/check-structure.py"
sed -i 's/^crates = grouped$/visibility = private\ncrates = grouped/' "$m/moru.conf"
for c in "$m"/crates/*/Cargo.toml "$m"/crates/*/*/Cargo.toml; do
  [[ -f "$c" ]] && sed -i 's/^\[package\]$/[package]\npublish = false/' "$c"
done
sed -i 's|^\[dependencies\]$|[dependencies]\ninner = { path = "../group/inner", version = "0.1.0", optional = true }|' \
  "$m/crates/moru-test/Cargo.toml"
sed -i 's/^default = \[\]$/&\ninner = ["dep:inner"]/' "$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "crates = grouped: a crate in a group passes check-structure" 0 run .moru/scripts/check-structure.py
expect "crates = grouped: a crate in a group is not external" 0 run .moru/scripts/check-deps.py
sed -i '/^crates = grouped$/d' "$m/moru.conf"
expect "flat: the same crate is external" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"'inner'"* ]] || fail "  … names it" "$out"

# A dependency only aarch64 builds is checked on any host.
fresh aarch64
mkdir -p "$tmp/ext/bar/src"
printf '[package]\nname = "bar"\nversion = "1.0.0"\nedition = "2024"\n' >"$tmp/ext/bar/Cargo.toml"
: >"$tmp/ext/bar/src/lib.rs"
printf '\n[target.%s.dependencies]\nbar = { path = "%s", version = "1.0.0" }\n' \
  "'cfg(target_arch = \"aarch64\")'" "$tmp/ext/bar" >>"$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "aarch64-only dependency in the default build" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"'bar' is in the default build"* ]] || fail "aarch64-only dependency named" "$out"
sed -i "s/cfg(target_arch = \"aarch64\")/cfg(target_env = \"musl\")/" "$m/crates/moru-test/Cargo.toml"
expect "musl-only dependency in the default build" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"'bar' is in the default build"* ]] || fail "  … is named" "$out"

# The default build takes no external crate, allow-listed or not; behind a
# feature, the allow-list decides.
fresh defaultdep
printf '\n[dependencies.bar]\npath = "%s"\nversion = "1.0.0"\n' "$tmp/ext/bar" >>"$m/crates/moru-test/Cargo.toml"
printf 'bar\r\n' >>"$m/scripts/allowed-deps.txt"
run cargo generate-lockfile --offline --quiet
expect "allow-listed crate in the default build" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"'bar' is in the default build"* ]] || fail "default-build crate named" "$out"
printf 'skip = deps-default  # bar is needed by default\n' >>"$m/moru.conf"
expect "skip = deps-default lets an allow-listed crate into the default build" 0 run .moru/scripts/check-deps.py
[[ "$out" == *"deps-default skipped (moru.conf: bar is needed by default)"* ]] || fail "  … and says so" "$out"
sed -i '/^skip = deps-default/d' "$m/moru.conf"
echo 'optional = true' >>"$m/crates/moru-test/Cargo.toml"
sed -i 's/^default = \[\]$/&\nbar = ["dep:bar"]/' "$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "allow-listed crate behind a feature (CRLF allow-list)" 0 run .moru/scripts/check-deps.py
printf 'gone  # removed from Cargo.toml
' >>"$m/scripts/allowed-deps.txt"
expect "check-deps: an allow-listed crate no build reaches" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"'gone' reaches no shipped build"* && "$out" != *"'bar'"* ]] || fail "  … names only it" "$out"
sed -i '/^gone /d' "$m/scripts/allowed-deps.txt"
# A line whose first field is no crate name is malformed, not a crate no
# build reaches.
cp "$m/scripts/allowed-deps.txt" "$tmp/allowed-deps.txt.ok"
sed -i 's/^bar\r$/bar# reason\r/' "$m/scripts/allowed-deps.txt"
expect "check-deps: an allow-list line with '#' against the name is malformed" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"allowed-deps.txt:"*": malformed line: 'bar#' is not a crate name"* && "$out" != *"reaches no shipped build"* ]] \
  || fail "  … says so" "$out"
# A byte-order mark an editor writes at the start of the file is not part
# of the first line.
{ printf '\xef\xbb\xbfbar\n' && grep -v '^bar' "$tmp/allowed-deps.txt.ok"; } >"$m/scripts/allowed-deps.txt"
expect "check-deps: an allow-list that starts with a byte-order mark" 0 run .moru/scripts/check-deps.py
cp "$tmp/allowed-deps.txt.ok" "$m/scripts/allowed-deps.txt"
# A lock file cargo would have to change makes `cargo tree --locked` fail:
# the check fails rather than read an empty tree.
mkdir -p "$tmp/ext/baz/src"
printf '[package]\nname = "baz"\nversion = "1.0.0"\nedition = "2024"\n' >"$tmp/ext/baz/Cargo.toml"
: >"$tmp/ext/baz/src/lib.rs"
sed -i 's|^\[dependencies.bar\]$|[dependencies.baz]\npath = "'"$tmp"'/ext/baz"\noptional = true\n\n&|; s/^default = \[\]$/&\nbaz = ["dep:baz"]/' \
  "$m/crates/moru-test/Cargo.toml"
expect "check-deps fails when cargo tree fails" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"cargo tree failed"* ]] || fail "cargo tree failure reported" "$out"

# Build dependencies are shipped: they run on the machine that builds.
fresh builddep
printf 'fn main() {}\n' >"$m/crates/moru-test/build.rs"
printf '\n[build-dependencies.bar]\npath = "%s"\nversion = "1.0.0"\n' "$tmp/ext/bar" >>"$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "check-deps: a build-dependency in the default build" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"'bar' is in the default build"* ]] || fail "  … names it" "$out"

# cargo-metadata.py: input that is not cargo's metadata exits 2 with one
# line, whatever value stands where a string is expected.
expect "cargo-metadata: a source that is not a string" 2 bash -c \
  "printf '{\"packages\":[{\"dependencies\":[{\"name\":\"x\",\"req\":\"1\",\"kind\":null,\"source\":1}]}]}' | '$base/.moru/scripts/cargo-metadata.py' direct-deps"
[[ "$out" == *"the input is not cargo's metadata"* ]] || fail "  … says so" "$out"

# One level-1 heading per document, code blocks aside.
fresh titles
fence='```'
sed -i "s/^## Scope\$/${fence}sh\n# a shell comment\n${fence}\n\n&/" "$m/README.md"
expect "'#' line in a code block is not a title" 0 run .moru/scripts/check-structure.py
sed -i 's/^## Scope$/# Second title\n\n&/' "$m/README.md"
sed -i 's/^## Start here$/# Other title\n\n&/' "$m/llms.txt"
expect "second level-1 heading" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"README.md: needs exactly one '# ' heading"*"llms.txt: needs exactly one '# ' heading"* ]] || fail "second title named" "$out"

# A workspace test helper as a version-less path dev-dependency.
fresh helper
crate_toml "$m/crates/helper" helper $'license = "MIT OR Apache-2.0"\n'
printf '//! Test helper.\n' >"$m/crates/helper/src/lib.rs"
member_add "$m" crates/helper
printf '\n[dev-dependencies]\nhelper = { path = "../helper" }\n' >>"$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "helper crate under crates/" 0 run .moru/scripts/check-structure.py
# A test helper (an unpublished library used only as a dev-dependency) is
# not shipped: its own dependencies are not in a shipped build.
cp -a "$m" "$tmp/helper.ok"
printf '\n[dependencies.bar]\npath = "%s"\nversion = "1.0.0"\n' "$tmp/ext/bar" >>"$m/crates/helper/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "check-deps: a test helper's dependency needs no allow-list" 0 run .moru/scripts/check-deps.py
printf 'fn main() {}\n' >"$m/crates/helper/src/main.rs"
expect "  … unless the helper has a binary" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"'bar' is in the default build"* ]] || fail "  … names it" "$out"
rm "$m/crates/helper/src/main.rs"
sed -i '/^helper = { path = "..\/helper" }$/d' "$m/crates/moru-test/Cargo.toml"
sed -i 's|^\[dependencies\]$|&\nhelper = { path = "../helper", version = "0.1.0" }|' "$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "  … unless a crate depends on it as a normal dependency" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"'bar' is in the default build"* ]] || fail "  … names it" "$out"
rm -rf "$m" && cp -a "$tmp/helper.ok" "$m"
# A helper that only another test helper depends on is not shipped either;
# one a shipped crate reaches through another member is.
printf '\n[dependencies.bar]\npath = "%s"\nversion = "1.0.0"\n' "$tmp/ext/bar" >>"$m/crates/helper/Cargo.toml"
crate_toml "$m/crates/helper2" helper2 $'license = "MIT OR Apache-2.0"\n\n[dependencies]\nhelper = { path = "../helper" }\n'
printf '//! Test helper.\n' >"$m/crates/helper2/src/lib.rs"
member_add "$m" crates/helper2
sed -i 's|^helper = { path = "../helper" }$|&\nhelper2 = { path = "../helper2" }|' "$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "check-deps: a helper only another test helper depends on is not shipped" 0 run .moru/scripts/check-deps.py
sed -i '/^helper2 = { path = "..\/helper2" }$/d' "$m/crates/moru-test/Cargo.toml"
sed -i 's|^\[dependencies\]$|&\nhelper2 = { path = "../helper2", version = "0.1.0" }|' "$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "  … unless a shipped crate reaches it through another member" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"'bar' is in the default build"* ]] || fail "  … names it" "$out"
rm -rf "$m" && cp -a "$tmp/helper.ok" "$m"
# A helper built for linking from outside Rust (cdylib, staticlib) is
# shipped, whoever depends on it.
printf '\n[dependencies.bar]\npath = "%s"\nversion = "1.0.0"\n' "$tmp/ext/bar" >>"$m/crates/helper/Cargo.toml"
sed -i 's/^\[lints\]$/[lib]\ncrate-type = ["cdylib"]\n\n&/' "$m/crates/helper/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "check-deps: an unpublished cdylib used as a dev-dependency is shipped" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"'bar' is in the default build"* ]] || fail "  … names its dependency" "$out"
rm -rf "$m" && cp -a "$tmp/helper.ok" "$m"
# A crate's dev-dependency on itself (its tests with features) makes it no
# test helper.
mkdir -p "$m/crates/tool/src"
printf '[package]\nname = "tool"\nversion = "0.1.0"\nedition = "2024"\npublish = false\nlicense = "MIT OR Apache-2.0"\n\n[features]\nextra = []\n\n[dependencies.bar]\npath = "%s"\nversion = "1.0.0"\n\n[dev-dependencies]\ntool = { path = ".", features = ["extra"] }\n\n[lints]\nworkspace = true\n' \
  "$tmp/ext/bar" >"$m/crates/tool/Cargo.toml"
printf '//! A tool.\n' >"$m/crates/tool/src/lib.rs"
member_add "$m" crates/tool
run cargo generate-lockfile --offline --quiet
expect "check-deps: an unpublished crate with a dev-dependency on itself is checked" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"'bar' is in the default build"* ]] || fail "  … names its dependency" "$out"
rm -rf "$m" && cp -a "$tmp/helper.ok" "$m"
# In a private repository every crate is publish = false, so none is a test
# helper: a library a sibling has as a dev-dependency, or that has itself
# as one, is checked, and an allow-list line for its dependency is used.
printf '\n[dependencies.bar]\npath = "%s"\nversion = "1.0.0"\noptional = true\n\n[features]\nbar = ["dep:bar"]\n' \
  "$tmp/ext/bar" >>"$m/crates/helper/Cargo.toml"
echo 'visibility = private' >>"$m/moru.conf"
sed -i 's/^\[package\]$/&\npublish = false/' "$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "check-deps: in a private repository a library a sibling tests with is checked" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"'bar' (all-features) is not in scripts/allowed-deps.txt"* ]] || fail "  … names its dependency" "$out"
printf 'bar  # helper\n' >>"$m/scripts/allowed-deps.txt"
expect "  … and its allow-list line is used" 0 run .moru/scripts/check-deps.py
sed -i '/^helper = { path = "..\/helper" }$/d' "$m/crates/moru-test/Cargo.toml"
printf '\n[dev-dependencies]\nhelper = { path = ".", features = ["bar"] }\n' >>"$m/crates/helper/Cargo.toml"
sed -i '/^bar  # helper$/d' "$m/scripts/allowed-deps.txt"
run cargo generate-lockfile --offline --quiet
expect "  … and so is one with a dev-dependency on itself" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"'bar' (all-features) is not in scripts/allowed-deps.txt"* ]] || fail "  … names its dependency" "$out"
rm -rf "$m" && cp -a "$tmp/helper.ok" "$m"
# A private library-only repository: every crate is unpublished, none a
# test helper, so its dependencies are still checked.
fresh privlib
echo 'visibility = private' >>"$m/moru.conf"
sed -i 's/^\[package\]$/&\npublish = false/' "$m/crates/moru-test/Cargo.toml"
printf '\n[dependencies.bar]\npath = "%s"\nversion = "1.0.0"\noptional = true\n' "$tmp/ext/bar" >>"$m/crates/moru-test/Cargo.toml"
sed -i 's/^default = \[\]$/&\nbar = ["dep:bar"]/' "$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "check-deps: a private library-only repository is still checked" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"'bar' (all-features) is not in scripts/allowed-deps.txt"* ]] || fail "  … names it" "$out"
expect "path dev-dependency allowed by cargo deny" 0 run cargo deny --offline --locked check bans
# The form check-moru allows after the region is one cargo-deny reads.
printf '\n[[advisories.ignore]]\nid = "RUSTSEC-2020-0159"\nreason = "test"\n' >>"$m/deny.toml"
expect "cargo deny reads an advisory ignore after the region" 0 run cargo deny --offline --locked check bans

# More published crates: moru-test-<part>, on the workspace version, each
# with its own description in its manifest and crate root.
fresh parts
mkdir -p "$m/crates/moru-test-io/src"
printf '[package]\nname = "moru-test-io"\ndescription = "Transport for the test member."\nversion.workspace = true\nrust-version.workspace = true\nedition.workspace = true\nlicense.workspace = true\n\n[lints]\nworkspace = true\n' \
  >"$m/crates/moru-test-io/Cargo.toml"
printf '//! # moru-test-io\n//!\n//! Transport for the test member.\n' >"$m/crates/moru-test-io/src/lib.rs"
member_add "$m" crates/moru-test-io
run cargo generate-lockfile --offline --quiet
expect "a second published crate moru-test-io" 0 run .moru/scripts/check-structure.py
cp -a "$m" "$tmp/parts.ok"
sed -i 's|^//! Transport for the test member\.$|//! Other text.|' "$m/crates/moru-test-io/src/lib.rs"
expect "  … with a crate root that states another description" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"crates/moru-test-io/src/lib.rs: description differs from crates/moru-test-io/Cargo.toml"* ]] \
  || fail "  … names both files" "$out"
rm -rf "$m" && cp -a "$tmp/parts.ok" "$m"
sed -i 's/Transport for the test member\./Transport. Two sentences./' \
  "$m/crates/moru-test-io/Cargo.toml" "$m/crates/moru-test-io/src/lib.rs"
expect "  … with two sentences" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"crates/moru-test-io/Cargo.toml: the description must be one sentence"* ]] || fail "  … says so" "$out"
rm -rf "$m" && cp -a "$tmp/parts.ok" "$m"
sed -i 's/Transport for the test member\./Transport for the test member/' \
  "$m/crates/moru-test-io/Cargo.toml" "$m/crates/moru-test-io/src/lib.rs"
expect "  … without its final period" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"crates/moru-test-io/Cargo.toml: the description must be one sentence ending in '.'"* ]] || fail "  … says so" "$out"
rm -rf "$m" && cp -a "$tmp/parts.ok" "$m"
sed -i 's/^version.workspace = true$/version = "0.1.0"/' "$m/crates/moru-test-io/Cargo.toml"
expect "  … with a version of its own" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"crates/moru-test-io/Cargo.toml: needs 'version.workspace = true'"* ]] || fail "  … says so" "$out"
rm -rf "$m" && cp -a "$tmp/parts.ok" "$m"
sed -i 's/^rust-version.workspace = true$/rust-version = "1.89"/' "$m/crates/moru-test-io/Cargo.toml"
expect "  … with an MSRV of its own" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"crates/moru-test-io/Cargo.toml: needs 'rust-version.workspace = true'"* ]] || fail "  … says so" "$out"
rm -rf "$m" && cp -a "$tmp/parts.ok" "$m"
sed -i 's/^name = "moru-test-io"$/name = "moru-testio"/' "$m/crates/moru-test-io/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "  … named outside moru-test-<part>" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"a published crate is named 'moru-test' or 'moru-test-<part>' (got: 'moru-testio')"* ]] \
  || fail "  … names it" "$out"
sed -i 's/^\[package\]$/[package]\npublish = false/' "$m/crates/moru-test-io/Cargo.toml"
expect "  … any name when it is not published" 0 run .moru/scripts/check-structure.py
rm -rf "$m" && cp -a "$tmp/parts.ok" "$m"
mv "$m/crates/moru-test-io" "$m/crates/io"
sed -i 's|"crates/moru-test-io"|"crates/io"|' "$m/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "  … in a directory of another name" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"crates/io/Cargo.toml: a published crate lives at crates/moru-test-io/"* ]] || fail "  … names both" "$out"
rm -rf "$m" && cp -a "$tmp/parts.ok" "$m"
sed -i 's/^\[lints\]$/[lib]\nproc-macro = true\n\n&/' "$m/crates/moru-test-io/Cargo.toml"
sed -i 's|^//! Transport for the test member\.$|//! Other text.|' "$m/crates/moru-test-io/src/lib.rs"
expect "  … a proc-macro crate's root is checked too" 1 run .moru/scripts/check-structure.py
[[ "$out" == *"crates/moru-test-io/src/lib.rs: description differs"* ]] || fail "  … names it" "$out"

# A crate of another moru member in the default build: marked `default`,
# and only when nothing else external comes with it.
fresh memberdep
mkdir -p "$tmp/ext/moru-ext/src"
printf '[package]\nname = "moru-ext"\nversion = "1.0.0"\nedition = "2024"\n' >"$tmp/ext/moru-ext/Cargo.toml"
: >"$tmp/ext/moru-ext/src/lib.rs"
printf '\n[dependencies.moru-ext]\npath = "%s"\nversion = "1.0.0"\n' "$tmp/ext/moru-ext" >>"$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
printf 'moru-ext\n' >>"$m/scripts/allowed-deps.txt"
expect "a moru member's crate in the default build, not marked" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"'moru-ext' is in the default build"*"marked 'default'"* ]] || fail "  … says how to mark it" "$out"
sed -i 's/^moru-ext$/moru-ext  default  # a moru member/' "$m/scripts/allowed-deps.txt"
expect "  … marked default" 0 run .moru/scripts/check-deps.py
printf '\n[dependencies.bar]\npath = "%s"\nversion = "1.0.0"\n' "$tmp/ext/bar" >>"$tmp/ext/moru-ext/Cargo.toml"
printf 'bar  # via moru-ext\n' >>"$m/scripts/allowed-deps.txt"
run cargo generate-lockfile --offline --quiet
expect "  … pulling another external crate into the default build" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"'bar' is in the default build"* ]] || fail "  … names that crate" "$out"
sed -i '/^bar  # via moru-ext$/s/.*/bar  default/' "$m/scripts/allowed-deps.txt"
expect "  … default marks only a moru member's crate" 1 run .moru/scripts/check-deps.py
[[ "$out" == *"'bar' is marked 'default', which only a crate of another moru member"* ]] || fail "  … says so" "$out"

# Each crate of several builds alone: a feature one crate asks for of a
# dependency, which a workspace build merges, does not hide that another
# uses it without asking.
mkdir -p "$tmp/ext/feat/src"
printf '[package]\nname = "feat"\nversion = "1.0.0"\nedition = "2024"\n\n[features]\ncrypto = []\n' >"$tmp/ext/feat/Cargo.toml"
printf '//! Feat.\n\n/// One.\n#[cfg(feature = "crypto")]\npub fn sign() -> u8 {\n    1\n}\n' >"$tmp/ext/feat/src/lib.rs"
m="$tmp/alone" && rm -rf "$m" && cp -a "$tmp/parts.ok" "$m"
printf '\n[dependencies.feat]\npath = "%s"\nversion = "1.0.0"\nfeatures = ["crypto"]\n' "$tmp/ext/feat" >>"$m/crates/moru-test/Cargo.toml"
printf '\n[dependencies.feat]\npath = "%s"\nversion = "1.0.0"\n' "$tmp/ext/feat" >>"$m/crates/moru-test-io/Cargo.toml"
printf '\n/// Signed.\n#[must_use]\npub fn signed() -> u8 {\n    feat::sign()\n}\n' >>"$m/crates/moru-test/src/lib.rs"
printf '\n/// The signature.\n#[must_use]\npub fn sign() -> u8 {\n    feat::sign()\n}\n' >>"$m/crates/moru-test-io/src/lib.rs"
run cargo generate-lockfile --offline --quiet
expect "lint: a crate that uses a feature it does not ask for" nonzero run env MORU_GUARDED=1 just lint
[[ "$out" == *"cannot find function \`sign\` in crate \`feat\`"* ]] || fail "  … fails when built alone" "$out"
sed -i '/^\[dependencies.feat\]$/,$ s/^version = "1.0.0"$/&\nfeatures = ["crypto"]/' "$m/crates/moru-test-io/Cargo.toml"
expect "  … passes once it asks for it" 0 run env MORU_GUARDED=1 just lint
rm -rf "$tmp/io" && cp -a "$m/crates/moru-test-io" "$tmp/io"
sed -i '/^\[dependencies.feat\]$/,$ { /^features = /d }' "$m/crates/moru-test-io/Cargo.toml"
printf '[features]\nextra = []\n' >>"$m/crates/moru-test-io/Cargo.toml"
sed -i 's/^\/\/\/ The signature\.$/#[cfg(feature = "extra")]\n&/' "$m/crates/moru-test-io/src/lib.rs"
expect "lint: … in code behind a feature of its own" nonzero run env MORU_GUARDED=1 just lint
[[ "$out" == *"cannot find function \`sign\` in crate \`feat\`"* ]] || fail "  … fails when built alone with every feature" "$out"
rm -rf "$m/crates/moru-test-io" && mv "$tmp/io" "$m/crates/moru-test-io"
# A test compiled only without a feature runs in the default build.
printf '[features]\nextra = []\n' >>"$m/crates/moru-test-io/Cargo.toml"
printf '\n#[cfg(all(test, not(feature = "extra")))]\nmod tests {\n    #[test]\n    fn test_default_build_runs() {\n        assert_eq!(1, 2, "DEFAULT-RAN");\n    }\n}\n' \
  >>"$m/crates/moru-test-io/src/lib.rs"
printf '\n#[test]\nfn test_every_build() {\n    assert_eq!(sign(), 1);\n}\n' >>"$m/crates/moru-test-io/src/lib.rs"
expect "test: each crate also runs with its default features" nonzero run env MORU_GUARDED=1 just test
[[ "$out" == *DEFAULT-RAN* ]] || fail "  … ran the default build's test" "$out"
expect "  … not with args (a filtered run)" 0 run env MORU_GUARDED=1 just test test_every
[[ "$out" != *DEFAULT-RAN* ]] || fail "  … ran only the filtered test" "$out"
# One crate: its default build, as its users build it, is tested too.
fresh onecrate
sed -i 's/^default = \[\]$/&\nextra = []/' "$m/crates/moru-test/Cargo.toml"
printf '\n#[cfg(all(test, not(feature = "extra")))]\nmod tests {\n    #[test]\n    fn test_default_build_runs() {\n        assert_eq!(1, 2, "DEFAULT-RAN");\n    }\n}\n' \
  >>"$m/crates/moru-test/src/lib.rs"
expect "test: a single crate also runs with its default features" nonzero run env MORU_GUARDED=1 just test
[[ "$out" == *DEFAULT-RAN* ]] || fail "  … ran the default build's test" "$out"
# A dependency no code uses: cargo's own lint, which -D warnings does not
# reach.
fresh unused
mkdir -p "$tmp/ext/idle/src"
printf '[package]\nname = "idle"\nversion = "1.0.0"\nedition = "2024"\n' >"$tmp/ext/idle/Cargo.toml"
: >"$tmp/ext/idle/src/lib.rs"
printf '\n[dependencies.idle]\npath = "%s"\nversion = "1.0.0"\n' "$tmp/ext/idle" >>"$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "lint: a dependency no code uses" nonzero run env MORU_GUARDED=1 just lint
[[ "$out" == *"unused dependency"*idle*"lint: a dependency no code uses"* ]] || fail "  … names it" "$out"
expect "  … again, from cargo's cache, its warnings turned off" nonzero run env MORU_GUARDED=1 CARGO_BUILD_WARNINGS=allow just lint
cp "$m/crates/moru-test/Cargo.toml" "$tmp/idle.toml"
sed -i 's/^\[dependencies\.idle\]$/[build-dependencies.idle]/' "$m/crates/moru-test/Cargo.toml"
expect "lint: a build dependency without a build script" nonzero run env MORU_GUARDED=1 just lint
[[ "$out" == *"unused build dependency"*idle* ]] || fail "  … names it" "$out"
mv "$tmp/idle.toml" "$m/crates/moru-test/Cargo.toml"
# cargo-mutants takes a mutant that does not build for unviable, so one that
# drops a dependency's last use must build.
expect "a dependency no code uses still builds" 0 run cargo check --workspace --locked --offline
printf '\nuse idle as _;\n' >>"$m/crates/moru-test/src/lib.rs"
expect "lint: a dependency named in the code for a feature of it" 0 run env MORU_GUARDED=1 just lint
# A clippy.toml entry clippy cannot use blocks nothing, and clippy only warns.
fresh clippytoml
entry() { printf '%s = [{ path = "%s"%s }]\n' "$1" "$2" "${3:-}" >"$m/clippy.toml"; }
entry disallowed-methods std::fs::raed
expect "lint: a clippy.toml entry that names no function" nonzero run env MORU_GUARDED=1 just lint
[[ "$out" == *"std::fs::raed"*"lint: a clippy.toml entry clippy cannot use"* ]] || fail "  … names it" "$out"
expect "  … again, from cargo's cache" nonzero run env MORU_GUARDED=1 just lint
entry disallowed-types std::fs::read
expect "lint: a clippy.toml entry that lists a function as a type" nonzero run env MORU_GUARDED=1 just lint
entry disallowed-methods std::fs::raed ", allow-invalid = true"
expect "lint: a clippy.toml entry accepted with allow-invalid" 0 run env MORU_GUARDED=1 just lint
entry disallowed-methods std::fs::read
expect "lint: a clippy.toml entry that names a function" 0 run env MORU_GUARDED=1 just lint
# The targets clippy's --all-targets leaves out; a gated one builds only
# with all features.
fresh untested
mkdir -p "$m/crates/moru-test/tests" "$m/crates/moru-test/benches"
printf '\n[[test]]\nname = "live"\ntest = false\n\n[[test]]\nname = "gated"\ntest = false\nrequired-features = ["extra"]\n\n[[bench]]\nname = "speed"\nharness = false\nbench = false\n' \
  >>"$m/crates/moru-test/Cargo.toml"
sed -i 's/^default = \[\]$/&\nextra = []/' "$m/crates/moru-test/Cargo.toml"
untested_case() { # <name> <file under crates/moru-test/>
  printf '//! Checks.\n\nfn main() {\n    let unused_here = 1;\n}\n' >"$m/crates/moru-test/$2"
  expect "$1" nonzero run env MORU_GUARDED=1 just lint
  [[ "$out" == *"unused variable"*"crates/moru-test/$2"* ]] || fail "  … names it" "$out"
  printf '//! Checks.\n\nfn main() {}\n' >"$m/crates/moru-test/$2"
}
for target in tests/live.rs tests/gated.rs benches/speed.rs; do
  printf '//! Checks.\n\nfn main() {}\n' >"$m/crates/moru-test/$target"
done
expect "lint: targets just test leaves out, clean" 0 run env MORU_GUARDED=1 just lint
untested_case "lint: a test with test = false" tests/live.rs
untested_case "lint: a test with test = false and required-features" tests/gated.rs
untested_case "lint: a benchmark with bench = false" benches/speed.rs
# An older version of the crate among its dependencies: its name alone
# names two packages.
mkdir -p "$tmp/ext/older/src"
printf '[package]\nname = "moru-test"\nversion = "0.0.1"\nedition = "2024"\n' >"$tmp/ext/older/Cargo.toml"
: >"$tmp/ext/older/src/lib.rs"
printf '\n[dev-dependencies.older]\npackage = "moru-test"\npath = "%s"\nversion = "0.0.1"\n' "$tmp/ext/older" >>"$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "lint: a crate that depends on an older version of itself" 0 run env MORU_GUARDED=1 just lint
expect "crates.sh: names that crate unambiguously" 0 run cargo pkgid --offline "$(run .moru/scripts/crates.sh)"
# The fuzz targets, cargo-fuzz's own workspace, are formatted and linted
# (a stand-in without libfuzzer-sys, so the test stays offline).
fresh fuzzws
mkdir -p "$m/fuzz/fuzz_targets"
printf '[package]\nname = "fuzz"\nversion = "0.0.0"\nedition = "2024"\npublish = false\n\n[workspace]\n\n[[bin]]\nname = "parse"\npath = "fuzz_targets/parse.rs"\ntest = false\n' >"$m/fuzz/Cargo.toml"
printf '//! Parse.\nfn main() {  let x = 1; }\n' >"$m/fuzz/fuzz_targets/parse.rs"
(cd "$m/fuzz" && cargo generate-lockfile --offline --quiet)
expect "fmt-check: an unformatted fuzz target" 1 run just fmt-check
run just fmt >/dev/null
expect "  … passes once formatted" 0 run just fmt-check
expect "lint: a clippy warning in a fuzz target" nonzero run env MORU_GUARDED=1 just lint
[[ "$out" == *"unused variable"* ]] || fail "  … names it" "$out"
printf '//! Parse.\nfn main() {}\n' >"$m/fuzz/fuzz_targets/parse.rs"
expect "  … passes once fixed" 0 run env MORU_GUARDED=1 just lint
cp -a "$m/fuzz" "$tmp/fuzz.ok"
printf '\n[dependencies]\nidle = { path = "%s", version = "1.0.0" }\n' "$tmp/ext/idle" >>"$m/fuzz/Cargo.toml"
(cd "$m/fuzz" && cargo generate-lockfile --offline --quiet)
expect "lint: a dependency no fuzz target uses" nonzero run env MORU_GUARDED=1 just lint
[[ "$out" == *"unused dependency"*idle* ]] || fail "  … names it" "$out"
rm -rf "$m/fuzz" && mv "$tmp/fuzz.ok" "$m/fuzz"
# A version raise leaves the fuzz workspace's Cargo.lock behind.
sed -i 's/^version = "0.0.0"$/version = "0.0.1"/' "$m/fuzz/Cargo.toml"
expect "lint: an out-of-date fuzz/Cargo.lock" 1 run env MORU_GUARDED=1 just lint
[[ "$out" == *"fuzz/Cargo.lock is out of date or missing"* ]] || fail "  … says so" "$out"

finish
