#!/usr/bin/env bash
# Connects Tick to Claude (desktop app, and Claude Code if installed).
set -euo pipefail
cd "$(dirname "$0")/.."
SERVER="$PWD/mcp/tick-mcp.mjs"
NODE="$(command -v node || true)"
[ -n "$NODE" ] || { echo "Node.js not found. Install it (brew install node) and run again."; exit 1; }

echo "Tick data file: $("$NODE" "$SERVER" --where)"

CONFIG="$HOME/Library/Application Support/Claude/claude_desktop_config.json"
mkdir -p "$(dirname "$CONFIG")"
[ -f "$CONFIG" ] && cp "$CONFIG" "$CONFIG.bak"
"$NODE" -e '
  const fs = require("fs"); const [cfg, node, server] = process.argv.slice(1);
  let c = {}; try { c = JSON.parse(fs.readFileSync(cfg, "utf8")); } catch {}
  c.mcpServers = c.mcpServers || {};
  c.mcpServers.tick = { command: node, args: [server] };
  fs.writeFileSync(cfg, JSON.stringify(c, null, 2));
' "$CONFIG" "$NODE" "$SERVER"
echo "✓ Added \"tick\" to the Claude desktop app. Quit Claude (⌘Q) and open it again."

if command -v claude >/dev/null; then
  claude mcp add --scope user tick -- "$NODE" "$SERVER" >/dev/null 2>&1 && echo "✓ Added \"tick\" to Claude Code." || true
fi
