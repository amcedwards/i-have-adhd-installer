#!/usr/bin/env sh
# Install the i-have-adhd skill and an always-on SessionStart hook.
#
#   - Fetches a pinned commit and verifies it, instead of the default branch.
#   - Never overwrites an unparseable settings.json. Keeps the first backup, writes atomically.
#   - Swaps the skill directory in atomically, so a failed copy leaves the old one.
#   - Copies this checkout (install.sh, hooks/, mods/, commands/) to $C/installer. The hook,
#     the adhd-indicator mod and the upgrade command all run from there.
#   - The hook checks upstream once a day (cached) and announces each new commit once.
#   - Installs /i-have-adhd-upgrade, a command that reviews and installs a newer commit.
#   - Reports failures to stderr and a log file. Exits 0 unless I_HAVE_ADHD_STRICT=1.
#
# Usage:
#   install.sh                 install the pinned commit (default)
#   install.sh install [SHA]   install SHA (full 40-char) instead of the pin
#   install.sh check           compare the installed commit with upstream HEAD
#   install.sh review [SHA]    show what changes between the installed commit and SHA
#                              (default upstream HEAD)
#
# Env overrides:
#   CLAUDE_CONFIG_DIR       config dir (default $HOME/.claude)
#   I_HAVE_ADHD_SHA         commit to install (full 40-char sha)
#   I_HAVE_ADHD_REPO        upstream URL (default github.com/ayghri/i-have-adhd)
#   I_HAVE_ADHD_STRICT=1    exit nonzero when install fails

REPO_URL="${I_HAVE_ADHD_REPO:-https://github.com/ayghri/i-have-adhd}"
SELF="$0"
PIN_SHA="${I_HAVE_ADHD_SHA:-cac5dd3efd9edbc241056c5059e0d7cf6da89311}"
C="${CLAUDE_CONFIG_DIR:-${HOME:+$HOME/.claude}}"
LOG="$C/.i-have-adhd-install.log"
SRC_DIR=$(cd -- "$(dirname -- "$SELF")" 2>/dev/null && pwd -P)
tmp=""

if [ -z "$C" ]; then
  printf 'i-have-adhd install: neither CLAUDE_CONFIG_DIR nor HOME is set\n' >&2
  [ "${1:-install}" = install ] && [ "${I_HAVE_ADHD_STRICT:-0}" != "1" ] && exit 0
  exit 1
fi
if [ ! -f "$SRC_DIR/hooks/lib.sh" ]; then
  printf 'i-have-adhd install: hooks/lib.sh not found beside %s. Run install.sh from a checkout.\n' "$SELF" >&2
  [ "${1:-install}" = install ] && [ "${I_HAVE_ADHD_STRICT:-0}" != "1" ] && exit 0
  exit 1
fi
. "$SRC_DIR/hooks/lib.sh"
export GIT_LFS_SKIP_SMUDGE=1 GIT_TERMINAL_PROMPT=0

# One line per event, shown to the user at session start by hooks/startup-status.sh.
status() {
  { mkdir -p "$C" && printf '%s\n' "$*" >>"$C/.setup-status"; } 2>/dev/null || true
}

err() {
  printf 'i-have-adhd install: %s\n' "$*" >&2
  status "FAILED: i-have-adhd install: $*"
  { mkdir -p "$C" && printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >>"$LOG"; } 2>/dev/null || true
}

cleanup() {
  [ -n "$tmp" ] && rm -rf "$tmp"
}
trap cleanup EXIT

# Copy this checkout to $C/installer (skipped when already running from there).
install_self() {
  dest="$C/installer"
  [ "$SRC_DIR" = "$(cd -- "$dest" 2>/dev/null && pwd -P)" ] && return 0
  for f in install.sh hooks/always-on.sh hooks/startup-status.sh commands/i-have-adhd-upgrade.md mods/adhd-indicator/.claude-plugin/plugin.json; do
    [ -f "$SRC_DIR/$f" ] || { err "$SRC_DIR/$f is missing; run install.sh from a complete checkout"; return 1; }
  done
  rm -rf "$dest.new" "$dest.old"
  mkdir -p "$dest.new" &&
    cp -R "$SRC_DIR/install.sh" "$SRC_DIR/hooks" "$SRC_DIR/mods" "$SRC_DIR/commands" "$dest.new/" ||
    { err "copy of installer failed"; rm -rf "$dest.new"; return 1; }
  [ -e "$dest" ] && mv "$dest" "$dest.old"
  mv "$dest.new" "$dest" || { err "cannot move installer into place"; [ -e "$dest.old" ] && mv "$dest.old" "$dest"; return 1; }
  rm -rf "$dest.old"
}

upstream_head() {
  out=$(with_timeout 15 git ls-remote "$REPO_URL" HEAD 2>/dev/null) || return 1
  h=$(printf '%s' "$out" | awk 'NR == 1 { print $1 }')
  is_sha "$h" || return 1
  printf '%s\n' "$h"
}

installed_sha() {
  awk 'NR == 1 { print $1 }' "$C/.i-have-adhd-version" 2>/dev/null
}

mode_check() {
  command -v git >/dev/null 2>&1 || { err "git not found"; return 1; }
  have=$(installed_sha)
  is_sha "$have" || { err "no installed version recorded in $C/.i-have-adhd-version"; return 1; }
  latest=$(upstream_head) || { err "could not read upstream HEAD from $REPO_URL"; return 1; }
  if [ "$have" = "$latest" ]; then
    printf 'i-have-adhd: up to date at %s\n' "$have"
  else
    printf 'i-have-adhd: installed %s, upstream HEAD %s\n' "$have" "$latest"
  fi
}

mode_review() {
  command -v git >/dev/null 2>&1 || { err "git not found"; return 1; }
  have=$(installed_sha)
  is_sha "$have" || { err "no installed version recorded in $C/.i-have-adhd-version"; return 1; }
  target="${1:-}"
  if [ -z "$target" ]; then
    target=$(upstream_head) || { err "could not read upstream HEAD from $REPO_URL"; return 1; }
  fi
  is_sha "$target" || { err "target must be a full 40-character lowercase hex sha"; return 1; }
  if [ "$have" = "$target" ]; then
    printf 'i-have-adhd: already at %s, nothing to review\n' "$target"
    return 0
  fi
  tmp=$(mktemp -d) || { err "mktemp failed"; return 1; }
  git init -q "$tmp/r" || return 1
  with_timeout 60 git -C "$tmp/r" fetch -q --depth 1 "$REPO_URL" "$target" || { err "fetch of $target failed"; return 1; }
  size=$(git -C "$tmp/r" cat-file -s "$target:skills/i-have-adhd/SKILL.md" 2>/dev/null) || size="missing"

  printf 'Review: %s -> %s\n' "$have" "$target"
  printf 'Install with the full sha: %s\n\n' "$target"
  # Everything under skills/i-have-adhd is installed, so the whole tree is diffed.
  if with_timeout 60 git -C "$tmp/r" fetch -q --depth 1 "$REPO_URL" "$have" 2>/dev/null; then
    printf '== files changed under skills/ and hooks/ ==\n'
    git -C "$tmp/r" --no-pager diff --no-color --stat "$have" "$target" -- skills hooks
    printf '\nSKILL.md size at target: %s bytes (hook refuses a body over 20000)\n' "$size"
    printf '\n== skills/i-have-adhd diff (untrusted text from %s) ==\n' "$REPO_URL"
    git -C "$tmp/r" --no-pager diff --no-color "$have" "$target" -- skills/i-have-adhd >"$tmp/d"
  else
    printf 'Installed commit %s is no longer fetchable upstream. Comparing the installed files\n' "$have"
    printf 'against %s instead. Changes outside skills/ and hooks/ are not shown.\n' "$target"
    printf '\nSKILL.md size at target: %s bytes (hook refuses a body over 20000)\n' "$size"
    printf '\n== skills/i-have-adhd diff (untrusted text from %s) ==\n' "$REPO_URL"
    mkdir "$tmp/t" && git -C "$tmp/r" archive "$target" skills/i-have-adhd | tar -x -C "$tmp/t"
    diff -ruN "$C/skills/i-have-adhd" "$tmp/t/skills/i-have-adhd" >"$tmp/d"
  fi
  head -n 600 "$tmp/d"
  lines=$(wc -l <"$tmp/d" | tr -d '[:space:]')
  [ "$lines" -le 600 ] || printf '\n[diff truncated: %s lines, first 600 shown. Read the rest yourself before installing.]\n' "$lines"
  [ "$lines" -gt 0 ] || printf '(no change to the skill files)\n'
  return 0
}

update_settings() {
  # $1 = settings.json, $2 = hook path, $3 = mod dir, $4 = status hook path
  python3 -I - "$1" "$2" "$3" "$4" <<'PY'
import json, os, shlex, shutil, sys, tempfile

path, hook, mod, status_hook = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
cmd = "sh " + shlex.quote(hook)
status_cmd = "sh " + shlex.quote(status_hook)
CMDS = (cmd, status_cmd)
# Hook commands from this installer and earlier layouts. Anything that ends this way is ours.
HOOK_ENDS = ("/installer/hooks/always-on.sh", "/installer/hooks/startup-status.sh", "/hooks/i-have-adhd-always-on.sh")
MOD_END = "/mods/adhd-indicator"

def is_ours(c):
    return isinstance(c, str) and c.rstrip("'\"").endswith(HOOK_ENDS)

def die(msg):
    print("settings.json: " + msg, file=sys.stderr)
    sys.exit(2)

existed = os.path.exists(path)
if existed:
    try:
        with open(path, encoding="utf-8") as f:
            s = json.load(f)
    except Exception as e:
        die("not valid JSON (%s); left untouched" % e)
    if not isinstance(s, dict):
        die("top level is not an object; left untouched")
else:
    s = {}

hooks = s.setdefault("hooks", {})
if not isinstance(hooks, dict):
    die("'hooks' is not an object; left untouched")
ss = hooks.setdefault("SessionStart", [])
if not isinstance(ss, list):
    die("'hooks.SessionStart' is not a list; left untouched")

changed = False

# Drop our hook entries that point somewhere else (old layout, other config dir).
kept = []
for e in ss:
    hs = e.get("hooks") if isinstance(e, dict) else None
    if isinstance(hs, list):
        left = [h for h in hs if not (isinstance(h, dict) and is_ours(h.get("command")) and h["command"] not in CMDS)]
        if len(left) != len(hs):
            changed = True
            e["hooks"] = left
            if not left:
                continue
    kept.append(e)
ss[:] = kept

for want, matcher in ((cmd, "startup|resume|clear|compact"), (status_cmd, "startup")):
    found = any(
        isinstance(e, dict) and isinstance(e.get("hooks"), list) and
        any(isinstance(h, dict) and h.get("command") == want for h in e["hooks"])
        for e in ss
    )
    if not found:
        ss.append({
            "matcher": matcher,
            "hooks": [{"type": "command", "command": want, "timeout": 30}],
        })
        changed = True

env = s.setdefault("env", {})
if not isinstance(env, dict):
    die("'env' is not an object; left untouched")
cur = env.get("CLAUDE_CODE_PLUGIN_DIRS", "")
if not isinstance(cur, str):
    die("env.CLAUDE_CODE_PLUGIN_DIRS is not a string; left untouched")
parts = [x for x in cur.split(os.pathsep) if x and not (x.endswith(MOD_END) and x != mod)]
if mod not in parts:
    parts.append(mod)
new = os.pathsep.join(parts)
if new != cur:
    env["CLAUDE_CODE_PLUGIN_DIRS"] = new
    changed = True

if not changed:
    sys.exit(0)

d = os.path.dirname(os.path.abspath(path))
os.makedirs(d, exist_ok=True)
bak = path + ".i-have-adhd.bak"
if existed and not os.path.exists(bak):  # keep the first backup: it is the original
    shutil.copy2(path, bak)
fd, tmp = tempfile.mkstemp(dir=d, prefix=".settings.", suffix=".tmp")
try:
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(s, f, indent=2, ensure_ascii=False)
        f.write("\n")
        f.flush()
        os.fsync(f.fileno())
    if existed:
        shutil.copymode(path, tmp)
    os.replace(tmp, path)
except Exception:
    try:
        os.unlink(tmp)
    except OSError:
        pass
    raise
PY
}

install_all() {
  rm -f "$C/.setup-status" 2>/dev/null
  command -v git >/dev/null 2>&1 || { err "git not found"; return 1; }
  command -v python3 >/dev/null 2>&1 || { err "python3 not found"; return 1; }
  is_sha "$PIN_SHA" || { err "pin must be a full 40-character lowercase hex sha, got: $PIN_SHA"; return 1; }
  mkdir -p "$C/skills" "$C/commands" || { err "cannot create $C"; return 1; }
  tmp=$(mktemp -d) || { err "mktemp failed"; return 1; }

  git init -q "$tmp/r" || { err "git init failed"; return 1; }
  with_timeout 120 git -C "$tmp/r" fetch -q --depth 1 "$REPO_URL" "$PIN_SHA" ||
    { err "fetch of $PIN_SHA failed"; return 1; }
  git -C "$tmp/r" -c advice.detachedHead=false checkout -q FETCH_HEAD ||
    { err "checkout failed"; return 1; }
  got=$(git -C "$tmp/r" rev-parse HEAD) || { err "rev-parse failed"; return 1; }
  [ "$got" = "$PIN_SHA" ] || { err "commit mismatch: wanted $PIN_SHA, got $got"; return 1; }

  src="$tmp/r/skills/i-have-adhd"
  [ -f "$src/SKILL.md" ] || { err "SKILL.md missing in $PIN_SHA"; return 1; }

  # Installer copy first: it supplies the hook, the mod and the upgrade command.
  install_self || return 1

  # Skill: stage, then swap. A failed copy leaves the existing skill in place.
  new="$C/skills/i-have-adhd.new"
  old="$C/skills/i-have-adhd.old"
  rm -rf "$new" "$old"
  mkdir -p "$new" && cp -R "$src/." "$new/" || { err "copy of skill failed"; rm -rf "$new"; return 1; }
  if [ -e "$C/skills/i-have-adhd" ]; then
    mv "$C/skills/i-have-adhd" "$old" || { err "cannot move old skill aside"; rm -rf "$new"; return 1; }
  fi
  if ! mv "$new" "$C/skills/i-have-adhd"; then
    err "cannot move new skill into place; restoring old"
    [ -e "$old" ] && mv "$old" "$C/skills/i-have-adhd"
    return 1
  fi
  rm -rf "$old"

  printf '%s\n' "$PIN_SHA" >"$C/.i-have-adhd-version.new" &&
    mv "$C/.i-have-adhd-version.new" "$C/.i-have-adhd-version" ||
    { err "cannot write version file"; return 1; }

  cmdfile="$C/commands/i-have-adhd-upgrade.md"
  cp "$SRC_DIR/commands/i-have-adhd-upgrade.md" "$cmdfile.new" && mv "$cmdfile.new" "$cmdfile" ||
    { err "cannot write upgrade command"; return 1; }

  touch "$C/.i-have-adhd-always" || { err "cannot create flag file"; return 1; }

  update_settings "$C/settings.json" "$C/installer/hooks/always-on.sh" "$C/installer/mods/adhd-indicator" "$C/installer/hooks/startup-status.sh" ||
    { err "settings.json not updated (see message above); files are installed but not registered"; return 1; }

  # Old layout. Safe to remove now that settings.json points at the new paths.
  rm -f "$C/hooks/i-have-adhd-always-on.sh" "$C/hooks/i-have-adhd-install.sh" \
    "$C/hooks/i-have-adhd.sha256" "$C/hooks/i-have-adhd.version"
  rm -rf "$C/mods/adhd-indicator"
  rmdir "$C/hooks" "$C/mods" 2>/dev/null

  printf 'i-have-adhd: installed commit %s into %s\n' "$PIN_SHA" "$C"
  status "i-have-adhd: installed $(printf '%s' "$PIN_SHA" | cut -c1-7)"
}

case "${1:-install}" in
  install)
    [ -n "${2:-}" ] && PIN_SHA="$2"
    rc=0
    install_all || rc=1
    if [ "$rc" -ne 0 ] && [ "${I_HAVE_ADHD_STRICT:-0}" = "1" ]; then
      exit 1
    fi
    exit 0
    ;;
  check)
    mode_check || exit 1
    ;;
  review)
    mode_review "${2:-}" || exit 1
    ;;
  *)
    printf 'usage: %s [install [SHA] | check | review [SHA]]\n' "$0" >&2
    exit 2
    ;;
esac
