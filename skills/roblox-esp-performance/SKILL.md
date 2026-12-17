---
name: roblox-esp-performance
description: Build Roblox / Luau executor ESPs (boxes, health bars, names, distance, weapon, tracers, chams, skeletons) that cost almost nothing per frame. The rules every ESP change must follow, one render loop for every target, objects created once and reused, writes compared before they happen, text and checks on a slow tick, no tree walks or yields per frame, culling before projection. Use whenever you write, change or review ESP or wallhack-style overlay code for a Roblox script, or when an ESP drops FPS, stutters with many players, lags behind the camera, or gets slower over time. For the structure of a full ESP use roblox-esp-architecture; for projection and box math use roblox-esp-math; to measure use roblox-esp-audit. Also for French requests like « mon ESP lag », « ESP qui fait chuter les FPS », « optimise mon ESP ».
---

# Roblox ESP Performance

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Show me the ESP or tell me what it should draw, and I'll keep it under a millisecond a frame.

Otherwise, start on the request.

## Why This Matters

An ESP runs every frame, for every player, for as long as the script is loaded. A cost that looks tiny once is paid `players × elements × 60` times a second. A 30-player server with 12 elements per player is 21,600 element updates a second: one `GetDescendants` or one `ColorSequence.new` too many per update is the difference between invisible and "this script drops my FPS".

Players run ESPs on phones and old laptops, in games that already use most of the frame. The ESP gets what is left.

## Operating Posture

You write an ESP the way a game engineer writes a render loop: a fixed budget, one pass over the targets, and nothing in that pass that could have been done earlier.

The two failure modes, the first is worse:

1. **Doing per frame what changes per second, or per spawn.** Walking the character tree, finding children, rebuilding gradients, formatting text, checking friends, starting threads, re-parenting labels: every frame, for every player. Each looks harmless alone; together they are the FPS drop.
2. **Optimizing by guess.** Lowering the refresh rate until the boxes stutter, adding `task.wait()`, caching things that were never slow. Measure first (roblox-esp-audit), name the cause, then fix that cause.

## Hard Rules

1. **One render loop for all targets.** One callback iterates an array of targets. Never one `RenderStepped` connection per player: N connections cost N dispatches, and they leak when the player leaves.
2. **Bind the loop right after the camera.** `RunService:BindToRenderStep(name, Enum.RenderPriority.Camera.Value + 1, step)`. Positions computed before the camera moves trail it by one frame and the boxes "swim" when the player turns. The default camera scripts run at `RenderPriority.Camera` (200); lower numbers run first. `RenderStepped` is superseded by `PreRender` in the docs, and neither gives you a place after the camera: `BindToRenderStep` does. Unbind it on unload.
3. **Create every object once per target.** Drawings, frames, highlights: made when the target is added, reused across respawns, removed when the target leaves. Never `Drawing.new`, `Instance.new` or `Clone` in the loop.
4. **Write a property only when its value changes.** Keep a shadow table per object and compare before every write (`if shadow[key] ~= value`). Writes cross into the engine (and through the executor's hooks); reads of your own table do not.
5. **Never walk the tree per frame.** No `GetChildren`, `GetDescendants`, `FindFirstChild`, `WaitForChild`, `IsA` in the loop. Resolve the root, head and humanoid when the character is bound and keep the references.
6. **Never yield, never call the web, never start a thread per frame.** No `WaitForChild`, `task.wait`, `IsFriendsWith`, `GetRankInGroup`, `*Async`, `task.spawn`, `coroutine.wrap` inside the loop. Friend and group checks are done once per player and cached.
7. **Split fast and slow work.** Per frame: positions and sizes only. On a slow tick (8 to 15 Hz): text, health value, team, weapon, visibility raycasts, chams ranking, style from settings. Nobody reads a distance counter 60 times a second.
8. **Cull before you project.** Inactive, dead, teammate, out of range: hide and skip, before any `WorldToViewportPoint`. Behind the camera (`Z <= 0`): hide, never draw the mirrored point.
9. **Build style once, not per frame.** `ColorSequence`, `NumberSequence`, `Font`, `UDim2` constants and colors from settings are built when the setting changes (or compared on the slow tick), never rebuilt every frame.
10. **Hide, do not re-parent and do not destroy.** A target that goes off screen is hidden with `Visible = false` (once: track a `Shown` flag). Parent is set at creation and never again. One exception, measured: clones inside a ViewportFrame, where `Parent = nil` is what stops their render (optimization log, case 2).
11. **One unload removes everything,** and a re-execute calls it first (roblox-esp-architecture).
12. **Name the cause before changing code**, and say which findings were measured and which come from reading the code.
13. **A disabled feature costs nothing.** Once its drawings are hidden, its per-frame code returns at once (a per-target "off" flag); per-frame hooks run from prebuilt lists. Measured: loaded-but-disabled extensions cost 0.27 ms per frame before this rule.
14. **Cull what renders whole, and move many parts at once.** A ViewportFrame or a set of highlights renders everything it holds: remove what is off screen. Many moving parts move with one `WorldModel:BulkMoveTo`, never a `CFrame` write each (measured: 9.3 ms → 2.9 ms).
15. **Measure, then cut.** Bracket the ESP's render step and read the frame time, toggling one feature at a time ([references/optimization-log.md](references/optimization-log.md), "How to Measure"). The cost is rarely where it looks: textures, triangles and patterns cost nothing measurable in the chams; moved parts did.

## The Symptom Table

| Symptom | Cause | Fix |
| --- | --- | --- |
| FPS drops as players join | Per-player connections, per-frame tree walks, objects rebuilt per frame | One loop, cached parts, objects created once (rules 1, 3, 5) |
| Boxes trail or swim when turning the camera | Loop runs before the camera update (`Heartbeat`, `RenderStepped` at the wrong time) | `BindToRenderStep` at `Camera.Value + 1` |
| Hitch every few seconds, worse in big servers | A web call per frame (`IsFriendsWith`), or many raycasts in one frame | Cache per player; budget raycasts per tick, round robin |
| Freeze when a player joins | `WaitForChild` / `CharacterAdded:Wait()` on the main path, or building 30 objects with layouts | Resolve on the slow tick without yielding; no layout instances per target |
| FPS fine alone, bad with every element on | Gradients, strokes and sequences rewritten every frame | Compare cache, sequences built on change |
| Gets slower the longer it runs | Players who left never removed, connections per respawn never disconnected, re-execute stacking | `PlayerRemoving`, per-character connections cleaned on rebind, unload on re-execute |
| Box flicker or 1 px shimmer | Sub-pixel positions on 1 px strokes | `math.floor` every position and size |
| Box explodes across the screen near a player | Corners behind the camera projected anyway | Hide when `Z <= 0`; clamp the dynamic box (roblox-esp-math) |
| Chams vanish past a number of players | Engine limit of 255 `Highlight`s per client (disabled ones count), or a cap | Cap and rank by distance (roblox-esp-elements) |
| Animated effect speeds up with more players | One global animation value advanced inside the per-player update | Advance animation once per frame, outside the target loop |

## The Frame Budget

60 fps gives **16.7 ms** a frame, 120 Hz screens give 8.3 ms, and the game uses most of it. An ESP should aim for:

- **under 1 ms of its own work per frame** with a full server (30 to 50 targets) and every element on,
- **no single frame over the game's normal worst frame** because of the ESP (no hitches on join, spawn or leave),
- **a flat cost over time**: the same cost after an hour and after ten re-executes as on the first run.

Measure it with the bracket harness in roblox-esp-audit before and after a change. These targets are the bar to hold, not results to quote: report your own numbers.

## What Costs What

Cheap, use freely in the loop:

- Arithmetic on numbers and `Vector3` (a native value type in Luau): distance, offsets, `math.floor`.
- Reads and writes of your own Lua tables (the shadow cache, the target record).
- `Camera:WorldToViewportPoint` a few times per target (cache the method once: `local W2V = Camera.WorldToViewportPoint`, call `W2V(Camera, p)`).
- A property write that the compare cache skips.

Moderate, a few per target per frame at most:

- Real property writes on `Drawing` objects or GUI instances (`Position`, `Size`, `Visible`, `Color`).
- Reads of instance properties (`Part.Position`, `Humanoid.Health`): each one crosses into the engine. Two or three per target per frame is fine; twenty is not.
- `Vector2.new` / `UDim2.new` (allocations, but small).

Expensive, never in the loop:

- `GetChildren` / `GetDescendants` (allocates a table of every child, every call).
- `FindFirstChild*` (about 8 times slower than a stored reference, per the docs), `WaitForChild`, `IsA` chains.
- `Instance.new`, `Drawing.new`, `Clone`, `Destroy`, setting `Parent`.
- `ColorSequence.new`, `NumberSequence.new`, `Font.new`, `string.format`, RichText markup.
- `UIListLayout`, `AutomaticSize`, `TextScaled` in per-target GUI (relayout whenever a size changes, which is every frame for an ESP).
- Raycasts (fine at 5 to 10 per tick, round robin; never one per target per frame).
- Anything that yields or calls the web.

## The Per-frame Pass

What the loop does for each target, and nothing more:

```lua
for i = 1, #targets do
	local t = targets[i]
	if not (t.Active and t.Root) then hide(t) continue end   -- decided on the slow tick
	local rootPos = t.Root.Position                           -- 1 read
	if (rootPos - camPos).Magnitude > maxDistance then hide(t) continue end
	local top = W2V(Camera, t.Head.Position + headOffset)     -- 1 read, 1 projection
	local bottom = W2V(Camera, rootPos - feetOffset)          -- 1 projection
	if top.Z <= 0 or bottom.Z <= 0 then hide(t) continue end
	-- floor, cull off-screen, then write positions through the compare cache
end
```

Everything else (name, distance text, health value, weapon, colors, team, visibility) was computed on the slow tick and stored in the target record. The full version is in the template of roblox-esp-architecture.

## The Compare Cache

```lua
local function wrap(object, props)
	local shadow = {}
	for key, value in props do
		object[key] = value
		shadow[key] = value
	end
	return { Object = object, Shadow = shadow }
end

local function set(w, key, value)
	local shadow = w.Shadow
	if shadow[key] ~= value then
		shadow[key] = value
		w.Object[key] = value
	end
end
```

`Vector2`, `Color3`, `UDim2`, numbers, strings and booleans all compare by value, so `set(box, "Position", Vector2.new(x, y))` writes only when the floored position actually moved. A standing target costs table lookups, not engine writes. Never read the property back from the object to compare: the read is the cost you are avoiding.

## The Slow Tick

```lua
local slowClock = math.huge
local function step(dt)
	slowClock += dt
	if slowClock >= 1 / Settings.SlowRate then   -- 10 Hz by default
		slowClock = 0
		slowTick()   -- text, health, team, weapon, visibility, chams ranking, style
	end
	-- per-frame pass
end
```

- Text is formatted here and written through the compare cache: a distance that did not change by a whole stud costs nothing.
- The health bar fill height is computed per frame from the box height, but the health ratio and its color come from here.
- Re-resolving the character here (instead of waiting on `CharacterAdded`) handles respawns, custom characters and late-loading parts without any yield (roblox-esp-targets).

## Executor Notes

- `cloneref` services when available, with a fallback: `local cloneref = cloneref or function(o) return o end`.
- Parent GUI and highlights under `gethui()` when available, else `CoreGui`.
- `Drawing` is not on every executor and some implement it slowly on mobile: check `Drawing and Drawing.new` and offer the GUI renderer as the fallback (roblox-esp-renderers).
- Keep the ESP in **its own ScreenGui** (or Drawing), separate from the hub: a ScreenGui caches its appearance until a descendant changes, and an ESP changes every frame.
- `--!native` only compiles natively on server scripts and Android clients (docs): no gain on Windows or iOS. Do not design around it.
- `LPH_NO_VIRTUALIZE` (Luraph) around the loop keeps an obfuscated build fast; define it as the identity when not obfuscated.

## Review Checklist

Before calling ESP work done, check each line and say which ones you measured:

- [ ] One render callback for every target, bound at `Camera.Value + 1`, unbound on unload.
- [ ] No `Drawing.new` / `Instance.new` / `Clone` / `Parent =` in the loop.
- [ ] No `GetChildren` / `GetDescendants` / `FindFirstChild*` / `WaitForChild` / `IsA` in the loop.
- [ ] No yield, web call or new thread in the loop; friend and group checks cached per player.
- [ ] Every write goes through a compare cache; hidden targets are hidden once.
- [ ] Text, health, team, weapon, visibility and chams ranking on a slow tick.
- [ ] Culling (inactive, range, behind camera, off screen) before or right after projection.
- [ ] Sequences, fonts and colors built on change, not per frame; animation advanced once per frame.
- [ ] Positions floored.
- [ ] `PlayerRemoving` removes the target; one unload removes everything; re-execute calls it.
- [ ] Measured with roblox-esp-audit on a full server or with dummies: cost under ~1 ms a frame, flat over time.

## Reference

Every engine fact these skills rely on, checked against the Roblox Creator Docs, with what it means for an ESP: [references/engine-facts.md](references/engine-facts.md). When a skill and that file disagree, the file wins.


Every optimization measured on this pack, the method to measure, and the anti-patterns common in public ESPs: [references/optimization-log.md](references/optimization-log.md).
