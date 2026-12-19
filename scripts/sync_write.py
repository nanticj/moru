"""Writes, or with --check compares, the files sync.py generates in a
repository: each replaced by rename, the MANIFEST last, and only in a
member without unrelated uncommitted changes (unmanaged_changes)."""

import contextlib
import os
import subprocess
import sys
from pathlib import Path

import moru_regions
import moru_repo
from sync_render import error

MANIFEST = moru_regions.MANIFEST
STAGED_SUFFIX = ".moru-sync"
LINK_FIX = (
    "a symlink or other non-regular file in place of a generated file (remove it, with 'git rm' if it is "
    "committed, then sync again)"
)
DIR_FIX = (
    "git would commit the link, not the copies under it: replace it with a real directory and, "
    "if the link is committed, commit that, then sync again"
)


def is_link_or_special(path: Path) -> bool:
    """A symlink, or something other than a regular file: never moru's copy."""
    return path.is_symlink() or (path.exists() and not path.is_file())


def executable(path: Path) -> bool:
    """Whether the file is executable by this user."""
    return os.access(path, os.X_OK)


def linked(root: Path, paths: list[str]) -> list[str]:
    """Of the paths a MANIFEST lists, the files that are symlinks or not
    regular files, and the symlinked directories on their paths
    (moru_repo.linked_dir), each once (a file holding regions has several
    entries, a directory several files)."""
    found = []
    for path in paths:
        file = path.partition("#")[0]
        if link := moru_repo.linked_dir(root, file):
            found.append(link)
        elif is_link_or_special(root / file):
            found.append(file)
    return list(dict.fromkeys(found))


class Writer:
    """Writes (or, with check, compares) generated files into a repository."""

    def __init__(self, root: Path, label: str, fix: str, *, check: bool) -> None:
        self.root, self.label, self.fix, self.check = root, label, fix, check
        self.written = 0

    def same(self, rel: str, data: bytes, *, make_executable: bool) -> bool:
        """The destination is a regular file with this content and executable bit."""
        dest = self.root / rel
        if (
            moru_repo.linked_dir(self.root, rel)
            or dest.is_symlink()
            or not dest.is_file()
        ):
            return False
        return dest.read_bytes() == data and executable(dest) == make_executable

    def apply(self, out: dict[str, bytes], executables: set[str], *, ok: bool) -> bool:
        """Write or compare every file, in order; the MANIFEST, if any, last,
        and written only when ok (nothing failed before) still holds."""
        for rel, data in out.items():
            make_executable = rel in executables
            # The MANIFEST (last) records what was written: after a failed
            # write or removal it would record content the member does not
            # have, or drop a stale copy that is still there.
            if rel == MANIFEST and not self.check and not ok:
                error(
                    f"{self.label}/{rel} not updated, since a write or removal failed"
                )
                continue
            if self.check:
                ok &= self.compare(rel, data, make_executable=make_executable)
            elif not self.same(rel, data, make_executable=make_executable):
                ok &= self.write(rel, data, make_executable=make_executable)
        return ok

    def compare(self, rel: str, data: bytes, *, make_executable: bool) -> bool:
        """--check: whether the file is up to date."""
        # The MANIFEST too, its source line included: a checkout is synced
        # only at the pinned release, so the commit it names differs only
        # after that release was cut again (versioning.md#release-procedure).
        fresh = self.same(rel, data, make_executable=make_executable)
        if fresh:
            return True
        dest = self.root / rel
        if link := moru_repo.linked_dir(self.root, rel):
            print(
                f"sync --check: {self.label}/{rel} is reached through the symlink {link} ({DIR_FIX})",
                file=sys.stderr,
            )
            return False
        # As a sync reports it: restoring the file would not replace a link
        # that is itself committed.
        if is_link_or_special(dest):
            print(f"sync --check: {self.label}/{rel} is {LINK_FIX}", file=sys.stderr)
            return False
        named = moru_regions.manifest_source(
            dest.read_bytes() if dest.is_file() else b""
        )
        expected = moru_regions.manifest_source(data)
        # The same release from another commit: that release was cut again.
        if (
            rel == MANIFEST
            and named
            and named != expected
            and named.split()[1:] == expected.split()[1:]
        ):
            print(
                f"sync --check: {self.label}/{rel} names {named}, expected {expected}: sync again "
                "('just sync-moru' there, or this script for a release not pushed)",
                file=sys.stderr,
            )
        else:
            print(
                f"sync --check: {self.label}/{rel} is out of date ({self.fix})",
                file=sys.stderr,
            )
        return False

    def write(self, rel: str, data: bytes, *, make_executable: bool) -> bool:
        """Replace the file by rename, never in place: a running script (e.g.
        a guard.sh waiting on a long build) keeps reading the file it opened,
        and bash reads scripts incrementally."""
        dest = self.root / rel
        if link := moru_repo.linked_dir(self.root, rel):
            error(
                f"{self.label}/{rel} is reached through the symlink {link}; left unchanged ({DIR_FIX})"
            )
            return False
        if is_link_or_special(dest):
            error(
                f"{self.label}/{rel} is a symlink or not a regular file; left unchanged "
                "(replace it with a regular file, or remove it)"
            )
            return False
        staged = dest.with_name(dest.name + STAGED_SUFFIX)
        try:
            dest.parent.mkdir(parents=True, exist_ok=True)
            staged.unlink(missing_ok=True)
            staged.write_bytes(data)
            if make_executable:
                umask = os.umask(0)
                os.umask(umask)
                # As `chmod +x`: execute for everyone the umask allows.
                staged.chmod(staged.stat().st_mode | (0o111 & ~umask))
            staged.replace(dest)
        except OSError:
            with contextlib.suppress(OSError):
                staged.unlink(missing_ok=True)
            error(f"cannot write {self.label}/{rel} (left unchanged)")
            return False
        self.written += 1
        return True


def unmanaged_changes(root: Path, repo: str, managed: set[str]) -> bool:
    """Refuse a member whose tracked files have uncommitted changes outside
    the paths the sync writes, anything under .moru/ (which holds only
    generated files), moru.conf (where the pin is raised) and the files the
    MANIFEST lists, as committed and as in the working tree, so the sync does
    not land among unrelated work. Changes to those paths (a sync not yet
    committed, a copy it removed, a region it asked to remove, a generated
    copy removed on adoption) are allowed; so are untracked files, which a
    sync does not touch, in a submodule too. A file that holds regions
    (Cargo.toml, README.md, CLAUDE.md, …) counts as managed as a whole: an
    unrelated edit to it is not caught, though the sync rewrites only its
    regions. A directory that is not the top of its own repository
    (new-member.sh, before `git init`) has nothing to mix. The paths are
    compared here, not as pathspecs, which would follow
    GIT_LITERAL_PATHSPECS and the like. True when the sync may go on."""

    def git(*args: str) -> subprocess.CompletedProcess[bytes]:
        # LC_ALL=C: the "not a git repository" message below is matched.
        env = {**os.environ, "LC_ALL": "C"}
        return subprocess.run(
            ["git", "-C", str(root), *args], capture_output=True, env=env, check=False
        )

    top = git("rev-parse", "--show-toplevel")
    if top.returncode != 0:
        # Any other failure (a safe.directory refusal, a broken repository)
        # must not skip the check unnoticed.
        if b"not a git repository" in top.stderr:
            return True
        error(
            f"cannot tell whether {repo} is a git repository: {top.stderr.decode(errors='replace').strip()}"
        )
        return False
    if Path(os.fsdecode(top.stdout.rstrip(b"\n"))) != root:
        return True
    managed = set(managed)
    committed = git("show", f"HEAD:{MANIFEST}")
    working = root / MANIFEST
    for data in (
        committed.stdout if committed.returncode == 0 else b"",
        working.read_bytes() if working.is_file() else b"",
    ):
        managed |= {
            path.partition("#")[0] for _, path in moru_regions.manifest_entries(data)
        }
    # A submodule moved to another commit, or with a tracked file changed, is
    # a change, whatever diff.ignoreSubmodules says. Its untracked files are
    # not: `none` would count them though --untracked-files=no does not.
    status = git(
        "status",
        "--porcelain",
        "-z",
        "--no-renames",
        "--untracked-files=no",
        "--ignore-submodules=untracked",
    )
    if status.returncode != 0:
        error(f"cannot read the status of {repo}")
        return False
    other = [
        path
        for entry in status.stdout.split(b"\0")
        if (path := os.fsdecode(entry[3:]))
        and path not in managed
        and not path.startswith(".moru/")
    ]
    if not other:
        return True
    error(
        f"{repo} has uncommitted changes to files the sync does not write; commit them, or restore them "
        "with 'git restore --staged --worktree -- <path>', first, so the sync is a change of its own:"
    )
    for path in other:
        print(f"  {path}", file=sys.stderr)
    return False


def report_conflicts(
    repo: str, edited: list[str], linked: list[str], owned: list[str], kept: list[str]
) -> bool:
    """Print a member's copies edited there, the links in place of generated
    files, the member's own files in moru's way and the edited copies in
    .moru/ moru no longer generates; True when there are none."""
    for paths, what in (
        (
            edited,
            "generated copies edited here (make the change in moru, or restore them with git)",
        ),
        (
            linked,
            "symlinks or other non-regular files in place of generated files or of their directories "
            "(replace each with a real file or directory and, if the link is committed, commit that, then sync again)",
        ),
        (owned, "files moru now generates already exist here (move them aside)"),
        (
            kept,
            "copies moru no longer generates, edited here, in .moru/, which holds only moru's copies "
            "(remove them; a rule of this repository's own goes to docs/rules.md)",
        ),
    ):
        if paths:
            error(f"{repo}: {what}:")
            for rel in paths:
                print(f"  {rel}", file=sys.stderr)
    return not (edited or linked or owned or kept)
