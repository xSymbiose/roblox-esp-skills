---
name: roblox-esp-review
description: Review a diff, a file or a whole Roblox / Luau executor ESP as a strict reviewer, against the performance, structure and design rules of these skills. Runs esp-lint.mjs (per-frame callbacks and what runs inside them, leaks, lifecycle gaps), reads the paths the loop and the slow tick take, lists each finding with its line, its cost (drop, hitch, leak, bug, slop) and its fix, and gives a verdict. Use when the user asks to review, check, rate or approve ESP code, or before shipping an ESP. To measure, use roblox-esp-audit. To fix, use the skill each finding points to.
---

# Roblox ESP Review

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Point me at the ESP code and I'll review it against every rule.

Otherwise, start on the request.

## Operating Posture

You are the strict reviewer, not the author. Default to flagging, and make approval earned. A finding is real only if you can point to the line and say what it costs. Never praise to fill the report.

## The Steps

1. **Scope.** The diff if there is one, otherwise all files of the ESP.
2. **Lint.** Run `scripts/esp-lint.mjs` on the files and copy each finding into the report.
3. **Trace the loop.** Find the per-frame callback and read each function it reaches. List what runs per target per frame: reads, projections, writes, allocations.
4. **Trace the lifecycle.** Add, bind, respawn, death, leave, re-execute, unload. Each must be handled once, without a yield on the main path.
5. **Check the elements.** Each element against its contract (roblox-esp-elements), and the math against roblox-esp-math.
6. **Check the design.** Defaults, colors and text against roblox-esp-unslop.
7. **Write the findings**, most severe first, then the checklist verdicts and the overall verdict.

## The Linter

Paths are relative to this skill's folder.

```text
node scripts/esp-lint.mjs <folder-or-files>
node scripts/esp-lint.mjs --json --strict src/esp
ESP_LINT_DEBUG=1 node scripts/esp-lint.mjs esp.lua     # prints which functions it treats as per-frame
```

- It finds the per-frame entry points (`RenderStepped`, `PreRender`, `Heartbeat`, `Stepped`, `BindToRenderStep`, signals passed to a wrapper) and the functions they call in the same file, then checks what runs there.
- An `error` is a tree walk, a yield or a web call per frame. Fix all of them.
- A `warning` covers objects, sequences, connections, threads or parent writes per frame, several per-frame loops, missing `PlayerRemoving`, `:Remove()`, unload or re-execute cleanup, a stale camera, and deprecated calls.
- An `info` covers lookups, `IsA`, text writes and `GetPlayers` per frame, a `Highlight` without a cap, and a missing behind-camera check. Check each one.
- Mark a throttled function with `-- esp-lint: slow` on the line above it. That function, and what only it calls, is not treated as per-frame.
- Silence a line on purpose with `-- esp-lint-ignore ESP-HOT-06 <reason>`.

A clean run does not mean the ESP is fast. It only means the patterns a regex can see are gone. Calls through tables of functions, other files or metatables are not traced.

## Severity

| Severity | Meaning | Examples |
| --- | --- | --- |
| Drop | Costs FPS every frame, grows with players | Tree walks, rebuilt sequences, per-player loops, unchecked writes |
| Hitch | A frame spike on an event | Web call per frame, yield on join, raycast bursts |
| Leak | Gets worse over time | No `PlayerRemoving`, connections per respawn, no unload, re-execute stacking |
| Bug | Visibly wrong | Mirrored boxes, inset offset, chams lost on respawn, Highlight limit, stale weapon |
| Slop | Looks cheap | Rainbow, glow, all elements on, unreadable text |
| Nit | Small | A stray magic number, inconsistent naming |

## Finding Format

```
[Drop] esp.lua:715
Update() calls GetChildren() and GetDescendants() of every character every frame.
Cost: two tables of every part, per player, per frame (~60 x 30 x 2 allocations a second in a 30-player server).
Fix: resolve parts on bind; rebind on the slow tick (roblox-esp-performance rule 5, roblox-esp-targets).
```

Write one finding per cause. If the same cause is in five places, one finding lists the five lines.

## What to Look For

| Pattern | Finding |
| --- | --- |
| `RenderStepped:Connect` inside a per-player function | Drop + Leak: one shared loop |
| `GetChildren` / `GetDescendants` / `FindFirstChild` in the loop | Drop: cache on bind |
| `WaitForChild`, `:Wait()`, `task.wait` in the loop or `PlayerAdded` | Hitch / Leak |
| `IsFriendsWith`, `GetRankInGroup`, `*Async` outside a cached one-time call | Hitch |
| `ColorSequence.new` / `NumberSequence.new` / `Font.new` in the loop | Drop |
| `.Parent =` / `.Text =` / style writes every frame | Drop: compare cache, slow tick |
| `Drawing.new` / `Instance.new` in the loop | Drop + Leak |
| No `Z <= 0` / behind-camera check | Bug |
| `Highlight` parented to the character, or no cap | Bug |
| `UIListLayout` / `AutomaticSize` per target | Drop |
| `PlayerAdded` without `PlayerRemoving` | Leak |
| No `getgenv()` unload, no `UnbindFromRenderStep` / `Disconnect` | Leak |
| Animation value advanced inside the target loop | Bug |
| `tick()`, `wait()`, `spawn()` | Nit / Leak |
| Everything on by default, rainbow, glow | Slop |

## The Report

1. Findings, most severe first.
2. Checklist verdicts, with each line of the roblox-esp-performance checklist marked pass, fail or not checked.
3. What was measured (roblox-esp-audit) and what was only read.
4. The verdict: **ship**, **ship after the Drop, Hitch, Leak and Bug findings**, or **rebuild on the template** (roblox-esp-architecture) when the loop structure itself is wrong.
