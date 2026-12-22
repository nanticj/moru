#!/usr/bin/env bash
# Regression tests of check-paths.py through the pre-push hook: what a pushed
# branch or tag points at builds against no local path outside the repository,
# whatever the working tree holds (.moru/rules/rust.md#dependencies,
# .moru/rules/releasing.md#distribution). It needs no cargo, as the manifests
# are read from git.
# shellcheck source=shared/private.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/private.sh"

# manifest <crate> [<more>]: a crate's Cargo.toml, then <more> (with \n).
manifest() { printf '[package]\nname = "%s"\nversion = "0.1.0"\nedition = "2024"\n%b' "$1" "${2:-}"; }

# A workspace whose crate `a` depends on `b` beside it: a path inside.
r="$tmp/inside"
repo "$r"
mkdir -p "$r/crates/a" "$r/crates/b"
manifest a 'build = "build.rs"\n\n[lib]\npath = "src/lib.rs"\n\n[[bin]]\nname = "t"\npath = "../b/main.rs"\n\n[dependencies]\nb = { path = "../b" }\n' >"$r/crates/a/Cargo.toml"
manifest b >"$r/crates/b/Cargo.toml"
printf '[workspace]\nmembers = ["../crates/*"]\n' >"$r/crates/Cargo.toml"
git_ -C "$r" add -A && git_ -C "$r" commit -qm 'feat: crates'
expect "check-paths: a path inside the repository" 0 git -C "$r" push -q origin develop

# A path that leaves it, in each place cargo reads one, is refused.
refused() { # <name> <file> <content>
  local d="$tmp/out-$((++n))"
  repo "$d"
  mkdir -p "$(dirname -- "$d/$2")"
  printf '%b' "$3" >"$d/$2"
  git_ -C "$d" add -A && git_ -C "$d" commit -qm 'feat: manifest'
  expect "$1" 1 git -C "$d" push -q origin develop
  # The working tree's check-lock may refuse it too; this one must.
  has "  … refused by check-paths" "check-paths: refs/heads/develop: "
}
n=0
refused "check-paths: a dependency beside the repository" crates/a/Cargo.toml "$(manifest a)"'\n[dependencies]\nm = { path = "../../../moru-x/crates/m" }\n'
has "  … names the file, the crate and the path" "refs/heads/develop: crates/a/Cargo.toml takes 'm' from ../../../moru-x/crates/m"
refused "check-paths: an absolute path" Cargo.toml "$(manifest a)"'\n[dependencies.m]\npath = "/opt/m"\n'
refused "check-paths: a dev-dependency under a target" Cargo.toml "$(manifest a)"'\n[target.'"'"'cfg(unix)'"'"'.dev-dependencies]\nm = { path = "../m" }\n'
refused "check-paths: a workspace dependency" Cargo.toml '[workspace]\nmembers = []\n\n[workspace.dependencies]\nm = { path = "../m" }\n'
refused "check-paths: a patch" Cargo.toml "$(manifest a)"'\n[patch.crates-io]\nm = { path = "../m" }\n'
refused "check-paths: a patch in .cargo/config.toml" .cargo/config.toml '[patch.crates-io]\nm = { path = "../m" }\n'
refused "check-paths: a git source on the machine" Cargo.toml "$(manifest a)"'\n[dependencies]\nm = { git = "FILE:///opt/m" }\n'
has "  … names it" "takes 'm' from the git repository FILE:///opt/m on this machine"
refused "check-paths: a git source on the machine, after a space" Cargo.toml "$(manifest a)"'\n[dependencies]\nm = { git = " file:///opt/m" }\n'
refused "check-paths: a git source on the machine in a patch" .cargo/config.toml '[patch."https://example.com/m"]\nm = { git = "file:///opt/m" }\n'
refused "check-paths: a workspace member outside" Cargo.toml '[workspace]\nmembers = ["crates/a", "../x"]\n'
has "  … names it" "Cargo.toml takes a workspace member from ../x"
refused "check-paths: a target's source file outside" crates/a/Cargo.toml "$(manifest a)"'\n[lib]\npath = "../../../x/src/lib.rs"\n'
refused "check-paths: a test target's source file outside" crates/a/Cargo.toml "$(manifest a)"'\n[[test]]\nname = "t"\npath = "/opt/x/t.rs"\n'
refused "check-paths: a build script outside" crates/a/Cargo.toml "$(manifest a)"'\nbuild = "../../../x/build.rs"\n'
has "  … names it" "crates/a/Cargo.toml takes its build script from ../../../x/build.rs"
refused "check-paths: a manifest that is not TOML" Cargo.toml '[package\n'
has "  … says it cannot read it" "cannot read Cargo.toml"
# cargo reads a manifest that starts with a byte-order mark.
r="$tmp/bom"
repo "$r"
mkdir -p "$r/crates/a"
{ printf '\xef\xbb\xbf' && manifest a; } >"$r/crates/a/Cargo.toml"
git_ -C "$r" add -A && git_ -C "$r" commit -qm 'feat: crate'
expect "check-paths: a manifest with a byte-order mark" 0 git -C "$r" push -q origin develop

# A release deployed against a local checkout, pushed later with a newer
# one whose develop no longer has the path: the working tree is clean,
# and what the tag points at is still refused.
r="$tmp/deployed"
repo "$r"
manifest a '\n[dependencies]\nm = { path = "../moru-x/crates/m" }\n' >"$r/Cargo.toml"
git_ -C "$r" add -A && git_ -C "$r" commit -qm 'feat: crate'
git_ -C "$r" tag -a v0.1.0 -m 'a v0.1.0'
# The newer release builds (the hook's check-lock reads the working
# tree's Cargo.lock): no dependency left, a library and its lock.
manifest a >"$r/Cargo.toml"
mkdir -p "$r/src" && : >"$r/src/lib.rs"
printf 'version = 4\n\n[[package]]\nname = "a"\nversion = "0.1.0"\n' >"$r/Cargo.lock"
git_ -C "$r" add -A && git_ -C "$r" commit -qm 'fix: no local path'
git_ -C "$r" tag -a v0.1.1 -m 'a v0.1.1'
expect "check-paths: a deployed release pushed with a newer one" 1 git -C "$r" push -q --atomic origin develop v0.1.1 v0.1.0
has "  … names the tag" "refs/tags/v0.1.0: Cargo.toml takes 'm' from ../moru-x/crates/m"
expect "check-paths: the newer release alone" 0 git -C "$r" push -q --atomic origin develop v0.1.1

# A branch pushed while another one is checked out is read as committed.
r="$tmp/other-branch"
repo "$r"
commit_file "$r" README.md '# x' 'chore: base'
git_ -C "$r" switch -q -c feature/x
manifest a '\n[dependencies]\nm = { path = "../m" }\n' >"$r/Cargo.toml"
git_ -C "$r" add -A && git_ -C "$r" commit -qm 'feat: crate'
git_ -C "$r" switch -q develop && git_ -C "$r" merge -q --ff-only feature/x && git_ -C "$r" switch -q feature/x
git_ -C "$r" rm -q Cargo.toml && git_ -C "$r" commit -qm 'chore: drop the crate here'
expect "check-paths: develop pushed from another branch" 1 git -C "$r" push -q origin develop

expect "check-paths: no ref and commit" 2 "$scripts/check-paths.py"

finish
