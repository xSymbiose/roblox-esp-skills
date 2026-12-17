---
name: roblox-esp-elements
description: The contract and the traps of every Roblox / Luau ESP element. Box (full, corner, filled, gradient, glow), health and armor bars, name, distance, weapon and flags text stack, chams with Highlight and its limit, skeleton, tracers, off-screen arrows, head dot, flags, weapon icons, level of detail, chams variants, fades on distance, death and leave, visible and team colors. What each element must do, what it costs, what it is built from, and what runs per frame versus on the slow tick. Use when adding, changing or fixing one ESP element, or when an element looks wrong, flickers, overlaps, disappears past a number of players, or costs more than the rest. For projection math use roblox-esp-math; for Drawing vs GUI use roblox-esp-renderers. Also for French requests like « box ESP », « barre de vie », « chams », « tracers », « skeleton », « flags ».
---

# Roblox ESP Elements

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Tell me which element you're adding or what looks wrong, and I'll build it to the contract.

Otherwise, start on the request.

## Vocabulary

Elements are named as ESP designers name them: inline and outline, corner box, fill, chams, snaplines, OOF arrows, flags, text stack, dormant. The full list is in [the glossary](../roblox-esp-unslop/references/glossary.md); use those names in settings and UI labels. Every element follows the pixel rules of roblox-esp-pixel.

## The Contract Every Element Follows

1. **Created once** with the record, hidden. Never created, destroyed or re-parented again until the record is removed.
2. **Per frame: geometry only.** Position, size, from/to, and `Visible`. Everything through the compare cache.
3. **Slow tick: content and style.** Text, colors, transparency, font, size, thickness.
4. **Hidden by one flag.** `hide(record)` sets `Visible = false` on every element once, then does nothing until the record is shown again.
5. **Removed by the record.** `:Remove()` for drawings, `:Destroy()` for instances, both from one list the record keeps.
6. **Has a settings block** with `Enabled` and its style values, read live.
7. **Costs a known amount** per target per frame: list it when adding the element (writes, projections).

## Box

Full guide, every box type, glow, stroke weights and the pixel audit: **roblox-esp-boxes**. Summary:

| Variant | Built from (Drawing) | Built from (GUI) | Per-frame writes |
| --- | --- | --- | --- |
| Full | 2 `Square`: outline (Thickness 3, black, under) and inline (Thickness 1, color), same rect | Frame + `UIStroke` ×2 (outline frame 1 px larger) | Position, Size ×2 |
| Corner | 8 `Line` + 8 outline `Line` | 8 thin Frames (+ 8 outline) | From, To ×16 |
| Filled | 1 `Square`, `Filled = true` | The box Frame's background | Position, Size |
| Gradient | n/a (Drawing has no gradients) | `UIGradient` on the stroke or fill | none (rotation per frame only if animated) |
| Glow | n/a | 9-slice `ImageLabel` behind the box | Position, Size |

- Outline under color: draw the black outline first (lower `ZIndex`) and the color on top. Thickness 3 black under thickness 1 color gives a 1 px black edge on both sides of a 1 px line.
- Corners: arms are a ratio of the side (0.2 to 0.3), so they scale with distance.
- Gradient sequences are built **when the colors change**, not per frame: the docs warn that setting `UIGradient.Color` or `Transparency` rebuilds the sequence, and to keep 6 color stops or fewer. An animated gradient writes only `Rotation`, advanced once per frame for every box (one angle, outside the target loop), and only for targets on screen.
- Drawing `Transparency` is opacity on most executors (1 = fully visible). Convert from your settings' transparency once: `opacity = 1 - transparency`.

## Glow

"Glow ESP" means three different things; pick the one the user means:

| Glow | Built from | Notes |
| --- | --- | --- |
| Model glow (chams glow) | `Highlight`: `FillColor` + `FillTransparency` 0.5 to 0.8, `OutlineColor` + `OutlineTransparency` 0 to 0.3, `DepthMode = AlwaysOnTop` | The engine draws it; no outline width property; counts against the Highlight limit |
| Box glow | GUI: a 9-slice `ImageLabel` behind the box (`ScaleType = Slice`, `SliceCenter` on the soft center of a blurred square image), padded by the blur radius, tinted with `ImageColor3` or a `UIGradient` | Position and size written only when the box changes; the gradient built when colors change |
| Text glow | A second text behind the label, same text, larger outline or a soft color | Doubles text cost; names only |

- Drawing has no blur: a Drawing ESP's glow is a Highlight, or a GUI glow layer under the Drawing box.
- Glow is an accent: off by default, one color, subtle (roblox-esp-unslop). Never glow on every element.
- The 9-slice image must be pixel aligned: position the glow at `(x - pad, y - pad)` with `pad` the image's blur radius in pixels, size `(w + 2 * pad, h + 2 * pad)`, all whole pixels (roblox-esp-pixel).

## Health and Armor Bars

- Background (black, 1 px larger on every side) + fill. Two objects, four writes per frame.
- The **ratio and the color** come from the slow tick: `hp = clamp(health / maxHealth, 0, 1)`, `color = empty:Lerp(full, hp)`. The fill **height** is computed per frame from the box height: `fillH = floor(h * hp + 0.5)`, anchored to the bottom.
- Vertical bars sit 3 to 4 px left of the box; horizontal bars (armor, shield) sit 2 px under the box, above the bottom text.
- Gradient bars (GUI): one `UIGradient` with green / yellow / red keypoints built once; move its `Offset` with the ratio instead of rebuilding the sequence.
- Health text: only when damaged (`health < maxHealth`), next to the top of the fill, updated on the slow tick when the rounded value changes.
- A game with its own health or armor value: return it from the Adapter (`GetHealth`, `GetArmor`), never hard-code a path in the element.

## The Text Stack

| Slot | Default content |
| --- | --- |
| Top (above the box) | Name |
| Bottom (below the box) | Distance, then weapon |
| Right | Flags (moving, jumping, reloading, low health), one per line |
| Left | Health value, when it follows the bar |

- Compute each line's position from the box and the text size: `top = y - size - 2`, `below = y + h + 2`, then `below += size` per line. No `UIListLayout`, no `AutomaticSize`: those relayout whenever the box size changes, which is every frame.
- Text content is formatted on the slow tick (`string.format("%d studs", math.floor(d))`) and written through the compare cache. The per-frame pass writes only the position.
- Skip empty lines: a player with no weapon does not leave a gap.
- Outline on (Drawing `Outline = true`, GUI `TextStrokeTransparency = 0`). Readability over everything.
- Friend and group tags: decided once per player (cached), added on the slow tick. Never call `IsFriendsWith` per frame.
- RichText: avoid in an ESP. If a tag needs another color, use a separate text object.

## Chams (Highlight)

Full guide: **roblox-esp-chams**. Summary:

- **The engine shows at most 255 `Highlight` instances per client** (Roblox docs). Beyond that they are "silently ignored", and **disabled highlights still use a slot**. Highlights from the game and other scripts count too. Older engine versions had a limit of 31, which is why many ESPs still cap there.
- **Cap anyway, and rank**: a design cap (31 by default) given to the **nearest** targets, re-ranked on the slow tick. Fewer highlights is less clutter and less render cost.
- **Destroy, do not hoard**: the highlight of a removed target is destroyed, not disabled and kept.
- **Create once, toggle `Enabled`**: per the docs, property changes are lightweight, disabled or fully transparent highlights cost nothing to render, but adding or removing a Highlight can spike, and the first rendered one can cost up to 1 ms of GPU on mobile. Never create and destroy highlights per tick.
- Highlight has no outline width property: the outline thickness is fixed by the engine. For thicker or exact outlines, use boxes or adornments.
- **Parent highlights to your own folder** (under `gethui()` or CoreGui) and set `Adornee = character`. A highlight parented to the character is destroyed with it at every respawn.
- On respawn, only `Adornee` changes. The highlight is never recreated.
- `DepthMode = AlwaysOnTop` shows through walls; `Occluded` shows only what is visible, a free visible check for chams.
- Style (`FillColor`, `FillTransparency`, `OutlineColor`, `OutlineTransparency`, `DepthMode`) is written on the slow tick through the compare cache.
- "Breathing" chams: one sine value per frame for every highlight, written only to the enabled ones, at 30 Hz at most.
- More targets than your cap need chams: switch the far ones to boxes only, or to adornments (below), which have no Highlight limit.

## Flags

Ready to use: [flags.lua](../roblox-esp-architecture/references/extensions/flags.lua) (roblox-esp-architecture, "Extensions").

Short state words to the right of the box, one per line, on the slow tick:

```lua
Flags = {
	Enabled = false,
	Get = function(target)               -- returns a small array of strings, or nil
		local h = target.Humanoid
		if not h then return nil end
		local out = {}
		if h.MoveDirection.Magnitude > 0 then out[#out + 1] = "moving" end
		if h.FloorMaterial == Enum.Material.Air then out[#out + 1] = "in air" end
		if h.SeatPart then out[#out + 1] = "seated" end
		return out
	end,
},
```

- The function runs on the slow tick; its result is joined with `"\n"` and written through the compare cache, so the text changes only when a flag does.
- Game flags (reloading, downed, invisible, has an item) come from the Adapter, never from a tree search.
- Lowercase words, no symbols; 3 lines at most; secondary text color.
- Reuse one output table per record (`table.clear`) instead of allocating one per tick in big servers.

## Weapon Icons

- A map `weapon name -> image id`; the icon (`Image` drawing where supported, else an `ImageLabel`) shows under the box, text as fallback.
- Look the icon up on the slow tick when the weapon name changes, not per frame.
- Preload the images once at load (`ContentProvider:PreloadAsync` in a background thread).
- Unknown weapons fall back to the text name; never show an empty image.

## Level of Detail

Far targets need less: decide a level on the slow tick from the distance, and the per-frame pass skips what the level turns off.

| Level | Distance (fraction of max) | Shows |
| --- | --- | --- |
| Near | 0 to 0.3 | Everything enabled: skeleton, flags, look line |
| Mid | 0.3 to 0.7 | Box, bar, name, distance, weapon |
| Far | 0.7 to 1 | Box and name only |

LOD lowers clutter (roblox-esp-unslop) and cost at the same time: skeletons and flags are the most expensive elements and the least readable far away.

## Chams Variants

| Variant | How | Cost |
| --- | --- | --- |
| Through walls | `DepthMode = AlwaysOnTop` | Free |
| Visible only | `DepthMode = Occluded` | Free, a visible check for chams |
| Outline only | `FillTransparency = 1` | Free |
| Breathing | One sine per frame, at 30 Hz, written to the enabled highlights only | One write per enabled highlight per update |
| Visible / hidden colors | Two highlights per target (Occluded colored over AlwaysOnTop dim) | Doubles the count against the limit: only for the nearest few |
| Box adornment | `BoxHandleAdornment` (`Size`, `CFrame`, `Color3`, `Transparency`, `AlwaysOnTop`, `ZIndex`, `AdornCullingMode`), `Adornee` = root | No Highlight limit; one instance per target in your folder |
| Sphere / cylinder | `SphereHandleAdornment` (`Radius`), `CylinderHandleAdornment` | Same; good for items and objectives |
| Selection box | `SelectionBox` (`LineThickness`, `Color3`, `SurfaceColor3`, `SurfaceTransparency`), `Adornee` = model | Outline of the bounding box; it has no `AlwaysOnTop` property (it is an InstanceAdornment, not a HandleAdornment): check how it renders through walls on your target engine |

Handle adornments (`BoxHandleAdornment`, `SphereHandleAdornment`, `CylinderHandleAdornment`), from the docs:

- Through walls: `AlwaysOnTop = true` ("render on top of all 3D objects"), or on `BoxHandleAdornment` / `SphereHandleAdornment` the newer `Shading` property: `XRay` / `XRayShaded` draw through occluding geometry, `AlwaysOnTop` draws with no depth test. The legacy `AlwaysOnTop` property only works while `Shading = Default`.
- `ZIndex` from -1 to 10, only used when `AlwaysOnTop` is on; -1 returns to depth sorting.
- `AdornCullingMode`: `Automatic` culls by distance from the camera, `Never` always renders. Use `Never` for ESP.
- `Transparency`: 0 visible, 1 invisible (unlike Drawing). `Size` in studs, `CFrame` relative to the `Adornee`, `SizeRelativeOffset` in units of the adornee's size.
- `SelectionBox` renders "when it is a descendant of the Workspace or anywhere where GUI objects are rendered"; its `LineThickness` is in studs, so it thins with distance. They are the fallback when more targets need a through-wall effect than Highlight allows.

## Skeleton

- Bones join **joint points** (a part plus a height fraction: shoulders, hips, neck), resolved on bind (roblox-esp-math has the R6 and R15 tables). Part centers draw an R6 arm as a flat line through the torso (seen in game). Missing parts drop their bone.
- One projection per distinct joint point per frame, then lines between the points.
- Hidden when any end has `Z <= 0`. Lines with outline cost double: offer the outline as an option, off by default for skeletons.
- Shorter range than boxes (skeleton lines are unreadable far away and cost ~15 projections).

## Snaplines (Tracers)

- One `Line` per target, origin computed once per frame (bottom, center or mouse).
- Hidden for targets behind the camera unless the segment is clipped to the near plane.
- Off by default: tracers are the most cluttering element. If on, thin (1 px) and semi-transparent.

## OOF Arrows (Off-screen Arrows)

- One `Triangle` (Drawing) or a rotated `ImageLabel` (GUI) per target, shown only when the target's box is not shown.
- Direction from the camera-space position (roblox-esp-math), on a circle around the center.
- Fade with distance; cap the count drawn (the nearest 10) in big servers.

## Head Dot, Look Line

- Head dot: one `Circle`, radius from depth, at least 2 px. Cheap.
- Look line: two projections and a `Line`. Short (3 to 5 studs). Off by default.

## Fades: Distance, Death, Leave

Nothing should pop. A target fades out when it dies, when its player leaves, and as it nears the max distance.

```lua
Fade = {
	OnDeath = true, OnLeave = true, OnDistance = true,
	Duration = 0.35,      -- seconds, death and leave
	DistanceStart = 0.75, -- fraction of MaxDistance where the distance fade starts
	MinOpacity = 0.15,
}
```

- **One opacity per target**: `alpha = DistanceAlpha * FadeAlpha`. Each element's own opacity (fill, chams) is multiplied by it.
- **Apply only on change**: keep `AppliedAlpha` in the record; when `alpha ~= AppliedAlpha`, write it to every element once. A target that is not fading costs one comparison per frame.
- **Round to steps of 0.05**: 20 visible levels, far fewer writes than a continuous value.
- **Distance fade** is computed on the slow tick: `clamp(1 - (d - start) / (max - start), MinOpacity, 1)` with `start = max * DistanceStart`.
- **Death fade**: the slow tick sees `health <= 0` on a target that was alive, active and shown, sets `Dying` and a start time, and stops refreshing it: the body keeps its box at its last state while the per-frame pass lowers `FadeAlpha`. At 0 the target is deactivated and its opacity reset to 1 for the next spawn. A respawn or revive during the fade cancels it.
- **Leave fade**: `PlayerRemoving` (or a model leaving the DataModel) marks `Leaving` instead of removing at once. The record is drawn at the last position read (parts of a destroyed character still return their last `Position`), and the per-frame pass removes it when the fade ends. Off-screen or inactive targets skip the fade and are removed at once.
- **Iterate the targets backwards** in the per-frame pass, since a finished leave fade removes its record (swap-remove).
- **Chams fade too**: `FillTransparency = 1 - (1 - base) * alpha`, same for the outline.
- Never call `IsA` per element to decide which transparency property to write: each element knows its own property when it is created. Drawing `Transparency` is opacity; GUI uses `BackgroundTransparency`, `TextTransparency`, `UIStroke.Transparency` (store the property name with the element at creation).

## Colors From State

Decide one `Color` per target on the slow tick, in this order, and every element reads it:

1. Visible check on: visible color or hidden color.
2. Team color on: the player's `TeamColor`.
3. Friend: the friend color.
4. Otherwise the element's own color.

## Element Cost Sheet

Per target per frame, Drawing renderer, typical:

| Element | Projections | Real writes when moving | Writes when standing still |
| --- | --- | --- | --- |
| Box + outline | shared (2) | 4 | 0 |
| Corner box + outline | shared | 32 | 0 |
| Health bar | shared | 4 | 0 |
| Name + distance + weapon | shared | 3 | 0 |
| Tracer | shared | 1 to 2 | 0 to 1 |
| Skeleton (R15) | 15 | 28 | 0 |
| Chams | 0 | 0 (slow tick only) | 0 |

"Shared": the box's two projections give every element its anchor. Standing still costs nothing because the compare cache skips every write.

## Checklist

- [ ] Every element created once, hidden, removed with the record.
- [ ] Per frame: geometry only; content and style on the slow tick.
- [ ] No layout instances in the text stack; empty lines skipped.
- [ ] Chams capped and ranked nearest first, highlights parented to your own folder, destroyed when their target goes.
- [ ] Gradients and sequences built on change; animation advanced once per frame.
- [ ] Every element hidden when its points are behind the camera.
