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
2. Swaps the skill into `~/.claude/skills/i-have-adhd` and records the commit in `~/.claude/.i-have-adhd-version`.
3. Copies this checkout (`install.sh`, `hooks/`, `mods/`, `commands/`) to `~/.claude/installer`. The hook, the mod and the upgrade command run from there.
4. Registers `installer/hooks/always-on.sh` in `settings.json`. The hook refuses to load a `SKILL.md` body over 20,000 bytes. A `settings.json` that is not valid JSON is left untouched. The first backup is kept as `settings.json.i-have-adhd.bak`.
5. Installs `/i-have-adhd-upgrade` and registers `installer/mods/adhd-indicator` in `env.CLAUDE_CODE_PLUGIN_DIRS`.
6. Removes entries and files from the older layout (`~/.claude/hooks/i-have-adhd-*`, `~/.claude/mods/adhd-indicator`).

There is one copy of each file. The hook is `hooks/always-on.sh`, the shared helpers are `hooks/lib.sh`, the upgrade command is `commands/i-have-adhd-upgrade.md`.
There is no checksum of `SKILL.md`: anyone who can edit it can also edit the hook and `settings.json`. Review changes with `review` before installing them.

## Update notices

At session start the hook reads a cached upstream HEAD (refreshed in the background, at most daily).
If it differs from the installed commit, you see one line suggesting `/i-have-adhd-upgrade`. Each upstream commit is announced once (recorded in `~/.claude/.i-have-adhd-seen`).
Only a validated 40-character sha is ever put in the notice.

Turn the check off: `touch ~/.claude/.i-have-adhd-no-check`.
Turn the mode off: delete `~/.claude/.i-have-adhd-always`.

## Upgrade

    sh ~/.claude/installer/install.sh check
    sh ~/.claude/installer/install.sh review [sha]
    sh ~/.claude/installer/install.sh install <sha>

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
