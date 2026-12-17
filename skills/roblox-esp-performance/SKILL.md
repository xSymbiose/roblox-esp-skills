---
name: roblox-esp-performance
description: Keep Roblox / Luau executor ESPs (boxes, health bars, names, distance, weapon, tracers, chams, skeletons) cheap per frame. One render loop, objects created once, compared writes, a slow tick for text and checks, culling before projection. Use when you write, change or review ESP code, or when an ESP drops FPS, stutters with many players, lags behind the camera or gets slower over time. For the structure of a full ESP use roblox-esp-architecture, for projection and box math use roblox-esp-math, to measure use roblox-esp-audit.
---

# Roblox ESP Performance

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Show me the ESP or tell me what it should draw, and I'll keep it under a millisecond a frame.

Otherwise, start on the request.

## Why This Matters

An ESP runs every frame, for every player, for as long as the script is loaded. A cost that looks tiny once is paid `players × elements × 60` times a second. A 30-player server with 12 elements per player makes 21,600 element updates a second, so one `GetDescendants` or one `ColorSequence.new` too many per update is the difference between an ESP nobody notices and "this script drops my FPS".

Players run ESPs on phones and old laptops, in games that already use most of the frame. The ESP gets what is left.

## Operating Posture

You write an ESP the way a game engineer writes a render loop. It has a fixed budget, one pass over the targets, and nothing in that pass that could have been done earlier.

There are two failure modes, and the first is worse.

1. **Doing per frame what changes per second, or per spawn.** Walking the character tree, finding children, rebuilding gradients, formatting text, checking friends, starting threads and re-parenting labels, every frame and for every player. Each looks harmless alone. Together they are the FPS drop.
2. **Optimizing by guess.** Lowering the refresh rate until the boxes stutter, adding `task.wait()`, caching things that were never slow. Measure first (roblox-esp-audit), name the cause, then fix that cause.

## Hard Rules

1. **One render loop for all targets.** One callback iterates an array of targets. Never use one `RenderStepped` connection per player. N connections cost N dispatches, and they leak when the player leaves.
2. **Bind the loop right after the camera** with `RunService:BindToRenderStep(name, Enum.RenderPriority.Camera.Value + 1, step)`. Positions computed before the camera moves trail it by one frame, and the boxes swim when the player turns. The default camera scripts run at `RenderPriority.Camera` (200), and lower numbers run first. The docs supersede `RenderStepped` with `PreRender`, but neither gives you a place after the camera. `BindToRenderStep` does. Unbind it on unload.
3. **Create each object once per target.** Drawings, frames and highlights are made when the target is added, reused across respawns and removed when the target leaves. Never call `Drawing.new`, `Instance.new` or `Clone` in the loop.
4. **Write a property only when its value changes.** Keep a shadow table per object and compare before each write (`if shadow[key] ~= value`). Writes cross into the engine and through the executor's hooks. Reads of your own table do not.
5. **Never walk the tree per frame.** No `GetChildren`, `GetDescendants`, `FindFirstChild`, `WaitForChild` or `IsA` in the loop. Resolve the root, head and humanoid when the character is bound and keep the references.
6. **Never yield, call the web or start a thread per frame.** No `WaitForChild`, `task.wait`, `IsFriendsWith`, `GetRankInGroup`, `*Async`, `task.spawn` or `coroutine.wrap` inside the loop. Friend and group checks run once per player and are cached.
7. **Split fast and slow work.** Per frame, compute positions and sizes only. Text, health value, team, weapon, visibility raycasts, chams ranking and style from settings go on a slow tick at 8 to 15 Hz. Nobody reads a distance counter 60 times a second.
8. **Cull before you project.** Inactive, dead, teammate and out-of-range targets are hidden and skipped before any `WorldToViewportPoint`. A point behind the camera (`Z <= 0`) is hidden, never drawn mirrored.
9. **Build style once.** `ColorSequence`, `NumberSequence`, `Font`, `UDim2` constants and colors from settings are built when the setting changes, or compared on the slow tick. They are never rebuilt every frame.
10. **Hide, do not re-parent and do not destroy.** A target that goes off screen is hidden with `Visible = false` once, tracked with a `Shown` flag. Parent is set at creation and never again. The one exception is clones inside a ViewportFrame, where `Parent = nil` is what stops their render (optimization log, case 2).
11. **One unload removes everything,** and a re-execute calls it first (roblox-esp-architecture).
12. **Name the cause before changing code**, and say which findings were measured and which come from reading the code.
13. **A disabled feature costs nothing.** Once its drawings are hidden, its per-frame code returns at once through a per-target "off" flag, and per-frame hooks run from prebuilt lists. Without this rule, extensions that were loaded but disabled cost 0.27 ms per frame.
14. **Cull what renders whole, and move many parts at once.** A ViewportFrame or a set of highlights renders everything it holds, so remove what is off screen. Many moving parts move with one `WorldModel:BulkMoveTo`, never a `CFrame` write each. For 173 parts that took the cost from 9.3 ms to 2.9 ms.
15. **Measure, then cut.** Bracket the ESP's render step and read the frame time, toggling one feature at a time ([references/optimization-log.md](references/optimization-log.md), "How to Measure"). The cost is rarely where it looks. In the chams, textures, triangles and patterns cost nothing measurable, and moved parts did.

## The Symptom Table

| Symptom | Cause | Fix |
| --- | --- | --- |
| FPS drops as players join | Per-player connections, per-frame tree walks, objects rebuilt per frame | One loop, cached parts, objects created once (rules 1, 3, 5) |
| Boxes trail or swim when turning the camera | Loop runs before the camera update (`Heartbeat`, `RenderStepped` at the wrong time) | `BindToRenderStep` at `Camera.Value + 1` |
| Hitch every few seconds, worse in big servers | A web call per frame (`IsFriendsWith`), or many raycasts in one frame | Cache per player, budget raycasts per tick in round robin |
| Freeze when a player joins | `WaitForChild` / `CharacterAdded:Wait()` on the main path, or building 30 objects with layouts | Resolve on the slow tick without yielding, no layout instances per target |
| FPS fine alone, bad with all elements on | Gradients, strokes and sequences rewritten every frame | Compare cache, sequences built on change |
| Gets slower the longer it runs | Players who left never removed, connections per respawn never disconnected, re-executes stacking | `PlayerRemoving`, per-character connections cleaned on rebind, unload on re-execute |
| Box flicker or 1 px shimmer | Sub-pixel positions on 1 px strokes | `math.floor` each position and size |
| Box explodes across the screen near a player | Corners behind the camera projected anyway | Hide when `Z <= 0`, clamp the dynamic box (roblox-esp-math) |
| Chams vanish past a number of players | Engine limit of 255 `Highlight`s per client (disabled ones count), or a cap | Cap and rank by distance (roblox-esp-elements) |
| Animated effect speeds up with more players | One global animation value advanced inside the per-player update | Advance animation once per frame, outside the target loop |

## The Frame Budget

60 fps gives **16.7 ms** a frame and 120 Hz screens give 8.3 ms, and the game uses most of it. An ESP should aim for these three things.

- Under 1 ms of its own work per frame with a full server (30 to 50 targets) and all elements on.
- No single frame over the game's normal worst frame because of the ESP, so no hitches on join, spawn or leave.
- A flat cost over time. After an hour and after ten re-executes it costs the same as on the first run.

Measure it with the bracket harness in roblox-esp-audit before and after a change. These targets are the bar to hold, not results to quote. Report your own numbers.

## What Costs What

Cheap, use freely in the loop:

- Arithmetic on numbers and `Vector3` (a native value type in Luau), such as distance, offsets and `math.floor`.
- Reads and writes of your own Lua tables (the shadow cache, the target record).
- `Camera:WorldToViewportPoint` a few times per target. Cache the method once with `local W2V = Camera.WorldToViewportPoint` and call `W2V(Camera, p)`.
- A property write that the compare cache skips.

Moderate, a few per target per frame at most:

- Real property writes on `Drawing` objects or GUI instances (`Position`, `Size`, `Visible`, `Color`).
- Reads of instance properties (`Part.Position`, `Humanoid.Health`). Each one crosses into the engine. Two or three per target per frame is fine, twenty is not.
- `Vector2.new` / `UDim2.new`, which allocate, but little.

Expensive, never in the loop:

- `GetChildren` / `GetDescendants`, which allocate a table of all children on each call.
- `FindFirstChild*` (about 8 times slower than a stored reference, per the docs), `WaitForChild`, `IsA` chains.
- `Instance.new`, `Drawing.new`, `Clone`, `Destroy`, setting `Parent`.
- `ColorSequence.new`, `NumberSequence.new`, `Font.new`, `string.format`, RichText markup.
- `UIListLayout`, `AutomaticSize` and `TextScaled` in per-target GUI. They relayout whenever a size changes, which for an ESP is every frame.
- Raycasts. Five to ten per tick in round robin is fine, one per target per frame is not.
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

Everything else (name, distance text, health value, weapon, colors, team, visibility) is computed on the slow tick and stored in the target record. The full version is in the template of roblox-esp-architecture.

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

`Vector2`, `Color3`, `UDim2`, numbers, strings and booleans all compare by value, so `set(box, "Position", Vector2.new(x, y))` writes only when the floored position moved. A standing target costs table lookups, not engine writes. Never read the property back from the object to compare, because that read is the cost you are avoiding.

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

- Text is formatted here and written through the compare cache, so a distance that did not change by a whole stud costs nothing.
- The health bar fill height is computed per frame from the box height, but the health ratio and its color come from here.
- Re-resolving the character here, instead of waiting on `CharacterAdded`, handles respawns, custom characters and late-loading parts without any yield (roblox-esp-targets).

## Executor Notes

- `cloneref` services when available, with a fallback: `local cloneref = cloneref or function(o) return o end`.
- Parent GUI and highlights under `gethui()` when available, else `CoreGui`.
- `Drawing` is not on all executors, and some implement it slowly on mobile. Check `Drawing and Drawing.new` and offer the GUI renderer as the fallback (roblox-esp-renderers).
- Keep the ESP in **its own ScreenGui** (or Drawing), separate from the hub. A ScreenGui caches its appearance until a descendant changes, and an ESP changes every frame.
- `--!native` only compiles natively on server scripts and Android clients (per the docs), so it gives no gain on Windows or iOS. Do not design around it.
- `LPH_NO_VIRTUALIZE` (Luraph) around the loop keeps an obfuscated build fast. Define it as the identity when the build is not obfuscated.

## Review Checklist

Before calling ESP work done, check each line and say which ones you measured:

- [ ] One render callback for all targets, bound at `Camera.Value + 1`, unbound on unload.
- [ ] No `Drawing.new` / `Instance.new` / `Clone` / `Parent =` in the loop.
- [ ] No `GetChildren` / `GetDescendants` / `FindFirstChild*` / `WaitForChild` / `IsA` in the loop.
- [ ] No yield, web call or new thread in the loop. Friend and group checks cached per player.
- [ ] All writes go through a compare cache, and hidden targets are hidden once.
- [ ] Text, health, team, weapon, visibility and chams ranking on a slow tick.
- [ ] Culling (inactive, range, behind camera, off screen) before or right after projection.
- [ ] Sequences, fonts and colors built on change, not per frame. Animation advanced once per frame.
- [ ] Positions floored.
- [ ] `PlayerRemoving` removes the target, one unload removes everything, and a re-execute calls it.
- [ ] Measured with roblox-esp-audit on a full server or with dummies, under about 1 ms a frame and flat over time.

## Reference

The engine facts these skills rely on, checked against the Roblox Creator Docs, with what each means for an ESP, are in [references/engine-facts.md](references/engine-facts.md). When a skill and that file disagree, the file wins.

The cost cases behind these rules, the method to measure, and the anti-patterns common in public ESPs are in [references/optimization-log.md](references/optimization-log.md).
