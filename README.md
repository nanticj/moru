# moru

Common rules and shared tooling for the moru libraries and any repository
that follows them.

> **Status: active.** The rules and tooling every member follows; this
> repository has no crate of its own.

<!-- >>> moru:about — generated from the moru repository; do not edit here. -->
*moru* is a family of libraries. The name is Korean for *anvil*: the
block that other tools are forged on. Every moru library follows the same
priorities, in order: correctness and security, performance, minimal
external dependencies.
Family home: [nanticj/moru](https://github.com/nanticj/moru).
<!-- <<< moru:about -->

## Members

Each member's README states its status, and in *Scope* what its `develop`
implements.

- [moru-market](https://github.com/nanticj/moru-market)
- [moru-net](https://github.com/nanticj/moru-net)
- [moru-quant](https://github.com/nanticj/moru-quant)
- [moru-types](https://github.com/nanticj/moru-types)

## Contents

- `.moru/`: what every repository that follows moru carries, copied into
  each: the common rules ([`.moru/rules/`](.moru/rules/README.md)), the
  shared tooling (`.moru/scripts/`) and the templates of the regions and
  root files a sync writes (`.moru/templates/`)
- `skeleton/`: the starting point of a new member (`just new-member`)
- `scripts/`: the sync, `just new-member`, `just machine` and this
  repository's own checks
- `tests/`: regression tests of the scripts

The map of every path: [`CLAUDE.md`](CLAUDE.md#map).

## Setup

```sh
just machine   # Debian: install or update the machine's tools
just setup     # in each repository: its tools and git hooks
```

In a public repository the git hooks `just setup` enables refuse every
commit and push until the machine has `private-terms.txt`
([`.moru/rules/security.md`](.moru/rules/security.md)). What each installs:
[`.moru/rules/dependencies.md`](.moru/rules/dependencies.md#development-tools).

<!-- >>> moru:development — generated from the moru repository; do not edit here. -->
## Development

Developed by Claude Code sessions under the
[moru common rules](https://github.com/nanticj/moru/blob/main/.moru/rules/README.md).
Every change passes the same mechanical gates (`just verify`) and an
independent review before it merges. Releases, pushes, distributions,
abandoning a release and rewriting pushed history each start only at
the maintainer's request.
<!-- <<< moru:development -->

<!-- >>> moru:license — generated from the moru repository; do not edit here. -->
## License

Licensed under either of

- Apache License, Version 2.0 ([LICENSE-APACHE](LICENSE-APACHE))
- MIT license ([LICENSE-MIT](LICENSE-MIT))

at your option.

Unless you explicitly state otherwise, any contribution intentionally
submitted for inclusion in the work by you, as defined in the Apache-2.0
license, shall be dual licensed as above, without any additional terms or
conditions.
<!-- <<< moru:license -->
