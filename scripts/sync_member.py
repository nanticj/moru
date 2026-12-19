"""Sync one repository (sync.py): build every copy and region in memory,
validate, then write what changed and the MANIFEST last. The moru
repository itself goes through the same code (`own`): its .moru/ is the
source, so it gets no copy of it and no MANIFEST, only what the templates
write outside .moru/, and it imports every rule file (it is their source).

The executable bit is read from the file system (sync_write.executable),
in moru and in the member: a file system that reports every file as
executable (WSL drvfs mounted without `metadata`) never compares as up to
date, and is not supported (code.md: Linux only)."""

import sys
from pathlib import Path

import moru_conf
import moru_regions
import moru_repo
import moru_settings
import sync_render
from sync_render import error
from sync_source import MORU, TEMPLATES, Source, sha256
from sync_write import (
    MANIFEST,
    Writer,
    executable,
    is_link_or_special,
    linked,
    report_conflicts,
    unmanaged_changes,
)

# Regions marked with `#` comments, (template, file, name): the template is
# the whole region, markers included. The TOML ones need their markers in
# place; the git ones are created when missing (sync_render.git_region).
TOML_REGIONS = [
    ("lints.toml", "Cargo.toml", "lints"),
    ("deny.toml", "deny.toml", "deny"),
]
GIT_REGIONS = [
    (".gitignore", ".gitignore", "gitignore"),
    (".gitattributes", ".gitattributes", "gitattributes"),
]
# moru's hooks in Claude Code's project settings, merged into the
# repository's own (moru_settings.py); the file is created when missing.
SETTINGS_REGIONS = [("claude-settings.json", moru_settings.FILE, "claude-hooks")]
# Generated files (paths in the member) for one kind of repository only.
RUST_ONLY = {
    "rustfmt.toml",
    ".moru/scripts/check-deps.py",
    ".moru/scripts/check-lock.py",
    ".moru/scripts/check-paths.py",
    ".moru/scripts/crates.sh",
    ".moru/scripts/has-lib.sh",
    ".moru/scripts/dev-link.py",
    ".moru/scripts/moru_patch.py",
    ".moru/scripts/min-versions.sh",
    ".moru/scripts/semver.sh",
    ".moru/scripts/install-tools.sh",
    ".moru/scripts/tools.txt",
    ".moru/scripts/moru.just",
    ".moru/scripts/fmt.sh",
    ".moru/scripts/lint.sh",
    ".moru/scripts/test.sh",
    ".moru/scripts/test-flags.sh",
    ".moru/scripts/coverage.sh",
    ".moru/scripts/test-target.sh",
    ".moru/scripts/mutants.sh",
    ".moru/scripts/fuzz.sh",
    ".moru/scripts/msrv.sh",
    ".moru/scripts/gate-tool.sh",
    ".moru/scripts/check-pushed.sh",
    ".moru/scripts/check-size.py",
    ".moru/scripts/moru_size.py",
    ".moru/scripts/cargo-metadata.py",
}
PLAIN_ONLY = {".moru/scripts/moru-plain.just"}
# The files .moru/templates/ writes at the root, whole; LICENSE-* and
# SECURITY.md only in a public repository.
ROOT_FILES = ("rustfmt.toml", "LICENSE-MIT", "LICENSE-APACHE", "SECURITY.md")
PUBLIC_ONLY = {"LICENSE-MIT", "LICENSE-APACHE", "SECURITY.md"}
# The rule files that apply only to a repository whose kind (moru.conf)
# lists their language: rust.md is for a kind that lists rust; python.md
# also covers the Python tooling of every repository (moru's own scripts
# run on Python everywhere), so every repository imports it.
LANGUAGE_RULES = {"rust.md": "rust"}
RULES_REGION = ("CLAUDE.md", "claude-rules")
RULE_IMPORT = b"@.moru/rules/"


class Member:
    """One member repository and what the sync generates for it."""

    def __init__(
        self, root: Path, source: Source, *, check: bool, own: bool = False
    ) -> None:
        self.root, self.source, self.check, self.own = root, source, check, own
        # moru has no moru.conf: a public repository without Rust code.
        self.conf = moru_conf.Conf(kind="plain") if own else moru_conf.parse(root)
        self.repo = "moru" if own else moru_repo.repo_name(root)
        rust = moru_conf.has_rust(self.conf)
        self.marked = (TOML_REGIONS if rust else []) + GIT_REGIONS + SETTINGS_REGIONS
        self.left_out = PLAIN_ONLY if rust else RUST_ONLY
        private = self.conf.visibility == "private"
        self.region_files = ["CLAUDE.md"] if private else source.region_files()
        self.private = private
        self.removed = 0

    def validate(self) -> bool:
        """The pin, Cargo.toml and every region's markers, before anything is built."""
        if not self.own and not self.validate_pin():
            return False
        # Every file is checked, so each prints its findings.
        checked = [
            sync_render.check_marked_region(self.root, self.repo, file, name)
            for _, file, name in self.marked
        ]
        names = self.source.region_names
        checked += [
            sync_render.check_regions(self.root / t, f"{self.repo}/{t}", names(t))
            for t in self.region_files
        ]
        if self.own:
            checked += [self.own_stale_regions(t) for t in self.region_files]
        return all(checked)

    def own_stale_regions(self, target: str) -> bool:
        """No region of moru's own file lacks its template, which a sync would
        otherwise leave unchecked: moru has no MANIFEST to name a region it no
        longer generates, as a member's does. True when there is none."""
        path = self.root / target
        marked = moru_regions.named(path.read_bytes()) if path.is_file() else []
        names = [n for n in marked if n not in self.source.region_names(target)]
        for name in names:
            error(
                f"moru/{target}#{name} has no template .moru/templates/regions/{target}/{name}.md; "
                "remove the region with its markers, or restore its template, then sync again"
            )
        return not names

    def validate_pin(self) -> bool:
        """A member's Cargo.toml when it has Rust, and its pin: the release
        this checkout is at."""
        if moru_conf.has_rust(self.conf) and not (self.root / "Cargo.toml").is_file():
            error(
                f"{self.repo} has no Cargo.toml (a repository without Rust sets 'kind = python' "
                "or 'kind = plain' in moru.conf)"
            )
            return False
        if not self.conf.pin:
            error(
                f"{self.repo} pins no moru release; add 'moru = v<x.y.z>' to its moru.conf"
            )
            return False
        if self.conf.pin in self.source.lightweight:
            error(
                f"{self.repo} follows moru {self.conf.pin} (moru.conf), but {self.conf.pin} at this moru checkout "
                "is a lightweight tag, and a lightweight tag is no release (versioning.md#terms): a release "
                f"is tagged with an annotated tag ('git tag -a {self.conf.pin}')"
            )
            return False
        if self.conf.pin not in self.source.tags:
            # --check compares with this checkout, so the checkout must move;
            # a sync can instead fetch the pinned release in the member.
            fix = (
                f"check out {self.conf.pin} in this moru checkout, with no changes, and check again"
                if self.check
                else f"run 'just sync-moru' there, or, for a release not pushed yet, check out {self.conf.pin} "
                "in this moru checkout, with no changes, and sync again"
            )
            error(
                f"{self.repo} follows moru {self.conf.pin} (moru.conf), but this moru is at {self.source.rev}; {fix}"
            )
            return False
        return True

    def copies(self) -> tuple[dict[str, bytes], set[str]]:
        """The copied files (path in the repository -> content), in MANIFEST
        order, and those that are executable: .moru/ byte for byte (a
        member's only), then the root files the templates write."""
        out: dict[str, bytes] = {}
        executables: set[str] = set()
        for path in [] if self.own else self.source.files:
            if path == MANIFEST or path in self.left_out:
                continue
            out[path] = (MORU / path).read_bytes()
            if executable(MORU / path):
                executables.add(path)
        repo = self.repo.encode(errors="surrogateescape")
        for name in ROOT_FILES:
            if name in self.left_out or (self.private and name in PUBLIC_ONLY):
                continue
            origin = f".moru/templates/{name}"
            out[name] = sync_render.render(MORU / origin, origin, repo)
        return out, executables

    def region_content(self, target: str, name: str) -> bytes:
        """One Markdown region: its template, substituted; the rules region
        imports only the rule files of the repository's kind."""
        data = sync_render.substitute(
            (TEMPLATES / "regions" / target / f"{name}.md").read_bytes(),
            self.repo.encode(errors="surrogateescape"),
        )
        if (target, name) != RULES_REGION or self.own:
            return data
        languages = moru_conf.languages(self.conf)
        dropped = {
            RULE_IMPORT + rule.encode()
            for rule, language in LANGUAGE_RULES.items()
            if language not in languages
        }
        return b"".join(
            line + b"\n" for line in moru_regions.lines(data) if line not in dropped
        )

    def filled(self) -> dict[str, bytes] | None:
        """The files that hold regions, with their regions filled."""
        out: dict[str, bytes] = {}
        for template_name, file, name in self.marked:
            template = (TEMPLATES / template_name).read_bytes()
            if name == "lints" and "docs" in self.conf.skip:
                off = sync_render.docs_off(TEMPLATES / template_name)
                if off is None:
                    return None
                template = off
            if moru_regions.is_json(file):
                data = sync_render.settings_region(self.root / file, template)
            elif file.startswith(".git"):
                data = sync_render.git_region(self.root / file, name, template)
            else:
                data = sync_render.fill_region(
                    (self.root / file).read_bytes(), file, name, template
                )
            if data is None:
                error(f"{self.repo}/{file}: unterminated moru:{name}")
                return None
            out[file] = data
        for target in self.region_files:
            data = sync_render.fill_regions(
                self.root / target,
                f"{self.repo}/{target}",
                {
                    name: self.region_content(target, name)
                    for name in self.source.region_names(target)
                },
            )
            if data is None:
                return None
            out[target] = data
        return out

    def manifest(
        self, copies: dict[str, bytes], filled: dict[str, bytes]
    ) -> tuple[bytes, set[str]]:
        """The MANIFEST, and every path or region it generates."""
        lines = [
            "# moru common-rules manifest. Generated by moru scripts/sync.py; do not edit.",
            f"# source moru@{self.source.rev} {self.conf.pin}",
        ]
        # The files that hold regions are current too, as whole files.
        entries = [*copies, *filled]
        lines += [f"{sha256(data)} {rel}" for rel, data in copies.items()]
        for _, file, name in self.marked:
            entries.append(f"{file}#{name}")
            lines.append(
                f"{sha256(moru_regions.region(filled[file], file, name))} {file}#{name}"
            )
        for target in self.region_files:
            for name in self.source.region_names(target):
                entries.append(f"{target}#{name}")
                lines.append(
                    f"{sha256(moru_regions.region(filled[target], target, name))} {target}#{name}"
                )
        return "".join(f"{line}\n" for line in lines).encode(
            errors="surrogateescape"
        ), set(entries)

    def recorded(self) -> list[tuple[str, str]]:
        """The (hash, path) entries of the member's current MANIFEST."""
        path = self.root / MANIFEST
        return (
            list(moru_regions.manifest_entries(path.read_bytes()))
            if path.is_file()
            else []
        )

    def edited(self, out: dict[str, bytes]) -> list[str]:
        """Entries of the member's MANIFEST that moru still generates whose
        file or region has neither the recorded hash nor the new content
        (edited in the member; a copy already equal to the new output, e.g.
        after an interrupted sync, is not). Stale entries and links
        (linked) are handled apart."""
        found = []
        for recorded, path in self.recorded():
            file, _, name = path.partition("#")
            dest = self.root / file
            if is_link_or_special(dest) or not dest.is_file() or file not in out:
                continue
            actual, new = dest.read_bytes(), out[file]
            if name:
                if not moru_regions.present(new, file, name):
                    continue
                actual, new = (
                    moru_regions.region(actual, file, name),
                    moru_regions.region(new, file, name),
                )
            if sha256(actual) not in (recorded, sha256(new)):
                found.append(path)
        return found

    def stale(self, current: set[str]) -> tuple[list[str], list[str], dict[str, str]]:
        """Files and regions the member's MANIFEST lists but moru no longer
        generates, and the recorded hash of every file it lists."""
        files, regions, hashes = [], [], {}
        for recorded, path in self.recorded():
            if "#" not in path:
                hashes[path] = recorded
            if path in current:
                continue
            file, _, name = path.partition("#")
            if name:
                target = self.root / file
                if target.is_file() and moru_regions.present(
                    target.read_bytes(), file, name
                ):
                    regions.append(path)
            elif (self.root / path).exists():
                files.append(path)
        return files, regions, hashes

    def unedited(self, rel: str, recorded: str) -> bool:
        """A stale copy is a regular file, not reached through a symlink, with
        its recorded hash, so the sync may remove it."""
        path = self.root / rel
        return (
            not path.is_symlink()
            and path.is_file()
            and not moru_repo.linked_dir(self.root, rel)
            and sha256(path.read_bytes()) == recorded
        )

    def remove(self, rel: str, recorded: str) -> bool:
        """Remove a stale copy if it is unedited; False when the removal
        failed. An edited one outside .moru/ (edited ones inside it stop the
        sync first) is left in place, with a note, as the repository's own:
        its edit may be meant to stay."""
        path = self.root / rel
        if not self.unedited(rel, recorded):
            error(
                f"{self.repo}/{rel} is no longer generated by moru but differs from its copy; left in place "
                "(remove it, or keep it as this repository's own file without the generated notice)"
            )
            return True
        try:
            path.unlink()
        except OSError as failure:
            error(f"cannot remove {self.repo}/{rel}: {failure.strerror}")
            return False
        self.removed += 1
        parent = Path(rel).parent
        while parent != Path():
            try:
                (self.root / parent).rmdir()
            except OSError:
                break
            parent = parent.parent
        return True

    def sync(self) -> bool:
        """Sync the repository (or, with check, compare it); True on success."""
        if not self.validate():
            return False
        copies, executables = self.copies()
        if self.own:
            return self.sync_own(copies)
        marked_files = [file for _, file, _ in self.marked]
        managed = {"moru.conf", MANIFEST, *copies, *marked_files, *self.region_files}
        if not self.check and not unmanaged_changes(self.root, self.repo, managed):
            return False
        filled = self.filled()
        if filled is None:
            return False
        manifest, current = self.manifest(copies, filled)
        stale, stale_regions, hashes = self.stale(current)
        # A file moru now generates that the MANIFEST does not record (any,
        # without a MANIFEST) and that already has other content belongs to
        # the member.
        writer = Writer(
            self.root,
            self.repo,
            "if it was edited there, restore it with git; else run 'just sync-moru' there (this script for a "
            "release not pushed)",
            check=self.check,
        )
        owned = [
            rel
            for rel, data in copies.items()
            if rel not in hashes
            and ((self.root / rel).exists() or (self.root / rel).is_symlink())
            and not writer.same(rel, data, make_executable=rel in executables)
        ]
        # A stale region blocks the sync: a MANIFEST written without it would
        # stop every later check from naming it.
        for rel in stale_regions:
            file = rel.partition("#")[0]
            if (
                self.private
                and file in self.source.region_files()
                and file not in self.region_files
            ):
                why = "is left out of a private repository (visibility = private)"
            elif file in {f for _, f, _ in TOML_REGIONS} and not moru_conf.has_rust(
                self.conf
            ):
                why = f"is left out of a repository without Rust (kind = {self.conf.kind})"
            else:
                why = "is no longer generated by moru"
            error(
                f"{self.repo}/{rel} {why}; remove it with its markers, then sync again"
            )
        ok = not stale_regions
        if self.check:
            for rel in stale:
                print(
                    f"sync --check: {self.repo}/{rel} is no longer generated by moru",
                    file=sys.stderr,
                )
            # As report_conflicts says it, not as a copy out of date: a sync
            # would refuse to overwrite it.
            for rel in owned:
                print(
                    f"sync --check: {self.repo}/{rel} is this repository's own file where moru now generates one "
                    "(move it aside)",
                    file=sys.stderr,
                )
            ok &= not (stale or owned)
        else:
            if stale_regions:
                return False
            # .moru/ holds only moru's copies, so an edited one there cannot
            # stay as the repository's own (check-moru.py would refuse it).
            kept = [
                rel
                for rel in stale
                if rel.startswith(".moru/") and not self.unedited(rel, hashes[rel])
            ]
            if not report_conflicts(
                self.repo,
                self.edited({**copies, **filled}),
                linked(self.root, [path for _, path in self.recorded()]),
                owned,
                kept,
            ):
                return False
            removals = [self.remove(rel, hashes[rel]) for rel in stale]
            ok &= all(removals)
        out = {
            rel: data
            for rel, data in {**copies, **filled, MANIFEST: manifest}.items()
            if rel not in owned
        }
        ok = writer.apply(out, executables, ok=ok)
        if not self.check:
            print(
                f"sync: {self.repo} <- moru@{self.source.rev} ({writer.written} of {len(out)} files written, "
                f"{self.removed} removed)"
            )
            # A commit made before the hooks are enabled is checked only by
            # `just verify` and at push. Before `git init` (new-member.sh, which
            # enables them itself) there is nothing to enable yet.
            if (self.root / ".git").exists() and not moru_repo.hooks_enabled(self.root):
                print(
                    f"sync: {self.repo}: the moru git hooks are not enabled; run 'just hooks' there before committing"
                )
        elif ok:
            # Positive evidence a review can quote, not only an exit status.
            print(
                f"sync --check: {self.repo} is up to date with moru@{self.source.rev} {self.conf.pin}"
            )
        return ok

    def sync_own(self, copies: dict[str, bytes]) -> bool:
        """The moru repository: its generated files and regions written or
        compared, with no MANIFEST (its .moru/ is the source)."""
        filled = self.filled()
        if filled is None:
            return False
        writer = Writer(
            self.root, "moru", "run scripts/sync.py --self", check=self.check
        )
        ok = writer.apply({**copies, **filled}, set(), ok=True)
        if not self.check:
            print(
                f"sync: moru (self) <- .moru/templates/ ({writer.written} files written)"
            )
        elif ok:
            print("sync --check: moru (self) is up to date")
        return ok
