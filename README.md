# Claude Code Max Context Patch

Patch Claude Code's `cli.js` to allow custom context window sizes via `CLAUDE_CODE_MAX_CONTEXT_TOKENS` environment variable.

## Problem

Claude Code hardcodes 200K context window for non-Anthropic models. The `CLAUDE_CODE_MAX_CONTEXT_TOKENS` environment variable exists but requires `DISABLE_COMPACT` to also be set (AND condition), which disables auto-compaction entirely.

## Solution

One-line patch in `cli.js`'s `rv()` function:

```diff
- if(F6(process.env.DISABLE_COMPACT)&&process.env.CLAUDE_CODE_MAX_CONTEXT_TOKENS){
+ if(process.env.CLAUDE_CODE_MAX_CONTEXT_TOKENS){
```

## Usage

### 1. Configure settings.json

Add to `~/.claude/settings.json`:

```json
{
  "env": {
    "CLAUDE_CODE_MAX_CONTEXT_TOKENS": "500000",
    "CLAUDE_AUTOCOMPACT_PCT_OVERRIDE": "85"
  }
}
```

### 2. Apply the patch

```powershell
.\claude-code-patch.bat patch
```

### 3. Restart Claude Code

Run `/context` to verify — should show your custom value instead of 200K.

## Commands

| Command | Description |
|---------|-------------|
| `claude-code-patch.bat` | Apply the patch (creates backup automatically) |
| `claude-code-patch.bat status` | Check current patch state |
| `claude-code-patch.bat rollback` | Restore from latest backup |
| `claude-code-patch.bat info` | Show help and configuration |
| `claude-code-patch.bat list` | List all backups and patch notes |

## How it works

1. **Backup**: Before patching, `cli.js` is copied to `.patches/cli.js.bak.{timestamp}`
2. **Patch**: PowerShell replaces the condition in the minified `rv(q,K)` function
3. **Verify**: Script confirms the patched pattern exists, rolls back if verification fails
4. **Document**: A `patch-notes-{timestamp}.txt` file is generated with full details

## Notes

- Claude Code updates overwrite `cli.js` — re-run the patch after each update
- The script detects if Claude Code's source code has changed and will refuse to patch
- Rollback always creates a safety backup before restoring
- All backups and patch notes are stored in `.patches/` directory

## File Structure

```
claude-code-patch.bat           # Main script (Windows batch)
.examples/
  settings-example.json         # Example settings.json configuration
```

## License

MIT
