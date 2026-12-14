<p align="center">
  <img src="docs/images/banner.png" alt="Tick — the minimal task calendar for macOS" width="100%">
</p>

<p align="center">
  <a href="https://github.com/Abhijit-Birle/solid-sniffle/releases/latest"><img src="https://img.shields.io/badge/Download-.dmg-18181B?style=for-the-badge&logo=apple&logoColor=white" alt="Download DMG"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-2F6FEB?style=for-the-badge&logo=apple&logoColor=white" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-SwiftUI-F2700F?style=for-the-badge&logo=swift&logoColor=white" alt="SwiftUI">
  <img src="https://img.shields.io/badge/Local--first-no%20account-3BA55C?style=for-the-badge" alt="Local-first">
</p>

<p align="center">
  <b>A calendar of tasks you tick off.</b><br>
  Put every task on a timeline, tick it when it's done, and finish the whole day to grow your streak.<br>
  No server. No account. Your data stays on your Mac.
</p>

<p align="center">
  <a href="#-tech-stack">Tech stack</a> •
  <a href="#-what-it-does">What it does</a> •
  <a href="#-features">Features</a> •
  <a href="#-screenshots">Screenshots</a> •
  <a href="#-install">Install</a> •
  <a href="#%EF%B8%8F-keyboard-shortcuts">Shortcuts</a>
</p>

<p align="center">
  <img src="docs/images/hero.png" alt="Tick week view on a MacBook" width="92%">
</p>

---

## 🧰 Tech stack

| Layer | Built with |
|---|---|
| **App & UI** | Swift · SwiftUI · AppKit (menu bar, windows) |
| **Widgets** | WidgetKit + App Intents (tick tasks from the desktop) |
| **Notifications** | UserNotifications (local only) |
| **Storage** | A single JSON file in a shared App Group container |
| **AI integration** | Built-in MCP server: Swift CLI `tick-mcp` (JSON-RPC 2.0 over stdio) → local HTTP server on `127.0.0.1:47321` |
| **Project & build** | XcodeGen (`project.yml`) · shell DMG script · GitHub Actions (`macos-15`) |
| **Requirements** | macOS 14 Sonoma or later |

---

## ✨ What it does

Most to-do apps give you a list. Most calendars give you meetings. **Tick is both**: each task gets a time, a length and a colour, so you can see your day, and each one has a checkbox.

1. **Plan:** drop tasks on the Day, 3 Days or Week grid, or type them: `Gym tomorrow 7am 1h green daily`.
2. **Do:** the running task fills up as time passes, and a red line shows *now*.
3. **Tick:** check it off in the app, the menu bar, a desktop widget, a notification or through your AI assistant.
4. **Keep the streak:** a day counts when every task on it is done. Empty days don't break it.

---

## 🚀 Features

### 🗓 Calendar & tasks
- **Day, 3 Days and Week views** (`⌘1` `⌘3` `⌘7`) with a mini month picker in the sidebar
- **Drag to move, drag the edge to resize**, snapping to 15 minutes
- **Quick add (`⌘K`)** in plain language: `Gym tomorrow 7am 1h green daily`
- **Anytime tasks** in a row above the hourly grid
- **Subtasks:** tick, add, rename, reorder, delete; cards show `done/total`
- **8 colours:** blue, teal, green, yellow, orange, red, purple, graphite
- **Repeats:** never, daily, weekdays, weekly. Delete one occurrence, this and future, or all
- **Carry-over banner** for unfinished tasks from the past week (*Move to today* or *Skip*)
- **Light / Dark / System** appearance · **System / 24h / 12h** clock

### 🔥 Streaks & weekly summary
- **Streak tracking** with a 13-week activity heatmap
- **Weekly Summary (`⌘⇧R`)**: completion rate vs last week, time done vs planned, perfect days, best day
- Mon–Sun bar chart (click a day to jump to it), breakdown by colour, remaining tasks with checkboxes
- **Copy as Markdown** for reviews, notes or journaling

### 📌 Menu bar app
- Closing the window keeps Tick running in the menu bar (you can turn this off in Settings)
- Today's progress, the **Now** task countdown, a quick-add field, task checkboxes and your streak

### 🧩 Desktop widgets
Right-click the desktop › **Edit Widgets…** › search **Tick**
- **Now:** current task with a live countdown, or the next task on a timeline strip
- **Today:** the date, the next task and today's progress
- **Streak:** current and best streak, with the heatmap
- **Today's tasks:** tick tasks without opening the app

### 🔔 Local notifications
- Heads-up 5, 10, 15 or 30 minutes before a task starts
- End-of-task check-in with **Mark done** and **Snooze 15 min**
- Evening check-in if tasks remain, and an *"All done today"* celebration

### 🤖 Built-in MCP server (works with any AI client)
Tick ships a zero-dependency helper at `Tick.app/Contents/MacOS/tick-mcp`, so you don't need Node.js or this repo.
Open **Settings (`⌘,`) › AI Assistants (MCP)** to copy a ready-made config for Claude Desktop, Claude Code, Cursor, Windsurf, VS Code, Codex CLI or Gemini CLI. You can also use **Add to JSON config…**, which merges the entry into an existing file and keeps a `.bak` backup.

| Tool | What it does |
|---|---|
| `list_tasks` | List tasks for a day (up to 14 days), with IDs and subtasks |
| `add_task` | Create a task: title, date, start, duration, colour, repeat, subtasks |
| `set_done` | Tick or untick a task occurrence |
| `set_subtask_done` | Tick or untick a subtask by number or title prefix |
| `update_task` | Change any field (the whole series for repeating tasks) |
| `delete_task` | Delete one occurrence, this and future, or all |
| `get_streak` | Current and best streak, today's progress, the last 14 days |
| `find_free_time` | Find open slots of a given length on a day |

---

## 📸 Screenshots

<table>
  <tr>
    <td colspan="2"><img src="docs/images/modes.png" alt="Light and dark mode"><p align="center"><sub><b>Light & dark:</b> follows your system appearance</sub></p></td>
  </tr>
  <tr>
    <td colspan="2"><img src="docs/images/desk.png" alt="Desktop widgets and menu bar"><p align="center"><sub><b>Widgets & menu bar:</b> tick tasks without opening the app</sub></p></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/images/now.png" alt="Now widget"><p align="center"><sub><b>Now:</b> live countdown for the running task</sub></p></td>
    <td width="50%"><img src="docs/images/review.png" alt="Week review"><p align="center"><sub><b>Week review:</b> see what slipped and why</sub></p></td>
  </tr>
</table>

---

## 📦 Install

### Option 1: Download the DMG (easiest)

1. Go to **[Releases](https://github.com/Abhijit-Birle/solid-sniffle/releases/latest)** and download `Tick.dmg`.<br>
   <sub>No release yet? Open **Actions › Build DMG › Run workflow**, then download `Tick-dmg` from the run's **Artifacts**.</sub>
2. Open the DMG and drag **Tick** into **Applications**.
3. On first launch, macOS may say the app is from an unidentified developer, because the CI build is ad-hoc signed. **Right-click Tick › Open › Open**, or run:
   ```sh
   xattr -dr com.apple.quarantine /Applications/Tick.app
   ```
4. Allow notifications when asked. To try it with sample data, go to **Settings (`⌘,`) › Data › Add a sample week**.

> [!NOTE]
> The downloadable build is ad-hoc signed. The app, menu bar and MCP server all work, but **widgets stay empty**. For working widgets, build the app yourself (Option 2).

### Option 2: Build your own DMG (widgets work)

You need Xcode, signed in once with your Apple ID (**Xcode › Settings › Accounts**). A free Personal Team works.

```sh
brew install xcodegen
git clone https://github.com/Abhijit-Birle/solid-sniffle.git && cd solid-sniffle
bash scripts/make-dmg.sh          # → build/Tick.dmg
```

The script finds your Team ID by itself, so the app and its widgets share data. Use `--adhoc` to build without an Apple ID.

### Option 3: Run from Xcode

```sh
brew install xcodegen
xcodegen && open Tick.xcodeproj
```

Under **Signing & Capabilities**, pick your team for **Tick** and **TickWidgets**, then press `⌘R`.

---

## ⌨️ Keyboard shortcuts

| Action | Shortcut |
|---|---|
| New task | `⌘N` (or double-click an empty slot) |
| Quick add | `⌘K` |
| Weekly summary | `⌘⇧R` |
| Today · Previous · Next | `⌘T` · `⌘←` · `⌘→` |
| Day · 3 Days · Week | `⌘1` · `⌘3` · `⌘7` |
| Settings | `⌘,` |
| Edit task | Double-click a task, or right-click › Edit |

---

## 🗂 Project structure

```
App/         macOS app: window, sidebar, calendar grid, weekly summary, editor,
             quick add, menu bar, settings, notifications, local HTTP server
Shared/      shared by app, widgets & MCP: models, JSON store, streak logic, theme
Widget/      WidgetKit extension (Now, Today, Streak, Today's tasks)
mcp/         bundled Swift MCP server (main.swift) + legacy Node script
scripts/     DMG build and legacy MCP install scripts
project.yml  XcodeGen configuration
```

All data lives in one JSON file inside the App Group container. **Settings › Data** shows the exact path.

---

## 🚧 Known limits

- Dragging a **repeating** task moves the whole series, not just that day
- No system-wide quick-add hotkey yet; use the menu bar field
- Local only: no sync between devices yet
- Notarised builds for others need a paid Apple Developer membership

<p align="center"><br><img src="docs/images/icon.png" width="64" alt="Tick icon"><br><sub>Made with SwiftUI · Plan it. Tick it. Keep the streak.</sub></p>
