#!/usr/bin/env bash
# Regression tests of the release procedures (.moru/scripts/release.sh, which
# `just release`, `just hotfix` and `just abandon` run;
# .moru/rules/releasing.md), with the hooks on and each kept release pushed
# with the command the script prints, so a rule or hook change that breaks one
# fails here; and of the unpushed commits squashed on develop
# (.moru/rules/versioning.md#branches). Only the setup (the commits that stand
# for a task's work) is made without the hooks.
# shellcheck source=shared/private.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/private.sh"

r="$tmp/proc"
repo "$r"
g() { git -C "$r" "$@"; }
rel() { (cd "$r" && "$scripts/release.sh" "$@"); }
# version <x.y.z>...: CHANGELOG.md with a section per version, newest first,
# committed without the hooks.
version() {
  printf '# Changelog\n' >"$r/CHANGELOG.md"
  printf '\n## [%s]\n' "$@" >>"$r/CHANGELOG.md"
  git_ -C "$r" add CHANGELOG.md
  git_ -C "$r" commit -qm "feat: version $1"
}
# checked [branch]: the release checks recorded in a fresh clone of the
# branch (develop by default), as `just verify-release` ends.
checked() {
  rm -rf "$tmp/clone"
  git clone -q -b "${1:-develop}" "$r" "$tmp/clone"
  (cd "$tmp/clone" && "$scripts/release.sh" checked) >/dev/null
}
# push: the push command the last release printed, run.
push() {
  local command
  command="$(grep -m1 '^  git push ' <<<"$out")" || {
    fail "$1" "no push command in: $out"
    return
  }
  # shellcheck disable=SC2086  # the printed command, split into its words
  expect "$1" 0 git -C "$r" ${command#  git }
}
main_at() {
  if [[ "$(g rev-parse main)" == "$(g rev-parse "$2^{commit}")" ]]; then pass "$1"; else fail "$1" "main at $(g describe --always main)"; fi
}

# A history longer than a pipe takes in one write (abandon reads it whole).
for i in $(seq 60); do commit_file "$r" history.txt "$i" "chore: history $i"; done
version 0.1.0
expect "release refuses a commit the release checks have not passed at" 1 rel release
has "  … says to run them" "just release-check"
git clone -q -b develop "$r" "$tmp/dirty"
printf 'x\n' >"$tmp/dirty/new.txt"
expect "the release checks are not recorded in a tree with an untracked file" 1 env -C "$tmp/dirty" "$scripts/release.sh" checked
rm -rf "$tmp/dirty"
checked
printf 'x\n' >"$r/untracked.txt"
expect "release refuses a working tree with an untracked file" 1 rel release
rm "$r/untracked.txt"
g switch -q -c feature/x
expect "release refuses a branch other than develop" 1 rel release
g switch -q develop
g branch -q -D feature/x
git_ -C "$r" tag v0.1.0
expect "release refuses a lightweight tag of its version" 1 rel release
has "  … says to delete it" "a lightweight tag v0.1.0 exists here, which is no release: delete it"
git_ -C "$r" tag -d v0.1.0 >/dev/null
expect "release: the first one creates main and tags it" 0 rel release
main_at "  … main at the tag" v0.1.0
if [[ "$(g cat-file -t v0.1.0)" == tag ]]; then pass "  … an annotated tag"; else fail "  … an annotated tag"; fi
# Named as repo_name names it: here by origin, a local directory.
subject="$(g for-each-ref --format='%(contents:subject)' refs/tags/v0.1.0)"
if [[ "$subject" == "proc.remote v0.1.0" ]]; then pass "  … its message names the repository"; else fail "  … its message names the repository" "$subject"; fi
expect "abandoning the first release deletes main" 0 rel abandon 0.1.0
if [[ -z "$(g branch --list main)" && -z "$(g tag --list v0.1.0)" ]]; then pass "  … and its tag"; else fail "  … and its tag" "$(g branch --list main) $(g tag)"; fi
expect "an abandoned release cut again" 0 rel release
push "release push: the printed command, atomically"
g tag -d v0.1.0 >/dev/null
expect "release refuses a version origin holds" 1 rel release
has "  … says so" "origin holds the tag v0.1.0"
g fetch -q origin tag v0.1.0
expect "release refuses a version already released" 1 rel release
has "  … says the tag exists" "the tag v0.1.0 exists"

# *Branches*: the unpushed develop commits squashed on top of what is pushed.
commit_file "$r" b.txt 1 "feat: add b"
commit_file "$r" c.txt 1 "fix: add c"
g reset -q --soft origin/develop
g commit -qm "feat: add b and c" >/dev/null
expect "unpushed develop commits squashed, then pushed without force" 0 g push -q origin develop

# *Abandon*: main back to the release before; a pushed release is refused.
version 0.1.1 0.1.0
checked
# Listed first (by name), ahead of more worktrees than one write of the
# listing holds.
g worktree add -q "$tmp/0-main" main
for i in $(seq 150); do git_ -C "$r" worktree add -q --detach "$tmp/wt-$i"; done
expect "release refuses while main is checked out in a worktree" 1 rel release
if [[ -z "$(g tag --list v0.1.1)" ]] && [[ "$(g rev-parse main)" == "$(g rev-parse 'v0.1.0^{commit}')" ]]; then pass "  … before it tags or moves main"; else fail "  … before it tags or moves main"; fi
g worktree remove "$tmp/0-main"
for i in $(seq 150); do git_ -C "$r" worktree remove "$tmp/wt-$i"; done
url="$(g remote get-url origin)"
g remote set-url origin "$tmp/missing"
expect "a later release, while origin cannot be listed" 0 rel release
has "  … its push says the earlier tags are not named" "origin could not be listed to name them"
n="$(grep -c 'does not appear to be a git repository' <<<"$out")"
if ((n == 1)); then pass "  … git's error shown once"; else fail "  … git's error shown once" "$out"; fi
expect "abandon refuses while origin cannot be listed and its remote-tracking refs are left" 1 rel abandon 0.1.1
g for-each-ref --format='%(refname)' refs/remotes/origin | while IFS= read -r ref; do g update-ref --no-deref -d "$ref"; done
g worktree add -q "$tmp/wt-main" main
expect "abandon refuses while main is checked out in a worktree" 1 rel abandon 0.1.1
if [[ -n "$(g tag --list v0.1.1)" ]]; then pass "  … before it deletes the tag"; else fail "  … before it deletes the tag"; fi
g worktree remove "$tmp/wt-main"
g switch -q -c feature/y
expect "abandon refuses a branch other than develop" 1 rel abandon 0.1.1
g switch -q develop
g branch -q -D feature/y
printf 'x\n' >>"$r/history.txt"
expect "abandon refuses a working tree with changes" 1 rel abandon 0.1.1
g checkout -q history.txt
expect "abandon refuses a version given with its v" 1 rel abandon v0.1.1
has "  … says to give it without" "without the v"
expect "abandon refuses a revision, not a version" 1 rel abandon '0.1.1^{}'
has "  … says to give a version" "<x.y.z>"
git_ -C "$r" tag -a v0.1.1-rc1 -m rc main
expect "abandon refuses a tag that is no release's version" 1 rel abandon 0.1.1-rc1
git_ -C "$r" tag -d v0.1.1-rc1 >/dev/null
expect "abandon stops when the release tags cannot be listed" 2 env PATH="$(path_without uv)" bash -c "cd '$r' && '$scripts/release.sh' abandon 0.1.1"
if [[ -n "$(g tag --list v0.1.1)" ]] && [[ "$(g rev-parse main)" == "$(g rev-parse 'v0.1.1^{commit}')" ]]; then pass "  … before it deletes the tag or main"; else fail "  … before it deletes the tag or main" "$out"; fi
expect "abandon goes on while origin cannot be listed once no remote-tracking ref is left" 0 rel abandon 0.1.1
main_at "  … main back to the release before" v0.1.0
g remote set-url origin "$url"
g fetch -q origin
commit_file "$r" d.txt 1 "fix: add d"
checked
expect "an abandoned release cut again at the same version" 0 rel release
push "  … and pushed"
expect "abandon refuses a release origin holds" 1 rel abandon 0.1.1
has "  … says it is never abandoned" "never abandoned"

# *Push*: a release left local (deployed) goes in the next release's push;
# a release abandoned after it moves main back to it.
version 0.1.2 0.1.1
checked
expect "a release left local" 0 rel release
# A pre-release tag between the two is no release to go back to.
commit_file "$r" e.txt 1 "fix: add e"
git_ -C "$r" tag -a v0.1.3-rc1 -m rc
version 0.1.3 0.1.2
checked
expect "  … then the next" 0 rel release
expect "abandon refuses a release main has moved past" 1 rel abandon 0.1.2
has "  … says only the newest is abandoned" "only the newest release"
expect "  … abandoned" 0 rel abandon 0.1.3
main_at "  … main back to the release left local, not to origin's" v0.1.2
commit_file "$r" f.txt 1 "fix: add f"
# A pre-release or lightweight tag is no release: never pushed with one.
git_ -C "$r" tag -a v0.1.2-rc1 -m rc main
git_ -C "$r" tag v0.0.5 main
checked
expect "  … cut again" 0 rel release
has "a release's push names an earlier release left local" "v0.1.3 v0.1.2"
push "  … which is pushed with it"

# A hotfix: one commit on main, released, merged into develop uncommitted.
version 0.2.0 0.1.3
g switch -q -c hotfix/h main
version 0.1.4 0.1.3
commit_file "$r" h.txt 1 "fix: add h"
checked hotfix/h
expect "hotfix refuses a branch of more than one commit on main" 1 rel hotfix
has "  … says to squash it" "squash it into one"
g reset -q --soft main
git_ -C "$r" commit -qm "fix: add h"
# A merge of another branch is not one commit, though its first parent is main.
h="$(g rev-parse HEAD)"
g branch -q side "$h"
g reset -q --hard main
git_ -C "$r" merge -q --no-ff -m "fix: add h" side
checked hotfix/h
expect "hotfix refuses a merge commit on main" 1 rel hotfix
has "  … says to squash it" "squash it into one"
g reset -q --hard "$h"
g branch -q -D side
expect "hotfix refuses a commit the release checks have not passed at" 1 rel hotfix
has "  … says to run them" "just release-check"
checked hotfix/h
printf 'x\n' >"$r/untracked.txt"
expect "hotfix refuses a working tree with an untracked file" 1 rel hotfix
rm "$r/untracked.txt"
g branch -q -m develop away
held="$(g rev-parse -q --verify refs/remotes/origin/develop || true)"
[[ -z "$held" ]] || g update-ref -d refs/remotes/origin/develop
expect "hotfix refuses without a develop, before the cut" 1 rel hotfix
has "  … says so" "there is no develop"
[[ -z "$(g tag -l 'v0.1.4')" ]] || fail "  … and cuts nothing" "$(g tag -l)"
g branch -q -m away develop
[[ -z "$held" ]] || g update-ref refs/remotes/origin/develop "$held"
g switch -q -c fix/h
expect "hotfix refuses a branch other than hotfix/<slug>" 1 rel hotfix
g switch -q hotfix/h
g branch -q -D fix/h
g worktree add -q "$tmp/wt" develop
expect "hotfix refuses while develop is checked out in another worktree" 1 rel hotfix
if [[ -z "$(g tag --list v0.1.4)" ]]; then pass "  … before it tags"; else fail "  … before it tags"; fi
g worktree remove "$tmp/wt"
expect "hotfix: main at its commit, tagged, merged into develop uncommitted" 0 rel hotfix
has "  … develop keeps its version above the hotfix's" "it keeps its version 0.2.0"
main_at "  … main at the hotfix's tag" v0.1.4
if [[ "$(g symbolic-ref --short HEAD)" == develop ]] && g rev-parse -q --verify MERGE_HEAD >/dev/null; then pass "  … develop merging main"; else fail "  … develop merging main"; fi
expect "abandon refuses while a hotfix's merge is not committed" 1 rel abandon 0.1.4
has "  … names the abort" "git merge --abort"
if g rev-parse -q --verify MERGE_HEAD >/dev/null && [[ -n "$(g tag --list v0.1.4)" ]]; then pass "  … the merge and the release kept"; else fail "  … the merge and the release kept" "$(g status --porcelain)"; fi
g merge --abort
expect "  … abandoned once the merge is aborted" 0 rel abandon 0.1.4
if ! g rev-parse -q --verify MERGE_HEAD >/dev/null && [[ -z "$(g status --porcelain)" ]]; then pass "  … develop as before"; else fail "  … develop as before" "$(g status --porcelain)"; fi
main_at "  … main back to the release before" v0.1.3
# hotfix_merged: the hotfix released again, and develop's merge committed,
# keeping develop's version and adding the hotfix's section.
hotfix_merged() {
  g switch -q hotfix/h
  expect "$1" 0 rel hotfix
  printf '# Changelog\n\n## [0.2.0]\n\n## [0.1.4]\n\n## [0.1.3]\n' >"$r/CHANGELOG.md"
  g add CHANGELOG.md
  g commit -q --no-edit >/dev/null
}
hotfix_merged "a hotfix cut again"
expect "abandoning a hotfix undoes develop's merge" 0 rel abandon 0.1.4
if ! g rev-parse -q --verify 'HEAD^2' >/dev/null && [[ "$(g rev-parse HEAD:CHANGELOG.md)" != "$(g rev-parse hotfix/h:CHANGELOG.md)" ]]; then pass "  … develop before the merge"; else fail "  … develop before the merge"; fi
main_at "  … main back to the release before" v0.1.3
hotfix_merged "a hotfix cut once more"
printed="$out"
commit_file "$r" k.txt 1 "feat: add k"
expect "abandon refuses a hotfix develop has moved past" 1 rel abandon 0.1.4
has "  … says to take it out first" "take the hotfix out of develop first"
g reset -q --hard HEAD~1
# origin's develop at a commit not fetched here: whether it holds the merge is
# unknown, so the merge is not undone.
pushed="$(git --git-dir="$r.remote" rev-parse develop)"
unseen="$(git --git-dir="$r.remote" commit-tree "$pushed^{tree}" -p "$pushed" -m "fix: elsewhere")"
git --git-dir="$r.remote" update-ref refs/heads/develop "$unseen"
expect "abandon refuses a hotfix while origin's develop is at a commit not fetched here" 1 rel abandon 0.1.4
has "  … says to fetch" "a commit not fetched here"
git --git-dir="$r.remote" update-ref refs/heads/develop "$pushed"
# Pushed by URL, so origin/develop here stays behind what origin holds.
g push -q "$(g remote get-url origin)" develop
expect "abandon refuses a hotfix whose merge origin's develop holds" 1 rel abandon 0.1.4
has "  … says so" "origin's develop holds the merge of v0.1.4"
out="$printed"
push "a hotfix: its release and develop's merge of main pushed"
# develop's later unpushed commits squash on top of that merge (*Branches*).
commit_file "$r" i.txt 1 "feat: add i"
commit_file "$r" j.txt 1 "fix: add j"
g reset -q --soft HEAD~2
g commit -qm "feat: add i and j" >/dev/null
checked
expect "  … and the next release, fast-forwarded from develop" 0 rel release
push "  … pushed"

# Abandoning moves main back to the release before the abandoned one, also one
# develop does not hold (a hotfix whose merge was given up).
for fix in 0.2.1 0.2.2; do
  g switch -q -c "hotfix/$fix" main
  version "$fix" 0.2.0
  checked "hotfix/$fix"
  rel hotfix >/dev/null 2>&1
  g merge --abort
done
expect "abandon after a hotfix develop does not hold" 0 rel abandon 0.2.2
main_at "  … main back to that hotfix, the release before" v0.2.1
# A release cut at develop's merge of a hotfix holds it through the merge's
# second parent: abandoned, main goes back to the hotfix.
version 0.3.0 0.2.0
checked
expect "release refuses while develop does not hold main's release" 1 rel release
has "  … says main cannot be fast-forwarded" "cannot be fast-forwarded"
g merge -q --no-ff --no-commit main 2>/dev/null || true
printf '# Changelog\n\n## [0.3.0]\n\n## [0.2.1]\n\n## [0.2.0]\n' >"$r/CHANGELOG.md"
g add CHANGELOG.md
g commit -q --no-edit >/dev/null
checked
expect "a release cut at develop's merge of a hotfix" 0 rel release
expect "  … abandoned" 0 rel abandon 0.3.0
main_at "  … main back to the hotfix it merged" v0.2.1

# No version below the latest release is released.
version 0.0.9
checked
expect "release refuses a version below the latest release" 1 env -C "$r" "$scripts/release.sh" release
has "  … says so" "is not above the latest release v0.2.1"

# A hotfix right after a release, in a repository whose pushes check develop's
# version (it has a moru.conf): develop, with no task since or carrying the
# hotfix's version, takes the PATCH after the hotfix's.
r="$tmp/proc2"
repo "$r"
commit_file "$r" moru.conf 'kind = plain' 'chore: conf'
version 0.1.0
g switch -q -c hotfix/early
version 0.1.1 0.1.0
expect "hotfix refuses a repository with no main" 1 rel hotfix
has "  … says so" "there is no main to fix"
g switch -q develop
g branch -q -D hotfix/early
checked
g remote rename origin kept
expect "release in a repository with no origin" 0 rel release
has "  … says there is none" "this repository has no remote origin"
g remote rename kept origin
push "  … pushed once origin is added"
# changelog <section>...: CHANGELOG.md with these sections, each a heading and
# its entry, committed without the hooks.
changelog() {
  printf '# Changelog\n' >"$r/CHANGELOG.md"
  printf '\n%s\n' "$@" >>"$r/CHANGELOG.md"
  git_ -C "$r" add CHANGELOG.md
  git_ -C "$r" commit -qm "fix: changelog"
}
g switch -q -c hotfix/a main
changelog $'## [0.1.1]\n\n- fix a' '## [0.1.0]'
checked hotfix/a
before="$(g rev-parse develop)"
expect "hotfix right after a release" 0 rel hotfix
has "  … names the PATCH develop takes" "it takes 0.1.2"
printed="$out"
if g rev-parse -q --verify MERGE_HEAD >/dev/null && [[ "$(g rev-parse HEAD)" == "$before" ]]; then pass "  … develop merging main, not fast-forwarded to it"; else fail "  … develop merging main, not fast-forwarded to it" "$(g log --oneline -3)"; fi
g commit -q --no-edit >/dev/null
expect "  … develop left at the hotfix's version: its push is refused" 1 g push -q --atomic origin develop main v0.1.1
has "  … says why" "not above the latest release v0.1.1"
printf '# Changelog\n\n## [0.1.2]\n\n## [0.1.1]\n\n- fix a\n\n## [0.1.0]\n' >"$r/CHANGELOG.md"
g add CHANGELOG.md
g commit -q --amend --no-edit >/dev/null
out="$printed"
push "  … raised to the following PATCH: pushed"
# develop carries the hotfix's version (0.1.2), with an entry of its own.
changelog $'## [0.1.2]\n\n- develop\'s entry' $'## [0.1.1]\n\n- fix a' '## [0.1.0]'
g switch -q -c hotfix/b main
changelog $'## [0.1.2]\n\n- fix b' $'## [0.1.1]\n\n- fix a' '## [0.1.0]'
checked hotfix/b
expect "hotfix while develop carries its version" 0 rel hotfix
has "  … names the PATCH develop takes" "it takes 0.1.3"
printed="$out"
printf '# Changelog\n\n## [0.1.3]\n\n- develop'"'"'s entry\n\n## [0.1.2]\n\n- fix b\n\n## [0.1.1]\n\n- fix a\n\n## [0.1.0]\n' >"$r/CHANGELOG.md"
g add CHANGELOG.md
resolved="$(g rev-parse :CHANGELOG.md)"
expect "abandon refuses a hotfix's merge resolved and not committed" 1 rel abandon 0.1.2
if g rev-parse -q --verify MERGE_HEAD >/dev/null && [[ "$(g rev-parse :CHANGELOG.md)" == "$resolved" ]]; then pass "  … the merge and its resolution kept"; else fail "  … the merge and its resolution kept" "$(g status --porcelain)"; fi
g commit -q --no-edit >/dev/null
out="$printed"
push "  … develop raised past it: pushed"
# check-version refuses: the manifest and the changelog disagree.
printf '[workspace.package]\nversion = "9.9.9"\n' >"$r/Cargo.toml"
git_ -C "$r" add Cargo.toml
git_ -C "$r" commit -qm "chore: manifest"
checked
expect "release refuses a version check-version refuses" 1 rel release
has "  … says so" "the version is not ready for a release"
g switch -q -c hotfix/c main
printf '[workspace.package]\nversion = "9.9.9"\n' >"$r/Cargo.toml"
git_ -C "$r" add Cargo.toml
changelog '## [0.1.3]' '## [0.1.2]'
checked hotfix/c
expect "hotfix refuses a version check-version refuses" 1 rel hotfix
has "  … says so" "the version is not ready for a release"

finish
