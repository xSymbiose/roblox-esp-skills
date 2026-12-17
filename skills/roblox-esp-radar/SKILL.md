---
name: roblox-esp-radar
description: Radar, minimap and off-screen arrows (OOF arrows) for a Roblox / Luau ESP, fully themable. Square or round radar, rotating or fixed north, draggable with mouse and touch, anchored to any corner, grid cross and range rings, north marker, self marker, dots or facing arrows per target, colors and filters per category (enemy, team, friend, NPC), height cues, edge clamping, names, custom markers for objectives and items, nearest-N cap, smooth per-frame redraw. Arrows on a ring or pinned to the screen edge, triangle or chevron, outlined, scaled and faded by distance, pulse when close, distance and name labels. Pooled objects, camera-space math, no second loop. Use when the user wants a radar, minimap, compass, off-screen indicators, or arrows to players behind them, or wants to move, restyle or filter them. Also for French requests like « radar ESP », « flèches hors écran », « bouger le radar ».
---

# Roblox ESP Radar and Off-screen Arrows

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Tell me radar, off-screen arrows or both, and how it should look, and I'll build them on the ESP's target list.

Otherwise, start on the request.

Ready to use, both plugged into the reference ESP with `ESP.Use` (roblox-esp-architecture, "Extensions"), both tested in a live server:

- [radar.lua](../roblox-esp-architecture/references/extensions/radar.lua)
- [arrows.lua](../roblox-esp-architecture/references/extensions/arrows.lua)

## Hard Rules

1. **Same targets, same loop.** Read the ESP's records (`Root`, `Distance`, `Category`, `Alive`, `Active`, `Color`, `DistanceAlpha`). No second player loop, no second render callback.
2. **Camera space, no projection.** `CFrame:PointToObjectSpace` per target is cheaper than `WorldToViewportPoint` and works behind the camera.
3. **A fixed pool.** Every dot, ring, label and arrow is created once (first frame, or with the record) and shown or hidden through the compare cache.
4. **Capped, nearest first.** Sort only when over the cap; reuse the candidate table.
5. **Redraw every frame when it rotates.** A radar that turns with the camera at 30 Hz looks choppy while turning (reported in testing). The compare cache makes per-frame redraws cheap: a still scene writes almost nothing. `Rate` stays available for low-end devices.
6. **Pixel snapped.** Every point `floor(v + 0.5)`; the radar's top-left on whole pixels; half the size floored once.

## The Radar

### Settings (all live, all themable)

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

Change anything with `ESP.Configure({ Radar = { ... } })`; a theme or a saved config is just such a patch (roblox-esp-themes, roblox-esp-config).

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

- **Clamp to the edge**: a circle clamps to its radius, a square to the larger axis (`max(|ox|, |oy|)`), both 3 px inside the border. Clamped dots dim to `EdgeOpacity`; `ClampToEdge = false` hides them instead.
- **Height cue** from `rel.Y`: past `Threshold` studs above or below, the dot goes hollow (or dims).
- **Facing arrow** (`Dots.Shape = "Arrow"`): the target's `LookVector` through `yawCF:VectorToObjectSpace`, a small triangle pointing that way.
- **North marker**: world `-Z` through `yawCF:VectorToObjectSpace`, placed on the edge (divided by the larger axis on a square, so it rides the border).
- **Self marker**: an arrow pointing up when the radar rotates, or along the camera's look when fixed north.

### What goes on it

- Candidates: bound, alive, not leaving, and either active (enemies past the team check) or `Team` / `Friend` (shown even when the ESP's team check hides their boxes), with their category's `Show` on.
- Categories come from `Adapter.GetCategory(target)` on the slow tick: `NPC` for models, `Friend` from a cached `IsFriendsWithAsync` (a thread per player at record creation, never per frame), `Team` when both players are on the same team, else `Enemy`. Override it for game teams, roles or factions.

### Custom markers

```lua
local Radar = loadstring(game:HttpGet(url))()
ESP.Use(Radar)
Radar.AddMarker("flag", { Target = workspace.Flag, Color = Color3.new(1, 0.85, 0.2), Label = "Flag" })
Radar.AddMarker("drop", { Target = Vector3.new(120, 4, -80), Label = "Drop" })
Radar.RemoveMarker("flag")
Radar.ClearMarkers()
```

`Target` is a `Vector3`, a `BasePart` or a `Model` (read through `GetPivot`), read at every redraw, so moving objectives follow. Markers are pooled (32), clamped like dots, labeled under the square.

### Dragging and anchors

- Press on the radar, move, release: mouse (`MouseButton1` + `MouseMovement`) and touch (the touch's own `InputObject` reports its moves).
- **The top bar trap (measured in game)**: `InputObject.Position` excludes the GUI inset (the 58 px top bar on desktop), while Drawing and `UserInputService:GetMouseLocation()` include it. Add `GuiService:GetGuiInset()` to input positions before hit-testing a Drawing radar, or the press lands 58 px off.
- `Position` is stored as an offset from `Anchor`, so a radar dragged near the bottom-right stays there at another resolution. The top-left is clamped inside the viewport.
- `Locked = true` (a UI toggle) ignores drags. Clicks on a Drawing radar also reach the game (Drawing is not GUI, nothing sinks the input): ship it `Locked` and unlock while the menu is open, if the game fires on click.
- `Radar.OnMoved = function(position) end` runs once per drag, to autosave (roblox-esp-config).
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

The core calls `OffScreen(t, on)` every frame with `on = active and not drawn and off screen` (behind the camera, or past an edge). Arrows never show for targets that are on screen, inactive or out of range. Candidates are collected there and drawn in `Frame`: sorted by distance only when over `MaxCount`.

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

- **Outline**: the triangle grown about its centroid by `(size + 4) / size`, black, under it; chevron lines use the 1 px-past-both-ends outline (`kit.SetLine`).
- **Scale and opacity with distance**: nearer threats are bigger and louder; multiplied by the target's own fade alpha.
- **Pulse**: only under `Under` studs, one sine per frame.
- **Label**: light text with a black outline (a dark label is unreadable on dark ground, seen in testing), behind the base, distance and/or name from the slow tick.

## Cost

Per frame with 24 dots and 10 arrows: 34 `PointToObjectSpace`, a few dozen compared writes, no projection. A still camera writes almost nothing. Measured with everything on (radar, arrows, skeleton, 3D boxes, chams), 44 targets: ESP bracket 0.60 ms average (roblox-esp-audit).

## Tested in Game

| Check | Result |
| --- | --- |
| Square and circle radar, cross, rings, north | Drawn, snapped, north rides the edge |
| Categories and names | Enemy, NPC dots colored apart; names under dots (crowded at 12 players: off by default) |
| Rotation at 30 Hz | Choppy while turning; default now every frame |
| `InputObject.Position` vs `GetMouseLocation` | 58 px apart (top bar): the drag adds the inset |
| Arrows, ring mode, labels | Pointing to targets behind; labels were black (unreadable), now light with outline |
| Unload | Every radar and arrow drawing removed, input disconnected |

## Checklist

- [ ] Reads the ESP's records; no second loop or render callback.
- [ ] Camera-space math, pitch flattened, last yaw kept when looking straight up or down.
- [ ] Pooled drawings; nearest-N cap; candidate table reused.
- [ ] Every point snapped; layers ordered; dots outlined.
- [ ] Categories with their own colors and filters; markers API for objectives.
- [ ] Draggable with the inset added, anchored, clamped, lockable, position saved.
- [ ] Arrows only for off-screen active targets, light outlined labels, distance-scaled.
- [ ] Everything removed and disconnected on unload.
