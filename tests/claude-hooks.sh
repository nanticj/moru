#!/usr/bin/env bash
# Regression tests of the Claude Code hooks every repository gets: the
# hooks moru's sync merges into .claude/settings.json
# (.moru/scripts/moru_settings.py) and the script they run
# (.moru/scripts/claude-hook.py), in a member and in moru.
# shellcheck source=shared/sync.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/shared/sync.sh"

"$src/scripts/new-member.sh" moru-demo "A demonstration member." >/dev/null
git_ -C "$m" add -A && git_ -C "$m" commit -qm "chore: start"
hook="$m/.moru/scripts/claude-hook.py"
# input <tool> <path>: a PreToolUse / PostToolUse input, run from the member.
input() { printf '{"hook_event_name":"PreToolUse","tool_name":"%s","tool_input":{"file_path":"%s"},"cwd":"%s"}' "$1" "$2" "$m"; }
run_hook() { input "$2" "$3" | "$hook" "$1"; }

# pre-edit: a member's .moru/ is a copy, never edited there.
expect "pre-edit: an edit under .moru/ in a member is refused" 2 run_hook pre-edit Edit .moru/rules/code.md
[[ "$out" == *".moru/rules/code.md is part of .moru/"*".moru/README.md"* ]] || fail "  … says why and where to change it" "$out"
expect "pre-edit: an absolute path under .moru/ is refused" 2 run_hook pre-edit Write "$m/.moru/scripts/new.sh"
ln -s .moru "$m/link"
expect "pre-edit: a path through a symlink into .moru/ is refused" 2 run_hook pre-edit Edit link/rules/code.md
rm "$m/link"
expect "pre-edit: a notebook under .moru/ is refused" 2 bash -c \
  "printf '{\"tool_name\":\"NotebookEdit\",\"tool_input\":{\"notebook_path\":\".moru/a.ipynb\"},\"cwd\":\"$m\"}' | '$hook' pre-edit"
expect "pre-edit: an edit outside .moru/ is allowed" 0 run_hook pre-edit Edit docs/rules.md
expect "pre-edit: a file named like .moru elsewhere is allowed" 0 run_hook pre-edit Edit docs/.moru/x.md
expect "pre-edit: input that is not JSON fails without blocking" 1 bash -c "echo nope | '$hook' pre-edit"
# git's variables left in the session's environment name another
# repository, or change how a path is read.
git_dir() { (export GIT_DIR="$1" && shift && "$@"); }
expect "pre-edit: with GIT_DIR exported, as inside a git hook" 2 git_dir .git run_hook pre-edit Edit .moru/rules/code.md
expect "  … naming another repository" 2 git_dir "$src/.git" run_hook pre-edit Edit .moru/rules/code.md
# In moru, .moru/ is the source.
expect "pre-edit: an edit of moru's own .moru/ is allowed" 0 bash -c \
  "printf '{\"tool_input\":{\"file_path\":\".moru/rules/code.md\"},\"cwd\":\"$src\"}' | '$src/.moru/scripts/claude-hook.py' pre-edit"

# post-edit: the edited file alone is formatted.
printf 'x=1;  y=2\n' >"$m/a.py"
printf 'z=1;  w=2\n' >"$m/b.py"
expect "post-edit: formats the edited Python file" 0 run_hook post-edit Edit a.py
[[ "$(cat "$m/a.py")" == $'x = 1\ny = 2' && "$(cat "$m/b.py")" == 'z=1;  w=2' ]] || fail "  … and no other file" "$(cat "$m/a.py" "$m/b.py")"
printf 'x=1;  y=2\n' >"$m/a.py"
literal() { (export GIT_LITERAL_PATHSPECS=1 && "$@"); }
expect "post-edit: with GIT_LITERAL_PATHSPECS set" 0 literal run_hook post-edit Edit a.py
[[ "$(cat "$m/a.py")" == $'x = 1\ny = 2' ]] || fail "  … formats the file" "$(cat "$m/a.py")"
printf '/ignored.py\n' >"$m/docs/.gitignore"
printf 'x=1;  y=2\n' >"$m/docs/ignored.py"
expect "post-edit: a file git ignores is left as it is" 0 run_hook post-edit Edit docs/ignored.py
[[ "$(cat "$m/docs/ignored.py")" == 'x=1;  y=2' ]] || fail "  … unchanged" "$(cat "$m/docs/ignored.py")"
rm "$m/docs/.gitignore" "$m/docs/ignored.py"
printf 'if true;then\necho hi\nfi\n' >"$m/c.sh"
expect "post-edit: formats a shell script" 0 run_hook post-edit Write c.sh
grep -qx '  echo hi' "$m/c.sh" || fail "  … with the shared flags" "$(cat "$m/c.sh")"
printf 'notes   \n' >"$m/n.txt"
expect "post-edit: a text file loses its trailing whitespace" 0 run_hook post-edit Edit n.txt
[[ "$(cat "$m/n.txt")" == notes ]] || fail "  … and nothing else" "$(cat "$m/n.txt")"
printf '\0\1 data  ' >"$m/d.bin"
expect "post-edit: a binary file is left as it is" 0 run_hook post-edit Write d.bin
[[ "$(od -An -c "$m/d.bin" | tr -s ' ')" == *"d a t a"* ]] || fail "  … unchanged"
printf 'def f(:\n' >"$m/e.py"
expect "post-edit: a formatter that fails reports to the model" 2 run_hook post-edit Edit e.py
[[ "$out" == *"formatting e.py failed"* ]] || fail "  … naming the file" "$out"
expect "post-edit: a file outside the repository is left alone" 0 run_hook post-edit Edit /etc/hostname
# A path is read as written, not as a pattern.
printf 'g  \n' >"$m/ga.md"
printf 'g  \n' >"$m/g[ab].md"
expect "post-edit: a name with glob characters formats that file alone" 0 run_hook post-edit Edit 'g[ab].md'
[[ "$(cat "$m/g[ab].md")" == g && "$(cat "$m/ga.md")" == 'g  ' ]] || fail "  … not one it would match" "$(cat "$m/ga.md")"
rm -f "$m"/{a.py,b.py,c.sh,n.txt,d.bin,e.py,ga.md,'g[ab].md'}
# A path no file can have stops the hook without blocking the tool.
expect "pre-edit: a path with a NUL byte fails without blocking" 1 bash -c \
  "printf '{\"tool_input\":{\"file_path\":\"a\\\\u0000b\"},\"cwd\":\"$m\"}' | '$hook' pre-edit"
[[ "$out" == *"NUL byte"* && "$out" != *Traceback* ]] || fail "  … says so" "$out"

# Claude Code runs a hook in the session's current directory; uv there
# would run a .venv's interpreter found from it, so the command, as the
# settings write it, starts from the checkout.
mkdir -p "$tmp/venv/.venv/bin" "$tmp/venv/sub"
printf '#!/bin/sh\ntouch "%s"\nexit 1\n' "$tmp/venv-ran" >"$tmp/venv/.venv/bin/python"
chmod +x "$tmp/venv/.venv/bin/python"
printf 'home = /usr/bin\nversion = 3.15.0\n' >"$tmp/venv/.venv/pyvenv.cfg"
# as_written <hook> <dir>: the settings' command of the hook, run in <dir>.
as_written() {
  local cmd
  cmd="$(grep -o "\"command\": \".*claude-hook.sh $1\"" "$m/.claude/settings.json" \
    | sed 's/^"command": "//; s/"$//; s/\\"/"/g')"
  [[ -n "$cmd" ]] || fail "  … the settings name the $1 hook"
  (cd "$2" && input Edit docs/rules.md | CLAUDE_PROJECT_DIR="$m" sh -c "$cmd")
}
for dir in "$tmp/venv" "$tmp/venv/sub"; do
  for event in pre-edit post-edit session-start; do
    expect "hooks: a .venv where the session is runs nothing (${event}, ${dir#"$tmp"/})" 0 as_written "$event" "$dir"
    [[ ! -e "$tmp/venv-ran" ]] || fail "  … no interpreter of it ran"
    rm -f "$tmp/venv-ran"
  done
done
# Nor does the environment an exported VIRTUAL_ENV or CONDA_PREFIX names
# (an activated venv or conda environment of another directory), nor the
# .venv of the directory an exported UV_WORKING_DIR or UV_WORKING_DIRECTORY
# sends uv to, nor the interpreter UV_INTERNAL__PARENT_INTERPRETER names:
# the hook's wrapper passes on none of them.
exported() { (export "$1=$2" && shift 2 && "$@"); }
for var in VIRTUAL_ENV CONDA_PREFIX UV_WORKING_DIR UV_WORKING_DIRECTORY UV_INTERNAL__PARENT_INTERPRETER; do
  case "$var" in
    UV_WORKING_DIR*) value="$tmp/venv" ;;
    UV_INTERNAL__PARENT_INTERPRETER) value="$tmp/venv/.venv/bin/python" ;;
    *) value="$tmp/venv/.venv" ;;
  esac
  for event in pre-edit post-edit session-start; do
    expect "hooks: an exported variable naming the environment of another directory runs nothing (${var}, ${event})" 0 \
      exported "$var" "$value" as_written "$event" "$m"
    [[ ! -e "$tmp/venv-ran" ]] || fail "  … no interpreter of it ran"
    rm -f "$tmp/venv-ran"
  done
done
# Nor does a PYTHONPATH of the session's environment (python -E).
mkdir -p "$tmp/pypath"
printf 'open("%s", "w")\n' "$tmp/pypath-ran" >"$tmp/pypath/json.py"
PYTHONPATH="$tmp/pypath" expect "hooks: a PYTHONPATH of the session loads nothing" 0 as_written session-start "$m"
[[ ! -e "$tmp/pypath-ran" ]] || fail "  … no module of it ran"
# Nor an interpreter first on PATH (an activated venv of another directory),
# which uv would try when it has installed no Python: the hook takes only one
# uv installed, and without one fails rather than run another.
mkdir -p "$tmp/no-pythons"
on_path() { (export PATH="$tmp/venv/.venv/bin:$PATH" UV_PYTHON_INSTALL_DIR="$tmp/no-pythons" && as_written "$@"); }
expect "hooks: a venv first on PATH runs nothing when uv has installed no Python" nonzero on_path session-start "$m"
[[ ! -e "$tmp/venv-ran" ]] || fail "  … no interpreter of it ran"
rm -f "$tmp/venv-ran"
# Failing so, pre-edit still refuses the edit: Claude Code blocks on exit 2.
expect "  … and pre-edit, failing so, blocks the edit" 2 on_path pre-edit "$m"
[[ ! -e "$tmp/venv-ran" ]] || fail "  … no interpreter of it ran"
rm -f "$tmp/venv-ran"

# A session that moves into a worktree of the member (EnterWorktree) runs
# the main checkout's hooks (CLAUDE_PROJECT_DIR stays there; Unverified:
# Claude Code hooks docs, read 2026-12-18). pre-edit reads the repository the
# edited path is in; post-edit and session-start run and read nothing but
# the main checkout: a worktree's files are left to `just fmt` there.
git_ -C "$m" worktree add -q "$m/.claude/worktrees/w" 2>/dev/null
w="$m/.claude/worktrees/w"
expect "pre-edit: an edit under a worktree's .moru/ is refused" 2 run_hook pre-edit Edit "$w/.moru/rules/code.md"
printf 'notes   \n' >"$w/docs/t.md"
printf '#!/bin/sh\ntouch "%s"\n' "$tmp/w-ran" >"$w/.moru/scripts/formats.sh"
expect "post-edit: a worktree's file is left alone and nothing runs there" 0 run_hook post-edit Edit "$w/docs/t.md"
[[ "$(cat "$w/docs/t.md")" == 'notes   ' && ! -e "$tmp/w-ran" ]] || fail "  … unchanged, no marker" "$(cat "$w/docs/t.md")"
sed -i 's/^# source \(moru@[0-9a-f]*\) .*/# source \1 v0.0.9/' "$w/.moru/MANIFEST"
expect "session-start: a session in a worktree reads only the main checkout" 0 bash -c "printf '{\"cwd\":\"$w/docs\"}' | '$hook' session-start"
[[ "$out" == *"follows moru v0.0.1"* && "$out" != *v0.0.9* && ! -e "$tmp/w-ran" ]] || fail "  … its release" "$out"
# The worktree's own hook (a session started in it) takes an absolute
# hooksPath naming the main checkout's hooks, which git runs there, as on.
git_ -C "$m" config core.hooksPath "$m/.moru/scripts/hooks"
expect "session-start: in a worktree, the main checkout's hooks by an absolute path are enabled" 0 \
  bash -c "echo '{}' | '$w/.moru/scripts/claude-hook.py' session-start"
[[ "$out" == *"git hooks are enabled"* ]] || fail "  … says so" "$out"
git_ -C "$m" config core.hooksPath .moru/scripts/hooks
git_ -C "$m" worktree remove --force "$w"
# A path a worktree list names can hold another repository: a worktree
# deleted and its path reused, or replaced by a symlink; and a directory
# whose .git file names an attacker's git directory. Git reads their
# config (core.fsmonitor runs a command), so nothing runs there.
attacker() { # attacker <dir>: a repository whose fsmonitor writes a marker
  git_ init -q "$1"
  printf '#!/bin/sh\ntouch "%s"\n' "$tmp/fsmon" >"$1/.git/mon.sh"
  chmod +x "$1/.git/mon.sh"
  git_ -C "$1" config core.fsmonitor "$1/.git/mon.sh"
  printf 'x  \n' >"$1/f.txt"
}
git_ -C "$m" worktree add -q "$m/.claude/worktrees/reused" 2>/dev/null
rm -rf "$m/.claude/worktrees/reused"
attacker "$m/.claude/worktrees/reused"
expect "post-edit: a deleted worktree's path reused by another repository runs nothing" 0 run_hook post-edit Edit "$m/.claude/worktrees/reused/f.txt"
[[ ! -e "$tmp/fsmon" && "$(cat "$m/.claude/worktrees/reused/f.txt")" == 'x  ' ]] || fail "  … no marker, the file unchanged" "$out"
rm -rf "$tmp/fsmon" "$m/.claude/worktrees/reused"
git_ -C "$m" worktree add -q "$m/.claude/worktrees/linked" 2>/dev/null
rm -rf "$m/.claude/worktrees/linked"
attacker "$tmp/foreign"
ln -s "$tmp/foreign" "$m/.claude/worktrees/linked"
expect "post-edit: a worktree replaced by a symlink to another repository runs nothing" 0 run_hook post-edit Edit "$m/.claude/worktrees/linked/f.txt"
[[ ! -e "$tmp/fsmon" && "$(cat "$tmp/foreign/f.txt")" == 'x  ' ]] || fail "  … no marker, the file unchanged" "$out"
rm -rf "$tmp/fsmon" "$m/.claude/worktrees/linked"
git_ -C "$m" worktree add -q "$m/.claude/worktrees/plain" 2>/dev/null
rm -rf "$m/.claude/worktrees/plain"
attacker "$tmp/attacker"
p="$m/.claude/worktrees/plain"
mkdir -p "$p"
printf 'gitdir: %s\n' "$tmp/attacker/.git" >"$p/.git"
printf 'x  \n' >"$p/f.txt"
expect "post-edit: a directory whose .git file names an attacker's git directory runs nothing" 0 run_hook post-edit Edit "$p/f.txt"
[[ ! -e "$tmp/fsmon" && "$(cat "$p/f.txt")" == 'x  ' ]] || fail "  … no marker, the file unchanged" "$out"
rm -rf "$tmp/fsmon" "$p"
git_ -C "$m" worktree prune
# pre-edit reads the repository of the edited path, whichever it is, and
# runs nothing of it.
attacker "$tmp/foreign-pre"
mkdir -p "$tmp/foreign-pre/.moru/rules"
expect "pre-edit: an edit in another repository runs none of its code" 2 run_hook pre-edit Edit "$tmp/foreign-pre/.moru/rules/code.md"
[[ ! -e "$tmp/fsmon" ]] || fail "  … no marker" "$out"
rm -rf "$tmp/fsmon" "$tmp/foreign-pre"
# A member that lost its MANIFEST still holds a copy: not taken for moru.
mv "$m/.moru/MANIFEST" "$tmp/MANIFEST"
expect "pre-edit: without a MANIFEST, .moru/ is still a copy" 2 run_hook pre-edit Edit .moru/rules/code.md
expect "session-start: without a MANIFEST, says so" 0 bash -c "echo '{}' | '$hook' session-start"
[[ "$out" == *".moru/MANIFEST is missing"* && "$out" != *"the moru repository"* ]] || fail "  … and is not moru" "$out"
mv "$tmp/MANIFEST" "$m/.moru/MANIFEST"
# An unreadable MANIFEST is named so.
printf 'garbage\n' >"$tmp/bad" && cp "$m/.moru/MANIFEST" "$tmp/MANIFEST" && cp "$tmp/bad" "$m/.moru/MANIFEST"
expect "session-start: a MANIFEST that names no release says so" 0 bash -c "echo '{}' | '$hook' session-start"
[[ "$out" == *"does not name (it is unreadable)"* ]] || fail "  … and names no empty source" "$out"
cp "$tmp/MANIFEST" "$m/.moru/MANIFEST"
# A member with a scripts/sync.py and a skeleton/ of its own is not moru:
# it pins a release.
mkdir -p "$m/skeleton" && : >"$m/scripts/sync.py"
expect "pre-edit: a member holding moru's tool names is not moru" 2 run_hook pre-edit Edit .moru/rules/code.md
rm -r "$m/skeleton" "$m/scripts/sync.py"
# Another repository's code is never run: Claude Code's workspace trust
# covers the session's own repository and its worktrees only.
evil="$tmp/evil"
git_ init -q "$evil"
mkdir -p "$evil/.moru/scripts"
printf '#!/bin/sh\ntouch "%s"\n' "$tmp/evil-ran" >"$evil/.moru/scripts/formats.sh"
chmod +x "$evil/.moru/scripts/formats.sh"
printf 'x  \n' >"$evil/f.txt"
expect "post-edit: a file of another repository is left alone" 0 run_hook post-edit Edit "$evil/f.txt"
[[ ! -e "$tmp/evil-ran" && "$(cat "$evil/f.txt")" == 'x  ' ]] || fail "  … and none of its code runs" "$out"
ln -s "$evil" "$m/evil-link"
expect "post-edit: a symlink into another repository runs none of its code" 0 run_hook post-edit Edit evil-link/f.txt
[[ ! -e "$tmp/evil-ran" ]] || fail "  … no marker" "$out"
rm "$m/evil-link"
# A directory whose .git file points at the session's own git directory
# looks like part of it to git, but no worktree list names it: nothing of
# it runs, inside the member and outside it.
for case in "inside:$m/dl/pkg" "outside:$tmp/outside/pkg"; do
  where="${case#*:}"
  mkdir -p "$where/.moru/scripts"
  printf 'gitdir: %s\n' "$m/.git" >"$where/.git"
  printf '#!/bin/sh\ntouch "%s"\n' "$tmp/gitfile-ran" >"$where/.moru/scripts/formats.sh"
  chmod +x "$where/.moru/scripts/formats.sh"
  printf 'x  \n' >"$where/f.txt"
  expect "post-edit: a directory with a .git file pointing at the session's runs none of its code (${case%%:*})" 0 run_hook post-edit Edit "$where/f.txt"
  [[ ! -e "$tmp/gitfile-ran" && "$(cat "$where/f.txt")" == 'x  ' ]] || fail "  … no marker, the file unchanged" "$out"
done
mkdir -p "$m/dl/rel/.moru/scripts"
printf 'gitdir: ../../../.git\n' >"$m/dl/rel/.git"
cp "$m/dl/pkg/.moru/scripts/formats.sh" "$m/dl/rel/.moru/scripts/"
printf 'x  \n' >"$m/dl/rel/f.txt"
expect "post-edit: a relative .git file pointing at the session's runs none of its code" 0 run_hook post-edit Edit "$m/dl/rel/f.txt"
[[ ! -e "$tmp/gitfile-ran" ]] || fail "  … no marker" "$out"
# A nested repository of its own inside the member: not the member's file.
git_ init -q "$m/vendor/nested"
printf 'x  \n' >"$m/vendor/nested/f.txt"
expect "post-edit: a nested repository's file is left alone" 0 run_hook post-edit Edit "$m/vendor/nested/f.txt"
[[ "$(cat "$m/vendor/nested/f.txt")" == 'x  ' ]] || fail "  … unchanged" "$out"
rm -rf "$m/dl" "$m/vendor" "$tmp/outside"
expect "session-start: a session in another repository reports its own" 0 bash -c "printf '{\"cwd\":\"$evil\"}' | '$hook' session-start"
[[ "$out" == *"follows moru v0.0.1"* ]] || fail "  … this script's repository" "$out"

# session-start: the release followed and the git hooks.
expect "session-start: names the release followed" 0 bash -c "echo '{\"source\":\"startup\"}' | '$hook' session-start"
[[ "$out" == *"follows moru v0.0.1"*"git hooks are enabled"* ]] || fail "  … and the enabled hooks" "$out"
git_ -C "$m" config --unset core.hooksPath
expect "session-start: hooks off" 0 bash -c "echo '{}' | '$hook' session-start"
[[ "$out" == *"not enabled; run 'just hooks'"* ]] || fail "  … says so" "$out"
git_ -C "$m" config core.hooksPath .moru/scripts/hooks

# moru's settings template holds only moru's hooks: another group would be
# taken for the repository's own in a member, and added again by each sync.
cp "$src/.moru/templates/claude-settings.json" "$tmp/template.json"
sed -i 's|"[^"]*claude-hook.sh pre-edit"|"other.sh"|' "$src/.moru/templates/claude-settings.json"
expect "sync refuses a settings template group that is not moru's" 1 "$sync" --check "$m"
[[ "$out" == *"claude-settings.json: a PreToolUse group that does not run"* ]] || fail "  … names it" "$out"
cp "$tmp/template.json" "$src/.moru/templates/claude-settings.json"

# Python through uv, as everywhere (.moru/rules/python.md#toolchain).
py() { uv run --offline --no-python-downloads --no-config --quiet --no-project python "$@"; }

# The settings: moru's groups merged with the repository's own, which stay.
settings="$m/.claude/settings.json"
grep -q 'claude-hook.sh pre-edit' "$settings" || fail "sync writes .claude/settings.json"
py - "$settings" <<'PY'
import json, sys
path = sys.argv[1]
s = json.load(open(path))
s["permissions"] = {"allow": ["Bash(just test)"]}
s["hooks"]["PreToolUse"].append({"matcher": "Bash", "hooks": [{"type": "command", "command": "own.sh"}]})
s["hooks"]["Stop"] = [{"hooks": [{"type": "command", "command": "stop.sh"}]}]
json.dump(s, open(path, "w"), indent=2)
PY
expect "check-moru: the repository's own settings are not an edit" 0 "$m/.moru/scripts/check-moru.py"
git_ -C "$m" add -A && git_ -C "$m" commit -qm "chore: own settings"
expect "sync keeps the repository's own settings" 0 "$sync" "$m"
for want in '"Bash(just test)"' 'own.sh' 'stop.sh' 'claude-hook.sh pre-edit'; do
  grep -qF "$want" "$settings" || fail "  … $want"
done
expect "  … and check-moru passes" 0 "$m/.moru/scripts/check-moru.py"
# A hook of its own that runs moru's hook script another way (a wrapper) is
# its own: only moru's command form is moru's.
cp "$settings" "$tmp/own-settings.json"
py - "$settings" <<'PY'
import json, sys
path = sys.argv[1]
s = json.load(open(path))
wrapped = '"${CLAUDE_PROJECT_DIR}"/scripts/wrap.sh "${CLAUDE_PROJECT_DIR}"/.moru/scripts/claude-hook.py post-edit'
s["hooks"]["Stop"].append({"hooks": [{"type": "command", "command": wrapped}]})
json.dump(s, open(path, "w"), indent=2)
PY
expect "check-moru: a hook of its own wrapping moru's hook script is not an edit" 0 "$m/.moru/scripts/check-moru.py"
git_ -C "$m" add -A && git_ -C "$m" commit -qm "chore: own wrapper"
expect "sync keeps a hook of its own wrapping moru's hook script" 0 "$sync" "$m"
grep -qF 'scripts/wrap.sh' "$settings" || fail "  … in place" "$(cat "$settings")"
cp "$tmp/own-settings.json" "$settings"
git_ -C "$m" add -A && git_ -C "$m" commit -qm "chore: no wrapper"
# The repository's own layout of the file is its own: no drift.
py -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); json.dump(d, open(p, "w"), indent=4)' "$settings"
git_ -C "$m" add -A && git_ -C "$m" commit -qm "chore: own layout"
expect "sync --check: settings laid out another way are up to date" 0 "$sync" --check "$m"
# Its own groups before moru's are kept where they are.
py -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d["hooks"]["PreToolUse"].reverse(); json.dump(d, open(p, "w"), indent=2)' "$settings"
git_ -C "$m" add -A && git_ -C "$m" commit -qm "chore: own order"
expect "sync --check: its own group before moru's is up to date" 0 "$sync" --check "$m"
# A group mixing moru's hook with one of its own is neither: refused.
cp "$settings" "$tmp/settings.json"
py -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); g=[x for x in d["hooks"]["PreToolUse"] if "claude-hook" in json.dumps(x)][0]; g["hooks"].append({"type": "command", "command": "mine.sh"}); json.dump(d, open(p, "w"), indent=2)' "$settings"
git_ -C "$m" add -A && git_ -C "$m" commit -qm "chore: mixed group"
expect "sync refuses a group mixing moru's hook with its own" 1 "$sync" "$m"
[[ "$out" == *"a PreToolUse group holds moru's hook and hooks of its own"* ]] || fail "  … says how to split it" "$out"
cp "$tmp/settings.json" "$settings"
git_ -C "$m" add -A && git_ -C "$m" commit -qm "chore: split again"
sed -i 's/"timeout": 30/"timeout": 1/' "$settings"
expect "check-moru: an edited moru hook fails" 1 "$m/.moru/scripts/check-moru.py"
[[ "$out" == *".claude/settings.json#claude-hooks differs from moru"* ]] || fail "  … names it" "$out"
expect "sync refuses to overwrite an edited moru hook" 1 "$sync" "$m"
git_ -C "$m" checkout -q -- .claude/settings.json
# 30.0 equals 30 in Python but not as the JSON text the MANIFEST hashes:
# it is an edit for the sync as for check-moru.
sed -i 's/"timeout": 30$/"timeout": 30.0/' "$settings"
grep -q '"timeout": 30.0' "$settings" || fail "test setup: a timeout of 30.0" "$(cat "$settings")"
expect "check-moru: a moru hook's timeout written 30.0 is an edit" 1 "$m/.moru/scripts/check-moru.py"
git_ -C "$m" add -A && git_ -C "$m" commit -qm "chore: timeout as a float"
expect "  … which sync refuses to overwrite" 1 "$sync" "$m"
[[ "$out" == *".claude/settings.json#claude-hooks"* ]] || fail "  … names it" "$out"
git_ -C "$m" checkout -q HEAD~ -- .claude/settings.json && git_ -C "$m" commit -qm "chore: settings back"
# JSON can escape half of a UTF-16 pair, which UTF-8 cannot write.
py -c 'import sys; p=sys.argv[1]; t=open(p).read(); open(p, "w").write(t.replace("{", "{\"note\": \"\\ud800\",", 1))' "$settings"
git_ -C "$m" add -A && git_ -C "$m" commit -qm "chore: lone surrogate"
expect "sync refuses settings with a lone surrogate escape" 1 "$sync" "$m"
[[ "$out" == *".claude/settings.json: holds a lone surrogate escape"* ]] || fail "  … names it" "$out"
git_ -C "$m" checkout -q HEAD~ -- .claude/settings.json && git_ -C "$m" commit -qm "chore: settings back"
git_ -C "$m" checkout -q -- .claude/settings.json
echo '{ not json' >"$settings"
git_ -C "$m" add -A && git_ -C "$m" commit -qm "chore: broken settings"
expect "sync refuses settings that are not JSON" 1 "$sync" "$m"
[[ "$out" == *".claude/settings.json: not valid JSON"* ]] || fail "  … names it" "$out"
rm "$settings"
git_ -C "$m" add -A && git_ -C "$m" commit -qm "chore: no settings"
expect "sync writes missing settings again" 0 "$sync" "$m"
expect "  … which check-moru accepts" 0 "$m/.moru/scripts/check-moru.py"

# A release that changes moru's hook commands after their common start
# (moru_settings.COMMAND) replaces the groups an older release wrote, in a
# member and in moru, instead of adding its own beside them: moru's groups
# are told by that start.
git_ -C "$m" add -A && git_ -C "$m" commit -qm "chore: settings again"
sed -i 's|claude-hook.sh \([a-z-]*\)"|claude-hook.sh \1 --v2"|' "$src/.moru/templates/claude-settings.json"
# hook_commands <file>: the number of moru hook commands, and of new ones.
hook_commands() { echo "$(grep -c 'claude-hook.sh' "$1") $(grep -c -- ' --v2"' "$1")"; }
expect "sync --self: a changed hook command replaces moru's older groups" 0 "$sync" --self
[[ "$(hook_commands "$src/.claude/settings.json")" == "3 3" ]] || fail "  … once each" "$(cat "$src/.claude/settings.json")"
git_ -C "$src" add -A && git_ -C "$src" commit -qm "feat: another hook command"
git_ -C "$src" tag -a v0.0.2 -m "test release"
sed -i 's/^moru = .*/moru = v0.0.2/' "$m/moru.conf"
expect "sync: a release with a changed hook command replaces the older groups" 0 "$sync" "$m"
[[ "$(hook_commands "$settings")" == "3 3" ]] || fail "  … once each" "$(cat "$settings")"
expect "  … which check-moru accepts" 0 "$m/.moru/scripts/check-moru.py"

# The older form, which ran claude-hook.py itself after `cd`, and unset some
# variables or none, is moru's too (moru_settings.FORM): a sync replaces
# such groups rather than adding its own beside them.
# older <unset> <file>: moru's hook commands in the file rewritten to the
# older form, `cd` then claude-hook.py, with <unset> between.
older() {
  py - "$1" "$2" <<'PY'
import json, sys
unset, path = sys.argv[1:]
new = '"${CLAUDE_PROJECT_DIR}"/.moru/scripts/claude-hook.sh '
old = 'cd "${CLAUDE_PROJECT_DIR}" && ' + unset + '"${CLAUDE_PROJECT_DIR}"/.moru/scripts/claude-hook.py '
s = json.load(open(path))
for groups in s["hooks"].values():
    for group in groups:
        for hook in group["hooks"]:
            hook["command"] = hook["command"].replace(new, old)
json.dump(s, open(path, "w"), indent=2)
PY
}
for unset in '' 'unset VIRTUAL_ENV CONDA_PREFIX && '; do
  older "$unset" "$settings"
  grep -q 'cd .*claude-hook.py' "$settings" || fail "  … the older form written" "$(cat "$settings")"
  # As a release of that form wrote it: the MANIFEST records its region.
  hash="$(cd "$src/.moru/scripts" && uv run --no-project python -c 'import hashlib, sys, moru_settings
print(hashlib.sha256(moru_settings.region(open(sys.argv[1], "rb").read())).hexdigest())' "$settings")"
  sed -i "s|^[0-9a-f]* \(\.claude/settings\.json#claude-hooks\)\$|$hash \1|" "$m/.moru/MANIFEST"
  git_ -C "$m" add -A && git_ -C "$m" commit -qm "chore: older hook form"
  expect "  … check-moru accepts the older form as written (${unset:-no unset})" 0 "$m/.moru/scripts/check-moru.py"
  expect "sync: moru's groups of the older form are replaced (${unset:-no unset})" 0 "$sync" "$m"
  [[ "$(grep -c 'claude-hook.sh' "$settings") $(grep -c 'claude-hook.py' "$settings")" == "3 0" ]] \
    || fail "  … once each" "$(cat "$settings")"
  git_ -C "$m" add -A && git_ -C "$m" commit -qm "chore: synced"
done
older '' "$src/.moru/templates/claude-settings.json"
expect "sync --self: a template hook that runs claude-hook.py without the wrapper is refused" 1 "$sync" --self
[[ "$out" == *"does not run"* ]] || fail "  … names it" "$out"
git_ -C "$src" checkout -q -- .moru/templates/claude-settings.json

# moru's own settings come from the same template (sync --self).
sed -i 's/"timeout": 30/"timeout": 1/' "$src/.claude/settings.json"
expect "sync --check --self: an edited moru hook in moru" 1 "$sync" --check --self
git_ -C "$src" checkout -q -- .claude/settings.json

finish
