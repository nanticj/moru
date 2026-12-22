#!/usr/bin/env bash
# Regression tests of the version checks of the pre-push hook: a release tag
# names its commit's version, `main` moves only to a release, and `develop`
# only to a version check-version.py accepts, in a repository that follows
# moru and in moru itself (.moru/rules/versioning.md#what-goes-to-the-remote,
# .moru/rules/versioning.md#branches).
# shellcheck source=shared/private.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/private.sh"

# --- Versions where the pushed commit has a moru.conf ----------------------
r="$tmp/push-version"
repo "$r"
commit_file "$r" moru.conf 'kind = plain' 'chore: conf'
commit_file "$r" CHANGELOG.md $'# Changelog\n\n## [0.1.0]' 'feat: one'
git_ -C "$r" tag -a v0.1.0 -m r
git_ -C "$r" branch -f main HEAD
expect "pre-push with a moru.conf: develop at its release" 0 git -C "$r" push -q --atomic origin develop main v0.1.0
commit_file "$r" b.txt 1 'fix: b'
expect "pre-push refuses develop at a version not above the latest release" 1 git -C "$r" push -q origin develop
has "  … says so" "not above the latest release v0.1.0"
git_ -C "$r" tag -a v0.2.0 -m r
expect "pre-push with a moru.conf refuses a release tag of another version" 1 git -C "$r" push -q origin v0.2.0
git_ -C "$r" tag -d v0.2.0 >/dev/null
git_ -C "$r" branch -f main HEAD
expect "pre-push with a moru.conf refuses main at a commit no release tag points at" 1 git -C "$r" push -q origin main
# A heading in a fenced block above the newest section is no section.
commit_file "$r" CHANGELOG.md $'# Changelog\n\n```\n## [9.9.9]\n```\n\n## [0.1.1]\n\n## [0.1.0]' 'fix: c'
expect "pre-push accepts develop once its version is raised" 0 git -C "$r" push -q origin develop
git_ -C "$r" tag -a v0.1.1 -m r
git_ -C "$r" branch -f main HEAD
expect "pre-push reads a tag's version as check-version.py does, past a fenced heading" 0 git -C "$r" push -q --atomic origin main v0.1.1
# moru itself has no moru.conf, only its .moru/: its develop is checked too.
r="$tmp/push-version-moru"
repo "$r"
mkdir "$r/.moru"
commit_file "$r" .moru/README.md '# .moru' 'chore: source'
commit_file "$r" CHANGELOG.md $'# Changelog\n\n## [0.1.0]' 'feat: one'
git_ -C "$r" tag -a v0.1.0 -m r
git_ -C "$r" branch -f main HEAD
expect "pre-push in moru: develop at its release" 0 git -C "$r" push -q --atomic origin develop main v0.1.0
commit_file "$r" b.txt 1 'fix: b'
expect "pre-push in moru refuses develop at a version not above the latest release" 1 git -C "$r" push -q origin develop
has "  … says so" "not above the latest release v0.1.0"

finish
