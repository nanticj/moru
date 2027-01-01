# Dependencies

Few external dependencies, each one justified (`principles.md`). In Rust
`just deps` enforces it (`rust.md#dependencies`); a Python dependency is
checked in review, and a new direct one needs the maintainer
(`python.md#dependencies`).

- External packages are allowed only where an in-house version would be
  less safe or less correct (async runtime, TLS, key-handling
  cryptography) or for pure interop (serialization).
- A package is proposed only after checking it is the one meant: its exact
  name, its repository and its publisher (a look-alike name can be a
  squatted copy).
- **No external package's types in the public API.** Wrap them, so
  upgrading a dependency is never a breaking change for users. The
  exception is a crate of another moru member that the design doc names
  (`principles.md`, *Independent members*), whose types the family shares:
  a breaking change of that crate is then a breaking change of this
  repository too.
- Test-only dependencies are allowed when a test genuinely needs one;
  prefer writing the helper. They are reviewed when added.

## Third-party data

Data copied or generated from someone else's work into a committed file (a
table from a published standard) has a license of its own, which no tool
checks; the reference values a test cites (`testing.md`) are not meant
here. Before it is committed, its license is read and allows the use; the
notice it asks for sits beside the data and, in a published crate, in the
package; the generated file's header names the source and the
license. In a public repository committing it is a maintainer decision
(`README.md#maintainer-decisions`), with its reason in
`docs/design/architecture.md`; data whose license would add to the crate's
`MIT OR Apache-2.0` needs a change in moru first, whose README region
states that license.

## Development tools

- **Machine prerequisites**, installed on Debian by `just machine` in the moru
  repository (`scripts/machine.sh`; on another distribution, outside the
  supported setup of `README.md#supported-setup`, by the machine's own setup):
  `git`, `curl`, `tar`, `sha256sum`, `pgrep` (procps), `flock` (util-linux),
  `gcc` and `g++` (build-essential: the linker, and crates that build C or C++
  code, such as cargo-fuzz's `libfuzzer-sys`), `rustup` (with `cargo`), `just`
  and `uv`; a repository without Rust (`kind = python` or `plain`) needs all
  but the compilers and `rustup`; `just setup` checks for them. `just machine`
  also installs a workstation set beyond them (`scripts/machine/packages.txt`),
  of which moru's own tests need only `ssh-keygen` (`docs/rules.md`). `uv` also
  runs moru's Python scripts, offline, with a Python it installed (`uv python
  install`, `python.md#toolchain`) that satisfies their `requires-python`; it
  never downloads one there, nor takes one from `PATH` (how and why: the header
  of `.moru/scripts/moru_conf.py`). Every repository needs that Python,
  whatever its kind: the hooks and guarded builds read `moru.conf` through them
  (`just setup` names it when uv cannot find it).
- **Pinned tools.** `shellcheck` and `shfmt` decide a gate in every repository,
  and another version finds more or less, or formats differently, so they are
  pinned in `.moru/scripts/tools.txt`, as are `just` and Rust's gate tools
  (`rust.md#toolchain`): `just setup` installs each official binary once
  its hash matches, the first three into `~/.local/bin`, where `just machine`
  puts them too, and `.moru/scripts/formats.sh` refuses `shellcheck` or `shfmt`
  at another version.
- **Languages: the latest stable release**, never a nightly or
  pre-release: `rust.md#toolchain` and `python.md#toolchain`. Running
  `just machine` again updates every tool it installs, the pinned ones to their
  pins.
- Each language's pinned and optional tools are listed in its rules.
- **Standard locations.** Each language and tool keeps the places it uses by
  default, its settings files included, so it finds them however it is started
  (`clippy.toml` at the root, cargo-mutants' in `.cargo/`, nextest's in
  `.config/`): in Rust `~/.rustup`, `~/.cargo` and `target/` at the root; in
  Python `.venv/` in the project's directory (the root, or
  `python.md#python-in-a-rust-repository`), uv's Pythons and cache, and
  `__pycache__/` beside the code; each tool's own cache directory (ruff's
  `.ruff_cache/` beside the `ruff.toml` it reads). moru's `.gitignore` region
  ignores those of the tools moru runs. A repository keeps them there
  (`README.md#supported-setup`). moru's scripts set such a variable only for a
  run they start, at a directory of that run (`guard.sh`'s temporary files
  under `target/`, `just min-versions`, a tool built by `just setup-source`),
  and its tests to keep the machine's places when they move `HOME`.

## Machine resources

Builds and tests must not exhaust the machine: an out-of-memory or full
disk can stop the whole machine, not just the build.

- A session bounds every command it runs with a timeout and stops one
  that exceeds it, signalling only what it started: the command's process
  group, or each process of its tree, by ID, never by a name pattern (a
  signal to `just`'s own process alone stops none of the recipe's
  processes); builds and tests go through the guarded recipes, which bound
  their resources. Each guarded command of a recipe first waits for its
  turn, up to `queue_wait` (`.moru/scripts/guard.sh`), so a recipe runs in
  the background with a timeout that leaves room for the waits; one stopped
  while it waited ("another guarded run … holds" is its last line) is no
  result. `just mutants` takes turns for each part of a long run
  (`.moru/scripts/mutants-parts.sh`), and needs the tree left alone until it
  ends.
- Cargo builds and tests through the `just` recipes, not bare `cargo`, which
  is only for installing an optional tool and for what builds nothing and no
  recipe does, such as `cargo update --workspace` after a version raise (it
  updates `Cargo.lock`). The recipes that build or test (all but `just audit`
  and the toolchain install of `just msrv`) use `.moru/scripts/guard.sh`,
  which bounds their memory, parallelism, disk and temporary files, lowers
  their priority and runs one at a time per user (how: the script's header).
- Limits are per machine, never committed: `resources.conf` in the moru
  config directory, `~/.config/moru/` (keys and defaults in
  `.moru/scripts/guard.sh`; `just setup` writes a commented-out copy).
  Without the file, defaults are derived from the machine. It also names where
  this machine keeps release clones and the builds of mutation runs, such as a
  RAM-backed `/tmp` beside a slow disk. How long a test may take is the
  repository's to set, so a gate gives the same result on every machine
  (`rust.md#testing`).
- A repository whose builds share a machine with work they must not
  disturb (a running service) sets minimums in its `moru.conf`: niceness,
  out-of-memory preference, a required memory cap and the free disk a run
  must leave
  (`.moru/scripts/moru_conf.py`). The stricter of each and the machine's
  value applies, and a minimum that cannot be applied refuses the run.
- A limit that is hit stops the run with an error naming the limit and
  where to change it; nothing is skipped silently.
- Limits outside the machine's own OS (e.g. the memory of a WSL virtual
  machine, set in Windows' `.wslconfig`) are set by the machine's own
  setup, like the machine prerequisites.
