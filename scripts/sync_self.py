"""Sync the moru repository itself (sync.py --self) through the code that
syncs a member (sync_member.Member): its .moru/ is the source, so it gets no
copy of it and no MANIFEST, only what the templates write outside .moru/, and
it imports the rule files of every kind (it is their source)."""

import moru_conf
import moru_regions
from sync_member import Member
from sync_render import error
from sync_write import Writer, linked, report_conflicts


class Moru(Member):
    """The moru repository itself (sync.py --self): its generated files and
    regions written or compared, with no copy of .moru/ (its source) and no
    MANIFEST."""

    def settings(self) -> moru_conf.Conf:
        """moru has no moru.conf: a public repository without Rust code."""
        return moru_conf.Conf(kind="plain")

    def name(self) -> str:
        """moru's name, whatever its directory is called."""
        return "moru"

    def validate(self) -> bool:
        """Every region's markers, and a template for each region of moru's
        own files."""
        if not self.validate_regions():
            return False
        # Every file is checked, so each prints its findings.
        fresh = [self.stale_regions(t) for t in self.region_files]
        return all(fresh)

    def stale_regions(self, target: str) -> bool:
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

    def region_content(self, target: str, name: str) -> bytes:
        """One Markdown region: its template, substituted; the rules region
        imports every rule file."""
        return self.region_template(target, name)

    def sync(self) -> bool:
        """Sync moru's generated files (or, with check, compare them); True
        on success."""
        if not self.validate():
            return False
        filled = self.filled()
        if filled is None:
            return False
        writer = Writer(
            self.root, "moru", "run scripts/sync.py --self", check=self.check
        )
        out = {**self.root_copies(), **filled}
        if not self.check and not report_conflicts(
            "moru", [], linked(self.root, list(out)), [], []
        ):
            return False
        ok = writer.apply(out, set(), ok=True)
        if not self.check:
            print(
                f"sync: moru (self) <- .moru/templates/ ({writer.written} files written)"
            )
        elif ok:
            print("sync --check: moru (self) is up to date")
        return ok
