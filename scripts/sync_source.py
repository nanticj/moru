"""The moru checkout sync.py copies from: its revision, release tags and
files."""

import hashlib
import os
import re
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

import sync_render

MORU = Path(__file__).resolve().parent.parent
TEMPLATES = MORU / ".moru" / "templates"
EXIT_ERROR = 2
# The directory copied whole into every repository that follows moru, and
# the paths of moru's own code that renders and writes the copies.
SHARED = ".moru"
CODE = (SHARED, "scripts")
RULE = re.compile(r"\.moru/rules/[^/]+\.md")
REGION_TEMPLATE = re.compile(r"\.moru/templates/regions/[^/]+/[^/]+\.md")


@dataclass
class Source:
    """The moru checkout the copies come from."""

    rev: str
    tags: set[str]
    lightweight: set[str]
    rules: list[str]
    files: list[str]
    regions: list[str]

    def region_files(self) -> list[str]:
        """The files that hold Markdown regions (README.md, CLAUDE.md, llms.txt)."""
        return list(dict.fromkeys(path.split("/")[3] for path in self.regions))

    def region_names(self, target: str) -> list[str]:
        """The regions of one file, in order."""
        prefix = f".moru/templates/regions/{target}/"
        return [
            path.removeprefix(prefix).removesuffix(".md")
            for path in self.regions
            if path.startswith(prefix)
        ]


def sha256(data: bytes) -> str:
    """The hex SHA-256 of the data, as the MANIFEST records it."""
    return hashlib.sha256(data).hexdigest()


# Apart from the other git() helpers, as moru_repo.py says.
def git(*args: str) -> str | None:
    """The output of a git command in moru; None when it fails."""
    result = subprocess.run(
        ["git", "-C", str(MORU), *args],
        capture_output=True,
        text=True,
        errors="surrogateescape",
        check=False,
    )
    return result.stdout if result.returncode == 0 else None


def source_files(directory: str) -> list[str] | None:
    """Sorted paths under the directory, tracked or untracked but never
    ignored (an untracked file marks the source -dirty), that are files on
    disk (a tracked one missing is refused first: hidden_files); None when
    git cannot list them."""
    listing = git(
        "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", directory
    )
    if listing is None:
        return None
    paths = {path for path in listing.split("\0") if path and (MORU / path).is_file()}
    # Byte order, whatever the locale: the MANIFEST lists them in this order.
    return sorted(paths, key=lambda path: path.encode(errors="surrogateescape"))


def hidden_files() -> list[str] | None:
    """Tracked paths under .moru/ or scripts/ (the code that renders and
    writes the copies) whose working-tree content git status
    does not vouch for: missing on disk, or marked skip-worktree (a sparse
    checkout) or assume-unchanged, which status leaves out, so a clean
    status at the tag would not mean the release's files. None when git
    cannot list them."""
    # -v tags skip-worktree entries `S`, assume-unchanged ones in lower case.
    listing = git("ls-files", "-z", "-v", "--", *CODE)
    if listing is None:
        return None
    hidden = []
    for entry in listing.split("\0"):
        tag, _, path = entry.partition(" ")
        if path and (tag == "S" or tag.islower() or not os.path.lexists(MORU / path)):
            hidden.append(path)
    return hidden


def fail(message: str) -> None:
    """Report an unreadable checkout and stop."""
    sync_render.error(message)
    sys.exit(EXIT_ERROR)


def read_source() -> Source:
    """The checkout's revision, release tags and files; exits on a git failure."""
    rev = git("rev-parse", "--short=12", "HEAD")
    if rev is None:
        fail(f"{MORU} is not a git checkout with a commit")
    status = git(
        "status",
        "--porcelain",
        "--untracked-files=all",
        "--ignore-submodules=none",
        "--",
        *CODE,
    )
    if status is None:
        fail(f"cannot read the status of {MORU}")
    hidden = hidden_files()
    if hidden is None:
        fail(f"cannot list the files of {MORU}")
    if hidden:
        sync_render.error(
            f"{MORU} does not hold these tracked files as committed (missing, or marked skip-worktree by a "
            "sparse checkout, or assume-unchanged); restore them ('git sparse-checkout disable', "
            "'git update-index --no-skip-worktree --no-assume-unchanged <path>', 'git restore <path>') "
            "or stage their removal, then sync again:"
        )
        for path in hidden or []:
            print(f"  {path}", file=sys.stderr)
        sys.exit(EXIT_ERROR)
    rev = str(rev).strip() + ("-dirty" if status else "")
    # The release tags moru is at (a commit can carry more than one): a
    # repository is synced only from the release its moru.conf pins, from a
    # clean checkout.
    tags: set[str] = set()
    lightweight: set[str] = set()
    if not status:
        # Annotated tags only, as a release is (versioning.md#terms): a
        # lightweight `v<x.y.z>` can never be pushed (pre-push refuses it),
        # so `just sync-moru` could never fetch it.
        listing = git(
            "for-each-ref",
            "--points-at",
            "HEAD",
            "--format=%(objecttype) %(refname:strip=2)",
            "refs/tags/v[0-9]*",
        )
        if listing is None:
            fail(f"cannot list the tags of {MORU}")
        refs = [line.split(" ", 1) for line in str(listing).splitlines()]
        tags = {name for kind, name in refs if kind == "tag"}
        # Named when it is the pin, so the refusal says why.
        lightweight = {name for kind, name in refs if kind == "commit"}
    files = source_files(SHARED)
    # A failed listing must not read as "nothing to generate": every copy
    # would then be stale.
    if files is None:
        fail(f"cannot list the files of {MORU}")
    files = files or []
    return Source(
        rev=rev,
        tags=tags,
        lightweight=lightweight,
        rules=[p for p in files if RULE.fullmatch(p)],
        files=files,
        regions=[p for p in files if REGION_TEMPLATE.fullmatch(p)],
    )
