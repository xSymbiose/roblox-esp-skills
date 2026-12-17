---
name: roblox-esp-radar
description: Radar, minimap and off-screen arrows for a Roblox / Luau ESP. Covers square or round radars that rotate or keep north up, dragging with mouse and touch, anchors, grid and rings, per-category colors and filters, height cues, custom markers, and arrows on a ring or the screen edge that scale and fade with distance, all on the ESP's own target list with pooled drawings. Use when the user wants a radar, a minimap, a compass or arrows to players behind them, or wants to move, restyle or filter them.
---

# Roblox ESP Radar and Off-screen Arrows

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Tell me radar, off-screen arrows or both, and how it should look, and I'll build them on the ESP's target list.

Otherwise, start on the request.

Both plug into the reference ESP with `ESP.Use` (roblox-esp-architecture, "Extensions"):

- [radar.lua](../roblox-esp-architecture/references/extensions/radar.lua)
- [arrows.lua](../roblox-esp-architecture/references/extensions/arrows.lua)

## Hard Rules

1. **Same targets, same loop.** Read the ESP's records (`Root`, `Distance`, `Category`, `Alive`, `Active`, `Color`, `DistanceAlpha`). No second player loop, no second render callback.
2. **Camera space, no projection.** `CFrame:PointToObjectSpace` per target is cheaper than `WorldToViewportPoint` and works behind the camera.
3. **A fixed pool.** Each dot, ring, label and arrow is created once (first frame, or with the record) and shown or hidden through the compare cache.
4. **Capped, nearest first.** Sort only when over the cap, and reuse the candidate table.
5. **Redraw each frame when it rotates.** A radar that turns with the camera at 30 Hz looks choppy while turning. The compare cache keeps per-frame redraws cheap, since a still scene writes almost nothing. `Rate` stays available for low-end devices.
6. **Pixel snapped.** Each point is `floor(v + 0.5)`, the radar's top-left sits on whole pixels, and half the size is floored once.

## The Radar

### Settings

All of these are live and themable.

```lua
Radar = {
	Enabled = false,
	Shape = "Square",            -- "Square" or "Circle"
	Anchor = "TopLeft",          -- "TopLeft", "TopRight", "BottomLeft", "BottomRight"
	Position = Vector2.new(20, 220), -- offset from the anchor corner
	Draggable = true, Locked = false,
	Size = 170, Range = 250, Rotate = true, Rate = 0, MaxDots = 24,
	Background = Color3.fromRGB(15, 15, 18), BackgroundOpacity = 0.5,
	Border = Color3.fromRGB(70, 70, 78), BorderOpacity = 1, BorderThickness = 1,
	Grid = { Cross = true, Rings = 2, Color = Color3.fromRGB(255, 255, 255), Opacity = 0.12 },
	North = { Enabled = true, Color = Color3.fromRGB(235, 90, 90), Size = 12 },
	Self = { Shape = "Arrow", Color = Color3.fromRGB(255, 255, 255), Size = 5 },
	Dots = { Shape = "Dot", Size = 3, Outline = true, ClampToEdge = true, EdgeOpacity = 0.5, ScaleWithDistance = false },
	Height = { Mode = "Hollow", Threshold = 10 },   -- "Hollow", "Fade", "None"
	Names = { Enabled = false, Size = 11, Color = Color3.fromRGB(230, 230, 230), Opacity = 0.85 },
	ColorMode = "Category",      -- "Category" or "Target" (the ESP's color: team, visibility)
	Categories = {
		Enemy = { Show = true, Color = Color3.fromRGB(235, 80, 80) },
		Team = { Show = true, Color = Color3.fromRGB(90, 170, 255) },
		Friend = { Show = true, Color = Color3.fromRGB(120, 230, 120) },
		NPC = { Show = true, Color = Color3.fromRGB(235, 200, 90) },
	},
	Markers = { Show = true, Size = 4, LabelSize = 11 },
}
```

Change anything with `ESP.Configure({ Radar = { ... } })`. A theme or a saved config is just such a patch (roblox-esp-themes, roblox-esp-config).

### Anatomy and layer order

| Z | Layer |
| --- | --- |
| 5 | Background (Square or Circle, filled) |
| 6 | Border, grid cross, range rings |
| 7 | Dot outlines (black, radius + 1) |
| 8 | Dots or facing arrows, marker squares |
| 9 | Self marker, north "N", names, marker labels |

### Geometry

```lua
-- once per redraw
local look = camCF.LookVector
if math.abs(look.X) + math.abs(look.Z) > 1e-3 then          -- straight up or down: keep the last yaw
	yawCF = CFrame.lookAt(camCF.Position, camCF.Position + Vector3.new(look.X, 0, look.Z))
end
local half = math.floor(Size / 2)
local scale = half / Range                                  -- pixels per stud

-- per target
local rel = yawCF:PointToObjectSpace(root.Position)         -- x right, -z forward, y height
local ox, oy = rel.X * scale, rel.Z * scale                 -- forward is up on screen
```

- **Edge clamping.** A circle clamps to its radius and a square to the larger axis (`max(|ox|, |oy|)`), both 3 px inside the border. Clamped dots dim to `EdgeOpacity`. With `ClampToEdge = false` they are hidden instead.
- **Height cue.** It comes from `rel.Y`. Past `Threshold` studs above or below, the dot goes hollow (or dims).
- **Facing arrow.** With `Dots.Shape = "Arrow"`, the target's `LookVector` goes through `yawCF:VectorToObjectSpace` and a small triangle points that way.
- **North marker.** World `-Z` goes through `yawCF:VectorToObjectSpace` and is placed on the edge. On a square it is divided by the larger axis, so it rides the border.
- **Self marker.** An arrow pointing up when the radar rotates, or along the camera's look when north is fixed.

### What goes on it

- Candidates are bound, alive, not leaving, and either active (enemies past the team check) or `Team` / `Friend`, with their category's `Show` on. Team and friends appear even when the ESP's team check hides their boxes.
- Categories come from `Adapter.GetCategory(target)` on the slow tick. Models are `NPC`. `Friend` comes from a cached `IsFriendsWithAsync`, run in a thread per player at record creation and never per frame. `Team` is used when both players are on the same team, otherwise `Enemy`. Override it for game teams, roles or factions.

### Custom markers

```lua
local Radar = loadstring(game:HttpGet(url))()
ESP.Use(Radar)
Radar.AddMarker("flag", { Target = workspace.Flag, Color = Color3.new(1, 0.85, 0.2), Label = "Flag" })
Radar.AddMarker("drop", { Target = Vector3.new(120, 4, -80), Label = "Drop" })
Radar.RemoveMarker("flag")
Radar.ClearMarkers()
```

`Target` is a `Vector3`, a `BasePart` or a `Model` (read through `GetPivot`). It is read at each redraw, so moving objectives follow. Markers are pooled (32), clamped like dots and labeled under the square.

### Dragging and anchors

- Press on the radar, move, release. It works with the mouse (`MouseButton1` + `MouseMovement`) and with touch, where the touch's own `InputObject` reports its moves.
- **Add the GUI inset to input positions.** `InputObject.Position` excludes the GUI inset (the 58 px top bar on desktop), while Drawing and `UserInputService:GetMouseLocation()` include it. Add `GuiService:GetGuiInset()` before hit-testing a Drawing radar, or the press lands 58 px off.
- `Position` is stored as an offset from `Anchor`, so a radar dragged near the bottom-right stays there at another resolution. The top-left is clamped inside the viewport.
- `Locked = true` (a UI toggle) ignores drags. Clicks on a Drawing radar also reach the game, because Drawing is not GUI and nothing sinks the input. If the game fires on click, ship it `Locked` and unlock it while the menu is open.
- `Radar.OnMoved = function(position) end` runs once per drag, for autosave (roblox-esp-config).
- The three input connections are made on first draw and disconnected in `Unload`.

## Off-screen Arrows

### Settings

```lua
Arrows = {
	Enabled = false, MaxDistance = 400, MaxCount = 10,
	Mode = "Ring",               -- "Ring" (circle around the center) or "Edge" (pinned to the screen edge)
	Ring = 0.35, EdgeMargin = 36,
	Shape = "Triangle",          -- "Triangle" or "Chevron"
	Size = 14, Width = 0.6, Filled = true, Outline = true, Thickness = 1,
	ScaleWithDistance = { Enabled = true, Near = 25, Far = 400, MinScale = 0.65 },
	OpacityWithDistance = { Enabled = true, Near = 25, Far = 400, MinOpacity = 0.35 },
	Pulse = { Enabled = false, Under = 40, Speed = 6, Depth = 0.4 },
	Label = { Distance = true, Name = false, Unit = "studs", Size = 12, Color = Color3.fromRGB(235, 235, 235), Gap = 6 },
	ColorMode = "Category",
	Categories = { Enemy = { Show = true, ... }, Team = { Show = false, ... }, Friend = { Show = false, ... }, NPC = { Show = true, ... } },
}
```

### Which targets

The core calls `OffScreen(t, on)` each frame with `on = active and not drawn and off screen` (behind the camera, or past an edge). Arrows never show for targets that are on screen, inactive or out of range. Candidates are collected there and drawn in `Frame`, sorted by distance only when over `MaxCount`.

### Geometry

```lua
local rel = camCF:PointToObjectSpace(root.Position)
local dx, dy = rel.X, rel.Z                 -- top-down: ahead is up, behind is down
-- normalize, then:
-- Ring: tip = center + dir * (min(halfW, halfH) * 2 * Ring)
-- Edge: tip = center + dir * min((halfW - margin) / |dx|, (halfH - margin) / |dy|)
local base = tip - dir * size
local side = Vector2.new(-dir.Y, dir.X) * size * Width
-- triangle: tip, base + side, base - side; chevron: two lines base ± side -> tip
```

- **Outline.** The triangle is grown about its centroid by `(size + 4) / size`, black, under it. Chevron lines use the outline that runs 1 px past both ends (`kit.SetLine`).
- **Scale and opacity with distance.** Nearer threats are bigger and louder. Both are multiplied by the target's own fade alpha.
- **Pulse.** Only under `Under` studs, one sine per frame.
- **Label.** Light text with a black outline, placed behind the base, with distance and/or name from the slow tick. A dark label is unreadable on dark ground.

## Cost

With 24 dots and 10 arrows a frame costs 34 `PointToObjectSpace` calls and a few dozen compared writes, with no projection. A still camera writes almost nothing. With everything on (radar, arrows, skeleton, 3D boxes, chams) and 44 targets, the ESP bracket averages 0.60 ms (roblox-esp-audit).

Names under dots crowd the radar at 12 players, which is why they are off by default.

## Checklist

- [ ] Reads the ESP's records, with no second loop or render callback.
- [ ] Camera-space math, pitch flattened, last yaw kept when looking straight up or down.
- [ ] Pooled drawings, nearest-N cap, candidate table reused.
- [ ] Each point snapped, layers ordered, dots outlined.
- [ ] Categories with their own colors and filters, and a markers API for objectives.
- [ ] Draggable with the inset added, anchored, clamped, lockable, position saved.
- [ ] Arrows only for off-screen active targets, with light outlined labels, scaled by distance.
- [ ] All drawings removed and input disconnected on unload.
