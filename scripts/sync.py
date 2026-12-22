#!/usr/bin/env -S uv run --offline --no-python-downloads --no-config --quiet --no-project --managed-python --python >=3.15 python -S -E
# /// script
# requires-python = ">=3.15"
# dependencies = []
# ///
"""Copy moru's .moru/ into member repositories, and write what its templates
generate outside .moru/ in them and in moru itself.

    scripts/sync.py [--check] <member-dir>...  update members
    scripts/sync.py [--check] --self           update the moru repository

For a member repository, whose .moru/ directory holds moru's copies only:
  .moru/**              -> .moru/**, byte for byte (no placeholder or notice:
                           .moru/README.md says it is generated)
  .moru/templates/rustfmt.toml, LICENSE-*, SECURITY.md
                        -> the same name at the root ({{REPO}} substituted,
                           a generated notice added but to a license)
  .moru/templates/lints.toml  -> the `# >>> moru:lints` region of Cargo.toml
  .moru/templates/deny.toml   -> the `# >>> moru:deny` region of deny.toml
  .moru/templates/.gitignore, .gitattributes
                        -> the `# >>> moru:gitignore` / `gitattributes`
                           region of the root file, created (or put first)
                           when the file has none; the rest of each file
                           belongs to the repository
  .moru/templates/claude-settings.json
                        -> moru's hooks in .claude/settings.json (Claude
                           Code), merged with the repository's own settings,
                           which stay (moru_settings.py); created when
                           missing
  .moru/templates/regions/<file>/<name>.md
                        -> the `<!-- >>> moru:<name> -->` …
                           `<!-- <<< moru:<name> -->` region of <file>
                           (README.md, CLAUDE.md, llms.txt); every region
                           is required exactly once; the CLAUDE.md rules
                           region imports only the rule files of the
                           repository's kind (sync_layout.LANGUAGE_RULES)
  .moru/MANIFEST        -> sha256 of every generated file and region
A repository of kind = plain or python (moru.conf: no Rust) needs no
Cargo.toml and gets neither the TOML regions nor the Rust-only scripts
and root files (RUST_ONLY); a Rust one does not get PLAIN_ONLY.

--self, for the moru repository, runs the same code (sync_member.Member,
`own`) as for a public repository of kind = plain with no MANIFEST: its
.moru/ is the source, so only what the templates write outside .moru/ is
written; its CLAUDE.md imports every rule file but READ_WHEN_NEEDED. A region of its README.md,
CLAUDE.md or llms.txt with no template stops it, as a region a member's
MANIFEST names and moru no longer generates stops a member's sync (a
member's region that its MANIFEST does not name is the member's own text).

The files of .moru/ are those git tracks or would track (ignored files
are never copied). A generated file the MANIFEST lists but moru no longer
generates is removed when unedited; edited, it stays as the member's own
file, with a note, unless it is in .moru/ (which holds nothing of the
member's own). A region moru no longer generates, a generated file or region
edited in the member, such a stale copy edited in .moru/, or a file of the
member's own where moru now generates one stops the sync: remove the region
or the stale copy, restore the copy with git, or make the change in moru. A
file of the member's own in .moru/ that moru does not generate is
check-moru.py's finding (`just verify`), not the sync's.

A member with uncommitted changes to tracked files the sync does not write
(other than moru.conf) is refused, so the sync is a change of its own
(sync_write.unmanaged_changes).

A repository's moru.conf (.moru/scripts/moru_conf.py) pins the moru
release it follows, which this source must be (a checkout at that
annotated tag with no change under .moru/ or scripts/, the files a sync
reads, holding each of their tracked files as committed: one missing, marked
skip-worktree or assume-unchanged is refused, as git status does not show
it), and can make it private, which leaves out LICENSE-*, SECURITY.md and
the README.md and llms.txt regions.

A copy reached through a symlinked directory is refused, as a copy that is
itself a symlink is: git tracks the link, not the copy. Every input is
validated before anything is written, except such a directory on the path
of a copy the MANIFEST does not list yet, found when that copy is written:
the sync then writes the other copies but not the MANIFEST, and fails; once
the link is replaced (and that committed, when the link is), the next sync
completes it. A stale copy that cannot be removed also leaves the MANIFEST
as it was, so the next sync tries again.
--check writes nothing and fails if anything is out of date; when nothing
is, it says so, naming for a member the release and commit it checked
against.

Messages name a member by its repository name; a malformed moru.conf is
named with the directory given, and exits 2 once every other member named
is synced or checked. A pin lowered below the release the
MANIFEST names is not flagged: the checkout must be at the pinned release,
so a typo is refused anyway, and a lower pin that syncs was chosen.
Refused without a message of their own, since each is rare and nothing is
written: a .gitignore or .gitattributes that is a directory (a traceback);
a moru.conf that is a dangling symlink (read as no file: no release
pinned). A MANIFEST holding merge-conflict lines is refused as one not as a
sync writes it (one of its paths is empty): take either side of .moru/, then
sync. git's location variables
(GIT_DIR exported, as inside a git hook) are dropped first, so each git call
reads the repository it names.
"""

import os
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / ".moru" / "scripts"))

# Shared modules in .moru/scripts/, on the path set above, and this
# script's own beside it.
import moru_conf
import moru_settings
import sync_layout
import sync_member
import sync_render
import sync_source
from sync_source import MORU, TEMPLATES, Source

EXIT_USAGE = 2
# Rule files a session reads only when it needs them, so every other session
# does not load them.
READ_WHEN_NEEDED = {"releasing.md"}


def check_templates(source: Source) -> bool:
    """Each region template is its whole region, start marker first and end
    marker last. Checked before anything is written, so a broken template
    never reaches a member."""
    ok = True
    for target in source.region_files():
        for name in source.region_names(target):
            ok &= sync_render.template_ok(
                TEMPLATES / "regions" / target / f"{name}.md", name, target
            )
    for template, target, name in sync_layout.TOML_REGIONS + sync_layout.GIT_REGIONS:
        ok &= sync_render.template_ok(TEMPLATES / template, name, target)
    for template, _, _ in sync_layout.SETTINGS_REGIONS:
        ok &= settings_template_ok(TEMPLATES / template)
    return ok and rules_imported(source)


def settings_template_ok(template: Path) -> bool:
    """The settings template holds only `hooks`, and each hook of its groups
    runs moru_settings.COMMAND: a group of another command would not be
    recognised as moru's in a member (moru_settings.is_moru), so each sync
    would add it again, and one that runs claude-hook.py without the
    wrapper could run an interpreter of another directory."""
    try:
        settings = moru_settings.parse(template.read_bytes())
    except (OSError, moru_settings.SettingsError) as error:
        sync_render.error(f"{template.relative_to(MORU)}: {error}")
        return False
    problems = [f"a key other than hooks: {key}" for key in settings if key != "hooks"]
    for event, groups in settings.get("hooks", {}).items():
        problems += [
            f"a {event} group that does not run {moru_settings.COMMAND.strip()}"
            for group in groups
            if not moru_settings.is_moru(group)
            or not all(
                str(hook.get("command", "")).startswith(moru_settings.COMMAND)
                for hook in group.get("hooks", [])
            )
        ]
    for problem in problems:
        sync_render.error(f"{template.relative_to(MORU)}: {problem}")
    return not problems


def rules_imported(source: Source) -> bool:
    """The CLAUDE.md rules region imports exactly the files under .moru/rules/,
    but for READ_WHEN_NEEDED, which it names: a rule added or dropped without
    it would be missing or a dangling import."""
    template = TEMPLATES / "regions" / "CLAUDE.md" / "claude-rules.md"
    prefix = "@.moru/rules/"
    text = template.read_text()
    imported = {
        line.removeprefix(prefix)
        for line in text.splitlines()
        if line.startswith(prefix)
    }
    every = {Path(rule).name for rule in source.rules}
    rules = every - READ_WHEN_NEEDED
    unnamed = sorted(
        name for name in every & READ_WHEN_NEEDED if f"`.moru/rules/{name}`" not in text
    )
    for name in unnamed:
        sync_render.error(
            f"{template.relative_to(MORU)} does not name `.moru/rules/{name}`, which it does not import either; say when to read it"
        )
    for name in sorted(rules - imported):
        sync_render.error(
            f"{template.relative_to(MORU)} does not import .moru/rules/{name}; add '{prefix}{name}'"
        )
    for name in sorted(imported - rules):
        sync_render.error(
            f"{template.relative_to(MORU)} imports {name}, which .moru/rules/ does not have; remove it"
        )
    return rules == imported and not unnamed


def git_location_variables() -> list[str]:
    """The variables that point a git call at another repository
    (`git rev-parse --local-env-vars`); none when git cannot list them.

    All of them go, the configuration ones (`git -c`) too, unlike in the
    shell scripts (.moru/scripts/git-net.sh, git_drop_location), which keep
    those for a fetch: a sync fetches nothing, and a caller's `git -c`
    setting could change the git output it reads."""
    result = subprocess.run(
        ["git", "rev-parse", "--local-env-vars"],
        capture_output=True,
        text=True,
        check=False,
    )
    return result.stdout.split() if result.returncode == 0 else []


def main(argv: list[str]) -> int:
    for name in git_location_variables():
        os.environ.pop(name, None)
    check = self_ = False
    targets: list[str] = []
    for arg in argv:
        if arg in ("--check", "--self"):
            check |= arg == "--check"
            self_ |= arg == "--self"
        elif arg.startswith("-"):
            sync_render.error(f"unknown option '{arg}'")
            return usage()
        else:
            targets.append(arg)
    if self_ == bool(targets):
        return usage()
    source = sync_source.read_source()
    if not (source.rules and source.regions):
        sync_render.error("cannot list moru .moru/rules/ and .moru/templates/regions/")
        return 1
    if not check_templates(source):
        return 1
    if self_:
        own = sync_member.Member(sync_source.MORU, source, check=check, own=True)
        return 0 if own.sync() else 1
    status = 0
    malformed = False
    # Every member is synced, or checked, even after one fails.
    for target in targets:
        # Path("") is the current directory: an unset variable, not a member.
        if not target or not Path(target).is_dir():
            sync_render.error(f"no such directory '{target}'")
            status = 1
            continue
        try:
            ok = sync_member.Member(Path(target).resolve(), source, check=check).sync()
        except moru_conf.ConfError as error:
            sync_render.error(f"{target}: {error}")
            malformed = True
            continue
        status |= 0 if ok else 1
    return EXIT_USAGE if malformed else status


def usage() -> int:
    """Print the usage; the exit status of a usage error."""
    print(f"usage: {sys.argv[0]} [--check] (--self | <member-dir>...)", file=sys.stderr)
    return EXIT_USAGE


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
