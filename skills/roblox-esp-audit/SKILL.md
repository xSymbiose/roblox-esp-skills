---
name: roblox-esp-audit
description: Measure and optimize a Roblox / Luau executor ESP that already exists. Run the included esp-bench harness (bracket timing of the render step, frame time with the ESP on and off, local dummy rigs to simulate a full server), read the MicroProfiler, name the cause of each cost, fix it with the rule that applies, measure again, and write a before and after report. Use when an ESP drops FPS, stutters, gets slower over time, or before shipping an ESP, and whenever someone claims an ESP change is faster.
---

# Roblox ESP Audit

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Load the ESP and tell me the server size, and I'll measure what it costs and why.

Otherwise, start on the request.

## Operating Posture

No claim without a number. Measure, name the cause, fix one cause at a time, measure again. A change that does not move the number is reverted.

## The Steps

1. **Lint first** (roblox-esp-review): `node skills/roblox-esp-review/scripts/esp-lint.mjs <esp files>`. Errors there are the first suspects.
2. **Baseline.** Load the ESP, then run [scripts/esp-bench.lua](scripts/esp-bench.lua) with the same settings every time:
   - a real full server if you have one, else `Dummies = 30` (local rigs around you, removed at the end),
   - every element on (worst case), then the defaults,
   - stand still for one run, turn the camera continuously for another (standing still shows the compare cache; turning shows the real per-frame cost).
3. **Read the report.** `esp bracket` is the ESP's own time per frame when it binds at `Camera.Value + 1`. `cost on frame avg` is the difference with the ESP off. Spikes count frames over 20 ms.
4. **Find where it goes.** MicroProfiler (`Ctrl+F6`), pause on a slow frame, look under `RenderStep` / the bound name, or add temporary `debug.profilebegin("esp:box")` / `debug.profileend()` around each element.
5. **Name the cause** with the table below, fix it with the rule from roblox-esp-performance.
6. **Measure again** with the same settings. Keep the fix only if the number moved.
7. **Time test.** Run for 10 minutes with players joining and leaving (or dummies added and removed), re-execute 5 times, bench again. The cost must be the same as the first run.
8. **Report.**

## Measuring One Feature

The bench gives the total. To find which feature costs, toggle one at a time and measure again, as in [optimization-log.md](../roblox-esp-performance/references/optimization-log.md) ("How to Measure"): the render-step bracket for the ESP's Lua, the `Heartbeat` frame time for what the engine renders (viewports, highlights), with the number of targets on screen noted at each sample.

## Running the Bench

Paste the file in the executor after the ESP, edit `Config` at the top:

```lua
local Config = {
	Duration = 8,   -- seconds per phase
	Dummies = 30,   -- needs getgenv().ESP.AddModel
	Radius = 60,
	SpikeMs = 20,
}
```

Example output shape:

```
esp-bench
------------------------------------------------------------------------
frame, off     avg   x.xx ms   p99   x.xx ms   worst   x.xx ms   spikes>20ms n / N
frame, on      avg   x.xx ms   ...
esp bracket    avg   x.xx ms   ...
cost on frame avg: +x.xx ms
targets: 12 players, 30 dummies
```

An ESP that uses `RenderStepped:Connect` is not inside the bracket: read the on / off difference instead, then move it to `BindToRenderStep` (roblox-esp-performance rule 2).

## Cause Table

| What you see | Likely cause | Rule |
| --- | --- | --- |
| Bracket grows linearly and steeply with targets | Per-target tree walks, allocations or rebuilt sequences | performance 5, 9 |
| High bracket even standing still | Writes not compared | performance 4 |
| Spikes on join or respawn | Yields, creation with layouts, web calls on add | performance 6, targets 1 |
| Spike every N seconds | Raycasts or friend checks in one burst | targets: ray budget, cache |
| Cost grows over the session | Records or connections never removed, re-execute stacking | performance 11 |
| Bracket small but frame on/off difference large | Engine cost: too many GUI layouts, strokes, highlights, or a second loop outside the bracket | renderers, elements |
| Cost fine on PC, bad on phone | Drawing slow on that executor, or GUI layouts | renderers: switch or simplify |

## Bars to Hold

- Full server or 30 dummies, every element on: ESP bracket average **under ~1 ms**, no ESP-caused spikes.
- Standing still: bracket close to the cost of the loop itself (compare cache doing its job).
- After 10 minutes and 5 re-executes: within noise of the first run.

These are targets to hold, not results: write down your own numbers.

## The Report

```
ESP audit: <script>, <executor>, <device>, <server size or dummies>

Lint: <errors> errors, <warnings> warnings (fixed: ...)

| Scenario | Before | After |
| --- | --- | --- |
| 30 targets, all elements, turning | bracket x.xx ms, worst x.xx ms | ... |
| 30 targets, defaults, standing | ... | ... |
| After 10 min + 5 re-executes | ... | ... |

Causes found:
1. <cause> at <file:line>: <cost measured>. Fix: <rule>.

Not measured: <what was only read>.
```

## Checklist

- [ ] Lint run and its errors fixed or explained.
- [ ] Baseline measured with fixed settings, standing and turning.
- [ ] Each cause named and fixed one at a time, measured after each.
- [ ] Time test: flat after 10 minutes and 5 re-executes.
- [ ] Report written with real numbers and what was not measured.
