# Tick — Minimal Task Calendar for macOS

A native macOS calendar of tasks you tick off. Schedule tasks with a time, duration, colour, subtasks, and optional repeat rule. Finish every task on a day to grow your streak.

**SwiftUI · macOS 14+ · Local-first (no server, no account)**

---

## Features

### Calendar & Tasks
- **Day, 3 Days, and Week views** (`⌘1`, `⌘3`, `⌘7`) with a mini month picker in the sidebar.
- **Drag & resize** directly on the timeline grid (snaps to 15 minutes).
- **Quick add (`⌘K`)** with natural language parsing — e.g. `Gym tomorrow 7am 1h green daily`.
- **Anytime tasks** that sit in a row above the hourly grid.
- **Subtasks** inside any task — tick, add (`Enter`), rename, reorder by dragging, or delete. Cards show `done/total` progress.
- **Colour coding** across 8 colours (`blue`, `teal`, `green`, `yellow`, `orange`, `red`, `purple`, `graphite`).
- **Repeat rules**: Never, Daily, Weekdays, Weekly (with delete scopes for this occurrence, this & future, or all).
- **Carry-over banner** for unfinished one-off tasks from the past week (**Move to today** or **Skip**).
- **System / 24h / 12h clock** and **Light / Dark / System** appearance.

### Streaks & Weekly Summary
- **Streak tracking**: a day counts when every task on it is ticked; empty days don't break your streak. Includes a 13-week activity heatmap in the sidebar.
- **Weekly Summary (`⌘⇧R` or sidebar `THIS WEEK` card)**:
  - Completion rate (with delta vs. previous week), time done vs. planned, perfect days, and best day.
  - Interactive Mon–Sun bar chart (click a day to jump to it).
  - Breakdown by category/colour with progress bars and durations.
  - Remaining unticked tasks with inline checkboxes.
  - **Copy Markdown** export for reviews, notes, or journaling.

### Menu Bar App
- Closing the window or pressing `⌘Q` keeps Tick running quietly in the menu bar (configurable in Settings).
- Shows today's progress, current **Now** task countdown (or next upcoming task), a quick-add field, task checkboxes, streak count, **Open Tick**, and **Quit Tick**.
- Clicking the Dock icon or any desktop widget brings the main window back.

### Desktop Widgets (WidgetKit)
Right-click the desktop › **Edit Widgets…** › search **Tick**:
- **Now** (`small`, `medium`): current task with live countdown & progress bar, or next task + horizontal timeline strip.
- **Today** (`small`): date, next task, and today's progress.
- **Streak** (`small`, `medium`): current & best streak with heatmap grid.
- **Today's tasks** (`medium`, `large`): tick tasks right from the desktop without opening the app.

### Local Notifications
All notifications are local and individually configurable in **Settings (`⌘,`)**:
- Heads-up before a task starts (`5`, `10`, `15`, or `30` min).
- End-of-task check-in (*"Did you finish…?"*) with **Mark done** and **Snooze 15 min**.
- Evening check-in if tasks remain (configurable hour, `17:00`–`22:00`).
- *"All done today"* celebration notification.

### Built-in MCP Server (Any AI Client)
Tick bundles a zero-dependency Swift CLI helper (`tick-mcp`) inside `Tick.app/Contents/MacOS/tick-mcp` — no Node.js or source repo required. It speaks MCP (JSON-RPC 2.0 over stdio) and connects to Tick's loopback server at `127.0.0.1:47321`.

Open **Tick › Settings (`⌘,`) › AI Assistants (MCP)** to:
- Copy ready-made config snippets for **Standard JSON** (`mcpServers` — Claude Desktop, Cursor, Windsurf, Antigravity, etc.), **VS Code** (`servers`), **Claude Code**, **Codex CLI**, and **Gemini CLI**.
- Copy the helper binary path for any other MCP client.
- Click **Add to JSON config…** to safely merge `tick` into any existing JSON config file (creates a `.bak` backup).

| Tool | What it does |
|---|---|
| `list_tasks` | List tasks for a day or up to 14 days, with IDs and optional subtasks |
| `add_task` | Create a task (title, date, start, duration, colour, repeat, subtasks) |
| `set_done` | Tick or untick a task occurrence |
| `set_subtask_done` | Tick or untick a subtask by number or title prefix |
| `update_task` | Update any field (whole series for repeating tasks) |
| `delete_task` | Delete one occurrence, this and future, or all |
| `get_streak` | Current streak, best streak, today's progress, last 14 days |
| `find_free_time` | Find open time slots of a given duration on a day |

> **Legacy Node script:** [mcp/tick-mcp.mjs](mcp/tick-mcp.mjs) and [scripts/install-mcp.sh](scripts/install-mcp.sh) are also kept in the repo for local development.

---

## Keyboard Shortcuts

| Action | Shortcut |
|---|---|
| New task | `⌘N` (or double-click an empty grid slot) |
| Quick add | `⌘K` |
| Weekly summary | `⌘⇧R` |
| Today · Previous · Next | `⌘T` · `⌘←` · `⌘→` |
| Day · 3 Days · Week | `⌘1` · `⌘3` · `⌘7` |
| Settings | `⌘,` |
| Edit task | Double-click task or right-click › Edit |

---

## Build & Install

### Build a DMG (no Xcode window needed)

With Xcode installed and signed in to your Apple ID once (**Xcode › Settings › Accounts**):

```sh
bash scripts/make-dmg.sh
```

Output: `build/Tick.dmg`. Open it and drag **Tick** to `/Applications`. The script auto-detects your Team ID so widgets share the App Group container properly.

For an ad-hoc build (no Apple ID required — app and MCP work, widgets can't read shared tasks):

```sh
bash scripts/make-dmg.sh --adhoc
```

### Run from Xcode

1. Install Xcode and XcodeGen:
   ```sh
   brew install xcodegen
   ```
2. Generate and open the project:
   ```sh
   xcodegen
   open Tick.xcodeproj
   ```
3. Under **Signing & Capabilities**, select your Apple ID team for **Tick** and **TickWidgets** (a free *Personal Team* works).
4. Press `⌘R` and allow notifications when prompted.

Want sample data right away? **Tick › Settings (`⌘,`) › Data › Add a sample week**.

---

## Project Structure

```
App/         macOS app: window, sidebar, calendar grid, weekly summary, editor, quick add, menu bar, settings, notifications, local HTTP server
Shared/      shared across app, widgets & MCP: models, JSON store, streak logic, theme, widget toggle intent
Widget/      WidgetKit extension (Now, Today, Streak, Today's tasks)
mcp/         bundled Swift stdio MCP server (main.swift) & legacy Node.js script (tick-mcp.mjs)
scripts/     build DMG & legacy MCP install scripts
project.yml  XcodeGen configuration
```

Data is stored locally as a single JSON file in the App Group container shared by the app and its widgets (**Settings › Data** shows the exact path).

---

## Known Limits

- Dragging a **repeating** task moves the entire series, not just that single day.
- No global system-wide quick-add hotkey yet; use the menu bar field.
- Local-only storage (no cross-device cloud sync yet).
- Free Personal Team signing works on your own Mac; distributing notarised builds to others requires a paid Apple Developer membership.
