# i-have-adhd-installer

Pinned installer for the [i-have-adhd](https://github.com/ayghri/i-have-adhd) Claude Code skill.
It installs one reviewed upstream commit, registers a SessionStart hook, and tells you when
upstream has something newer.

## Install

Local machine:

    sh install.sh

Cloud environment: attach this repo to the environment (Settings, Repositories), then paste
`setup-script.sh` into the Setup script field.

## What it does

1. Fetches the commit named by `PIN_SHA` in `install.sh` and checks that the commit matches.
2. Swaps the skill into `~/.claude/skills/i-have-adhd` and records a sha256 of `SKILL.md`.
3. Writes the hook to `~/.claude/hooks/i-have-adhd-always-on.sh`. The hook loads the ruleset only if
   `SKILL.md` still matches the recorded checksum and is under 20,000 bytes.
4. Registers the hook in `settings.json`. A `settings.json` that is not valid JSON is left untouched.
5. Installs `/i-have-adhd-upgrade` and keeps a copy of the installer at `~/.claude/hooks/i-have-adhd-install.sh`.
6. Copies `mods/adhd-indicator` to `~/.claude/mods/` and registers it in `settings.json` under `env.CLAUDE_CODE_PLUGIN_DIRS`.

`hooks/always-on.sh` is a readable copy of the hook embedded in `install.sh`. Edit `install.sh`,
then regenerate the copy. They must match.

## Update notices

At session start the hook reads a cached upstream HEAD (refreshed in the background, at most daily).
If it differs from the installed commit, you see one line suggesting `/i-have-adhd-upgrade`.
Only a validated 40-character sha is ever put in the notice.

Turn the check off: `touch ~/.claude/.i-have-adhd-no-check`.
Turn the mode off: delete `~/.claude/.i-have-adhd-always`.

## Upgrade

    sh ~/.claude/hooks/i-have-adhd-install.sh check
    sh ~/.claude/hooks/i-have-adhd-install.sh review [sha]
    sh ~/.claude/hooks/i-have-adhd-install.sh install <sha>

Or run `/i-have-adhd-upgrade [sha]` in a session. It shows the diff, asks, then installs.
Read the `SKILL.md` diff yourself: its text is injected into every session.

An in-session upgrade lasts until the container is rebuilt. To keep it, change `PIN_SHA` in
`install.sh`, commit, and push.

## Env overrides

- `CLAUDE_CONFIG_DIR`: config dir (default `~/.claude`)
- `I_HAVE_ADHD_SHA`: commit to install
- `I_HAVE_ADHD_REPO`: upstream URL
- `I_HAVE_ADHD_STRICT=1`: exit nonzero when install fails
- `I_HAVE_ADHD_CHECK_TTL`: seconds between upstream checks (default 86400)

## Mods

`mods/adhd-indicator` is a Claude Code mod that shows when ADHD mode is on (desktop gutter chip, terminal status line). See its README.
