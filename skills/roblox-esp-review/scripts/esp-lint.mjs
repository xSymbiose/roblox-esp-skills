#!/usr/bin/env node
// esp-lint: static checks for Roblox / Luau ESP code, from the rules of roblox-esp-skills.
//
//   node esp-lint.mjs [--json] [--strict] [--ignore=ESP-HOT-06,ESP-CODE-02] <file|dir>...
//
// It finds the per-frame callbacks (RenderStepped, PreRender, Heartbeat, Stepped, BindToRenderStep,
// including named functions passed to them and functions those call in the same file) and checks
// what runs inside them, then checks the file for leaks and lifecycle gaps.
//
// Exit code: 0 clean, 1 errors (or warnings with --strict), 2 usage problem.
// Heuristics only: a clean run does not mean the ESP is fast. Measure with roblox-esp-audit.
// Silence one line with a comment on it: -- esp-lint-ignore ESP-HOT-06 <reason>
// Mark a throttled function (a slow tick) with -- esp-lint: slow on the line above it.

import fs from "node:fs";
import path from "node:path";

const RULES = {
  "ESP-HOT-01": ["error", "GetChildren / GetDescendants per frame. Cache the parts when the character is bound."],
  "ESP-HOT-02": ["error", "Yielding call per frame (WaitForChild, task.wait, :Wait()). Resolve parts on the slow tick, never in the render loop."],
  "ESP-HOT-03": ["error", "Web or async call per frame (IsFriendsWith, GetRankInGroup, *Async). Call once per player and cache the result."],
  "ESP-HOT-04": ["warning", "Object created per frame (Instance.new, Drawing.new, Clone). Create once per target, reuse."],
  "ESP-HOT-05": ["warning", "ColorSequence / NumberSequence built per frame. Build when the setting changes."],
  "ESP-HOT-06": ["info", "FindFirstChild family per frame. Cache the reference when the character is bound."],
  "ESP-HOT-07": ["warning", ":Connect inside a per-frame callback. A new connection every frame leaks."],
  "ESP-HOT-08": ["warning", "Parent written per frame. Parent once; hide with Visible."],
  "ESP-HOT-09": ["warning", "Thread started per frame (task.spawn, coroutine.wrap, task.defer, task.delay)."],
  "ESP-HOT-10": ["info", "Text written per frame. Update text on the slow tick, only when it changes."],
  "ESP-HOT-11": ["info", "GetPlayers per frame allocates a table. Keep your own target list."],
  "ESP-HOT-12": ["info", "IsA per frame. Decide the type when the target is added."],
  "ESP-HOT-13": ["warning", "string.format / RichText markup per frame. Format on the slow tick."],
  "ESP-HOT-14": ["warning", "GetBoundingBox / GetExtentsSize per frame walks every part. Cache the extents on bind (roblox-esp-math)."],
  "ESP-PIX-01": ["warning", "ScreenInsets None or CoreUISafeInsets with viewport points. Viewport space is the device safe area: IgnoreGuiInset = true, ScreenInsets = DeviceSafeInsets."],
  "ESP-PIX-02": ["warning", "IgnoreGuiInset = false with WorldToViewportPoint. Boxes land one top-bar height too low."],
  "ESP-PIX-03": ["info", "UIScale in ESP code. A scaled ESP holder no longer matches viewport pixels."],
  "ESP-PIX-04": ["info", "Position or size from a division without rounding. Snap with math.floor(x + 0.5) (roblox-esp-pixel)."],
  "ESP-LOOP-01": ["warning", "More than one per-frame connection. One loop updates every target."],
  "ESP-LOOP-02": ["warning", "Per-frame connection made inside a function: one loop per target? Use one shared loop."],
  "ESP-LEAK-01": ["warning", "PlayerAdded is handled but PlayerRemoving is not. Visuals of players who left stay alive."],
  "ESP-LEAK-02": ["warning", "Drawing.new without any :Remove(). Drawings outlive the script."],
  "ESP-LEAK-03": ["warning", "Per-frame loop without any Disconnect / UnbindFromRenderStep. Nothing can unload it."],
  "ESP-LEAK-04": ["warning", "No re-execute cleanup (no getgenv / _G unload). A second execute doubles everything."],
  "ESP-LEAK-05": ["warning", "while true loop. Check an unloaded flag so it ends with the ESP."],
  "ESP-CODE-01": ["warning", "Deprecated wait / spawn / delay / tick. Use the task library and os.clock."],
  "ESP-CODE-02": ["info", "WorldToScreenPoint. Prefer WorldToViewportPoint with IgnoreGuiInset (or Drawing, which uses viewport space)."],
  "ESP-CODE-03": ["warning", "CurrentCamera read once and never refreshed. Listen to GetPropertyChangedSignal(\"CurrentCamera\")."],
  "ESP-CODE-04": ["warning", "Instance.new with a parent argument. Set Parent last."],
  "ESP-CODE-05": ["info", "Highlight used. The engine shows 255 per client, disabled ones included: cap, rank by distance, destroy unused ones."],
  "ESP-CODE-06": ["info", "No behind-camera check found (Z <= 0 or onScreen). Points behind the camera project mirrored."],
};

const SKIP_DIRS = new Set(["node_modules", ".git", "Packages", "DevPackages", "ServerPackages"]);
const EXT = new Set([".lua", ".luau", ".txt"]);

// Splits Luau source into code with strings and comments blanked, and the string literals.
function lex(src) {
  const code = src.split("");
  const strings = [];
  const n = src.length;
  let i = 0;
  let line = 1;
  const blank = (a, b) => { for (let k = a; k < b && k < n; k++) if (code[k] !== "\n") code[k] = " "; };
  const lines = (a, b) => { let c = 0; for (let k = a; k < b && k < n; k++) if (src[k] === "\n") c++; return c; };
  const longLevel = (at) => {
    if (src[at] !== "[") return -1;
    let j = at + 1;
    while (src[j] === "=") j++;
    return src[j] === "[" ? j - at - 1 : -1;
  };
  while (i < n) {
    const c = src[i];
    if (c === "-" && src[i + 1] === "-") {
      const lvl = longLevel(i + 2);
      let end;
      if (lvl >= 0) {
        const close = "]" + "=".repeat(lvl) + "]";
        const f = src.indexOf(close, i + 4 + lvl);
        end = f === -1 ? n : f + close.length;
      } else {
        const f = src.indexOf("\n", i);
        end = f === -1 ? n : f;
      }
      blank(i, end); line += lines(i, end); i = end; continue;
    }
    const lvl = longLevel(i);
    if (lvl >= 0) {
      const close = "]" + "=".repeat(lvl) + "]";
      const f = src.indexOf(close, i + 2 + lvl);
      const end = f === -1 ? n : f + close.length;
      strings.push({ text: src.slice(i + 2 + lvl, f === -1 ? n : f), line });
      // keep the quotes' place so code regexes still see "a string was here"
      blank(i, end); line += lines(i, end); i = end; continue;
    }
    if (c === '"' || c === "'" || c === "`") {
      let j = i + 1;
      while (j < n && src[j] !== c && src[j] !== "\n") { if (src[j] === "\\") j++; j++; }
      strings.push({ text: src.slice(i + 1, j), line });
      blank(i + 1, j); i = j + 1; continue; // keep the quote characters
    }
    if (c === "\n") line++;
    i++;
  }
  return { code: code.join(""), strings };
}

// Finds every function's line span and, when it has one, its name.
// Block openers: function, statement if, do, repeat. Closers: end, until.
function functionSpans(codeLines) {
  const spans = [];
  const stack = [];
  const TOKEN = /\b(function|if|do|repeat|end|until|then|else|elseif|return|and|or|not|in)\b|[=(,{;]/g;
  codeLines.forEach((l, idx) => {
    const line = idx + 1;
    let prev = null; // previous token on the line, to tell if-expressions from if-statements
    let m;
    TOKEN.lastIndex = 0;
    while ((m = TOKEN.exec(l))) {
      const tok = m[1] || m[0];
      if (tok === "function") {
        const before = l.slice(0, m.index);
        const after = l.slice(m.index + 8);
        let name = null;
        const named = after.match(/^\s*([\w.:]+)\s*\(/);
        if (named) name = named[1].split(/[.:]/).pop();
        else {
          const assigned = before.match(/([\w.]+)\s*=\s*$/);
          if (assigned) name = assigned[1].split(".").pop();
        }
        stack.push({ kind: "function", start: line, name, startCol: m.index });
      } else if (tok === "if") {
        const isStatement = prev === null || prev === "then" || prev === "do" || prev === "else" || prev === ";" || prev === "end";
        if (isStatement) stack.push({ kind: "block", start: line });
      } else if (tok === "do" || tok === "repeat") {
        stack.push({ kind: "block", start: line });
      } else if (tok === "end" || tok === "until") {
        const top = stack.pop();
        if (top && top.kind === "function") spans.push({ start: top.start, end: line, name: top.name, startCol: top.startCol, depth: stack.filter((s) => s.kind === "function").length });
      }
      prev = tok;
    }
  });
  return spans;
}

const FRAME_SIGNAL = /\b(RenderStepped|PreRender|PostSimulation|PreSimulation|PreAnimation|Heartbeat|Stepped)\s*\)?\s*:\s*Connect\s*\(|\.(RenderStepped|PreRender|PostSimulation|PreSimulation|PreAnimation|Heartbeat|Stepped)\s*,/;
const BIND = /BindToRenderStep\s*\(/;

function lintFile(file, ignoreSet) {
  const src = fs.readFileSync(file, "utf8");
  const srcLines = src.split("\n");
  const { code } = lex(src);
  const codeLines = code.split("\n");
  const out = [];
  const seen = new Set();
  const add = (id, line, detail) => {
    if (ignoreSet.has(id)) return;
    const key = `${id}:${line}`;
    if (seen.has(key)) return;
    seen.add(key);
    const raw = srcLines[line - 1] || "";
    const m = raw.match(/esp-lint-ignore\s+([\w-]+)/);
    if (m && m[1] === id) return;
    out.push({ file, line, id, severity: RULES[id][0], message: RULES[id][1], detail });
  };

  const spans = functionSpans(codeLines);
  const spanAt = (line) => spans.filter((s) => s.start <= line && s.end >= line).sort((a, b) => (a.end - a.start) - (b.end - b.start))[0];

  // 1. per-frame entry points
  const hot = []; // spans that run every frame
  const hotNames = new Set();
  let frameConnections = 0;
  codeLines.forEach((l, idx) => {
    const line = idx + 1;
    if (!FRAME_SIGNAL.test(l) && !BIND.test(l)) return;
    frameConnections++;
    const enclosing = spans.find((s) => s.start < line && s.end >= line); // a function around the call, not its own callback
    if (enclosing && FRAME_SIGNAL.test(l)) add("ESP-LOOP-02", line);
    // inline callback: the function that starts on this line (or the next)
    const inline = spans.find((s) => (s.start === line || s.start === line + 1) && s.end > line);
    const ref = l.match(/(?:Connect|BindToRenderStep)\s*\((?:[^,()]*,\s*[^,()]*,\s*)?\s*([A-Za-z_]\w*)\s*\)/);
    if (ref && !["function"].includes(ref[1])) hotNames.add(ref[1]);
    else if (inline) hot.push(inline);
    // LPH_NO_VIRTUALIZE(function ...) style wrappers
    const wrapped = l.match(/\(\s*\w+\s*\(\s*function/);
    if (wrapped && inline && !hot.includes(inline)) hot.push(inline);
  });
  if (frameConnections > 1) add("ESP-LOOP-01", 1, `${frameConnections} per-frame connections`);

  // 2. named functions passed to the loop, and every function hot code calls in this file
  const wrappers = new Set(); // functions that receive a frame signal, like AddConnection(RunService.PreRender, fn)
  codeLines.forEach((l) => {
    const w = l.match(/([A-Za-z_]\w*)\s*\(\s*[\w.]*\.(RenderStepped|PreRender|PostSimulation|PreSimulation|PreAnimation|Heartbeat|Stepped)\s*,/);
    if (w) wrappers.add(w[1]);
  });
  for (const name of wrappers) hotNames.add(name);
  // a function marked "-- esp-lint: slow" (on its line or the line above) is throttled on purpose:
  // it is not per-frame, and neither is what only it calls
  const isSlow = (s) => /esp-lint:\s*slow/.test(srcLines[s.start - 1] || "") || /esp-lint:\s*slow/.test(srcLines[s.start - 2] || "");
  for (let changed = true, guard = 0; changed && guard < 20; guard++) {
    changed = false;
    for (const s of spans) if (s.name && hotNames.has(s.name) && !hot.includes(s) && !isSlow(s)) { hot.push(s); changed = true; }
    for (const s of hot) {
      for (let line = s.start; line <= s.end; line++) {
        let l = codeLines[line - 1] || "";
        if (line === s.start && s.startCol !== undefined) l = l.slice(s.startCol); // skip the registering call
        const called = [...l.matchAll(/\b([A-Za-z_]\w*)\s*\(/g), ...l.matchAll(/\bx?pcall\s*\(\s*([A-Za-z_]\w*)/g)];
        for (const m of called) {
          const name = m[1];
          if (!hotNames.has(name) && spans.some((sp) => sp.name === name)) { hotNames.add(name); changed = true; }
        }
      }
    }
  }
  const inWrapper = (line) => spans.some((s) => wrappers.has(s.name) && s.start <= line && s.end >= line);
  const isHot = (line) => hot.some((s) => s.start <= line && s.end >= line);
  if (process.env.ESP_LINT_DEBUG) console.error(`${file} per-frame code: ${hot.map((s) => `${s.name || "inline"} ${s.start}-${s.end}`).join(", ") || "none"}`);

  // 3. what runs every frame
  codeLines.forEach((l, idx) => {
    const line = idx + 1;
    if (!isHot(line)) return;
    const raw = srcLines[idx] || "";
    if (/(:|\b)(GetChildren|GetDescendants)\s*\(/.test(l)) add("ESP-HOT-01", line);
    if (/(:|\b)WaitForChild\s*\(|\btask\.wait\s*\(|:Wait\s*\(/.test(l)) add("ESP-HOT-02", line);
    if (/(IsFriendsWith|GetRankInGroup|IsInGroup|GetRoleInGroup|\w+Async)\s*\(/.test(l)) add("ESP-HOT-03", line);
    if (/\b(Instance\.new|Drawing\.new|Drawing_new|Instance_new)\s*\(|:Clone\s*\(/.test(l)) add("ESP-HOT-04", line);
    if (/\b(ColorSequence|NumberSequence)(\.new|_new)\s*[({]/.test(l)) add("ESP-HOT-05", line);
    if (/(:|\b)(FindFirstChild|FindFirstChildOfClass|FindFirstChildWhichIsA|FindFirstAncestor\w*)\s*\(/.test(l)) add("ESP-HOT-06", line);
    if (/:Connect\s*\(/.test(l) && !FRAME_SIGNAL.test(l) && !inWrapper(line)) add("ESP-HOT-07", line);
    if (/\.Parent\s*=[^=]/.test(l)) add("ESP-HOT-08", line);
    if (/\b(task\.spawn|task\.defer|task\.delay|coroutine\.wrap|coroutine_wrap|task_spawn)\s*\(/.test(l)) add("ESP-HOT-09", line);
    if (/\.Text\s*=[^=]/.test(l)) add("ESP-HOT-10", line);
    if (/:GetPlayers\s*\(/.test(l)) add("ESP-HOT-11", line);
    if (/(:IsA|\bIsA)\s*\(/.test(l)) add("ESP-HOT-12", line);
    if (/\b(string\.format|string_format)\s*\(|<font\b/.test(raw)) add("ESP-HOT-13", line);
    if (/(:|\b)(GetBoundingBox|GetExtentsSize)\s*[(,)]/.test(l)) add("ESP-HOT-14", line);
    if (/(Position|Size)\s*=\s*(UDim2\.(new|fromOffset)|UDim2_new|UDim2_fromOffset|Vector2\.new|Vector2_new)\s*\(/.test(l) && /\/\s*[\d\w(]/.test(l) && !/floor|round|snap|ceil/.test(l)) add("ESP-PIX-04", line);
  });

  // 4. file-level checks
  const all = code;
  const lineOf = (re) => { const i = codeLines.findIndex((l) => re.test(l)); return i === -1 ? 1 : i + 1; };
  if (/PlayerAdded/.test(all) && !/PlayerRemoving/.test(all)) add("ESP-LEAK-01", lineOf(/PlayerAdded/));
  if (/\bDrawing(\.new|_new)\b/.test(all) && !/:Remove\s*\(|\.Remove\b|cleardrawcache/.test(all)) add("ESP-LEAK-02", lineOf(/\bDrawing(\.new|_new)\b/));
  if (frameConnections > 0 && !/:Disconnect\s*\(|UnbindFromRenderStep/.test(all)) add("ESP-LEAK-03", lineOf(/RenderStepped|PreRender|Heartbeat|Stepped|BindToRenderStep/));
  if (frameConnections > 0 && !/\b(getgenv|_G|shared)\b/.test(all)) add("ESP-LEAK-04", 1);
  if (/WorldTo\w+Point/.test(all) && !/(\.Z\s*(<=|<|>|>=)|OnScreen|onScreen|on_screen|visible\s*then|Visible\s*then)/.test(all)) add("ESP-CODE-06", 1);
  if (/CurrentCamera/.test(all) && !/GetPropertyChangedSignal\s*\(\s*"CurrentCamera"/.test(src)) {
    const readInHot = codeLines.some((l, idx) => isHot(idx + 1) && /CurrentCamera/.test(l));
    if (!readInHot) add("ESP-CODE-03", lineOf(/CurrentCamera/));
  }

  codeLines.forEach((l, idx) => {
    const line = idx + 1;
    const raw = srcLines[idx] || "";
    if (/\bwhile\s+true\s+do\b/.test(l)) add("ESP-LEAK-05", line);
    if (/(^|[^.:\w])(wait|spawn|delay|tick)\s*\(/.test(l)) add("ESP-CODE-01", line);
    if (/:WorldToScreenPoint\s*\(|\bWorldToScreenPoint\b/.test(l)) add("ESP-CODE-02", line);
    if (/Instance\.new\s*\(\s*"[^"]*"\s*,/.test(raw)) add("ESP-CODE-04", line);
    if (/["']Highlight["']/.test(raw) && /Instance|Create|new/.test(raw)) add("ESP-CODE-05", line);
    if (/ScreenInsets\s*=\s*Enum\.ScreenInsets\.(None|CoreUISafeInsets)/.test(l) && /WorldToViewportPoint|Drawing/.test(all)) add("ESP-PIX-01", line);
    if (/IgnoreGuiInset\s*=\s*false/.test(l) && /WorldToViewportPoint/.test(all)) add("ESP-PIX-02", line);
    if (/["']UIScale["']/.test(raw)) add("ESP-PIX-03", line);
  });

  return out.sort((a, b) => a.line - b.line);
}

function walk(p, files) {
  const st = fs.statSync(p);
  if (st.isDirectory()) {
    for (const e of fs.readdirSync(p)) {
      if (SKIP_DIRS.has(e)) continue;
      walk(path.join(p, e), files);
    }
  } else if (EXT.has(path.extname(p))) {
    files.push(p);
  }
}

const args = process.argv.slice(2);
const json = args.includes("--json");
const strict = args.includes("--strict");
const ignoreArg = args.find((a) => a.startsWith("--ignore="));
const ignoreSet = new Set(ignoreArg ? ignoreArg.slice(9).split(",") : []);
const targets = args.filter((a) => !a.startsWith("--"));
if (targets.length === 0) {
  console.error("usage: node esp-lint.mjs [--json] [--strict] [--ignore=ID,ID] <file|dir>...");
  process.exit(2);
}
const files = [];
for (const t of targets) {
  if (!fs.existsSync(t)) { console.error(`not found: ${t}`); process.exit(2); }
  walk(t, files);
}
const findings = files.flatMap((f) => lintFile(f, ignoreSet));
if (json) {
  console.log(JSON.stringify(findings, null, 2));
} else {
  for (const f of findings) {
    console.log(`${f.file}:${f.line}  ${f.severity.padEnd(7)} ${f.id}  ${f.message}${f.detail ? `\n    ${f.detail}` : ""}`);
  }
  const count = (s) => findings.filter((f) => f.severity === s).length;
  console.log(`\n${files.length} files, ${count("error")} errors, ${count("warning")} warnings, ${count("info")} info`);
}
const failed = findings.some((f) => f.severity === "error" || (strict && f.severity === "warning"));
process.exit(failed ? 1 : 0);
