#!/usr/bin/env sh
# SessionStart hook: reports $CLAUDE_CONFIG_DIR/.setup-status (default ~/.claude) to the user.
# install.sh and the environment setup script append lines to that file while the container is
# built. The hook emits a systemMessage, plus additionalContext that tells the model to open its
# first reply with the status. Replies stay visible when the UI hides hook output.
# Only runs on a fresh start, not resume, clear or compact.
# Never blocks session start: every path exits 0.

claude_dir="${CLAUDE_CONFIG_DIR:-${HOME:+$HOME/.claude}}"
[ -n "$claude_dir" ] || exit 0
status_path="$claude_dir/.setup-status"
[ -s "$status_path" ] || exit 0

script_dir=$(cd -- "$(dirname -- "$0")" 2>/dev/null && pwd -P)
[ -n "$script_dir" ] && [ -f "$script_dir/lib.sh" ] || exit 0
. "$script_dir/lib.sh"

source=""
if [ ! -t 0 ]; then
  input=$(cat 2>/dev/null) || input=""
  source=$(printf '%s' "$input" | sed -n 's/.*"source"[[:space:]]*:[[:space:]]*"\([a-z]*\)".*/\1/p' | head -n 1)
fi
case "$source" in resume | clear | compact) exit 0 ;; esac

status=$(head -n 20 "$status_path")
msg=$(printf '%s' "$status" | json_escape)
ctx=$(printf 'Session setup status, written by the user'"'"'s own setup scripts. Begin your first reply with these lines verbatim, before anything else, then answer normally. Do not repeat them later in the session.\n\n%s' "$status" | json_escape)
printf '{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"%s"},"systemMessage":"%s"}\n' "$ctx" "$msg"
exit 0
