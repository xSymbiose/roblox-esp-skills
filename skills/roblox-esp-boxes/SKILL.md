---
name: roblox-esp-boxes
description: Every ESP box for Roblox / Luau, built pixel perfect and tested in game. 2D rig box (head to feet), bounds box (body extents, hugs the arms and turns), corner box, filled box, box glow (layered Drawing rings, 9-slice image, model glow), stroke weights (bolder inline, thicker black outline, gutters that follow), 3D box with near-plane clipping, engine 3D box (BoxHandleAdornment, SelectionBox), one-projection box for far LOD, GUI boxes (UIStroke, UIGradient, UICorner, 9-slice glow), the 1-3-1 inline and outline stroke, layer order, gutters between box, bar and text, size hysteresis, the character load-order trap that leaves a torso-sized box, and which box to pick. Use when the user wants a box ESP, a 2D, corner, full, filled, 3D or bounding box, a box that hugs the character, or when boxes look too small, too big, soft, jittery, broken on some players, or missing pixels. Also for French requests like « box ESP », « box 3D », « corner box », « la box est trop petite sur certains joueurs ».
---

# Roblox ESP Boxes

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Tell me which box you want (2D, corner, filled, 3D, bounds, engine) or paste the box code that looks wrong.

Otherwise, start on the request.

Everything here runs in the reference ESP ([esp-template.lua](../roblox-esp-architecture/references/esp-template.lua)) and its extensions ([box3d.lua](../roblox-esp-architecture/references/extensions/box3d.lua), [box-adornment.lua](../roblox-esp-architecture/references/extensions/box-adornment.lua), [glow.lua](../roblox-esp-architecture/references/extensions/glow.lua)). Each box was tested in a live server (section "Tested in Game"). Pixel rules come from roblox-esp-pixel; projection math from roblox-esp-math.

## Vocabulary

| Term | Meaning |
| --- | --- |
| Inline | The colored 1 px stroke of the box |
| Outline (keyline) | The black stroke under the inline, 1 px wider on each side, that keeps it readable on any background |
| 1-3-1 stroke | Inline thickness 1 over outline thickness 3 on the same rect: 1 px black, 1 px color, 1 px black |
| Rig box | 2D box from the top of the head to the feet, width a fixed ratio of the height. Steady, the default |
| Bounds box | 2D box around the projected body extents: hugs the arms, widens when the target turns sideways |
| Corner box | Only the 4 corners, arms a ratio of each side |
| Fill | A translucent rect under the strokes |
| 3D box | The 12 edges of the body's oriented box, projected |
| Engine box | A 3D box drawn by the engine (`BoxHandleAdornment`, `SelectionBox`): no projection, no snapping |
| Gutter | The empty pixels between two elements (box and health bar, box and text) |
| Hysteresis | Changing the box size only when the raw size moved enough, so it does not breathe by 1 px |

## Pick a Box

| Box | Per target, per frame | Pixel perfect | Best for |
| --- | --- | --- | --- |
| Rig (Full) | 2 projections, 2 Squares | Yes | Default; competitive ESPs; any distance |
| Rig (Corner) | 2 projections, 16 Lines | Yes | Less clutter on crowded screens |
| Bounds | 8 projections, 2 Squares | Yes (edges snapped) | Hugging the silhouette; odd rigs, NPCs, vehicles |
| Filled | +1 Square | Yes | Readability on busy maps, under a light fill |
| 3D (lines) | 8 depths, ≤ 8 projections, 24 Lines | Endpoints snapped; diagonals are anti-aliased by nature | Showing facing and volume, close range |
| Engine (adornment) | 0 projections; compare-cached color and opacity | No (3D lines, studs) | Many targets, cheap through-wall volume, items |
| One-projection | 1 projection | Yes | Far LOD only: wrong at steep pitch |

Default to the rig box. Offer the others as a `Box.Mode` / `Box.Style` setting or an extension, never as separate scripts.

## Anatomy of a 2D Box

Layer order (Drawing `ZIndex`, low draws first):

| Z | Layer |
| --- | --- |
| 0 | Fill |
| 1 | Outline, bar background, corner outlines, snapline |
| 2 | Inline, bar fill, corner inlines, skeleton |
| 3 | Text (name, distance, weapon) |

Geometry, in this order, once per frame (the template's `draw`):

1. Project, hide when any point has `Z <= 0`.
2. **Snap edges, then derive sizes**: `y = floor(top.Y + 0.5)`, `h = floor(rawH + 0.5)`.
3. **Hysteresis**: keep the last `h` while `|rawH - lastRawH| < 0.75`.
4. **Symmetric around a whole-pixel center**: `cx = floor(centerX + 0.5)`, `halfW = floor(h * ratio / 2 + 0.5)`, `x = cx - halfW`, `w = 2 * halfW`. The box never has a 1 px heavier side.
5. Minimums: `h >= 4`, `halfW >= 2`, so a far box stays a box and never collapses to a dot.
6. Same `x, y, w, h` for outline, inline and fill: one rect, three draws.

The 1-3-1 stroke on Drawing: `Square` outline `Thickness = 3`, black, `Filled = false`; inline `Thickness = 1`; same `Position` and `Size`. The stroke is centered on the rect edge, so the outline covers `x - 1 .. x + 1`. On GUI: a Frame with `UIStroke` Thickness 1 (`BorderStrokePosition` controls where the stroke sits: keep it the same on both strokes) and a second Frame 1 px larger on every side with a black stroke behind it.

A `Square` of size `w` covers columns `x .. x + w - 1` (measured): the right and bottom edges are `x + w - 1` and `y + h - 1`.

Gutters used by the template, with `edge` = px from the rect to the outline's outer pixel (1 for the default stroke, see "Stroke Weights"):

| Element | Position | Gap to the box outline |
| --- | --- | --- |
| Health bar background | `x - edge - 1 - (barW + 2)`, `y - edge`, size `barW + 2` by `h + 2 * edge` | 1 px |
| Health bar fill | inside the background, 1 px inset, fills from the bottom | n/a |
| Name | centered at `cx`, top at `y - edge - 1 - textSize` | 1 px |
| Distance, weapon | centered at `cx`, from `y + h + edge + 1`, one `textSize` per line | 1 px |
| Flags | left edge `x + w + edge + 2`, top `y - edge` | 1 px plus the text's own outline |

## Stroke Weights (bolder box, thicker outline)

`Box.Thickness` (inline px, odd: 1 or 3) and `Box.OutlineWidth` (black px on each side: 0, 1, 2). The outline's thickness is `inline + 2 * OutlineWidth`, and every gutter above moves with `edge = (inline - 1) / 2 + OutlineWidth`. Even thicknesses are bumped to odd: measured in game, a stroke of 2 or 4 px comes out half-blended (gray instead of black). Table of looks and the code: roblox-esp-pixel, "Stroke Weights".

```lua
ESP.Configure({ Box = { Thickness = 3, OutlineWidth = 1 } })   -- bold box, 1 px keyline
ESP.Configure({ Box = { Thickness = 1, OutlineWidth = 2 } })   -- thin box, heavy keyline
```

## Rig Box (default)

Top: the head's top (`head.Position.Y + head.Size.Y / 2`), so crouches and emotes move it. Feet: from the root, with the Humanoid docs' heights:

| Rig | Feet offset below the root center |
| --- | --- |
| R15 | `root.Size.Y / 2 + HipHeight` |
| R6 | `LeftLeg.Size.Y + root.Size.Y / 2 + HipHeight` |
| No humanoid | `root.Size.Y / 2` |

Refresh the feet offset and the head half-height on the slow tick: scaling changes both after spawn.

Width ratio: 0.6 of the height frames the body without the arms on R15 and R6. A rig box is a frame, not a silhouette: for the arms, use the bounds box.

### The load-order trap (found in game)

Characters arrive in pieces: the root often replicates before the head and the humanoid. An ESP that binds once when the root appears gets `head = nil`, `humanoid = nil`, and draws a 2-stud box around the torso for that whole life, on some players only. Seen in a live server: the box spanned chest to hips, at 21 studs.

Fix, in the template's `bind` and `refresh`:

```lua
-- bind: watch the character while it loads
t.ChildConn = character.ChildAdded:Connect(function(child)
	if child:IsA("BasePart") or child:IsA("Humanoid") then
		t.PartsDirty = true        -- rebind on the next slow tick
	end
end)

-- refresh (slow tick): rebind on a new part, or a part replaced by an avatar change
if character ~= t.Character or not root or root.Parent ~= character or t.PartsDirty
	or (t.Head and t.Head.Parent ~= character) then
	bind(t, character)
end
```

Verified: a model given its root first, then its head and humanoid, went from a 1-stud feet offset to 3 studs and a 10-bone skeleton within one slow tick. Disconnect `ChildConn` on rebind and on remove.

## Bounds Box

Hugs the real body: arms out, emotes, odd proportions, NPCs.

1. **On bind** (and when a part is added), compute the extents in the root's space over the character's **direct BasePart children with `Transparency < 1`**: this skips the invisible root, accessories (their handles are inside `Accessory`) and tools. Keep the 8 corners (`t.ExtCorners`).
2. **Per frame**, 8 projections of `root.CFrame * corner`, min and max on screen, hide if any `Z <= 0`.
3. Snap the four edges, derive `w` and `h` from them: both sides land on whole pixels.

```lua
local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
for i = 1, 8 do
	local p = WorldToViewportPoint(Camera, rootCF * corners[i])
	if p.Z <= 0 then return hide(t) end
	minX, maxX = math.min(minX, p.X), math.max(maxX, p.X)
	minY, maxY = math.min(minY, p.Y), math.max(maxY, p.Y)
end
local x, y = math.floor(minX + 0.5), math.floor(minY + 0.5)
local w = math.max(math.floor(maxX + 0.5) - x, 2)
local h = math.max(math.floor(maxY + 0.5) - y, 4)
local cx = x + math.floor(w / 2)
```

- The extents are a snapshot of the pose at bind: limbs swinging in the run animation stay inside because the arms and legs are already in the box.
- It widens when the target turns sideways (it is the volume's shadow on screen). Users who want a steady width want the rig box.
- `Model:GetBoundingBox()` is not a replacement: it includes accessories and tools, and its orientation follows `PrimaryPart`.

## Corner Box

- Arms: `ax = max(floor(w * 0.25 + 0.5), 2)`, `ay = max(floor(h * 0.25 + 0.5), 2)`. Same arm on both ends of a side.
- 8 inline lines, 8 outline lines. **Each outline line is 1 px longer at both ends** than its inline (the template's `setLine`), or the corner's tip shows color with no black around it.
- Corner points are `x, y` and `x + w - 1, y + h - 1`: the last pixel column and row of the same rect as the full box, so switching style does not move a pixel. Using `x + w` puts the right and bottom arms 1 px outside the full box.
- Arms take `Thickness = inline`, their outlines `Thickness = outline`, extended `OutlineWidth` px past both ends.

## Filled Box

- One filled `Square` under the strokes, same rect. Drawing `Transparency` is opacity (1 = opaque): write `(1 - fillTransparency) * alpha`.
- Keep fills dark and light (75 to 85 % transparent): a fill reads as a backdrop for the inline, not a color block.
- The fill is not under the fades' `applyAlpha` loop: it carries its own opacity, so fade it explicitly.

## 3D Box

Ready to use: [box3d.lua](../roblox-esp-architecture/references/extensions/box3d.lua).

- Uses the same `t.ExtCorners`, so it turns with the body. Corner order `(-,-,-) (+,-,-) (-,+,-) (+,+,-) (-,-,+) (+,-,+) (-,+,+) (+,+,+)`, edges:

```lua
local EDGES = { {1,2},{2,4},{4,3},{3,1}, {5,6},{6,8},{8,7},{7,5}, {1,5},{2,6},{3,7},{4,8} }
```

- **Near-plane clipping**: an edge with one end behind the camera is cut where it crosses a plane 0.1 stud in front of the camera, then projected. Never project a point with `Z <= 0`: it comes back mirrored and draws a streak across the screen.

```lua
local d = (worldPoint - camPos):Dot(camLook)         -- depth along the view
if da <= NEAR and db <= NEAR then hide edge
elseif da <= NEAR then a = a:Lerp(b, (NEAR - da) / (db - da))
elseif db <= NEAR then b = b:Lerp(a, (NEAR - db) / (da - db)) end
```

- Each corner is projected once and shared by its 3 edges; only clipped ends cost an extra projection.
- Endpoints snapped to whole pixels; diagonal lines are anti-aliased by the executor, so "pixel perfect" for a 3D box means steady endpoints and no 1 px wobble, not hard pixels.
- While it shows, it sets `t.FlatBoxHidden`: the core hides its 2D box **and frames the health bar and texts on the bounds rect**, so they sit on the 3D box's outer edge. Without this the bar floats inside the 3D box (seen in game before the fix).
- Outline: black lines thickness `Thickness + 2` under every edge, 1 px past both ends.

## Engine Box (Adornments)

Ready to use: [box-adornment.lua](../roblox-esp-architecture/references/extensions/box-adornment.lua).

- `BoxHandleAdornment`: `Adornee = root`, `Size = extents size`, `CFrame = CFrame.new(extents center)` (relative to the adornee), `AlwaysOnTop = true` (works while `Shading = Default`), `ZIndex` 0 to 10, `Transparency` 0 visible, 1 invisible.
- `SelectionBox`: frames its adornee's own bounds. On the character model that includes hats and tools, and it has no `AlwaysOnTop`: walls hide it. Tested: offset from the body by the hat; off by default.
- Parented to the ESP's hidden folder (`kit.Folder`, under `gethui()`): renders there (tested on Potassium).
- Zero geometry per frame. Color and opacity go through the compare cache in one loop per frame, so fades still apply.
- Destroy them in the extension's `Remove` hook, or they outlive their target.

## One-projection Box

For the far level of detail only: one projection of the root, size from FOV and depth (roblox-esp-math). Read `FieldOfView` and the tangent once per frame. It assumes the box faces the camera, so it is wrong at steep pitch; swap to the rig box under ~150 studs.

## GUI Boxes

When the renderer is GUI (no Drawing, or for effects Drawing lacks):

| Effect | Build |
| --- | --- |
| Inline / outline | Frame `BackgroundTransparency = 1` + `UIStroke` (Thickness 1, color); outline Frame 1 px larger each side, black `UIStroke` |
| Gradient stroke | `UIGradient` under the `UIStroke`; ≤ 6 color stops; rebuild only when the colors change; animate with `Rotation` only |
| Rounded | `UICorner` on both frames, radius ≤ 2 px for ESP: larger radii read as UI cards, not boxes |
| Glow | 9-slice `ImageLabel` behind, padded by the blur radius, whole-pixel position and size |

Holder: `ScreenGui` with `IgnoreGuiInset = true` (it then uses `DeviceSafeInsets`, which matches `WorldToViewportPoint`), `ZIndexBehavior = Sibling`, parented to `gethui()`.

## Glow

Three kinds; pick the one the user means:

| Glow | Build | Pixel behavior | Cost per target |
| --- | --- | --- | --- |
| Layered glow (Drawing) | [glow.lua](../roblox-esp-architecture/references/extensions/glow.lua), `Method = "Layers"`: 1 px rings outside the outline, ring `i` at `edge + i`, opacity `Strength * (1 - i / (Layers + 1)) ^ Falloff` | Every ring on whole pixels: exact and symmetric | `Layers` Squares (4 by default) |
| Image glow (GUI, as GUI ESPs do it) | `Method = "Image"`: a 9-slice `ImageLabel` of a blurred frame (`ScaleType = Slice`, `SliceCenter` on the crisp middle), placed at `(x - pad, y - pad)`, size `(w + 2 pad, h + 2 pad)`, `pad` = the image's slice margin; tint with `ImageColor3` or a two-color `UIGradient` | Soft by design; whole-pixel position and size, so it stays centered | 1 ImageLabel |
| Model glow | Chams: `Highlight` with a light fill and a bright outline (roblox-esp-chams) | Engine drawn | 1 Highlight (counts against 255) |

- The image glow lives in a ScreenGui with `IgnoreGuiInset = true`: measured, it lines up with Drawing to the pixel. Drawing always draws over GUI, so the glow sits under the box with no ZIndex work.
- A ColorSequence is rebuilt only when a color changes (UIGradient docs: setting `Color` rebuilds it; keep ≤ 6 stops). Animate a gradient through `Rotation` only.
- Glow is an accent: off by default, one color, never on every element (roblox-esp-unslop).
- Opacity steps are rounded to 0.01 so fades write only when they change.

## Image in the Box

Ready to use: [box-image.lua](../roblox-esp-architecture/references/extensions/box-image.lua). An image drawn inside each box with the executor's Drawing `Image`: its `Data` takes the raw bytes of a PNG or JPEG (measured on Potassium: PNG transparency kept).

| `Source` | Where the bytes come from |
| --- | --- |
| `"Avatar"` | Each player's own headshot: `thumbnails.roblox.com/v1/users/avatar-headshot?userIds=ID&size=150x150&format=Png` returns the image URL, `game:HttpGet` its bytes. Once per player, at most 2 downloads at a time, cached |
| a workspace path | `readfile(path)`: an image the user put in the executor's workspace folder |
| an `http(s)` URL | `game:HttpGet(url)` |
| base64 | `crypt.base64decode` |

- Loaded in the background and assigned on the slow tick; the same `Data` string is shared by every target.
- `Mode = "Fit"` keeps the image's proportions (PNG width and height read from the IHDR header, bytes 17 to 24) and centers it in the box; `"Fill"` stretches it.
- **Inside the stroke**: the image starts `(inline - 1) / 2 + 1 + Padding` px inside the rect, so the inline and outline stay pixel exact, and sits at `ZIndex` 0, under both.
- `MinHeight` (24 px): no image on boxes too small to show it. Opacity follows the box's fades. A disabled image is hidden once and costs nothing after.

## Fades

Boxes fade with the target: death and leave fades (0.35 s), distance fade near `MaxDistance` in 0.05 steps. Write opacity only when it changes (`applyAlpha`). The fill carries its own opacity, multiply it by the same alpha. Engine boxes take `1 - (1 - base) * alpha` as their transparency.

## Tested in Game

Live server, 12 players and 30 local dummies, Potassium, 1920×1009, R6 and R15:

| Check | Result |
| --- | --- |
| Rig box, inline and outline, zoomed 400 % | Clean 1-3-1 stroke, no soft edge, bar and text gutters 1 px |
| Corner box | Tips outlined on both ends |
| Distance from the character while the camera follows it, from the camera otherwise (spectate, free camera, a flung character: a root at Y = 860818 was measured) | Labels stay right |
| Box on a player whose root loaded first | Was torso-sized; fixed by the rebind above, verified on a staged model |
| Bounds box | Hugs the arms, snapped edges |
| 3D box | Encloses the body, follows rotation; bar and texts now frame it |
| BoxHandleAdornment | Matches the extents; renders from `gethui()` |
| SelectionBox on the model | Offset by the hat, hidden behind walls: off by default |
| Death and leave fades | Opacity 1 → 0 in 0.35 s, then hidden or removed |
| Cost, 44 targets, everything on | ESP bracket 0.60 ms average, 1.74 ms p99; +0.40 ms per frame |

## Pixel Audit

Measure, do not eyeball: roblox-esp-pixel, "Pixel Audit" (`capture.py` + `pixel-audit.py`). It fails a box on a single gray outline pixel, a missing or blended inline pixel, a stray pixel, sides of different lengths, uneven corner arms, or a health bar not flush with the outline.

## Checklist

- [ ] One rect per box: outline, inline, fill and corners share `x, y, w, h`; right and bottom edges at `x + w - 1`, `y + h - 1`.
- [ ] Odd stroke widths; gutters derived from the stroke edge; `pixel-audit.py` passes.
- [ ] Edges snapped, sizes derived, symmetric around a whole-pixel center, minimum size.
- [ ] Size hysteresis on the rig box.
- [ ] Rebind when parts arrive or are replaced; no root-only bind.
- [ ] Bounds and 3D boxes from cached extents, never `GetDescendants` or 8 corners per part per frame.
- [ ] 3D box edges clipped at the near plane; nothing projected with `Z <= 0`.
- [ ] Bars and text framed on the visible box, whichever box is visible.
- [ ] Engine boxes in the hidden folder, destroyed with their target.
- [ ] Every box fades, and is hidden off screen through the compare cache.
