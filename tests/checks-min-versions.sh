#!/usr/bin/env bash
# Regression tests of min-versions.sh, on a member generated from this working
# tree by new-member.sh.
# shellcheck source=shared/member.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/member.sh"

# min-versions --plan: the lowest version of each direct dependency's
# requirement (its highest lower bound), the highest across members per
# semver series, a pre-release below its release; dev-dependencies left
# out; a requirement without a lower bound refused. Offline: nothing is
# resolved.
fresh nodeps
mkdir -p "$tmp/testcargo"
# shellcheck disable=SC2016 # stub script: expanded when it runs
printf '#!/bin/sh\n[ "$1" = metadata ] && exec %q "$@"\necho "cargo $*"\n' "$(command -v cargo)" >"$tmp/testcargo/cargo"
chmod +x "$tmp/testcargo/cargo"
expect "min-versions without dependencies" 0 run env MORU_GUARDED=1 PATH="$tmp/testcargo:$PATH" .moru/scripts/min-versions.sh
[[ "$out" == *"no direct registry dependencies; nothing to lower"* && "$out" != *"cargo test"* ]] || fail "  … stops before copying and building" "$out"
fresh minver
manifest="$m/crates/moru-test/Cargo.toml"
sed -i 's/^\[dependencies\]$/[dependencies]\nitoa = { version = "1.0", optional = true }\nitoa04 = { package = "itoa", version = "0.4" }\nryu = ">=1.0.5, >=1.0.1, <2"\nsemver = "1.0.0"\nmemchr = ">=0.4, <3"\nsemver_rc = { package = "semver", version = "1.0.0-rc.1" }\n[build-dependencies]\ncc = "=1.2.3"\n[dev-dependencies]\nserde = "1"/' "$manifest"
expect "min-versions --plan" 0 run .moru/scripts/min-versions.sh --plan
[[ "$out" == $'cc 1.2.3 =1.2.3\nitoa 0.4.0 ^0.4\nitoa 1.0.0 ^1.0\nmemchr 0.4.0 >=0.4, <3\nryu 1.0.5 >=1.0.5, >=1.0.1, <2\nsemver 1.0.0 ^1.0.0' ]] \
  || fail "  … one line per direct dependency and series" "$out"
expect "min-versions --plan refuses an extra argument" 2 run .moru/scripts/min-versions.sh --plan extra
# The run names the locked entry of each series with its source (`cargo
# update -p <source>#itoa@<locked>`): a bare name is ambiguous with two
# series locked. A requirement spanning series (memchr) lowers the only
# entry locked. The crates are lowered in rounds: one held up by another
# (itoa, until ryu is lowered) is retried. Cargo.lock is put back after,
# whether the run passes or fails, and a sibling path dependency resolves
# as in any build.
mkdir -p "$tmp/updcargo"
# What cargo would resolve: the member built with every registry entry of
# Cargo.lock as a dependency; with UNUSED set, that entry (`name@version`)
# left out.
cat >"$tmp/resolve.py" <<'EOF'
import json, os, sys, tomllib
from pathlib import Path

locked = tomllib.loads(Path(sys.argv[1]).read_text())["package"]
packages = [
    {"id": f"{p['name']}@{p['version']}", "name": p["name"], "version": p["version"], "source": p["source"]}
    for p in locked
    if p.get("source", "").startswith("registry+") and f"{p['name']}@{p['version']}" != os.environ.get("UNUSED")
]
deps = [{"pkg": p["id"], "dep_kinds": [{"kind": None}]} for p in packages]
deps.append({"pkg": "dev@1.0.0", "dep_kinds": [{"kind": "dev"}]})
packages.append({"id": "dev@1.0.0", "name": "dev", "version": "1.0.0", "source": "registry+x"})
nodes = [{"id": "m", "deps": deps}]
print(json.dumps({"packages": packages, "workspace_members": ["m"], "resolve": {"nodes": nodes}}))
EOF
# The stub lowers the entry in Cargo.lock as cargo would
# (update --manifest-path M -p SPEC --precise V); with RAISE set, lowering
# ryu raises the lowered itoa 0.4 back.
cat >"$tmp/updcargo/cargo" <<EOF
#!/bin/sh
case "\$*" in metadata*--all-features*) exec uv run --offline --no-project --quiet python $(printf %q "$tmp/resolve.py") "\$(dirname "\$3")/Cargo.lock" ;; esac
[ "\$1" = metadata ] && exec $(printf %q "$(command -v cargo)") "\$@"
echo "cargo \$*" >>$(printf %q "$tmp/calls")
case "\$*" in *"#ryu@"*) : >$(printf %q "$tmp/ryu-done") ;; *"#itoa@1"*) [ -e $(printf %q "$tmp/ryu-done") ] || exit 1 ;; esac
case "\$*" in "test --workspace"*--lib*) [ -z "\${FAILTEST:-}" ] || exit 101 ;; esac
case "\$*" in "check --workspace"*--benches*) [ -z "\${FAILBENCH:-}" ] || exit 101 ;; esac
case "\$*" in *"#semver@"*) [ -z "\${FAILUPD:-}" ] || { echo "error: a long cargo chain"; exit 1; } ;; esac
[ "\$1" = update ] || exit 0
lock="\$(dirname "\$3")/Cargo.lock" spec="\${5#*#}"
lower() { awk -v n="\$1" -v o="\$2" -v v="\$3" '/^name = /{c=\$3} c=="\""n"\"" && \$0=="version = \""o"\"" {\$0="version = \""v"\""} {print}' "\$lock" >"\$lock.new" && mv "\$lock.new" "\$lock"; }
lower "\${spec%@*}" "\${spec#*@}" "\$7\${META:-}"
[ -z "\${RAISE:-}" ] || [ "\${spec%@*}" != ryu ] || lower itoa 0.4.0 0.4.8
exit 0
EOF
chmod +x "$tmp/updcargo/cargo"
for p in itoa@0.4.8 itoa@1.0.19 memchr@2.7.4 ryu@1.0.20 semver@1.0.26 cc@1.2.40; do
  printf '\n[[package]]\nname = "%s"\nversion = "%s"\nsource = "registry+https://github.com/rust-lang/crates.io-index"\n' \
    "${p%@*}" "${p#*@}" >>"$m/Cargo.lock"
done
# A path dependency on a sibling repository.
mkdir -p "$tmp/sib/src"
printf '[package]\nname = "sib"\nversion = "0.1.0"\nedition = "2024"\n' >"$tmp/sib/Cargo.toml"
: >"$tmp/sib/src/lib.rs"
sed -i 's|^cc = "=1.2.3"$|cc = "=1.2.3"\nsib = { path = "../../../sib" }|' "$manifest"
commit
cp "$m/Cargo.lock" "$tmp/lock.before"
expect "min-versions with two series of a crate" 0 run env MORU_GUARDED=1 PATH="$tmp/updcargo:$PATH" .moru/scripts/min-versions.sh
reg="registry+https://github.com/rust-lang/crates.io-index"
for want in "itoa@0.4.8 --precise 0.4.0" "itoa@1.0.19 --precise 1.0.0" "memchr@2.7.4 --precise 0.4.0" "semver@1.0.26 --precise 1.0.0"; do
  grep -qF -- "cargo update --manifest-path $m/Cargo.toml -p $reg#$want" "$tmp/calls" \
    || fail "  … updates $want" "$(cat "$tmp/calls")"
done
if ! cmp -s "$m/Cargo.lock" "$tmp/lock.before" || [[ -e "$m/.git/moru-min-versions.Cargo.lock" ]]; then
  fail "  … puts Cargo.lock back" "$(diff "$tmp/lock.before" "$m/Cargo.lock")"
fi
[[ "$(grep -c '#itoa@1.0.19' "$tmp/calls")" == 2 ]] || fail "  … retries a crate held up by another" "$(cat "$tmp/calls")"
[[ "$out" == *"at their minimum: cc 1.2.3, itoa 0.4.0, itoa 1.0.0, memchr 0.4.0, ryu 1.0.5, semver 1.0.0"* ]] \
  || fail "  … names each crate at its minimum" "$out"
for want in "test --workspace --all-features --lib --bins --tests --examples" "test --workspace --all-features --doc" "check --workspace --all-features --benches"; do
  grep -qxF "cargo $want" "$tmp/calls" || fail "  … runs cargo $want" "$(cat "$tmp/calls")"
done
# A requirement spanning series whose lowest series another crate's
# requirement holds: cargo keeps building the higher entry.
cp "$m/Cargo.lock" "$tmp/lock.one"
printf '\n[[package]]\nname = "memchr"\nversion = "0.4.1"\nsource = "registry+https://github.com/rust-lang/crates.io-index"\n' >>"$m/Cargo.lock"
rm -f "$tmp/ryu-done"
expect "min-versions: a dependency still built above its minimum" 1 run env MORU_GUARDED=1 PATH="$tmp/updcargo:$PATH" .moru/scripts/min-versions.sh
[[ "$out" == *"still builds 'memchr' 2.7.4"* && "$out" != *"at their minimum:"* ]] || fail "  … names it" "$out"
rm -f "$tmp/ryu-done"
expect "  … and passes when no crate builds it" 0 run env MORU_GUARDED=1 UNUSED=memchr@2.7.4 PATH="$tmp/updcargo:$PATH" .moru/scripts/min-versions.sh
cp "$tmp/lock.one" "$m/Cargo.lock"
# A version with build metadata (toml 1.1.2+spec-1.1.0) is its minimum 1.1.2.
rm -f "$tmp/ryu-done"
expect "min-versions: a version with build metadata" 0 run env MORU_GUARDED=1 META=+spec PATH="$tmp/updcargo:$PATH" .moru/scripts/min-versions.sh
: >"$tmp/calls"
# A failing test step stops the guarded run with its status.
: >"$tmp/calls"
expect "min-versions stops at a failing test" 101 run env MORU_GUARDED=1 FAILTEST=1 PATH="$tmp/updcargo:$PATH" .moru/scripts/min-versions.sh
[[ "$(tail -n1 "$tmp/calls")" == "cargo test --workspace --all-features --lib --bins --tests --examples" ]] \
  || fail "  … and runs nothing after it" "$(cat "$tmp/calls")"
cmp -s "$m/Cargo.lock" "$tmp/lock.before" || fail "  … and puts Cargo.lock back" "$(diff "$tmp/lock.before" "$m/Cargo.lock")"
# A saved copy left by an interrupted run stops the next one.
cp "$m/Cargo.lock" "$m/.git/moru-min-versions.Cargo.lock"
expect "min-versions refuses while an interrupted run's copy is left" 2 run env MORU_GUARDED=1 PATH="$tmp/updcargo:$PATH" .moru/scripts/min-versions.sh
[[ "$out" == *"left from an interrupted run"* ]] || fail "  … says what to do" "$out"
rm "$m/.git/moru-min-versions.Cargo.lock"
# A save that fails (a full disk) stops the run before Cargo.lock changes.
ln -s /nonexistent/dir/lock "$m/.git/moru-min-versions.Cargo.lock.tmp"
expect "min-versions stops when Cargo.lock cannot be saved" 2 run env MORU_GUARDED=1 PATH="$tmp/updcargo:$PATH" .moru/scripts/min-versions.sh
[[ "$out" == *"cannot save Cargo.lock"*"nothing was changed"* ]] || fail "  … says so" "$out"
cmp -s "$m/Cargo.lock" "$tmp/lock.before" || fail "  … and leaves Cargo.lock as it was" "$(diff "$tmp/lock.before" "$m/Cargo.lock")"
[[ ! -e "$m/.git/moru-min-versions.Cargo.lock" ]] || fail "  … and saves nothing"
# Another run active in the repository: refused before anything changes.
exec 7>>"$m/.git/moru-min-versions.lock"
flock 7
echo "$$" >"$m/.git/moru-min-versions.lock"
expect "min-versions refuses while another run is active" 2 run env MORU_GUARDED=1 PATH="$tmp/updcargo:$PATH" .moru/scripts/min-versions.sh
[[ "$out" == *"another min-versions run is active in this repository (pid $$)"* ]] || fail "  … says so, with the holder's pid" "$out"
# A pid left by a run that is gone is not shown.
bash -c 'echo "$BASHPID" >"$1"' _ "$m/.git/moru-min-versions.lock"
expect "  … again" 2 run env MORU_GUARDED=1 PATH="$tmp/updcargo:$PATH" .moru/scripts/min-versions.sh
[[ "$out" == *"active in this repository (pid ?)"* ]] || fail "  … without a stale pid" "$out"
if ! cmp -s "$m/Cargo.lock" "$tmp/lock.before" || [[ -e "$m/.git/moru-min-versions.Cargo.lock" ]]; then
  fail "  … and changes nothing"
fi
exec 7>&-
# A crate that does not resolve is listed again at the end, below cargo's
# error.
rm -f "$tmp/ryu-done"
expect "min-versions lists what did not resolve" 1 run env MORU_GUARDED=1 FAILUPD=1 PATH="$tmp/updcargo:$PATH" .moru/scripts/min-versions.sh
[[ "$out" == *"a long cargo chain"*"not resolved at their minimum (raise these requirements):"*"  semver 1.0.0 ('^1.0.0')" ]] \
  || fail "  … last" "$out"
cmp -s "$m/Cargo.lock" "$tmp/lock.before" || fail "  … and puts Cargo.lock back"
# Not inside a guarded run: the whole run is guarded once.
rm -f "$tmp/ryu-done"
# A slice of its own, so the run does not change the user's real one.
expect "min-versions runs itself under guard" 0 run env -u MORU_GUARDED MORU_GUARD_SLICE="morutest$$.slice" PATH="$tmp/updcargo:$PATH" .moru/scripts/min-versions.sh
[[ "$out" == "guard: "*"at their minimum:"* && "$(grep -c '^guard: ' <<<"$out")" == 1 ]] || fail "  … once, before Cargo.lock changes" "$out"
systemctl --user stop "morutest$$.slice" 2>/dev/null || true
systemctl --user revert "morutest$$.slice" >/dev/null 2>&1 || true
# A private repository can turn the gate off; a public one cannot.
printf 'visibility = private\nskip = min-versions  # no users outside\n' >>"$m/moru.conf"
expect "skip = min-versions" 0 run env MORU_GUARDED=1 PATH="$tmp/updcargo:$PATH" .moru/scripts/min-versions.sh
[[ "$out" == *"min-versions skipped (moru.conf: no users outside)"* ]] || fail "  … says so" "$out"
sed -i '/^visibility = private$/d' "$m/moru.conf"
expect "skip = min-versions needs a private repository" 2 run .moru/scripts/min-versions.sh
sed -i '/^skip = min-versions/d' "$m/moru.conf"
rm -f "$tmp/ryu-done"
expect "min-versions checks each crate ends at its minimum" 1 run env MORU_GUARDED=1 RAISE=1 PATH="$tmp/updcargo:$PATH" .moru/scripts/min-versions.sh
[[ "$out" == *"'itoa' ended at 0.4.8, not its minimum 0.4.0"* ]] || fail "  … names the crate raised again" "$out"
sed -i 's/^ryu = .*/ryu = "<2"/' "$manifest"
expect "min-versions refuses a requirement without a lower bound" 1 run .moru/scripts/min-versions.sh --plan
[[ "$out" == *"'ryu' requires '<2', which has no lowest version"* ]] || fail "  … names it" "$out"
# A workspace without a library target (a binary only): cargo refuses
# --lib and --doc there, so neither is run.
sed -i 's/^ryu = .*/ryu = "1.0.5"/' "$manifest"
mv "$m/crates/moru-test/src/lib.rs" "$m/crates/moru-test/src/main.rs"
rm -f "$tmp/ryu-done" && : >"$tmp/calls"
expect "min-versions on a binary-only workspace" 0 run env MORU_GUARDED=1 PATH="$tmp/updcargo:$PATH" .moru/scripts/min-versions.sh
if ! grep -qxF "cargo test --workspace --all-features --bins --tests --examples" "$tmp/calls" \
  || grep -qE -e '--lib|--doc' "$tmp/calls"; then
  fail "  … runs no library or doctest step" "$(cat "$tmp/calls")"
fi
# The benchmarks are built too, at the dependencies' minimums.
grep -qxF "cargo check --workspace --all-features --benches" "$tmp/calls" \
  || fail "  … checks the benchmarks" "$(cat "$tmp/calls")"
rm -f "$tmp/ryu-done"
expect "min-versions stops at a benchmark that does not build" 101 run env MORU_GUARDED=1 FAILBENCH=1 PATH="$tmp/updcargo:$PATH" .moru/scripts/min-versions.sh
# A package's own metadata table that reads like a target or a dependency
# is neither: cargo's output is parsed, not matched as text.
printf '\n[package.metadata.fake]\nname = "evil"\nsource = "registry+https://example.com/index"\nreq = "^1"\nkind = "build"\n\n[package.metadata.k]\nkind = ["lib"]\n' >>"$manifest"
expect "has-lib: a metadata table is not a library target" 0 run .moru/scripts/has-lib.sh lib
[[ -z "$out" ]] || fail "  … prints nothing" "$out"
expect "min-versions --plan: a metadata table is not a dependency" 0 run .moru/scripts/min-versions.sh --plan
[[ "$out" != *evil* ]] || fail "  … leaves it out" "$out"
expect "has-lib: an extra argument is refused" 2 run .moru/scripts/has-lib.sh lib extra
# A failed cargo metadata stops the test run rather than leaving steps out.
cp "$manifest" "$tmp/manifest.saved" && echo 'not toml [' >>"$manifest"
expect "has-lib: a failed cargo metadata" 2 run .moru/scripts/has-lib.sh lib
expect "test.sh: a failed cargo metadata stops the run" 2 run env MORU_GUARDED=1 .moru/scripts/test.sh
cp "$tmp/manifest.saved" "$manifest"
expect "check-size.py: an extra argument is refused" 2 run .moru/scripts/check-size.py extra
expect "crates.sh: an extra argument is refused" 2 run .moru/scripts/crates.sh extra
expect "secret-modes.sh: an extra argument is refused" 2 run .moru/scripts/secret-modes.sh . extra

finish
