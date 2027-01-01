#!/usr/bin/env bash
# Regression tests of check-lock.py and dev-link.py, on a member generated
# from this working tree by new-member.sh.
# shellcheck source=shared/member.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/member.sh"

# A crate outside the repository, with a feature.
mkdir -p "$tmp/ext/feat/src"
printf '[package]\nname = "feat"\nversion = "1.0.0"\nedition = "2024"\n\n[features]\ncrypto = []\n' >"$tmp/ext/feat/Cargo.toml"
printf '//! Feat.\n\n/// One.\n#[cfg(feature = "crypto")]\npub fn sign() -> u8 {\n    1\n}\n' >"$tmp/ext/feat/src/lib.rs"

# A crate from a local path outside the repository (a dev-link override)
# fails check-lock; one inside it does not.
fresh lock
expect "check-lock: the skeleton" 0 run .moru/scripts/check-lock.py
printf '\n[dependencies.feat]\npath = "%s"\nversion = "1.0.0"\n' "$tmp/ext/feat" >>"$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "check-lock: a crate from a path outside" 1 run .moru/scripts/check-lock.py
[[ "$out" == *"resolves 'feat' from $tmp/ext/feat, a local path outside the repository"* ]] || fail "  … names it" "$out"
# Through a symlink in the repository, it is still outside.
ln -s "$tmp/ext" "$m/vendor"
sed -i 's|^path = "'"$tmp"'/ext/feat"$|path = "'"$m"'/vendor/feat"|' "$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "  … through a symlink in the repository" 1 run .moru/scripts/check-lock.py
sed -i 's|^path = "'"$m"'/vendor/feat"$|path = "'"$tmp"'/ext/feat"|' "$m/crates/moru-test/Cargo.toml"
rm "$m/vendor"
run cargo generate-lockfile --offline --quiet
# Behind a feature the default build does not enable, all the same.
sed -i 's|^path = "'"$tmp"'/ext/feat"$|&\noptional = true|' "$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
expect "  … behind a non-default feature" 1 run .moru/scripts/check-lock.py
sed -i '/^optional = true$/d' "$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
# A local checkout of a repository that follows moru: accepted with a
# warning while the libraries are developed together; never on release.
mkdir -p "$tmp/ext/.git" "$tmp/ext/.moru" && : >"$tmp/ext/.moru/MANIFEST"
expect "check-lock: a local moru checkout" 0 run .moru/scripts/check-lock.py
[[ "$out" == *"warning: 'feat' from $tmp/ext/feat, a local moru checkout"* ]] || fail "  … warns" "$out"
expect "check-lock --release: a local moru checkout" 1 run .moru/scripts/check-lock.py --release
[[ "$out" == *"switch to its released version first"* ]] || fail "  … says so" "$out"
expect "check-lock: usage" 2 run .moru/scripts/check-lock.py --bogus
# A config that starts with a byte-order mark, which cargo reads.
mkdir -p "$m/.cargo"
printf '\xef\xbb\xbf[build]\njobs = 2\n' >"$m/.cargo/config.toml"
expect "check-lock: a .cargo/config.toml with a byte-order mark" 0 run .moru/scripts/check-lock.py
rm "$m/.cargo/config.toml" && rmdir "$m/.cargo"
# A repository nested in a moru checkout (under its .local/) is its own.
mkdir "$tmp/ext/feat/.git"
expect "check-lock: a repository nested in a moru checkout" 1 run .moru/scripts/check-lock.py
rm -r "$tmp/ext/.git" "$tmp/ext/.moru" "$tmp/ext/feat/.git"
# A git source on this machine (file://) is a local checkout too.
cp -R "$tmp/ext/feat" "$tmp/gitfeat"
git -C "$tmp/gitfeat" init -q && git -C "$tmp/gitfeat" add -A \
  && git -C "$tmp/gitfeat" -c user.name=t -c user.email=t@example.com commit -qm init
sed -i 's|^path = "'"$tmp"'/ext/feat"$|git = "file://'"$tmp"'/gitfeat"|' "$m/crates/moru-test/Cargo.toml"
run env CARGO_NET_GIT_FETCH_WITH_CLI=true cargo generate-lockfile --quiet
expect "check-lock: a file:// git source" 1 run .moru/scripts/check-lock.py
[[ "$out" == *"a git repository on this machine"* ]] || fail "  … says so" "$out"
sed -i 's|^git = "file://'"$tmp"'/gitfeat"$|path = "'"$tmp"'/ext/feat"|' "$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
# A private repository may release against a local moru checkout that is
# clean and exactly at its annotated release tag; a push never.
git_ init -q "$tmp/ext" && mkdir "$tmp/ext/.moru" && : >"$tmp/ext/.moru/MANIFEST"
git_ -C "$tmp/ext" add -A && git_ -C "$tmp/ext" commit -qm "feat: feat"
printf 'visibility = private\n' >>"$m/moru.conf"
expect "check-lock --release, private: no release tag" 1 run .moru/scripts/check-lock.py --release
[[ "$out" == *"its checkout has no annotated release tag v1.0.0"* ]] || fail "  … says so" "$out"
git_ -C "$tmp/ext" tag v1.0.0
expect "  … a lightweight tag" 1 run .moru/scripts/check-lock.py --release
git_ -C "$tmp/ext" tag -d v1.0.0 >/dev/null && git_ -C "$tmp/ext" tag -a v1.0.0 -m "ext v1.0.0"
expect "  … at its release tag" 0 run .moru/scripts/check-lock.py --release
[[ "$out" == *"1 local moru checkout(s) at their release tags"* ]] || fail "  … says so" "$out"
expect "check-lock: private, a local moru checkout" 0 run .moru/scripts/check-lock.py
[[ "$out" == *"a push refuses it, and a release needs it at its release tag"* ]] || fail "  … warns" "$out"
expect "check-lock --push, private: refused all the same" 1 run .moru/scripts/check-lock.py --push
[[ "$out" == *"switch to its released version first"* ]] || fail "  … says so" "$out"
printf '//! Changed.\n' >"$tmp/ext/feat/src/extra.rs"
expect "check-lock --release, private: changes not in the tag" 1 run .moru/scripts/check-lock.py --release
[[ "$out" == *"has changes not in its release tag v1.0.0"* ]] || fail "  … says so" "$out"
git_ -C "$tmp/ext" add -A && git_ -C "$tmp/ext" commit -qm "feat: more"
expect "check-lock --release, private: past its release tag" 1 run .moru/scripts/check-lock.py --release
[[ "$out" == *"is not at its release tag v1.0.0"* ]] || fail "  … says so" "$out"
git_ -C "$tmp/ext" checkout -q v1.0.0
expect "  … back at it" 0 run .moru/scripts/check-lock.py --release
sed -i '/^visibility = private$/d' "$m/moru.conf"
expect "check-lock --release, public: refused at its release tag" 1 run .moru/scripts/check-lock.py --release
rm -rf "$tmp/ext/.git" "$tmp/ext/.moru" "$tmp/ext/feat/src/extra.rs"
# cargo-mutants builds a copy in a new directory under TMPDIR, where a
# relative path to a checkout beside the repository points inside TMPDIR:
# --link links that checkout there under its own name.
mkdir -p "$tmp/links" "$tmp/taken/ext"
expect "check-lock --link: a checkout beside the repository" 0 run .moru/scripts/check-lock.py --link "$tmp/links"
[[ "$(readlink "$tmp/links/ext")" == "$tmp/ext" ]] || fail "  … is linked under its name" "$(ls -l "$tmp/links")"
expect "  … again, the link in place" 0 run .moru/scripts/check-lock.py --link "$tmp/links"
# Another checkout's run left its link of the same name in a shared TMPDIR
# (a dangling one too): replaced. A link to anything but a checkout is
# left, and refused.
mkdir -p "$tmp/other/ext" && : >"$tmp/other/ext/Cargo.toml"
rm "$tmp/links/ext" && ln -s "$tmp/other/ext" "$tmp/links/ext"
expect "check-lock --link: replaces a link another run left" 0 run .moru/scripts/check-lock.py --link "$tmp/links"
[[ "$(readlink "$tmp/links/ext")" == "$tmp/ext" ]] || fail "  … with its own" "$(ls -l "$tmp/links")"
rm "$tmp/links/ext" && ln -s "$tmp/taken" "$tmp/links/ext"
expect "check-lock --link: a link to what is no checkout is refused" 1 run .moru/scripts/check-lock.py --link "$tmp/links"
[[ "$out" == *"$tmp/links/ext is a link to $tmp/taken, which is not a checkout (no Cargo.toml)"* ]] || fail "  … says what is there" "$out"
[[ "$(readlink "$tmp/links/ext")" == "$tmp/taken" ]] || fail "  … and leaves it" "$(ls -l "$tmp/links")"
rm "$tmp/links/ext" && ln -s "$tmp/gone" "$tmp/links/ext"
expect "check-lock --link: replaces a dangling link another run left" 0 run .moru/scripts/check-lock.py --link "$tmp/links"
[[ "$(readlink "$tmp/links/ext")" == "$tmp/ext" ]] || fail "  … with its own" "$(ls -l "$tmp/links")"
expect "  … a name taken by something else" 1 run .moru/scripts/check-lock.py --link "$tmp/taken"
[[ "$out" == *"$tmp/taken/ext exists and is not a link; remove it"* ]] || fail "  … says so" "$out"
expect "check-lock --link: no directory" 2 run .moru/scripts/check-lock.py --link "$tmp/none"
# A checkout reached through a symlink beside the repository is linked by
# the symlink's name, the one its relative path uses.
mv "$tmp/ext" "$tmp/ext-real" && ln -s "$tmp/ext-real" "$tmp/ext" && rm "$tmp/links/ext"
expect "check-lock --link: a symlinked checkout" 0 run .moru/scripts/check-lock.py --link "$tmp/links"
[[ -L "$tmp/links/ext" && ! -e "$tmp/links/ext-real" ]] || fail "  … under the symlink's name" "$(ls -l "$tmp/links")"
rm "$tmp/ext" && mv "$tmp/ext-real" "$tmp/ext"
rm -r "$tmp/links" "$tmp/taken" "$tmp/other"

# dev-link patches the crates of another member this one uses; dev-unlink
# removes the patch.
fresh devlink
mkdir -p "$tmp/other/crates/feat2/src" "$tmp/other/crates/unused/src"
printf '[workspace]\nresolver = "3"\nmembers = ["crates/feat2", "crates/unused"]\n' >"$tmp/other/Cargo.toml"
printf '[package]\nname = "feat2"\nversion = "1.0.0"\nedition = "2024"\n' >"$tmp/other/crates/feat2/Cargo.toml"
# Its unused crate shares a name with this member's own, which is never patched.
printf '[package]\nname = "moru-test"\nversion = "1.0.0"\nedition = "2024"\n' >"$tmp/other/crates/unused/Cargo.toml"
: >"$tmp/other/crates/feat2/src/lib.rs"
: >"$tmp/other/crates/unused/src/lib.rs"
expect "dev-link: a member this one does not use" 1 run env CARGO_NET_OFFLINE=true .moru/scripts/dev-link.py "$tmp/other"
[[ "$out" == *"Cargo.lock names no crate of"* ]] || fail "  … says so" "$out"
[[ ! -e "$m/.cargo/config.toml" ]] || fail "  … and writes nothing" "$(cat "$m/.cargo/config.toml")"
# Behind a feature the default build leaves off: still a crate it uses.
printf '\n[dependencies.feat2]\nversion = "1.0.0"\noptional = true\n' >>"$m/crates/moru-test/Cargo.toml"
printf '[patch.crates-io]\nfeat2 = { path = "%s/other/crates/feat2" }\n' "$tmp" >"$tmp/patch.toml"
run cargo generate-lockfile --offline --quiet --config "$tmp/patch.toml"
mkdir -p "$m/.local" && cp -a "$tmp/other" "$m/.local/other"
expect "dev-link: a member inside this repository" 1 run env CARGO_NET_OFFLINE=true .moru/scripts/dev-link.py "$m/.local/other"
rm -rf "$m/.local/other"
[[ "$out" == *"is inside this repository"* ]] || fail "  … says so" "$out"
# patches: each patch of .cargo/config.toml as `<source> <crate> <path>`, as
# cargo reads them: a URL is percent-encoded.
patches() {
  uv run --offline --no-project --quiet python -c '
import sys, tomllib, urllib.parse
for source, crates in tomllib.load(open(sys.argv[1], "rb")).get("patch", {}).items():
    for name, spec in crates.items():
        print(urllib.parse.unquote(source), name, spec.get("path", ""))' "$m/.cargo/config.toml"
}
expect "dev-link: a member this one uses" 0 run env CARGO_NET_OFFLINE=true .moru/scripts/dev-link.py "$tmp/other"
grep -qxF "crates-io feat2 $tmp/other/crates/feat2" <<<"$(patches)" \
  || fail "  … patches it" "$(cat "$m/.cargo/config.toml")"
[[ "$(cat "$m/.cargo/config.toml")" != *unused* ]] || fail "  … and only it" "$(cat "$m/.cargo/config.toml")"
[[ -z "$(git_ -C "$m" status --porcelain --ignored=no -- .cargo)" ]] || fail "  … in a file git ignores"
cp "$m/.cargo/config.toml" "$tmp/config.before"
expect "dev-link: again while the link is active" 0 run env CARGO_NET_OFFLINE=true .moru/scripts/dev-link.py "$tmp/other"
cmp -s "$m/.cargo/config.toml" "$tmp/config.before" || fail "  … leaves the config as it is" "$(cat "$m/.cargo/config.toml")"
# The linked member follows moru: a link still fails, unlike a committed path.
mkdir -p "$tmp/other/.git" "$tmp/other/.moru" && : >"$tmp/other/.moru/MANIFEST"
expect "  … check-lock fails while it is active" 1 run env CARGO_NET_OFFLINE=true .moru/scripts/check-lock.py
[[ "$out" == *"a \`just dev-link\` override"* ]] || fail "  … naming the link" "$out"
rm -r "$tmp/other/.git" "$tmp/other/.moru"
: >"$m/.cargo/config"
expect "dev-link: a legacy .cargo/config" 1 run env CARGO_NET_OFFLINE=true .moru/scripts/dev-link.py "$tmp/other"
[[ "$out" == *"cargo would read it instead"* ]] || fail "  … says so" "$out"
cmp -s "$m/.cargo/config.toml" "$tmp/config.before" || fail "  … leaves the config as it was" "$(cat "$m/.cargo/config.toml")"
rm "$m/.cargo/config"
expect "dev-unlink: the registry cannot provide it" 1 run env CARGO_NET_OFFLINE=true .moru/scripts/dev-link.py --unlink
[[ ! -e "$m/.cargo/config.toml" ]] || fail "  … the patch is removed all the same"
mkdir -p "$m/.cargo" && printf '[build]\njobs = 1\n' >"$m/.cargo/config.toml"
expect "dev-link: a config of the repository's own" 1 run env CARGO_NET_OFFLINE=true .moru/scripts/dev-link.py "$tmp/other"
[[ "$out" == *"is this repository's own"* && "$(cat "$m/.cargo/config.toml")" == *"jobs = 1"* ]] \
  || fail "  … is never touched" "$out"
# One that starts as dev-link writes it but that git tracks (`git add -f`)
# is the repository's own as well.
# shellcheck disable=SC2016 # the backquotes are the mark's own
printf '%s\n[build]\njobs = 1\n' '# Written by .moru/scripts/dev-link.py; `just dev-unlink` removes it.' >"$m/.cargo/config.toml"
git_ -C "$m" add -f .cargo/config.toml
expect "dev-link: a tracked config, though it starts with dev-link's mark" 1 run env CARGO_NET_OFFLINE=true .moru/scripts/dev-link.py "$tmp/other"
[[ "$out" == *"is this repository's own"* && "$(cat "$m/.cargo/config.toml")" == *"jobs = 1"* ]] \
  || fail "  … is never touched" "$out"
git_ -C "$m" rm -q --cached .cargo/config.toml
expect "dev-link: usage" 2 run .moru/scripts/dev-link.py
# A patch cargo does not use (a version the requirement rejects) is undone,
# Cargo.lock included. crates-io is a directory source here, so cargo can
# fall back to it offline and only warns.
fresh devlinkver
mkdir -p "$tmp/vendor/feat3/src" "$tmp/other3/crates/feat3/src" "$tmp/.cargo"
printf '[package]\nname = "feat3"\nversion = "1.0.0"\nedition = "2024"\n' >"$tmp/vendor/feat3/Cargo.toml"
: >"$tmp/vendor/feat3/src/lib.rs"
printf '{"files":{},"package":null}' >"$tmp/vendor/feat3/.cargo-checksum.json"
printf '[source.crates-io]\nreplace-with = "vendored"\n\n[source.vendored]\ndirectory = "%s/vendor"\n' "$tmp" >"$tmp/.cargo/config.toml"
printf '[workspace]\nresolver = "3"\nmembers = ["crates/feat3"]\n' >"$tmp/other3/Cargo.toml"
printf '[package]\nname = "feat3"\nversion = "2.0.0"\nedition = "2024"\n' >"$tmp/other3/crates/feat3/Cargo.toml"
: >"$tmp/other3/crates/feat3/src/lib.rs"
printf '\n[dependencies.feat3]\nversion = "1.0"\n' >>"$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
cp "$m/Cargo.lock" "$tmp/lock.before"
expect "dev-link: a version this repository does not accept" 1 run env CARGO_NET_OFFLINE=true .moru/scripts/dev-link.py "$tmp/other3"
[[ "$out" == *"cargo did not use feat3"* ]] || fail "  … says so" "$out"
[[ ! -e "$m/.cargo/config.toml" ]] || fail "  … removes the patch" "$(cat "$m/.cargo/config.toml")"
cmp -s "$m/Cargo.lock" "$tmp/lock.before" || fail "  … and puts Cargo.lock back" "$(diff "$tmp/lock.before" "$m/Cargo.lock")"
# An unpublished crate of the other member that shares a registry crate's
# name is another crate: it is not patched in.
mkdir -p "$tmp/other6/crates/feat3/src"
printf '[workspace]\nresolver = "3"\nmembers = ["crates/feat3"]\n' >"$tmp/other6/Cargo.toml"
printf '[package]\nname = "feat3"\nversion = "0.0.1"\nedition = "2024"\npublish = false\n' >"$tmp/other6/crates/feat3/Cargo.toml"
: >"$tmp/other6/crates/feat3/src/lib.rs"
expect "dev-link: an unpublished crate named as a registry one" 1 run env CARGO_NET_OFFLINE=true .moru/scripts/dev-link.py "$tmp/other6"
[[ "$out" == *"names no crate of"* ]] || fail "  … is not patched in" "$out"
# A newer version the requirement accepts is used, though Cargo.lock locked
# an older one.
mkdir -p "$tmp/other5/crates/feat3/src"
printf '[workspace]\nresolver = "3"\nmembers = ["crates/feat3"]\n' >"$tmp/other5/Cargo.toml"
printf '[package]\nname = "feat3"\nversion = "1.1.0"\nedition = "2024"\n' >"$tmp/other5/crates/feat3/Cargo.toml"
: >"$tmp/other5/crates/feat3/src/lib.rs"
expect "dev-link: a newer compatible version than Cargo.lock's" 0 run env CARGO_NET_OFFLINE=true .moru/scripts/dev-link.py "$tmp/other5"
grep -qx 'version = "1.1.0"' "$m/Cargo.lock" || fail "  … locks it" "$(cat "$m/Cargo.lock")"
# Two linked crates, one requiring the newer version of the other, which
# this member uses only through the first: updating the first carries the
# second along, so both are updated at once.
fresh devlinkpair
mkdir -p "$tmp/other6/crates/pa/src" "$tmp/other6/crates/pb/src"
for c in pa pb; do
  mkdir -p "$tmp/vendor/$c/src" && : >"$tmp/vendor/$c/src/lib.rs"
  printf '[package]\nname = "%s"\nversion = "1.0.0"\nedition = "2024"\n' "$c" >"$tmp/vendor/$c/Cargo.toml"
  printf '{"files":{},"package":null}' >"$tmp/vendor/$c/.cargo-checksum.json"
  printf '[package]\nname = "%s"\nversion = "1.1.0"\nedition = "2024"\n' "$c" >"$tmp/other6/crates/$c/Cargo.toml"
  : >"$tmp/other6/crates/$c/src/lib.rs"
done
printf '\n[dependencies]\npb = { path = "../pb", version = "1.1" }\n' >>"$tmp/other6/crates/pa/Cargo.toml"
printf '\n[dependencies]\npb = "1.0"\n' >>"$tmp/vendor/pa/Cargo.toml"
printf '[workspace]\nresolver = "3"\nmembers = ["crates/pa", "crates/pb"]\n' >"$tmp/other6/Cargo.toml"
printf '\n[dependencies.pa]\nversion = "1.0"\n' >>"$m/crates/moru-test/Cargo.toml"
run cargo generate-lockfile --offline --quiet
[[ "$(grep -c '^version = "1.0.0"$' "$m/Cargo.lock")" == 2 ]] || fail "dev-link: both locked at 1.0.0" "$(cat "$m/Cargo.lock")"
expect "dev-link: a crate requiring its sibling's newer version" 0 run env CARGO_NET_OFFLINE=true .moru/scripts/dev-link.py "$tmp/other6"
[[ "$(grep -c '^version = "1.1.0"$' "$m/Cargo.lock")" == 2 ]] || fail "  … locks both" "$(cat "$m/Cargo.lock")"
rm -rf "$tmp/.cargo"

# A dependency on another member's git tag (.moru/rules/rust.md#dependencies)
# is linked through a patch of its URL. Its own CARGO_HOME: the git fetch is
# cached there, not in the machine's.
fresh devlinkgit
prov="$tmp/prov4"
mkdir -p "$prov/src" "$tmp/other4/crates/feat4/src"
printf '[package]\nname = "feat4"\nversion = "1.0.0"\nedition = "2024"\n' >"$prov/Cargo.toml"
: >"$prov/src/lib.rs"
git_ -C "$prov" init -q && git_ -C "$prov" add -A && git_ -C "$prov" commit -q -m init && git_ -C "$prov" tag v1.0.0
printf '[workspace]\nresolver = "3"\nmembers = ["crates/feat4"]\n' >"$tmp/other4/Cargo.toml"
cp "$prov/Cargo.toml" "$tmp/other4/crates/feat4/Cargo.toml"
: >"$tmp/other4/crates/feat4/src/lib.rs"
printf '\n[dependencies.feat4]\ngit = "file://%s"\ntag = "v1.0.0"\n' "$prov" >>"$m/crates/moru-test/Cargo.toml"
run env CARGO_HOME="$tmp/cargo-git" cargo generate-lockfile --quiet
expect "dev-link: a member used through a git tag" 0 run env CARGO_HOME="$tmp/cargo-git" CARGO_NET_OFFLINE=true .moru/scripts/dev-link.py "$tmp/other4"
grep -qxF "file://$prov feat4 $tmp/other4/crates/feat4" <<<"$(patches)" \
  || fail "  … patches its URL" "$(cat "$m/.cargo/config.toml")"
expect "  … dev-unlink resolves it from the tag again" 0 run env CARGO_HOME="$tmp/cargo-git" CARGO_NET_OFFLINE=true .moru/scripts/dev-link.py --unlink
[[ ! -e "$m/.cargo/config.toml" ]] || fail "  … and removes the patch"

finish
