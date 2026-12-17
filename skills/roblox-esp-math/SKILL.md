---
name: roblox-esp-math
description: The projection and geometry behind a Roblox / Luau ESP, kept correct and cheap. Covers WorldToViewportPoint vs WorldToScreenPoint and the GUI inset, points behind the camera, head-to-feet boxes, FOV-correct scale, dynamic boxes from cached extents, 3D boxes, corner boxes, pixel snapping, R6 and R15 skeletons, tracers, off-screen arrows, head dots, look direction and distance units. Use when an ESP box has the wrong size or position, jumps or explodes near the screen edge or behind the camera, drifts with the GUI inset, scales wrong with zoom or FOV, or when adding a skeleton, 3D box, tracer or off-screen arrow. Per-frame cost rules live in roblox-esp-performance.
---

# Roblox ESP Math

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Tell me what is drawn wrong or what shape you need, and I'll get the geometry exact and cheap.

Otherwise, start on the request.

## Screen Spaces

- `Camera:WorldToViewportPoint(p)` returns `(x, y, depth)` in **viewport space**, where (0, 0) is the top-left of the 3D view, ignoring the top bar inset.
- `Camera:WorldToScreenPoint(p)` returns screen space, which includes the GUI inset.
- **Drawing objects use viewport space.** Use `WorldToViewportPoint` with Drawing.
- For GUI, use `WorldToViewportPoint` with a ScreenGui that has `IgnoreGuiInset = true`. Mixing the two conventions is the classic "box is 36 px too low" bug.
- `UserInputService:GetMouseLocation()` is in viewport space too (tracers from the mouse).
- `Camera.ViewportSize` is the size of that space. Read it once per frame.

Cache the method once with `local W2V = Camera.WorldToViewportPoint`, then call `W2V(Camera, p)`. The function is the same for any camera, so it stays valid when `CurrentCamera` changes, but the camera argument must be the current one.

## Behind the Camera

`depth = Z` is the distance along the camera's look direction. When `Z <= 0` the point is behind the camera and its `x, y` are mirrored. A player behind you is drawn in front of you, upside down, or as a huge box across the screen.

- One-point elements (name, head dot) hide when `Z <= 0`.
- Two-point elements (box top and bottom, tracer, skeleton bone) hide when **either** end has `Z <= 0`, or clip the segment to the near plane (below).
- The second return value (`onScreen`) is false both behind the camera and outside the viewport, so it cannot tell "behind" from "just off the edge". Use `Z` for "behind" and your own bounds check for "off screen".

Clip a 3D segment to the near plane when an element must stay drawn while partly behind, such as a tracer to a player behind you or a 3D box you stand inside:

```lua
local NEAR = 0.1
local function clipToNear(a, b, camCF)   -- a, b: world points; returns clipped world points or nil
	local la, lb = camCF:PointToObjectSpace(a), camCF:PointToObjectSpace(b)
	local za, zb = -la.Z, -lb.Z          -- camera looks down -Z
	if za < NEAR and zb < NEAR then return nil end
	if za < NEAR then a = a + (b - a) * ((NEAR - za) / (zb - za)) end
	if zb < NEAR then b = b + (a - b) * ((NEAR - zb) / (za - zb)) end
	return a, b
end
```

## The Head-to-feet Box (default)

Two projections per target give the right vertical extent at any camera pitch and FOV, and the box stays upright:

```lua
local top = W2V(Camera, head.Position + Vector3.new(0, headHalf, 0))          -- top of the head
local bottom = W2V(Camera, root.Position - Vector3.new(0, feetOffset, 0))      -- the feet
if top.Z <= 0 or bottom.Z <= 0 then return hide(t) end
local y = math.floor(top.Y + 0.5)                                 -- snap the edge
local h = math.max(math.floor(bottom.Y - top.Y + 0.5), 4)        -- then derive the size
local cx = math.floor((top.X + bottom.X) * 0.5 + 0.5)            -- one whole-pixel center
local halfW = math.max(math.floor(h * widthRatio * 0.5 + 0.5), 2) -- 0.55 to 0.65 on humanoids
local x, w = cx - halfW, halfW * 2                               -- symmetric: equal left and right
```

The offsets are cached on bind. The feet offset is also refreshed on the slow tick, since scaling changes it.

| Rig | `feetOffset` from the root center | top |
| --- | --- | --- |
| R15 | `root.Size.Y / 2 + humanoid.HipHeight` | `head.Position.Y + head.Size.Y / 2` |
| R6 | `leftLeg.Size.Y + root.Size.Y / 2 + humanoid.HipHeight` | same |
| No humanoid (NPC part, item) | `root.Size.Y / 2` | `root.Position.Y + root.Size.Y / 2` |

These are the heights the Humanoid docs give. `HipHeight` is the root's distance off the ground when standing, and on R6 it is a relative offset on top of the leg height. The docs do not name the reference point of "height", so treat the result as the root's center height above the feet, and check it once with the pixel harness on a standing rig.

Using the head position, not a fixed offset from the root, keeps the box right when the player crouches, slides or plays an emote.

## The One-projection Box (cheapest, approximate)

One projection plus FOV-correct scale. It suits far targets or items, and is slightly wrong at steep camera pitch because it assumes the box faces the camera.

```lua
local p = W2V(Camera, root.Position)
if p.Z <= 0 then return hide(t) end
local pixelsPerStud = Camera.ViewportSize.Y / (2 * p.Z * math.tan(math.rad(Camera.FieldOfView) / 2))
local h = 5.5 * pixelsPerStud          -- character height in studs
local w = h * 0.6
```

Read `FieldOfView` and compute `tan` once per frame, not per target. The docs measure `FieldOfView` on the fullscreen area while `ViewportSize` is the device safe area, so this scale is slightly off on notched devices. The two-projection box above has no such error. The often-copied `(root.Size.Y * viewportY) / (Z * 2)` ignores FOV, so boxes shrink when a game zooms in with FOV (scopes, sprint FOV).

## Dynamic Box From Cached Extents

When the box must hug the character's real shape (accessories, odd rigs), do not project the 8 corners of each part every frame. That is about 120 projections and 15 allocated tables per player. Cache one oriented box instead:

```lua
-- on bind, and again on the slow tick if the character's parts changed
local cf, size = character:GetBoundingBox()
t.ExtentsOffset = root.CFrame:ToObjectSpace(cf)    -- the box relative to the root
t.HalfSize = size / 2

-- per frame: 8 projections
local center = root.CFrame * t.ExtentsOffset
local hx, hy, hz = t.HalfSize.X, t.HalfSize.Y, t.HalfSize.Z
local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
for i = 1, 8 do
	local c = CORNERS[i]                           -- precomputed Vector3s of ±1
	local s = W2V(Camera, center * Vector3.new(c.X * hx, c.Y * hy, c.Z * hz))
	if s.Z <= 0 then return hide(t) end
	if s.X < minX then minX = s.X end
	if s.X > maxX then maxX = s.X end
	if s.Y < minY then minY = s.Y end
	if s.Y > maxY then maxY = s.Y end
end
```

`GetBoundingBox` includes tools and accessories. Exclude them by computing extents only over the body parts you cached, or accept it as an "include accessories" mode.

## 3D Box

The extension is [box3d.lua](../roblox-esp-architecture/references/extensions/box3d.lua), with near-plane clipping (roblox-esp-boxes, "3D Box"). It uses the same 8 corners, drawn as 12 lines (or 6 quads for a filled box). Project the 8 points once, then connect them:

```lua
local EDGES = { {1,2},{2,4},{4,3},{3,1}, {5,6},{6,8},{8,7},{7,5}, {1,5},{2,6},{3,7},{4,8} }
```

The corners are ordered `(-,-,-) (+,-,-) (-,+,-) (+,+,-) (-,-,+) (+,-,+) (-,+,+) (+,+,+)`. A 3D box needs near-plane clipping per edge if it must stay visible when the camera is inside it. Otherwise, hide it when any corner has `Z <= 0`.

## Corner Box

Eight segments from the box rect `(x, y, w, h)`, with arm lengths as a ratio of the side:

```lua
local ax, ay = math.floor(w * 0.25), math.floor(h * 0.25)
local r, b = x + w, y + h
-- top-left:     (x, y) -> (x + ax, y)      (x, y) -> (x, y + ay)
-- top-right:    (r, y) -> (r - ax, y)      (r, y) -> (r, y + ay)
-- bottom-left:  (x, b) -> (x + ax, b)      (x, b) -> (x, b - ay)
-- bottom-right: (r, b) -> (r - ax, b)      (r, b) -> (r, b - ay)
```

For outlined corners, draw each outline line 1 px longer at both ends than its colored line, or the ends show no outline.

## Pixel Snapping

Round each position to a whole pixel (`math.floor(v + 0.5)`) once, after all the math, snapping edges and deriving sizes from them. A 1 px stroke at `x + 0.5` spreads over two pixels at half intensity, and the executor does not snap for you. The compare cache also skips more writes on whole pixels. The full rules (symmetric boxes, odd strokes, gutters, hysteresis) are in roblox-esp-pixel.

## Skeleton

The extension is [skeleton.lua](../roblox-esp-architecture/references/extensions/skeleton.lua) (roblox-esp-architecture, "Extensions").

Cache the part pairs on bind, and never look them up per frame:

```lua
local R15 = {
	{"Head","UpperTorso"}, {"UpperTorso","LowerTorso"},
	{"UpperTorso","LeftUpperArm"}, {"LeftUpperArm","LeftLowerArm"}, {"LeftLowerArm","LeftHand"},
	{"UpperTorso","RightUpperArm"}, {"RightUpperArm","RightLowerArm"}, {"RightLowerArm","RightHand"},
	{"LowerTorso","LeftUpperLeg"}, {"LeftUpperLeg","LeftLowerLeg"}, {"LeftLowerLeg","LeftFoot"},
	{"LowerTorso","RightUpperLeg"}, {"RightUpperLeg","RightLowerLeg"}, {"RightLowerLeg","RightFoot"},
}
local R6 = { {"Head","Torso"}, {"Torso","Left Arm"}, {"Torso","Right Arm"}, {"Torso","Left Leg"}, {"Torso","Right Leg"} }
```

Part centers alone draw an R6 arm as a flat line through the torso. The extension joins **joint points** instead. A point is a part plus a height fraction (`0.5` the top, `-0.5` the bottom), computed as `part.CFrame * Vector3.new(0, part.Size.Y * fraction, 0)`. On R6 the neck goes from the head center to the torso top and the spine from the torso top to its bottom. Each arm goes from the torso top to the arm's shoulder (`0.4`), then down to its hand (`-0.5`). Each leg goes from the torso bottom to the hip (`0.5`), then to the foot (`-0.5`). Each distinct point is projected once.

- On bind, resolve each pair to part references and drop pairs with a missing part.
- Per frame, project each **distinct part** once (15 projections for R15, not 28), then draw the lines between projected points.
- Part centers make a stick figure that is close enough and works on any rig. New experiences give R15 characters `AnimationConstraint` joints instead of `Motor6D` (docs, `AvatarJointUpgrade`), so joint-based skeletons break there. Skinned rigs need `Bone.TransformedWorldCFrame`, because `WorldCFrame` ignores animation. For Motor6D rigs, a joint sits at `motor.Part0.CFrame * motor.C0` (cache the motors on bind), still one projection per joint.
- Skeletons cost the most of any element. Draw them only within a shorter range than boxes, for example 250 studs.

## Tracers

A tracer runs from an origin to the target's feet (the `bottom` of the box):

| Origin | Point |
| --- | --- |
| Bottom | `Vector2.new(viewport.X / 2, viewport.Y)` |
| Center | `viewport / 2` |
| Mouse | `UserInputService:GetMouseLocation()` |

Compute the origin once per frame, not per target. A target behind the camera has no valid screen point. Hide its tracer, or clip the segment to the near plane in 3D and project the clipped end.

## Off-screen Arrows

For targets outside the view (behind or past an edge), point an arrow from the screen center toward them:

```lua
local rel = Camera.CFrame:PointToObjectSpace(rootPos)   -- x right, y up, -z forward
local dir = Vector2.new(rel.X, rel.Z)                    -- top-down: forward (-Z) maps to screen up (-Y)
if dir.Magnitude < 1e-3 then return end
dir = dir.Unit
local center = viewport / 2
local tip = center + dir * radius                        -- radius: 30 to 40 % of the smaller viewport side
local side = Vector2.new(-dir.Y, dir.X)
-- triangle: tip, tip - dir * size + side * size * 0.6, tip - dir * size - side * size * 0.6
```

Draw arrows only for targets that are not drawn on screen, and fade them with distance.

## Head Dot and Look Direction

- The head dot is one projection of the head center. Its radius in pixels comes from the head size and depth (`headSize * pixelsPerStud / 2`), floored to at least 2.
- For the look direction, project `head.Position` and `head.Position + head.CFrame.LookVector * 4`, and draw a line when both have `Z > 0`.

## Distance

- `(rootPos - camPos).Magnitude` gives studs. Use the camera position for "what the player sees" and the local root for "how far to walk".
- Meters are `studs * 0.28` (the Roblox standard of 1 stud = 0.28 m). Label the unit.
- For range checks over many targets, compare squared distances only if profiling shows the `Magnitude` matters. With native `Vector3` it rarely does.

## Checklist

- [ ] `WorldToViewportPoint` with Drawing or an `IgnoreGuiInset` ScreenGui.
- [ ] Each element hidden or clipped when any of its points has `Z <= 0`.
- [ ] Box from head top and feet (or cached extents), not 8 corners of each part.
- [ ] FOV-correct scale wherever a size comes from depth.
- [ ] Each position and size rounded after the math.
- [ ] Skeleton parts cached on bind, one projection per distinct part.
- [ ] Tracer origin, viewport size and FOV values computed once per frame.
