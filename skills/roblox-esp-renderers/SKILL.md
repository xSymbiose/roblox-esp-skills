---
name: roblox-esp-renderers
description: Pick and set up the renderer of a Roblox / Luau executor ESP. Compares Drawing, GUI frames, Highlight, BillboardGui, adornments and ViewportFrame on cost, looks, executor support and mobile, with the setup and traps of each, custom fonts through getcustomasset with a fallback, and one renderer interface so an ESP can switch between Drawing and GUI. Use when starting an ESP, when Drawing is missing or slow, when the ESP must run on mobile executors, when adding gradients, glows or custom fonts, or when an ESP is invisible, drawn under the top bar or broken on some executors.
---

# Roblox ESP Renderers

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Tell me the executor and the look you want, and I'll pick the renderer and set it up.

Otherwise, start on the request.

## The Choice

| Renderer | Best for | Cost per write | Looks | Support | Traps |
| --- | --- | --- | --- | --- | --- |
| **Drawing** | Boxes, lines, text, tracers, skeletons | Low on most PC executors | Flat colors, outlines, no gradients | Most executors; some mobile ones are slow or partial | Must be `:Remove()`d; `Transparency` is opacity; fonts limited; `ZIndex` not everywhere |
| **GUI** (ScreenGui) | Gradients, glows, custom fonts, rounded shapes | Moderate (instance writes) | Everything the GUI engine can do | Everywhere | Layouts and `AutomaticSize` relayout per frame; inset; text measuring |
| **Highlight** | Chams | Zero per frame (engine-driven) | Fill + outline through walls | Everywhere | 255 per client, disabled ones included; no outline width; parent outside the character |
| **BillboardGui** | Labels above items or NPCs, far objects | Zero per frame (engine positions it) | Any GUI content | Everywhere | No box sizing; fixed pixel size unless `Size` uses scale; one per target |
| **Box/SphereHandleAdornment** | 3D markers, item chams past the Highlight limit | Zero per frame | 3D, `AlwaysOnTop` or `Shading = XRay` | Everywhere | `AdornCullingMode = Never`; `AlwaysOnTop` ignored unless `Shading = Default`; `Transparency` is transparency (not opacity); cleanup |
| **ViewportFrame** (full screen, camera copied) | Designed chams: patterns, two-tone, animated (roblox-esp-chams) | Per moved part on screen, engine side; with off-screen culling and one `WorldModel:BulkMoveTo` per frame, about 0.1 ms per target on screen | Real 3D clones, any material and texture, over the world | All executors | One viewport for all targets; clones in a WorldModel, moved with BulkMoveTo; off-screen targets out of the viewport; clones opaque (semi-transparent ones lose Textures by view angle); no depth against the world |

The default is **Drawing for the 2D overlay and Highlight for chams.** Use GUI when the user wants gradients, glows or a custom font, or when the executor's Drawing is missing or slow. Use BillboardGui for static labels on many objects (items, loot), where the engine does the positioning for free.

## Drawing

```lua
if not (Drawing and Drawing.new) then
	-- fall back to the GUI renderer, or warn and stop
end

local box = Drawing.new("Square")
box.Visible = false
box.Filled = false
box.Thickness = 1
box.Color = Color3.fromRGB(235, 235, 235)
pcall(function() box.ZIndex = 2 end)   -- not every executor has ZIndex
```

- The classes are `Line` (From, To, Thickness), `Square` (Position, Size, Filled, Thickness), `Text` (Text, Position, Size, Center, Outline, OutlineColor, Font), `Circle` (Position, Radius, NumSides, Filled), `Triangle` (PointA/B/C), `Quad` (PointA/B/C/D), and `Image` (Data, Position, Size) on some executors.
- `Text.Center = true` centers horizontally around `Position.X`. `Position.Y` is the top of the text.
- `Drawing.Fonts` holds `UI` (0), `System` (1), `Plex` (2) and `Monospace` (3). `Plex` reads best small.
- `Transparency` is opacity (1 = opaque) on most executors. Convert once.
- Coordinates are in viewport space, so use `WorldToViewportPoint`.
- Each object needs `:Remove()` on unload. `cleardrawcache()` exists on some executors as a last resort, but it removes the drawings of all scripts, not only yours.
- Drawing objects are not instances. They have no `Parent`, no `Destroy` and no events.

- **Images.** `Drawing.new("Image")` takes the raw bytes of a PNG or JPEG in `Data` (from `readfile`, `game:HttpGet` or `crypt.base64decode`), with `Position`, `Size`, `Transparency` (opacity), `Rounding` and `ZIndex`. PNG transparency is kept on Potassium. Load the bytes once and share the string (roblox-esp-boxes, "Image in the Box").

## GUI

```lua
local holder = Instance.new("ScreenGui")
holder.Name = "esp"
holder.IgnoreGuiInset = true                 -- matches WorldToViewportPoint (viewport = device safe area)
holder.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets   -- what IgnoreGuiInset sets; set it explicitly
holder.ResetOnSpawn = false
holder.ZIndexBehavior = Enum.ZIndexBehavior.Global
holder.DisplayOrder = 10000
holder.Parent = (gethui and gethui()) or game:GetService("CoreGui")
```

Per target:

- A box is one `Frame` (`BackgroundTransparency = 1` unless filled) with a `UIStroke` (`ApplyStrokeMode = Border`, `LineJoinMode = Miter`). For the black outline, put a second frame 1 px larger on each side with a thicker black stroke under it.
- Text is a `TextLabel` with `TextStrokeTransparency = 0` (cheaper than a `UIStroke` on text), a fixed `TextSize`, a fixed `Size` wide enough for the longest line, and `TextXAlignment` set once.
- **Position each element yourself.** No `UIListLayout`, `UIPadding` chains or `AutomaticSize` in per-target content. The box size changes each frame, and each change relayouts the subtree.
- Parent everything once at creation, to the target's own `Frame` holder if that saves writes (move the holder and the children follow), otherwise directly to the ScreenGui.
- Hide with `Visible = false` on the target's holder. One write hides the whole target.
- Gradients use a `UIGradient` whose `Color` / `Transparency` is built when the setting changes. Per frame only `Rotation` or `Offset` is written, and only if animated.

A target holder saves writes. Put all elements of a target in one `Frame` positioned at the box's top-left and sized to the box, with children positioned in **scale** (`UDim2.fromScale(0, 0)`, `UDim2.new(0, -5, 0, 0)` for the bar). Per frame you write the holder's `Position` and `Size`, two writes, and the children follow. Only the bar fill (scale from health) and texts change otherwise.

## Fonts (GUI)

Custom fonts go through `getcustomasset`, cached in the executor's workspace, with a fallback:

```lua
local function loadFont(name, url)
	local folder = "esp/fonts"
	if not isfolder("esp") then makefolder("esp") end
	if not isfolder(folder) then makefolder(folder) end
	local ttf, face = folder .. "/" .. name .. ".ttf", folder .. "/" .. name .. ".json"
	local ok = pcall(function()
		if not isfile(ttf) then writefile(ttf, game:HttpGet(url)) end
		writefile(face, game:GetService("HttpService"):JSONEncode({
			name = name,
			faces = { { name = "Regular", weight = 400, style = "normal", assetId = getcustomasset(ttf) } },
		}))
	end)
	if ok then
		local okFace, asset = pcall(getcustomasset, face)
		if okFace then return Font.new(asset, Enum.FontWeight.Regular) end
	end
	return Font.new("rbxasset://fonts/families/SourceSansPro.json")   -- mobile executors often fail above
end
```

- Download and build fonts **once at load**, before the first frame, never per target.
- Any `file*` function may be missing. Wrap them in `pcall` and fall back.
- Pixel fonts (`Silkscreen`, `Minecraftia`) read well at 8 to 10 px with `ResampleMode = Pixelated`-like crispness. Normal fonts read better at 12 to 14 px.

## Drawing on GUI (fallback)

[references/drawing-gui.lua](references/drawing-gui.lua) is a Drawing API built on ScreenGui frames. Run it **before** an ESP written for Drawing. On an executor without Drawing it installs `Drawing.new` (`Square`, `Line`, `Text`, `Circle`, `Triangle`), and the ESP runs unchanged.

- It installs only when `Drawing` is missing. Set `getgenv().ESP_FORCE_GUI_DRAWING = true` to force it, to compare looks or on an executor whose Drawing is slow.
- It keeps the Drawing conventions: viewport space, `Transparency` is opacity, `:Remove()`.
- Writes are collected and applied once per object per frame by one render step bound at `Camera.Value + 2`, right after the ESP. There is no thread per object, and unchanged text is never rewritten.
- `Triangle` is drawn as its three edges, since GUI has no filled triangle. `Image` is not supported.
- `getgenv().DrawingGuiUnload()` removes everything it made.

## Mobile Executors

Phones are the hardest target. They have less CPU, a 60 Hz budget the game already fills, and executors whose Drawing is often a slow Lua wrapper over GUI.

- **Measure on the phone** (roblox-esp-audit). If Drawing is slow there, force the GUI fallback and compare.
- **Lower the defaults on touch devices** (`UserInputService.TouchEnabled` and no keyboard): `SlowRate = 6`, `MaxDistance` 600 to 800, skeleton, tracers and radar off, chams `MaxCount` 10 to 15.
- **Use text of 13 to 15 px.** Phone screens are small but dense, and 11 px is unreadable.
- **Custom fonts often fail** (`getcustomasset`), so keep the fallback font.
- **There are no keybinds.** Each action is a UI toggle, and a panic button in the hub replaces the panic key.
- **Respect safe areas.** Keep the radar and any fixed element clear of the notch, the thumbstick (bottom left) and the jump button (bottom right).
- **Orientation changes resize the viewport.** Read `ViewportSize` each frame (the template does), never cache it at load.

## Renderer Interface

When an ESP must run on executors with and without Drawing, hide the renderer behind one small interface and keep the core identical:

```lua
-- renderer.box(), renderer.line(), renderer.text(), renderer.bar() each return an object with:
--   :Set(key, value)   compare-cached write
--   :Show(on)          visibility
--   :Remove()          cleanup
local Renderer = (Drawing and Drawing.new) and require("renderer_drawing") or require("renderer_gui")
```

The core passes the same values (viewport pixels, colors, opacity) to both. Each implementation converts once. The GUI one turns `(x, y, w, h)` into `UDim2.fromOffset`, the Drawing one turns transparency into opacity.

## BillboardGui for Items

For dozens of static items (loot, chests, objectives), a `BillboardGui` per item is cheaper than any per-frame ESP, because the engine positions it.

```lua
local tag = Instance.new("BillboardGui")
tag.Size = UDim2.fromOffset(120, 18)
tag.StudsOffsetWorldSpace = Vector3.new(0, 2, 0)
tag.AlwaysOnTop = true
tag.MaxDistance = 300
tag.LightInfluence = 0
tag.Adornee = itemPart
-- one TextLabel inside, text set once (or on the slow tick)
tag.Parent = folder   -- your folder, not the item
```

Set `MaxDistance` so far items cost nothing (0 or `inf`, the default, means no limit), and update their text only when it changes.

- With `AlwaysOnTop = true` it is drawn over 3D objects, colors match ScreenGui, and `LightInfluence` is treated as 0.
- A `Size` offset is in pixels (constant on screen). Scale is in studs (shrinks with distance).
- `StudsOffset` is relative to the camera's orientation and `StudsOffsetWorldSpace` to the world axes. Use the second for "above the head".
- `DistanceLowerLimit` / `DistanceUpperLimit` are deprecated. Do not use them for scaling.

## Checklist

- [ ] Renderer chosen for the job: Drawing for the overlay, Highlight for chams, Billboard for many static items, GUI for gradients and fonts or as the fallback.
- [ ] Drawing presence checked, with a fallback or a clear warning.
- [ ] GUI uses `IgnoreGuiInset = true`, `ScreenInsets = DeviceSafeInsets`, `ResetOnSpawn = false`, no layouts or `AutomaticSize` per target, one holder per target.
- [ ] Fonts loaded once with a fallback.
- [ ] Each object removed on unload by the renderer that made it.
