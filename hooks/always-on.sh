#!/usr/bin/env sh
# SessionStart hook: injects the i-have-adhd ruleset when the user has opted in
# by creating $CLAUDE_CONFIG_DIR/.i-have-adhd-always (default ~/.claude).
# Never blocks session start: every path exits 0.
#
# Refuses to inject (and prints a one-line systemMessage) when SKILL.md is
# missing or its body is over MAX_BYTES.
#
# Reads the hook's stdin JSON for "source". Full ruleset on startup, clear,
# compact and unknown sources. One-line reminder on resume, because the resumed
# transcript already holds the earlier injection.

MAX_BYTES=20000
CHECK_TTL="${I_HAVE_ADHD_CHECK_TTL:-86400}"
REPO_URL="${I_HAVE_ADHD_REPO:-https://github.com/ayghri/i-have-adhd}"
export GIT_TERMINAL_PROMPT=0

claude_dir="${CLAUDE_CONFIG_DIR:-${HOME:+$HOME/.claude}}"
[ -n "$claude_dir" ] || exit 0
flag_path="$claude_dir/.i-have-adhd-always"
latest_path="$claude_dir/.i-have-adhd-latest"
seen_path="$claude_dir/.i-have-adhd-seen"
nocheck_path="$claude_dir/.i-have-adhd-no-check"
version_path="$claude_dir/.i-have-adhd-version"
skill_path="$claude_dir/skills/i-have-adhd/SKILL.md"

[ -f "$flag_path" ] || exit 0

script_dir=$(cd -- "$(dirname -- "$0")" 2>/dev/null && pwd -P)
if [ -z "$script_dir" ] || [ ! -f "$script_dir/lib.sh" ]; then
  printf '{"systemMessage":"i-have-adhd: hook files are missing, ruleset not loaded. Re-run the installer."}\n'
  exit 0
fi
. "$script_dir/lib.sh"

json_escape() {
  tab=$(printf '\t')
  tr -d '\000-\010\013-\037' |
    sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e "s/$tab/\\\\t/g" |
    awk 'BEGIN { ORS = "" } NR > 1 { print "\\n" } { print }'
}

notice() {
  msg=$(printf '%s' "i-have-adhd: $*" | json_escape)
  printf '{"systemMessage":"%s"}\n' "$msg"
  exit 0
}

# Ask upstream for HEAD and cache "<sha> <epoch>". Keeps the previous sha on failure
# but still stamps the time, so a dead network is retried once per TTL, not per session.
refresh_latest() {
  prev=$(awk 'NR == 1 { print $1 }' "$latest_path" 2>/dev/null)
  is_sha "$prev" || prev=none
  new=$prev
  if command -v git >/dev/null 2>&1; then
    out=$(with_timeout 10 git ls-remote "$REPO_URL" HEAD 2>/dev/null)
    cand=$(printf '%s' "$out" | awk 'NR == 1 { print $1 }')
    is_sha "$cand" && new=$cand
  fi
  printf '%s %s\n' "$new" "$(date +%s)" >"$latest_path.$$" 2>/dev/null &&
    mv "$latest_path.$$" "$latest_path" 2>/dev/null
  return 0
}

if [ "${1:-}" = "--refresh" ]; then
  refresh_latest
  exit 0
fi

[ -f "$skill_path" ] || notice "SKILL.md not found at $skill_path, ruleset not loaded. Re-run the installer."

source=""
if [ ! -t 0 ]; then
  input=$(cat 2>/dev/null) || input=""
  source=$(printf '%s' "$input" | sed -n 's/.*"source"[[:space:]]*:[[:space:]]*"\([a-z]*\)".*/\1/p' | head -n 1)
fi

# Strip a leading YAML frontmatter block (--- ... --- at the very top of file).
# An unterminated fence is not frontmatter, so the whole file is kept unless the
# closing delimiter exists (two passes).
body=$(awk '
  NR == FNR {
    if (NR == 1 && $0 ~ /^---[[:space:]]*$/) { in_fm = 1; next }
    if (in_fm && $0 ~ /^---[[:space:]]*$/)   { in_fm = 0; closed = 1 }
    next
  }
  FNR == 1 { strip = closed }
  strip && FNR == 1 && $0 ~ /^---[[:space:]]*$/ { skipping = 1; next }
  skipping && $0 ~ /^---[[:space:]]*$/          { skipping = 0; next }
  !skipping { print }
' "$skill_path" "$skill_path") || notice "could not read SKILL.md, ruleset not loaded."

size=$(printf '%s' "$body" | wc -c | tr -d '[:space:]')
[ "$size" -le "$MAX_BYTES" ] || notice "SKILL.md body is $size bytes (limit $MAX_BYTES), ruleset not loaded."

update_line=""
if [ ! -f "$nocheck_path" ]; then
  installed=$(awk 'NR == 1 { print $1 }' "$version_path" 2>/dev/null)
  latest=$(awk 'NR == 1 { print $1 }' "$latest_path" 2>/dev/null)
  fetched=$(awk 'NR == 1 { print $2 }' "$latest_path" 2>/dev/null)
  seen=$(awk 'NR == 1 { print $1 }' "$seen_path" 2>/dev/null)
  if ! is_int "$fetched" || [ $(($(date +%s) - fetched)) -ge "$CHECK_TTL" ]; then
    # Detached, silent, and not waited on. The next session start reads the result.
    if command -v setsid >/dev/null 2>&1; then
      setsid sh "$0" --refresh </dev/null >/dev/null 2>&1 &
    else
      sh "$0" --refresh </dev/null >/dev/null 2>&1 &
    fi
  fi
  # Only validated hex shas ever reach the context. No upstream text is injected.
  # Each upstream commit is announced once, then recorded in $seen_path.
  if is_sha "$installed" && is_sha "$latest" && [ "$installed" != "$latest" ] && [ "$latest" != "$seen" ]; then
    update_line="i-have-adhd: upstream has a newer commit ($(printf '%s' "$installed" | cut -c1-7) to $(printf '%s' "$latest" | cut -c1-7)). Run /i-have-adhd-upgrade to review it."
    printf '%s\n' "$latest" >"$seen_path" 2>/dev/null
  fi
fi

case "$source" in
  resume)
    ctx=$(printf 'ADHD MODE ACTIVE (always-on). The ruleset was loaded earlier in this session and still applies. "stop adhd mode" turns it off for this session; delete %s to turn always-on off for good.' "$flag_path")
    ;;
  *)
    ctx=$(printf 'ADHD MODE ACTIVE (always-on). The ruleset below applies to every response. "stop adhd mode" turns it off for this session; delete %s to turn always-on off for good.\n\n%s' "$flag_path" "$body")
    ;;
esac

ctx="$ctx

Upgrading: only if the user asks (for example \"/i-have-adhd upgrade\", \"/i-have-adhd-upgrade [sha]\", or plain English), follow $claude_dir/commands/i-have-adhd-upgrade.md. Never upgrade unprompted."
msg=$(printf 'i-have-adhd: always-on mode loaded (source=%s)' "${source:-unknown}")
if [ -n "$update_line" ]; then
  ctx="$ctx
Update notice already shown to the user: $update_line Mention it only if the user asks about updates."
  msg="$msg
$update_line"
fi

ctx_json=$(printf '%s' "$ctx" | json_escape)
msg_json=$(printf '%s' "$msg" | json_escape)
printf '{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"%s"},"systemMessage":"%s"}\n' "$ctx_json" "$msg_json"
exit 0
