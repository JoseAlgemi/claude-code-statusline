# claude-code-statusline

A minimal status line for [Claude Code](https://docs.anthropic.com/en/docs/claude-code) that shows the current model and how full your context window is, right-aligned in your terminal:

```
                                        [Opus 5] ▓▓▓░░░░░░░ 34%
```

The percentage accounts for the reserved output tokens and the autocompact buffer, so it reflects how close you actually are to a compaction, not just raw token count.

## Requirements

- `jq` (`brew install jq`)

## Install

```sh
mkdir -p ~/.claude/hooks
curl -fsSL https://raw.githubusercontent.com/JoseAlgemi/claude-code-statusline/main/statusline.sh -o ~/.claude/hooks/statusline.sh
chmod +x ~/.claude/hooks/statusline.sh
```

Then add this to `~/.claude/settings.json`:

```json
"statusLine": {
  "type": "command",
  "command": "~/.claude/hooks/statusline.sh"
}
```

Restart Claude Code and the bar appears at the bottom of the terminal.

## How it works

Claude Code pipes session JSON (model, context window size, current usage) to the script on every update. The script computes used tokens plus the reserved output space, divides by the context window size, and renders a 10-character `▓░` bar. It respects `CLAUDE_CODE_MAX_OUTPUT_TOKENS`, `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE`, and the disable-compact settings when sizing the buffer.

## License

MIT
