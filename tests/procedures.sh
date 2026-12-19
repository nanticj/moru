#!/usr/bin/env bash
# Regression tests of the procedures .moru/rules/versioning.md writes out (*Release
# procedure*, *Branches*), each step run as written with the hooks on and each
# kept release pushed to a remote, so a rule or hook change that breaks one
# fails here. Only the setup (the commits that stand for a task's work, and
# the first `main`) is made without the hooks.
# shellcheck source=shared/private.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/private.sh"

r="$tmp/proc"
repo "$r"
g() { git -C "$r" "$@"; }
# release <x.y.z>: step 2 of *Release procedure*.
release() {
  g switch -q main
  g merge -q --ff-only develop
  g tag -a "v$1" -m "proc v$1"
  g switch -q develop
}

commit_file "$r" a.txt 1 "feat: start"
git_ -C "$r" branch main
release 0.1.0
expect "release push: develop, main and the tag, atomically" 0 g push -q --atomic origin develop main v0.1.0

# *Branches*: the unpushed develop commits squashed on top of what is pushed.
commit_file "$r" b.txt 1 "feat: add b"
commit_file "$r" c.txt 1 "fix: add c"
g reset -q --soft origin/develop
g commit -qm "feat: add b and c"
expect "unpushed develop commits squashed, then pushed without force" 0 g push -q origin develop

# *Abandon*: tag deleted, main back to origin/main, the version cut again.
release 0.1.1
g tag -d v0.1.1 >/dev/null
g branch -q -f main origin/main
commit_file "$r" d.txt 1 "fix: add d"
release 0.1.1
expect "an abandoned release cut again and pushed" 0 g push -q --atomic origin develop main v0.1.1

# *Push*: a release left local (deployed) goes in the next release's push;
# a release abandoned after it moves main back to it (*Abandon*).
commit_file "$r" e.txt 1 "fix: add e"
release 0.1.2
commit_file "$r" f.txt 1 "fix: add f"
release 0.1.3
g tag -d v0.1.3 >/dev/null
g branch -q -f main v0.1.2
commit_file "$r" f2.txt 1 "fix: add f2"
release 0.1.3
expect "a deployed release left local goes in the next push" 0 g push -q --atomic origin develop main v0.1.3 v0.1.2

# A hotfix: released from main, then merged into develop (not squashed);
# develop's later unpushed commits squash on top of that merge (*Branches*).
commit_file "$r" g.txt 1 "feat: add g"
g switch -q -c hotfix/h main
commit_file "$r" h.txt 1 "fix: add h"
g switch -q main
g merge -q --ff-only hotfix/h
g tag -a v0.1.4 -m "proc v0.1.4"
g switch -q develop
g merge -q --no-edit main
commit_file "$r" i.txt 1 "feat: add i"
commit_file "$r" j.txt 1 "fix: add j"
g reset -q --soft HEAD~2
g commit -qm "feat: add i and j"
expect "a hotfix: its release and develop's merge of main pushed" 0 g push -q --atomic origin develop main v0.1.4
release 0.2.0
expect "  … and the next release, fast-forwarded from develop, pushed" 0 g push -q --atomic origin develop main v0.2.0

finish
