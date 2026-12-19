---
name: roblox-esp-architecture
description: The structure of a Roblox / Luau executor ESP, with a reference implementation to start from. Covers the settings table read live, the target registry (array plus map), one record per target with its visuals created once, the Adapter for game-specific characters, health, weapons and teams, the fast pass and the slow tick, rebinding on respawn without yields, the unload a re-execute calls first, and the small public API a UI uses. Use when writing an ESP from scratch, rewriting an existing one, porting an ESP to another game, adding NPC or item ESP, or connecting an ESP to a UI library. The per-frame rules live in roblox-esp-performance and each visual element in roblox-esp-elements.
---

# Roblox ESP Architecture

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Tell me the game and what the ESP should show, and I'll build it on the reference structure.

Otherwise, start on the request.

## Start From the Template

[references/esp-template.lua](references/esp-template.lua) is a complete ESP that follows the rules of these skills. It has a box (full or corner, outline, fill), health bar, name, distance, weapon, tracer, chams capped and ranked nearest first, a visible check, a team check, NPC targets, live settings and an unload that removes everything. It passes `esp-lint.mjs` with no warnings.

A new ESP starts from it. Keep its structure and its loop, change the Adapter for the game, add or remove elements. Do not rewrite the core from memory, and do not regress it to per-player connections or per-frame lookups.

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
| Slow tick | `Adapter.GetCharacter(player)`. If it changed, or the root is missing or gone, rebind. |
| Bind | `Adapter.GetParts(character)` once for the root, head and humanoid. Cache offsets and set the highlight `Adornee`. |
| Respawn | The slow tick sees a new character and rebinds. Same visuals, same highlight. |
| Death | With `Fade.OnDeath`, the record fades out over `Fade.Duration`, then `Active = false`. Without it, `Active = false` at once (unless `ShowDead`). |
| Respawn or revive mid-fade | The fade is cancelled and opacity goes back to 1. |
| Near max distance | With `Fade.OnDistance`, opacity falls toward `MinOpacity` instead of popping. |
| `PlayerRemoving` | `leave(t)`. With `Fade.OnLeave` and the target on screen, it fades at its last position, then is removed. Otherwise it is removed at once. Every drawing is `:Remove()`d, the highlight destroyed and the record taken out of both tables. |
| NPC model removed | The slow tick sees `Parent == nil` and calls `leave(t)`, same as a player. |
| `CurrentCamera` changed | The camera upvalue is replaced. |
| Unload | Unbind the render step, disconnect everything, remove every record, destroy the folder, clear the global. |

The slow tick rebinds instead of `CharacterAdded` because it covers respawns, games that replace characters without firing `CharacterAdded`, custom characters in another folder and parts that load late, with no yield and no per-character connection to clean. The cost is at most one slow tick (100 ms) of delay after a respawn. If a game needs instant rebinding, also connect `CharacterAdded` to the same `bind` and track the connection.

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

Porting to a game means overriding these from outside, after the ESP loads:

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

Adapters run on bind or on the slow tick, never per frame. They never yield, and they return `nil` instead of erroring when something is missing. They never call the web either. Friend and group checks are cached in a table keyed by `UserId`, filled once in a background thread. More examples are in [references/adapters.md](references/adapters.md).

## Settings

- One nested table of plain values, documented inline. A UI library writes into it directly (`ESP.Settings.Box.Enabled = value`).
- The loop and the slow tick read it live. Every write goes through the compare cache, so reading settings every tick and writing through `set` costs nothing when nothing changed. There is no "apply" function, no version counter and no event per setting.
- Values that need building (`ColorSequence`, `Font`) are built on the slow tick when their inputs differ from the last built inputs, and stored.
- Use ratios, not pixels, for anything that scales with the box, such as the corner arm length. Bar width can stay in pixels.
- Defaults should look designed (roblox-esp-unslop). One accent, readable text size, outlines on.

## Configure

`ESP.Configure(patch)` deep-merges a partial settings table into `Settings`. Themes (roblox-esp-themes), saved configs and per-game profiles (roblox-esp-config) all go through it. Unknown keys and values of the wrong type are ignored, so an old saved config never breaks a newer ESP.

```lua
ESP.Configure({ Box = { Style = "Corner" }, Fade = { Duration = 0.5 } })
```

## Extensions

Elements beyond the core plug in with `ESP.Use(extension)`, without touching the template. The ones that ship are in [references/extensions](references/extensions):

| File | Adds | Settings key |
| --- | --- | --- |
| [skeleton.lua](references/extensions/skeleton.lua) | R6 / R15 skeleton on joint points (part ends), each point projected once, optional outline | `Skeleton` |
| [flags.lua](references/extensions/flags.lua) | State words right of the box (moving, in air, seated, or the game's own) | `Flags` |
| [arrows.lua](references/extensions/arrows.lua) | Off-screen arrows on a ring or the screen edge, triangle or chevron, with outline, distance scale and fade, pulse, labels and categories | `Arrows` |
| [radar.lua](references/extensions/radar.lua) | Square or round radar, draggable and anchored, with grid, north, categories, names and custom markers | `Radar` |
| [box3d.lua](references/extensions/box3d.lua) | 3D box on the body extents, near-plane clipped, outlined | `Box3D` |
| [box-adornment.lua](references/extensions/box-adornment.lua) | Engine 3D box (`BoxHandleAdornment`, optional `SelectionBox`) | `BoxAdornment` |
| [glow.lua](references/extensions/glow.lua) | Box glow, as layered Drawing rings or a 9-slice GUI image | `Glow` |
| [box-gradient.lua](references/extensions/box-gradient.lua) | The 2D box in GUI with one gradient across fill, inline and corners (Fade, Mirror, FadeOut, Solid), still, spinning or swaying | `BoxGradient` |
| [items.lua](references/extensions/items.lua) | Items from a folder as targets (coins, dropped weapons, traps): label, color, filter and group per watch, added a few per frame | `Items` |
| [split-chams.lua](references/extensions/split-chams.lua) | Visible parts in one color, hidden parts in another (Highlight per part) | `SplitChams` |
| [viewport-chams.lua](references/extensions/viewport-chams.lua) | Designed chams in pure Luau with animated patterns, two-tone and flow, exact on any head | `ViewportChams` |
| [box-image.lua](references/extensions/box-image.lua) | An image inside each box, either each player's avatar headshot or a file, URL or base64 image | `BoxImage` |
| [chams-themes.lua](references/extensions/chams-themes.lua) | 53 presets for viewport chams, `Presets.With` for variants | (a patch table) |

The core itself has `Box.Mode` (`"Rig"` head to feet, `"Bounds"` body extents), `Box.Style` (`"Full"`, `"Corner"`), and the stroke weights `Box.Thickness` and `Box.OutlineWidth` (roblox-esp-boxes). It also has `Tracer.OffScreen` (an off-screen target's tracer runs to the screen edge, toward it), `Chams.Animation` (`"Breathe"` or `"Pulse"` on the Highlight transparencies, in steps of 1/40 so most frames write nothing) and `ESP.Flash(key, color, seconds)`, which shows one target in a color for a moment (a kill, a callout, the player who just picked up the gun).

```lua
local ESP = loadstring(game:HttpGet(templateUrl))()
ESP.Use(loadstring(game:HttpGet(skeletonUrl))())
ESP.Settings.Skeleton.Enabled = true
```

An extension is a table with a `Name`, an optional `SettingsKey` and default `Settings` (merged into `ESP.Settings` once), and optional hooks. `ESP.Use` files each function under its hook name in a prebuilt list, so the core never looks a hook up per target per frame.

When an extension's setting is off, its `Draw`, `OffScreen` and `Frame` hide what they drew once, set a per-target flag (`t.SkeletonOff`, `t.Box3DOff`, `t.GlowOff`, or one module flag in `Frame`), and from then on return before any work. **A loaded but disabled extension costs nothing per frame.** Without this rule, disabled extensions cost 0.27 ms per frame with 14 targets.

| Hook | When | Rule |
| --- | --- | --- |
| `Attach(t, kit)` | Once per target (and for targets that exist when `Use` is called) | Create drawings with `kit.NewDrawing(t, class, props, zIndex, offScreen)`. They join the target's list, so hide, fade and remove handle them |
| `Bind(t, kit)` | The target got a character | Cache parts here, never per frame |
| `Refresh(t, kit)` | Slow tick, active targets | Text, style, anything that is not geometry |
| `Draw(t, frame, kit)` | Per frame, target on screen | Geometry only, through `kit.Set`. `frame` has `X, Y, W, H, CX, Below, Color, Alpha, CamPos, Viewport` (one reused table, so read it and never keep it) |
| `OffScreen(t, on, kit)` | Per frame, every target | `on` is true when the target is active and in range but not on screen. Drawings made with `offScreen = true` are left alone by `hide` and driven here |
| `Frame(kit)` | Once per frame, after every target | Global elements (radar). Throttle yourself if 60 Hz is not needed |
| `Remove(t, kit)` | The target is going away (left, removed, unload) | Destroy instances you made for it (adornments, GUI). Drawings made with `NewDrawing` are removed by the core |
| `Unload(kit)` | Unload | Remove what you made with `kit.NewGlobalDrawing`, disconnect your own connections |

`frame` also has `Edge`, the distance in pixels from the box rect to its outline's outer pixel, to place elements past the outline at any stroke weight.

`kit` gives `Settings`, `Targets`, `Set`, `Wrap`, `NewDrawing`, `NewGlobalDrawing`, `Project(position)`, `Camera()`, `Black`, `SetLine(line, outline, x1, y1, x2, y2, color, outlined, extend)`, `StrokeWidths()` (inline, outline, edge, side), `Folder` (the hidden folder for instances) and `LocalPlayer`.

Extensions can read these record fields: `Root`, `Head`, `Humanoid`, `Character`, `Player`, `Model`, `Label`, `Active`, `Alive`, `Shown`, `OffScreen`, `Distance`, `Category` (`Enemy`, `Team`, `Friend`, `NPC`), `IsFriend`, `Color`, `Health`, `IsVisible`, `DistanceAlpha`, `FadeAlpha`, `AppliedAlpha`, `Dying`, `Leaving`, and `ExtCorners` (8 body-extent corners in the root's space). Set `t.FlatBoxHidden = true` from `Refresh` to hide the core's 2D box, as a 3D box does. Bars and texts then frame the bounds rect. Set `t.BoxDrawnBy` to the extension's name to hide the flat box and its fill while keeping the same rect, as the gradient box does.

Per-target overrides the core reads: `ColorOverride` (box and text color), `ChamsFill`, `ChamsOutline`, `NoChams`, `BoundsBox` (this target's box uses its extents, for an item), `NoHealthBar` and `Hidden` (inactive on the next slow tick). `kit.AddModel(instance, label)` and `kit.RemoveTarget(key)` let an extension add and remove targets. The rules of roblox-esp-performance apply inside every hook, and `esp-lint.mjs` checks extension files like any other.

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

The UI never touches drawings, never calls internal functions, and never needs a "refresh" call. It writes settings and the next tick picks them up.

## Errors

- The render callback wraps the step in one `pcall` and warns once per distinct error. One broken target must not kill the ESP, and an error must not print 60 times a second.
- Do not wrap each event in a closure, a table and a coroutine to isolate errors. That allocates per frame, and one `pcall` around the step is enough.
- Adapters that may fail on a game's odd character return `nil`. The record stays inactive until the next tick.

## Re-execute and Unload

```lua
local Env = (getgenv and getgenv()) or _G
if type(Env.ESP) == "table" and type(Env.ESP.Unload) == "function" then
	pcall(Env.ESP.Unload)
end
-- build ...
Env.ESP = { Settings = Settings, Adapter = Adapter, Configure = configure, AddModel = addModel, Remove = remove, Unload = unload }
```

`unload` owns everything it built. That means the render step name, every connection in one list, every record (each removes its own drawings and highlight) and the folder. It clears the global only if the global still belongs to this run.

## Non-player Targets

`ESP.AddModel(model, label)` adds anything with parts, such as NPCs, vehicles, items and objectives. The record binds to the model directly and removes itself when the model leaves the DataModel. Find the models once and watch their folder. Never scan `workspace:GetDescendants()` on a timer.

```lua
local folder = workspace:WaitForChild("NPCs")
for _, model in folder:GetChildren() do ESP.AddModel(model) end
folder.ChildAdded:Connect(function(model) ESP.AddModel(model) end)  -- track this connection in your hub's cleanup
```

For items in a folder, [items.lua](references/extensions/items.lua) does this with a filter, a label and a color per watch, groups a UI can hide, a cap, and a few additions per frame. A `BasePart` is a valid target on its own: its box fits its size.

```lua
local Items = loadstring(game:HttpGet(itemsUrl))()
ESP.Use(Items)
local coins = Items.Watch(workspace.Coins, { Label = "Coin", Color = Color3.fromRGB(255, 215, 80), Group = "Loot" })
Items.SetGroupVisible("Loot", false)
```

Different target kinds (players, NPCs, items) can use different settings tables. Give the record a `Kind` and read `Settings[kind]` in the loop (roblox-esp-targets).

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

Each element module exports `create(record)`, `draw(record, frame)` (per frame, geometry only), `refresh(record)` (slow tick), `hide(record)` and `remove(record)`. The loop calls them in a fixed order. Bundle to one file for release.

## Checklist

- [ ] Started from the template structure, or matches it: registry, one loop, slow tick, adapter, unload.
- [ ] Game-specific code only in the Adapter.
- [ ] Records created without yielding, bound and rebound on the slow tick.
- [ ] Visuals created once per record and reused across respawns.
- [ ] Settings read live, with no apply or refresh call needed from the UI.
- [ ] One `pcall` around the step, errors warned once.
- [ ] Re-execute calls the previous unload, and unload removes everything this run made.
