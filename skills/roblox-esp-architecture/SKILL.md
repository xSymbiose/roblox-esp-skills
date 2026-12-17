---
name: roblox-esp-architecture
description: The structure of a clean, complete Roblox / Luau executor ESP, with a full reference implementation to start from. Settings table read live, target registry (array plus map), one record per target with its visuals created once, an Adapter for game-specific characters, health, weapons and teams, a fast pass and a slow tick, bind and rebind on respawn without yields, one unload that a re-execute calls first, and a small public API for a UI. Use when the user asks to write an ESP from scratch, rewrite or clean up an existing one, port an ESP to another game, add NPC or item ESP, or connect an ESP to a UI library. For the per-frame rules use roblox-esp-performance; for each visual element use roblox-esp-elements. Also for French requests like « fais-moi un ESP », « crée un ESP propre », « ESP pour NPC », « réécris mon ESP ».
---

# Roblox ESP Architecture

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Tell me the game and what the ESP should show, and I'll build it on the reference structure.

Otherwise, start on the request.

## Start From the Template

[references/esp-template.lua](references/esp-template.lua) is a complete ESP that follows every rule of these skills: box (full or corner, outline, fill), health bar, name, distance, weapon, tracer, chams capped and ranked nearest first, visible check, team check, NPC targets, live settings, full unload. It lints clean with `esp-lint.mjs`.

When writing a new ESP, start from it: keep its structure and its loop, change the Adapter for the game, add or remove elements. Do not rewrite the core from memory, and do not regress it to per-player connections or per-frame lookups.

## The Shape

```
Settings      plain table, read live by the loop and the slow tick
Adapter       the only game-specific code: character, parts, health, weapon, enemy
targets       array of target records, iterated every frame
byKey         Player or Model -> record, for add / remove
record        { Key, Player | Model, Character, Root, Head, Humanoid, Visuals, Highlight,
                Active, Shown, Distance, Health, HealthColor, Color, HasWeapon, IsVisible }
step(dt)      the render callback: slow tick when due, then the per-frame pass
slowTick()    refresh every record, visibility rays, chams ranking
unload()      unbind, disconnect, remove every drawing and instance, clear the global
```

## Lifecycle

| Event | What happens |
| --- | --- |
| Script start | Call the previous run's `getgenv().ESP.Unload()` if any, then build. |
| Player in server / `PlayerAdded` | Create the record and its visuals at once, hidden. No yield, no waiting for a character. |
| Slow tick | `Adapter.GetCharacter(player)`; if it changed, or the root is missing or gone, rebind. |
| Bind | `Adapter.GetParts(character)` once: root, head, humanoid; cache offsets; set highlight `Adornee`. |
| Respawn | The slow tick sees a new character and rebinds. Same visuals, same highlight. |
| Death | With `Fade.OnDeath`: the record fades out over `Fade.Duration`, then `Active = false`. Without it: `Active = false` at once (unless `ShowDead`). |
| Respawn or revive mid-fade | The fade is cancelled, opacity back to 1. |
| Near max distance | `Fade.OnDistance`: opacity falls toward `MinOpacity` instead of popping. |
| `PlayerRemoving` | `leave(t)`: with `Fade.OnLeave` and the target on screen, fades at its last position, then removed; otherwise removed at once: every drawing `:Remove()`d, highlight destroyed, record out of both tables. |
| NPC model removed | The slow tick sees `Parent == nil` and calls `leave(t)`, same as a player. |
| `CurrentCamera` changed | The camera upvalue is replaced. |
| Unload | Unbind the render step, disconnect everything, remove every record, destroy the folder, clear the global. |

Why the slow tick rebinds instead of `CharacterAdded`: it covers respawns, games that replace characters without firing `CharacterAdded`, custom characters in another folder, and parts that load late, with no yield and no per-character connection to clean. The cost is at most one slow tick (100 ms) of delay after a respawn. If a game needs instant rebinding, also connect `CharacterAdded` to the same `bind` and track the connection.

## The Adapter

Everything that differs between games goes here, and nowhere else:

```lua
local Adapter = {}

function Adapter.GetCharacter(player)      -- per slow tick
	return player.Character
end

function Adapter.GetParts(character)       -- on bind only
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") or (humanoid and humanoid.RootPart) or character.PrimaryPart
	return root, character:FindFirstChild("Head"), humanoid
end

function Adapter.GetHealth(target)         -- per slow tick
	local h = target.Humanoid
	if not h then return 1, 1 end
	return h.Health, h.MaxHealth
end

function Adapter.GetWeapon(target)         -- per slow tick
	local tool = target.Character and target.Character:FindFirstChildOfClass("Tool")
	return tool and tool.Name or nil
end

function Adapter.IsEnemy(target)           -- per slow tick
	-- team check, or the game's own team attribute
end
```

Porting to a game is overriding these from outside, after the ESP loads:

```lua
local ESP = getgenv().ESP
ESP.Adapter.GetCharacter = function(player)
	local folder = workspace:FindFirstChild("Characters")   -- a game with its own character folder
	return folder and folder:FindFirstChild(player.Name)
end
ESP.Adapter.GetHealth = function(target)
	local character = target.Character
	local hp = character and character:GetAttribute("Health")
	return hp or 100, 100
end
```

Rules for adapters: they run on bind or on the slow tick, never per frame; they never yield; they return `nil` instead of erroring when something is missing; they never call the web (cache friend and group checks in a table keyed by `UserId`, filled once in a background thread).

## Settings

- One nested table, plain values, documented inline. A UI library writes into it directly (`ESP.Settings.Box.Enabled = value`).
- The loop and the slow tick read it live. Because every write goes through the compare cache, reading settings every tick and writing through `set` costs nothing when nothing changed: no "apply" function, no version counter, no event per setting.
- Values that need building (`ColorSequence`, `Font`) are built on the slow tick when their inputs differ from the last built inputs, and stored.
- Ratios, not pixels, for anything that scales with the box (corner arm length, bar width can stay in pixels).
- Defaults that look designed (roblox-esp-unslop): one accent, readable text size, outlines on.

## Configure

`ESP.Configure(patch)` deep-merges a partial settings table into `Settings`. Themes (roblox-esp-themes), saved configs and per-game profiles (roblox-esp-config) all go through it. Unknown keys and values of the wrong type are ignored, so an old saved config never breaks a newer ESP.

```lua
ESP.Configure({ Box = { Style = "Corner" }, Fade = { Duration = 0.5 } })
```

## Extensions

Elements beyond the core plug in with `ESP.Use(extension)`, without touching the template. Twelve are ready in [references/extensions](references/extensions), all tested in a live server:

| File | Adds | Settings key |
| --- | --- | --- |
| [skeleton.lua](references/extensions/skeleton.lua) | R6 / R15 skeleton on joint points (part ends), each point projected once, optional outline | `Skeleton` |
| [flags.lua](references/extensions/flags.lua) | State words right of the box (moving, in air, seated, or the game's own) | `Flags` |
| [arrows.lua](references/extensions/arrows.lua) | Off-screen arrows: ring or screen edge, triangle or chevron, outline, distance scale and fade, pulse, labels, categories | `Arrows` |
| [radar.lua](references/extensions/radar.lua) | Square or round radar, draggable, anchored, grid, north, categories, names, custom markers | `Radar` |
| [box3d.lua](references/extensions/box3d.lua) | 3D box on the body extents, near-plane clipped, outlined | `Box3D` |
| [box-adornment.lua](references/extensions/box-adornment.lua) | Engine 3D box (`BoxHandleAdornment`, optional `SelectionBox`) | `BoxAdornment` |
| [glow.lua](references/extensions/glow.lua) | Box glow: layered Drawing rings or a 9-slice GUI image | `Glow` |
| [split-chams.lua](references/extensions/split-chams.lua) | Visible parts one color, hidden parts another (Highlight per part) | `SplitChams` |
| [viewport-chams.lua](references/extensions/viewport-chams.lua) | Designed chams in pure Luau: animated patterns, two-tone, flow, every head exact | `ViewportChams` |
| [box-image.lua](references/extensions/box-image.lua) | An image inside each box: every player's avatar headshot, or a file, URL or base64 image | `BoxImage` |
| [chams-themes.lua](references/extensions/chams-themes.lua) | 50 presets for viewport chams, `Presets.With` for variants | (a patch table) |

The core itself has `Box.Mode` (`"Rig"` head to feet, `"Bounds"` body extents), `Box.Style` (`"Full"`, `"Corner"`), and the stroke weights `Box.Thickness` and `Box.OutlineWidth` (roblox-esp-boxes).

```lua
local ESP = loadstring(game:HttpGet(templateUrl))()
ESP.Use(loadstring(game:HttpGet(skeletonUrl))())
ESP.Settings.Skeleton.Enabled = true
```

An extension is a table with a `Name`, an optional `SettingsKey` and default `Settings` (merged into `ESP.Settings` once), and optional hooks. `ESP.Use` files each function under its hook name in a prebuilt list, so the core never looks a hook up per target per frame.

**The disabled rule**: when the extension's setting is off, its `Draw`, `OffScreen` and `Frame` hide what they drew once, set a per-target flag (`t.SkeletonOff`, `t.Box3DOff`, `t.GlowOff`, or one module flag in `Frame`), and from then on return before any work. A loaded-but-disabled extension costs nothing per frame (measured: 0.27 ms before the rule, 14 targets).

| Hook | When | Rule |
| --- | --- | --- |
| `Attach(t, kit)` | Once per target (and for targets that exist when `Use` is called) | Create drawings with `kit.NewDrawing(t, class, props, zIndex, offScreen)`: they join the target's list, so hide, fade and remove handle them |
| `Bind(t, kit)` | The target got a character | Cache parts here, never per frame |
| `Refresh(t, kit)` | Slow tick, active targets | Text, style, anything that is not geometry |
| `Draw(t, frame, kit)` | Per frame, target on screen | Geometry only, through `kit.Set`. `frame` has `X, Y, W, H, CX, Below, Color, Alpha, CamPos, Viewport` (one reused table: read it, never keep it) |
| `OffScreen(t, on, kit)` | Per frame, every target | `on` is true when the target is active and in range but not on screen. Drawings made with `offScreen = true` are left alone by `hide` and driven here |
| `Frame(kit)` | Once per frame, after every target | Global elements (radar). Throttle yourself if 60 Hz is not needed |
| `Remove(t, kit)` | The target is going away (left, removed, unload) | Destroy instances you made for it (adornments, GUI): drawings made with `NewDrawing` are removed by the core |
| `Unload(kit)` | Unload | Remove what you made with `kit.NewGlobalDrawing`, disconnect your own connections |

`frame` also has `Edge`: the px from the box rect to its outline's outer pixel, to place elements past the outline at any stroke weight.

`kit` gives `Settings`, `Targets`, `Set`, `Wrap`, `NewDrawing`, `NewGlobalDrawing`, `Project(position)`, `Camera()`, `Black`, `SetLine(line, outline, x1, y1, x2, y2, color, outlined, extend)`, `StrokeWidths()` (inline, outline, edge, side), `Folder` (the hidden folder for instances), `LocalPlayer`.

Record fields extensions can read: `Root`, `Head`, `Humanoid`, `Character`, `Player`, `Model`, `Label`, `Active`, `Alive`, `Shown`, `OffScreen`, `Distance`, `Category` (`Enemy`, `Team`, `Friend`, `NPC`), `IsFriend`, `Color`, `Health`, `IsVisible`, `DistanceAlpha`, `FadeAlpha`, `AppliedAlpha`, `Dying`, `Leaving`, `ExtCorners` (8 body-extent corners in the root's space). Set `t.FlatBoxHidden = true` from `Refresh` to hide the core's 2D box (a 3D box does): bars and texts then frame the bounds rect. The rules of roblox-esp-performance apply inside every hook; `esp-lint.mjs` checks extension files like any other.

## Connecting a UI

```lua
local ESP = loadstring(game:HttpGet(url))()  -- the template returns its public table
local s = ESP.Settings

Section:CreateToggle({ Name = "Boxes", Default = s.Box.Enabled, Callback = function(v) s.Box.Enabled = v end })
Section:CreateDropdown({ Name = "Box style", Options = { "Full", "Corner" }, Default = s.Box.Style, Callback = function(v) s.Box.Style = v end })
Section:CreateSlider({ Name = "Max distance", Min = 100, Max = 5000, Default = s.MaxDistance, Callback = function(v) s.MaxDistance = v end })
-- on the hub's unload
ESP.Unload()
```

The UI never touches drawings, never calls internal functions, and never needs a "refresh" call: it writes settings, the next tick picks them up.

## Errors

- The render callback wraps the step in one `pcall` and warns once per distinct error. One broken target must not kill the ESP, and an error must not print 60 times a second.
- Do not wrap each event in a closure, a table and a coroutine to isolate errors: that allocates per frame. One `pcall` around the step is enough.
- Adapters that may fail on a game's odd character return `nil`; the record stays inactive until the next tick.

## Re-execute and Unload

```lua
local Env = (getgenv and getgenv()) or _G
if type(Env.ESP) == "table" and type(Env.ESP.Unload) == "function" then
	pcall(Env.ESP.Unload)
end
-- build ...
Env.ESP = { Settings = Settings, Adapter = Adapter, Configure = configure, AddModel = addModel, Remove = remove, Unload = unload }
```

`unload` owns everything: the render step name, every connection in one list, every record (each removes its own drawings and highlight), the folder. It clears the global only if the global is still this run's.

## Non-player Targets

`ESP.AddModel(model, label)` adds anything with parts: NPCs, vehicles, items, objectives. The record binds to the model directly and removes itself when the model leaves the DataModel. Find the models once and watch their folder, never scan `workspace:GetDescendants()` on a timer:

```lua
local folder = workspace:WaitForChild("NPCs")
for _, model in folder:GetChildren() do ESP.AddModel(model) end
folder.ChildAdded:Connect(function(model) ESP.AddModel(model) end)  -- track this connection in your hub's cleanup
```

Different target kinds (players, NPCs, items) can use different settings tables: give the record a `Kind` and read `Settings[kind]` in the loop (roblox-esp-targets).

## File Layout for a Larger ESP

When the ESP grows past one file:

```
esp/
  init.lua         builds, returns the public table, owns unload
  settings.lua     defaults
  adapter.lua      game-specific functions (one file per game: adapter_<game>.lua)
  targets.lua      registry, add / remove / bind / refresh
  render.lua       the per-frame pass and the compare cache
  elements/        box.lua, bars.lua, text.lua, chams.lua, tracer.lua, skeleton.lua, arrows.lua
```

Each element module exports `create(record)`, `draw(record, frame)` (per frame, geometry only), `refresh(record)` (slow tick), `hide(record)`, `remove(record)`. The loop calls them in a fixed order. Bundle to one file for release.

## Checklist

- [ ] Started from the template structure, or matches it: registry, one loop, slow tick, adapter, unload.
- [ ] Game-specific code only in the Adapter.
- [ ] Records created without yielding; bound and rebound on the slow tick.
- [ ] Visuals created once per record and reused across respawns.
- [ ] Settings read live; no apply / refresh call needed from the UI.
- [ ] One `pcall` around the step, errors warned once.
- [ ] Re-execute calls the previous unload; unload removes everything this run made.
