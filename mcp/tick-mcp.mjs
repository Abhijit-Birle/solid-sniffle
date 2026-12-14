#!/usr/bin/env node
// Tick MCP server — lets Claude read and change your Tick tasks.
// Zero dependencies: speaks MCP (JSON-RPC 2.0) over stdio, one JSON message per line.
// It edits the same tasks.json the Tick app and its widgets use; the app picks changes up within ~3 s.

import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import crypto from "node:crypto";
import readline from "node:readline";

// ---------- where the data lives ----------

function findDataFile() {
  if (process.env.TICK_DATA) return process.env.TICK_DATA;
  const lib = path.join(os.homedir(), "Library");
  const candidates = [];
  // Signed build: App Group container "<TEAMID>.com.ab.tick"
  try {
    for (const d of fs.readdirSync(path.join(lib, "Group Containers"))) {
      if (d.endsWith(".com.ab.tick")) candidates.push(path.join(lib, "Group Containers", d, "tasks.json"));
    }
  } catch {}
  // Ad-hoc build: inside the app's sandbox container
  candidates.push(path.join(lib, "Containers", "com.ab.tick", "Data", "Library", "Application Support", "Tick", "tasks.json"));
  // Unsandboxed fallback
  candidates.push(path.join(lib, "Application Support", "Tick", "tasks.json"));
  const existing = candidates.filter((f) => fs.existsSync(f));
  if (existing.length) {
    existing.sort((a, b) => fs.statSync(b).mtimeMs - fs.statSync(a).mtimeMs);
    return existing[0];
  }
  return candidates[0];
}

const DATA = findDataFile();

const ACCESS_HELP =
  "Tick isn't running, and macOS won't let Claude open Tick's data directly. " +
  "Open Tick (it stays in the menu bar) and try again.";

// Preferred path: ask the running Tick app (127.0.0.1 only). No macOS permissions needed.
const API = `http://127.0.0.1:${process.env.TICK_PORT || 47321}/tasks`;

async function load() {
  try {
    const r = await fetch(API, { headers: { "X-Tick": "1" }, signal: AbortSignal.timeout(2000) });
    if (r.ok) {
      const f = await r.json();
      return Array.isArray(f.tasks) ? f.tasks : [];
    }
  } catch {}
  return loadFile();
}

async function save(tasks) {
  let res;
  try {
    res = await fetch(API, {
      method: "PUT",
      headers: { "X-Tick": "1", "Content-Type": "application/json" },
      body: JSON.stringify({ version: 1, tasks }),
      signal: AbortSignal.timeout(3000),
    });
  } catch {
    return saveFile(tasks); // app not running
  }
  if (!res.ok) throw new Error(`Tick refused the change (${res.status}): ${await res.text()}`);
}

function loadFile() {
  let raw;
  try {
    raw = fs.readFileSync(DATA, "utf8");
  } catch (e) {
    if (e.code === "ENOENT") return []; // no tasks yet
    if (e.code === "EPERM" || e.code === "EACCES") throw new Error(ACCESS_HELP);
    throw e;
  }
  const f = JSON.parse(raw);
  return Array.isArray(f.tasks) ? f.tasks : [];
}

function saveFile(tasks) {
  try {
    fs.mkdirSync(path.dirname(DATA), { recursive: true });
    const tmp = DATA + ".tmp-" + process.pid;
    fs.writeFileSync(tmp, JSON.stringify({ tasks, version: 1 }, null, 2));
    fs.renameSync(tmp, DATA);
  } catch (e) {
    if (e.code === "EPERM" || e.code === "EACCES") throw new Error(ACCESS_HELP);
    throw e;
  }
}

// Swift's .iso8601 decoder rejects fractional seconds, so drop them.
const stamp = () => new Date().toISOString().replace(/\.\d{3}Z$/, "Z");

// ---------- days ("yyyy-MM-dd", local time, Monday = 0) ----------

const pad = (n) => String(n).padStart(2, "0");
const keyOf = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
const dateOf = (k) => { const [y, m, d] = k.split("-").map(Number); return new Date(y, m - 1, d); };
const addDays = (k, n) => { const d = dateOf(k); d.setDate(d.getDate() + n); return keyOf(d); };
const weekday = (k) => (dateOf(k).getDay() + 6) % 7;
const today = () => keyOf(new Date());
const nowMinutes = () => { const d = new Date(); return d.getHours() * 60 + d.getMinutes(); };
const WD = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
const MON = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const pretty = (k) => { const d = dateOf(k); return `${WD[weekday(k)]} ${d.getDate()} ${MON[d.getMonth()]}`; };

function resolveDay(s) {
  if (!s || s === "today") return today();
  if (s === "tomorrow") return addDays(today(), 1);
  if (s === "yesterday") return addDays(today(), -1);
  if (/^\d{4}-\d{2}-\d{2}$/.test(s)) return s;
  const i = WD.findIndex((w) => s.toLowerCase().startsWith(w.toLowerCase()));
  if (i >= 0) { const t = today(); let diff = i - weekday(t); if (diff < 0) diff += 7; return addDays(t, diff); }
  throw new Error(`Can't read the date "${s}". Use YYYY-MM-DD, today, tomorrow or a weekday.`);
}

function parseTime(s) {
  if (s == null || s === "" || s === "anytime") return null;
  const m = String(s).trim().toLowerCase().match(/^(\d{1,2})(?::(\d{2}))?\s*(am|pm)?$/);
  if (!m) throw new Error(`Can't read the time "${s}". Use HH:MM (24h) or e.g. 7:30pm.`);
  let h = Number(m[1]);
  const min = Number(m[2] || 0);
  if (m[3]) { h = h % 12; if (m[3] === "pm") h += 12; }
  if (h > 23 || min > 59) throw new Error(`"${s}" isn't a valid time.`);
  return h * 60 + min;
}

const fmtTime = (m) => `${pad(Math.floor(m / 60))}:${pad(m % 60)}`;
const fmtDur = (m) => (m < 60 ? `${m}m` : m % 60 ? `${Math.floor(m / 60)}h ${m % 60}m` : `${m / 60}h`);

// ---------- tasks (same rules as the app) ----------

const COLORS = ["blue", "teal", "green", "yellow", "orange", "red", "purple", "graphite"];
const REPEATS = ["never", "daily", "weekdays", "weekly"];

function occurs(t, k) {
  if (k < t.date) return false;
  if (t.endDate && k > t.endDate) return false;
  if ((t.skipDates || []).includes(k)) return false;
  switch (t.repeatRule) {
    case "daily": return true;
    case "weekdays": return weekday(k) < 5;
    case "weekly": return weekday(k) === weekday(t.date);
    default: return k === t.date;
  }
}

function occurrences(tasks, k) {
  return tasks
    .filter((t) => occurs(t, k))
    .map((t) => ({ t, day: k, done: (t.doneDates || []).includes(k) }))
    .sort((a, b) => (a.t.start ?? -1) - (b.t.start ?? -1) || a.t.title.localeCompare(b.t.title));
}

function findTask(tasks, id) {
  const q = String(id || "").trim().toUpperCase();
  if (!q) throw new Error("Give the task id (the 8-character id from list_tasks is enough).");
  const hits = tasks.filter((t) => t.id.toUpperCase().startsWith(q));
  if (hits.length === 0) throw new Error(`No task with id ${id}. Call list_tasks to see ids.`);
  if (hits.length > 1) throw new Error(`Id ${id} matches ${hits.length} tasks; give more characters.`);
  return hits[0];
}

const subProgress = (t) => (t.subtasks?.length ? `  [${t.subtasks.filter((x) => x.done).length}/${t.subtasks.length} subtasks]` : "");

const line = (o) =>
  `[${o.done ? "x" : " "}] ${o.t.start == null ? "anytime" : fmtTime(o.t.start)}  ${o.t.title}  ` +
  `(${fmtDur(o.t.duration)}, ${o.t.color}${o.t.repeatRule !== "never" ? ", " + o.t.repeatRule : ""})  id=${o.t.id.slice(0, 8)}` +
  subProgress(o.t);

const subLines = (t) => (t.subtasks || []).map((x, i) => `      ${i + 1}. [${x.done ? "x" : " "}] ${x.title}`).join("\n");

/// New checklist from titles; keeps the done state of titles that were already there.
function makeSubtasks(titles, old = []) {
  if (!Array.isArray(titles)) throw new Error("subtasks must be a list of titles.");
  return titles.map((x) => String(x).trim()).filter(Boolean).map((title) => {
    const prev = old.find((o) => o.title === title);
    return prev ? { ...prev } : { id: crypto.randomUUID().toUpperCase(), title, done: false };
  });
}

function level(tasks, k) {
  const o = occurrences(tasks, k);
  if (!o.length) return -1;
  const d = o.filter((x) => x.done).length;
  return d === o.length ? 3 : d === 0 ? 0 : d / o.length >= 0.5 ? 2 : 1;
}

function streak(tasks) {
  const t = today();
  const first = tasks.map((x) => x.date).sort()[0];
  if (!first || first > t) return { current: 0, best: 0 };
  let start = first; const floor = addDays(t, -730); if (start < floor) start = floor;
  let best = 0, run = 0;
  for (let d = start; d <= t; d = addDays(d, 1)) {
    const l = level(tasks, d);
    if (l === 3) { run++; best = Math.max(best, run); } else if (l >= 0 && d !== t) run = 0;
  }
  let current = level(tasks, t) === 3 ? 1 : 0;
  for (let d = addDays(t, -1); d >= start; d = addDays(d, -1)) {
    const l = level(tasks, d);
    if (l === 3) current++; else if (l >= 0) break;
  }
  return { current, best: Math.max(best, current) };
}

// ---------- tools ----------

const tools = [
  {
    name: "list_tasks",
    description: "List Tick tasks for a day or several days, with done state, time, length, colour, repeat and id.",
    inputSchema: {
      type: "object",
      properties: {
        date: { type: "string", description: "YYYY-MM-DD, today, tomorrow, yesterday or a weekday. Default today." },
        days: { type: "integer", minimum: 1, maximum: 14, description: "How many days from that date. Default 1." },
        show_subtasks: { type: "boolean", description: "Also list each task's subtasks. Default false." },
      },
    },
    async run({ date, days = 1, show_subtasks = false }) {
      const tasks = await load();
      const start = resolveDay(date);
      const out = [];
      for (let i = 0; i < days; i++) {
        const k = addDays(start, i);
        const o = occurrences(tasks, k);
        const done = o.filter((x) => x.done).length;
        out.push(`${pretty(k)} (${k}) — ${done}/${o.length} done`);
        out.push(o.length ? o.map((x) => (show_subtasks && x.t.subtasks?.length ? line(x) + "\n" + subLines(x.t) : line(x))).join("\n") : "  nothing planned");
      }
      return out.join("\n");
    },
  },
  {
    name: "add_task",
    description: "Add a task. Leave start empty for an 'anytime' task.",
    inputSchema: {
      type: "object",
      required: ["title"],
      properties: {
        title: { type: "string" },
        date: { type: "string", description: "YYYY-MM-DD, today, tomorrow or a weekday. Default today." },
        start: { type: "string", description: "Start time, HH:MM (24h) or e.g. 7pm. Omit for anytime." },
        duration: { type: "integer", minimum: 5, maximum: 720, description: "Minutes. Default 60." },
        color: { type: "string", enum: COLORS },
        repeat: { type: "string", enum: REPEATS },
        subtasks: { type: "array", items: { type: "string" }, description: "Checklist titles, in order." },
      },
    },
    async run({ title, date, start, duration = 60, color = "blue", repeat = "never", subtasks }) {
      if (!title || !title.trim()) throw new Error("A title is needed.");
      if (!COLORS.includes(color)) throw new Error(`Colour must be one of ${COLORS.join(", ")}.`);
      if (!REPEATS.includes(repeat)) throw new Error(`Repeat must be one of ${REPEATS.join(", ")}.`);
      const tasks = await load();
      const t = {
        id: crypto.randomUUID().toUpperCase(), title: title.trim(), date: resolveDay(date),
        duration: Math.round(duration), color, repeatRule: repeat,
        doneDates: [], skipDates: [], carryDismissed: false, updatedAt: stamp(),
      };
      const s = parseTime(start);
      if (s != null) t.start = s;
      if (subtasks?.length) t.subtasks = makeSubtasks(subtasks);
      tasks.push(t);
      await save(tasks);
      return `Added: ${pretty(t.date)} ${line({ t, done: false })}`;
    },
  },
  {
    name: "set_done",
    description: "Tick or untick a task on a given day.",
    inputSchema: {
      type: "object",
      required: ["id"],
      properties: {
        id: { type: "string" },
        date: { type: "string", description: "Which day's occurrence. Default today." },
        done: { type: "boolean", description: "Default true." },
      },
    },
    async run({ id, date, done = true }) {
      const tasks = await load();
      const t = findTask(tasks, id);
      const k = resolveDay(date);
      if (!occurs(t, k)) throw new Error(`"${t.title}" isn't on ${pretty(k)}.`);
      t.doneDates = (t.doneDates || []).filter((d) => d !== k);
      if (done) t.doneDates.push(k);
      t.updatedAt = stamp();
      await save(tasks);
      const all = occurrences(tasks, k);
      const left = all.filter((x) => !x.done).length;
      return `${done ? "Ticked" : "Unticked"} "${t.title}" on ${pretty(k)}. ` +
        (left === 0 ? `Everything on ${pretty(k)} is done.` : `${left} left that day.`);
    },
  },
  {
    name: "set_subtask_done",
    description: "Tick or untick one subtask of a task. Name the subtask by its number (1-based, from list_tasks with show_subtasks) or the start of its title.",
    inputSchema: {
      type: "object",
      required: ["id", "subtask"],
      properties: {
        id: { type: "string" },
        subtask: { type: "string", description: "Number, e.g. \"2\", or the start of its title." },
        done: { type: "boolean", description: "Default true." },
      },
    },
    async run({ id, subtask, done = true }) {
      const tasks = await load();
      const t = findTask(tasks, id);
      const subs = t.subtasks || [];
      if (!subs.length) throw new Error(`"${t.title}" has no subtasks.`);
      const q = String(subtask).trim();
      let hits = /^\d+$/.test(q) ? [subs[Number(q) - 1]].filter(Boolean)
        : subs.filter((x) => x.title.toLowerCase().startsWith(q.toLowerCase()));
      if (hits.length !== 1) throw new Error(hits.length ? `"${q}" matches ${hits.length} subtasks; be more specific.` : `No subtask "${q}" in "${t.title}".`);
      hits[0].done = done;
      t.updatedAt = stamp();
      await save(tasks);
      return `${done ? "Ticked" : "Unticked"} "${hits[0].title}" in "${t.title}".${subProgress(t)}`;
    },
  },
  {
    name: "update_task",
    description: "Change a task's title, date, start, length, colour, repeat or subtasks. For repeating tasks this changes the whole series.",
    inputSchema: {
      type: "object",
      required: ["id"],
      properties: {
        id: { type: "string" },
        title: { type: "string" },
        date: { type: "string" },
        start: { type: "string", description: "HH:MM, e.g. 7pm, or 'anytime'." },
        duration: { type: "integer", minimum: 5, maximum: 720 },
        color: { type: "string", enum: COLORS },
        repeat: { type: "string", enum: REPEATS },
        subtasks: {
          type: "array", items: { type: "string" },
          description: "Replace the checklist with these titles, in order. Titles already there keep their ticks. [] clears it.",
        },
      },
    },
    async run(a) {
      const tasks = await load();
      const t = findTask(tasks, a.id);
      if (a.title) t.title = a.title.trim();
      if (a.date) {
        const nd = resolveDay(a.date);
        if (t.repeatRule === "never" && (t.doneDates || []).includes(t.date)) t.doneDates = [nd];
        t.date = nd;
      }
      if (a.start !== undefined) { const s = parseTime(a.start); if (s == null) delete t.start; else t.start = s; }
      if (a.duration) t.duration = Math.round(a.duration);
      if (a.color) { if (!COLORS.includes(a.color)) throw new Error("Unknown colour."); t.color = a.color; }
      if (a.repeat) { if (!REPEATS.includes(a.repeat)) throw new Error("Unknown repeat."); t.repeatRule = a.repeat; }
      if (a.subtasks !== undefined) {
        const subs = makeSubtasks(a.subtasks, t.subtasks || []);
        if (subs.length) t.subtasks = subs; else delete t.subtasks;
      }
      t.updatedAt = stamp();
      await save(tasks);
      return `Updated: ${pretty(t.date)} ${line({ t, done: (t.doneDates || []).includes(t.date) })}`;
    },
  },
  {
    name: "delete_task",
    description: "Delete a task. For repeating tasks choose scope: one (that day only), future (that day onward) or all.",
    inputSchema: {
      type: "object",
      required: ["id"],
      properties: {
        id: { type: "string" },
        date: { type: "string", description: "The day, for scope one or future. Default today." },
        scope: { type: "string", enum: ["one", "future", "all"], description: "Default: all for one-off tasks, one for repeating." },
      },
    },
    async run({ id, date, scope }) {
      const tasks = await load();
      const t = findTask(tasks, id);
      const k = resolveDay(date);
      const sc = scope || (t.repeatRule === "never" ? "all" : "one");
      let msg;
      if (sc === "all" || t.repeatRule === "never" || (sc === "future" && k <= t.date)) {
        tasks.splice(tasks.indexOf(t), 1);
        msg = `Deleted "${t.title}".`;
      } else if (sc === "one") {
        t.skipDates = [...(t.skipDates || []), k];
        msg = `Removed "${t.title}" on ${pretty(k)} only.`;
      } else {
        t.endDate = addDays(k, -1);
        msg = `"${t.title}" now ends before ${pretty(k)}.`;
      }
      t.updatedAt = stamp();
      await save(tasks);
      return msg;
    },
  },
  {
    name: "get_streak",
    description: "Current streak (days in a row with every task ticked), best streak, today's progress and the last 14 days.",
    inputSchema: { type: "object", properties: {} },
    async run() {
      const tasks = await load();
      const s = streak(tasks);
      const t = today();
      const o = occurrences(tasks, t);
      const sym = { "-1": "·", 0: "○", 1: "◔", 2: "◑", 3: "●" };
      const last = [];
      for (let i = 13; i >= 0; i--) last.push(sym[level(tasks, addDays(t, -i))]);
      return `Streak: ${s.current} day(s) · best ${s.best}\nToday: ${o.filter((x) => x.done).length}/${o.length} done\n` +
        `Last 14 days (oldest → today): ${last.join(" ")}   ● all done ◑ most ◔ some ○ none · no tasks`;
    },
  },
  {
    name: "find_free_time",
    description: "Find free slots on a day that fit a given length, between two times.",
    inputSchema: {
      type: "object",
      required: ["duration"],
      properties: {
        duration: { type: "integer", minimum: 5, maximum: 720, description: "Minutes needed." },
        date: { type: "string", description: "Default today." },
        from: { type: "string", description: "Earliest start, default 08:00 (or now, if today)." },
        to: { type: "string", description: "Latest end, default 21:00." },
      },
    },
    async run({ duration, date, from, to }) {
      const k = resolveDay(date);
      let lo = parseTime(from || "08:00"), hi = parseTime(to || "21:00");
      if (k === today()) lo = Math.max(lo, Math.ceil(nowMinutes() / 15) * 15);
      const busy = occurrences(await load(), k)
        .filter((o) => o.t.start != null)
        .map((o) => [o.t.start, o.t.start + o.t.duration])
        .sort((a, b) => a[0] - b[0]);
      const free = [];
      let cur = lo;
      for (const [s, e] of busy) {
        if (s - cur >= duration && s <= hi) free.push([cur, Math.min(s, hi)]);
        cur = Math.max(cur, e);
      }
      if (hi - cur >= duration) free.push([cur, hi]);
      return free.length
        ? `Free on ${pretty(k)} for ${fmtDur(duration)}:\n` + free.map(([a, b]) => `  ${fmtTime(a)}–${fmtTime(b)}`).join("\n")
        : `No ${fmtDur(duration)} gap on ${pretty(k)} between ${fmtTime(lo)} and ${fmtTime(hi)}.`;
    },
  },
];

// ---------- MCP over stdio ----------

let queue = Promise.resolve();
const send = (msg) => process.stdout.write(JSON.stringify(msg) + "\n");
const reply = (id, result) => send({ jsonrpc: "2.0", id, result });
const fail = (id, code, message) => send({ jsonrpc: "2.0", id, error: { code, message } });

function handle(msg) {
  const { id, method, params } = msg;
  if (id === undefined) return; // notifications (e.g. notifications/initialized) need no reply
  switch (method) {
    case "initialize":
      return reply(id, {
        protocolVersion: params?.protocolVersion || "2025-06-18",
        capabilities: { tools: {} },
        serverInfo: { name: "tick", version: "1.0.0" },
        instructions:
          "Tick is the user's minimal task calendar. Days are local dates (YYYY-MM-DD), times are 24h. " +
          "Call list_tasks first to see ids. A day counts toward the streak when every task on it is ticked.",
      });
    case "ping":
      return reply(id, {});
    case "tools/list":
      return reply(id, { tools: tools.map(({ name, description, inputSchema }) => ({ name, description, inputSchema })) });
    case "tools/call": {
      const tool = tools.find((t) => t.name === params?.name);
      if (!tool) return fail(id, -32602, `Unknown tool: ${params?.name}`);
      // One call at a time, so two edits never overwrite each other.
      queue = queue
        .then(() => tool.run(params.arguments || {}))
        .then((text) => reply(id, { content: [{ type: "text", text }] }))
        .catch((e) => reply(id, { content: [{ type: "text", text: String(e.message || e) }], isError: true }));
      return queue;
    }
    default:
      return fail(id, -32601, `Method not found: ${method}`);
  }
}

if (process.argv.includes("--where")) {
  console.log(DATA);
  process.exit(0);
}

const rl = readline.createInterface({ input: process.stdin });
rl.on("line", (l) => {
  if (!l.trim()) return;
  let msg;
  try { msg = JSON.parse(l); } catch { return fail(null, -32700, "Parse error"); }
  try { handle(msg); } catch (e) { if (msg.id !== undefined) fail(msg.id, -32603, String(e.message || e)); }
});
