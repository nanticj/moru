"""What a sync generates (sync_member.py), by kind and visibility: the
regions, the copies of one kind only, and the root files the templates
write."""

import moru_settings
from sync_source import Source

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
    ".moru/scripts/mutants-parts.sh",
    ".moru/scripts/fuzz.sh",
    ".moru/scripts/verify-release.sh",
    ".moru/scripts/msrv.sh",
    ".moru/scripts/gate-tool.sh",
    ".moru/scripts/check-pushed.sh",
    ".moru/scripts/cargo-metadata.py",
}
PLAIN_ONLY = {".moru/scripts/moru-plain.just"}
# Where the templates of the root files are (root_files).
ROOT_TEMPLATES = ".moru/templates/"
# Of the root files, LICENSE-* and SECURITY.md are written only
# in a public repository.
PUBLIC_ONLY = {"LICENSE-MIT", "LICENSE-APACHE", "SECURITY.md"}
# The rule files that apply only to a repository whose kind (moru.conf)
# lists their language: rust.md is for a kind that lists rust; python.md
# also covers the Python tooling of every repository (moru's own scripts
# run on Python everywhere), so every repository imports it.
LANGUAGE_RULES = {"rust.md": "rust"}
RULES_REGION = ("CLAUDE.md", "claude-rules")
RULE_IMPORT = b"@.moru/rules/"


def root_files(source: Source) -> list[str]:
    """The files .moru/templates/ writes at the root, whole: every file of
    the source directly in it but the region templates, so a template added
    or removed there is a root file added or removed (an untracked one too,
    which a release, made from a clean tree, cannot hold)."""
    regions = {t for t, _, _ in TOML_REGIONS + GIT_REGIONS + SETTINGS_REGIONS}
    return [
        name
        for path in source.files
        if path.startswith(ROOT_TEMPLATES)
        and "/" not in (name := path.removeprefix(ROOT_TEMPLATES))
        and name not in regions
    ]
