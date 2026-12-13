# adhd-indicator

Claude Code mod that shows when i-have-adhd is on. In the desktop app it draws a small `⚡ ADHD` chip in the gutter beside the message box. In the terminal it appends `· ADHD mode` to the status line.

It shows while the flag file `~/.claude/.i-have-adhd-always` exists, and hides after you send "stop adhd mode" or "normal mode" (a trailing period, "!" or "please" is fine; anything longer is not matched). A reload brings it back.

## Install

`install.sh` copies the whole checkout to `$CLAUDE_CONFIG_DIR/installer` (default `~/.claude/installer`) and adds `installer/mods/adhd-indicator` to `env.CLAUDE_CODE_PLUGIN_DIRS` in `settings.json`. An entry from an older layout (`~/.claude/mods/adhd-indicator`) is removed. By hand: run Claude Code with `--plugin-dir mods/adhd-indicator`.

## Limits

- The flag check is cached for 2 seconds.
- The flag path is `$CLAUDE_CONFIG_DIR/.i-have-adhd-always`, falling back to `$HOME/.claude/.i-have-adhd-always`. The same rule the installer and hook use.
- The desktop draws the chip in monospace, pinned to the right edge of the gutter. The API has no slot next to the model chip.
- Tuning: `marginBottom` sets the vertical alignment (in fractions of a text row). Colors are the two hex values in the chip.
