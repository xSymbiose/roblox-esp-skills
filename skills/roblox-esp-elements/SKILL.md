---
name: roblox-esp-elements
description: The contract and the traps of each Roblox / Luau ESP element. Covers boxes (full, corner, filled, gradient, glow), health and armor bars, the text stack for name, distance, weapon and flags, chams with Highlight and its limit, chams variants, skeletons, tracers, off-screen arrows, head dots, weapon icons, level of detail, fades on distance, death and leave, and visible and team colors. Says what each element is built from, what it costs, and what runs per frame versus on the slow tick. Use when adding, changing or fixing one ESP element, or when an element looks wrong, flickers, overlaps, disappears past a number of players, or costs more than the rest. Projection math lives in roblox-esp-math and Drawing vs GUI in roblox-esp-renderers.
---

# Roblox ESP Elements

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Tell me which element you're adding or what looks wrong, and I'll build it to the contract.

Otherwise, start on the request.

## Vocabulary

Elements are named the way ESP designers name them: inline and outline, corner box, fill, chams, snaplines, OOF arrows, flags, text stack, dormant. The full list is in [the glossary](../roblox-esp-unslop/references/glossary.md). Use those names in settings and UI labels. Every element follows the pixel rules of roblox-esp-pixel.

## The Contract

Every element follows these rules.

1. **Created once** with the record, hidden. It is never created, destroyed or re-parented again until the record is removed.
2. **Per frame, geometry only.** Position, size, from/to, and `Visible`, all through the compare cache.
3. **Content and style on the slow tick.** Text, colors, transparency, font, size, thickness.
4. **Hidden by one flag.** `hide(record)` sets `Visible = false` on each element once, then does nothing until the record is shown again.
5. **Removed by the record.** `:Remove()` for drawings and `:Destroy()` for instances, both from one list the record keeps.
6. **A settings block** with `Enabled` and its style values, read live.
7. **A known cost** per target per frame. List it (writes, projections) when adding the element.

## Box

The guide for each box type, glow, stroke weights and the pixel audit is roblox-esp-boxes. In short:

| Variant | Built from (Drawing) | Built from (GUI) | Per-frame writes |
| --- | --- | --- | --- |
| Full | 2 `Square`: outline (Thickness 3, black, under) and inline (Thickness 1, color), same rect | Frame + `UIStroke` ×2 (outline frame 1 px larger) | Position, Size ×2 |
| Corner | 8 `Line` + 8 outline `Line` | 8 thin Frames (+ 8 outline) | From, To ×16 |
| Filled | 1 `Square`, `Filled = true` | The box Frame's background | Position, Size |
| Gradient | n/a (Drawing has no gradients) | `UIGradient` on the stroke or fill | none (rotation per frame only if animated) |
| Glow | n/a | 9-slice `ImageLabel` behind the box | Position, Size |

- The outline goes under the color. Draw the black outline first (lower `ZIndex`) and the color on top. Thickness 3 black under thickness 1 color gives a 1 px black edge on both sides of a 1 px line.
- Corner arms are a ratio of the side (0.2 to 0.3), so they scale with distance.
- Build gradient sequences **when the colors change**, not per frame. The docs warn that setting `UIGradient.Color` or `Transparency` rebuilds the sequence, and to keep 6 color stops or fewer. An animated gradient writes only `Rotation`, advanced once per frame for all boxes (one angle, outside the target loop), and only for targets on screen.
- Drawing `Transparency` is opacity on most executors (1 is fully visible). Convert from your settings' transparency once with `opacity = 1 - transparency`.

## Glow

"Glow ESP" means three different things. Pick the one the user means.

| Glow | Built from | Notes |
| --- | --- | --- |
| Model glow (chams glow) | `Highlight`: `FillColor` + `FillTransparency` 0.5 to 0.8, `OutlineColor` + `OutlineTransparency` 0 to 0.3, `DepthMode = AlwaysOnTop` | The engine draws it. No outline width property. Counts against the Highlight limit |
| Box glow | GUI: a 9-slice `ImageLabel` behind the box (`ScaleType = Slice`, `SliceCenter` on the soft center of a blurred square image), padded by the blur radius, tinted with `ImageColor3` or a `UIGradient` | Position and size written only when the box changes. The gradient is built when colors change |
| Text glow | A second text behind the label, same text, larger outline or a soft color | Doubles text cost. Names only |

- Drawing has no blur. A Drawing ESP's glow is a Highlight, or a GUI glow layer under the Drawing box.
- Glow is an accent. Off by default, one color, subtle (roblox-esp-unslop). Never glow on all elements.
- The 9-slice image must be pixel aligned. Position the glow at `(x - pad, y - pad)` with `pad` the image's blur radius in pixels, and size it `(w + 2 * pad, h + 2 * pad)`, all in whole pixels (roblox-esp-pixel).

## Health and Armor Bars

- A bar is a background (black, 1 px larger on each side) and a fill. Two objects, four writes per frame.
- The **ratio and the color** come from the slow tick, with `hp = clamp(health / maxHealth, 0, 1)` and `color = empty:Lerp(full, hp)`. The fill height is computed per frame from the box height, `fillH = floor(h * hp + 0.5)`, anchored to the bottom.
- Vertical bars sit 3 to 4 px left of the box. Horizontal bars (armor, shield) sit 2 px under the box, above the bottom text.
- Gradient bars (GUI) use one `UIGradient` with green, yellow and red keypoints built once. Move its `Offset` with the ratio instead of rebuilding the sequence.
- Health text shows only when damaged (`health < maxHealth`), next to the top of the fill, updated on the slow tick when the rounded value changes.
- A game with its own health or armor value returns it from the Adapter (`GetHealth`, `GetArmor`). Never hard-code a path in the element.

## The Text Stack

| Slot | Default content |
| --- | --- |
| Top (above the box) | Name |
| Bottom (below the box) | Distance, then weapon |
| Right | Flags (moving, jumping, reloading, low health), one per line |
| Left | Health value, when it follows the bar |

- Compute each line's position from the box and the text size: `top = y - size - 2`, `below = y + h + 2`, then `below += size` per line. No `UIListLayout` and no `AutomaticSize`. Those relayout whenever the box size changes, which is every frame.
- Text content is formatted on the slow tick (`string.format("%d studs", math.floor(d))`) and written through the compare cache. The per-frame pass writes only the position.
- Skip empty lines, so a player with no weapon does not leave a gap.
- Keep the outline on (Drawing `Outline = true`, GUI `TextStrokeTransparency = 0`). Readability comes first.
- Friend and group tags are decided once per player, cached, and added on the slow tick. Never call `IsFriendsWith` per frame.
- Avoid RichText in an ESP. If a tag needs another color, use a separate text object.

## Chams (Highlight)

The full guide is roblox-esp-chams. In short:

- **The engine shows at most 255 `Highlight` instances per client** (Roblox docs). Beyond that they are "silently ignored", and disabled highlights still use a slot. Highlights from the game and other scripts count too. Older engine versions had a limit of 31, which is why many ESPs still cap there.
- Cap anyway, and rank. A design cap (31 by default) goes to the **nearest** targets, re-ranked on the slow tick. Fewer highlights means less clutter and less render cost.
- Destroy the highlight of a removed target. Do not disable it and keep it.
- Create once and toggle `Enabled`. Per the docs, property changes are lightweight and disabled or fully transparent highlights cost nothing to render, but adding or removing a Highlight can spike, and the first rendered one can cost up to 1 ms of GPU on mobile. Never create and destroy highlights per tick.
- Highlight has no outline width property, and the engine fixes the outline thickness. For thicker or exact outlines, use boxes or adornments.
- **Parent highlights to your own folder** (under `gethui()` or CoreGui) and set `Adornee = character`. A highlight parented to the character is destroyed with it at each respawn.
- On respawn, only `Adornee` changes. The highlight is never recreated.
- `DepthMode = AlwaysOnTop` shows through walls. `Occluded` shows only what is visible, which gives chams a free visible check.
- Style (`FillColor`, `FillTransparency`, `OutlineColor`, `OutlineTransparency`, `DepthMode`) is written on the slow tick through the compare cache.
- "Breathing" chams use one sine value per frame for all highlights, written only to the enabled ones, at 30 Hz at most.
- When more targets need chams than your cap allows, switch the far ones to boxes only, or to adornments (below), which have no Highlight limit.

## Flags

The extension is [flags.lua](../roblox-esp-architecture/references/extensions/flags.lua) (roblox-esp-architecture, "Extensions").

Flags are short state words to the right of the box, one per line, set on the slow tick:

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

- The function runs on the slow tick. Its result is joined with `"\n"` and written through the compare cache, so the text changes only when a flag does.
- Game flags (reloading, downed, invisible, has an item) come from the Adapter, never from a tree search.
- Lowercase words, no symbols, 3 lines at most, secondary text color.
- Reuse one output table per record (`table.clear`) instead of allocating one per tick in big servers.

## Weapon Icons

- Keep a map of `weapon name -> image id`. The icon (an `Image` drawing where supported, else an `ImageLabel`) shows under the box, with the text as fallback.
- Look the icon up on the slow tick when the weapon name changes, not per frame.
- Preload the images once at load (`ContentProvider:PreloadAsync` in a background thread).
- Unknown weapons fall back to the text name. Never show an empty image.

## Level of Detail

Far targets need less. Decide a level on the slow tick from the distance, and the per-frame pass skips what the level turns off.

| Level | Distance (fraction of max) | Shows |
| --- | --- | --- |
| Near | 0 to 0.3 | All enabled elements, including skeleton, flags and look line |
| Mid | 0.3 to 0.7 | Box, bar, name, distance, weapon |
| Far | 0.7 to 1 | Box and name only |

LOD lowers clutter (roblox-esp-unslop) and cost at the same time. Skeletons and flags are the most expensive elements and the least readable far away.

## Chams Variants

| Variant | How | Cost |
| --- | --- | --- |
| Through walls | `DepthMode = AlwaysOnTop` | Free |
| Visible only | `DepthMode = Occluded` | Free, a visible check for chams |
| Outline only | `FillTransparency = 1` | Free |
| Breathing | One sine per frame, at 30 Hz, written to the enabled highlights only | One write per enabled highlight per update |
| Visible / hidden colors | Two highlights per target (Occluded colored over AlwaysOnTop dim) | Doubles the count against the limit, so only for the nearest few |
| Box adornment | `BoxHandleAdornment` (`Size`, `CFrame`, `Color3`, `Transparency`, `AlwaysOnTop`, `ZIndex`, `AdornCullingMode`), `Adornee` = root | No Highlight limit. One instance per target in your folder |
| Sphere / cylinder | `SphereHandleAdornment` (`Radius`), `CylinderHandleAdornment` | Same. Good for items and objectives |
| Selection box | `SelectionBox` (`LineThickness`, `Color3`, `SurfaceColor3`, `SurfaceTransparency`), `Adornee` = model | Outline of the bounding box. It has no `AlwaysOnTop` property (it is an InstanceAdornment, not a HandleAdornment), so check how it renders through walls on your target engine |

What the docs say about handle adornments (`BoxHandleAdornment`, `SphereHandleAdornment`, `CylinderHandleAdornment`):

- To draw through walls, set `AlwaysOnTop = true` ("render on top of all 3D objects"), or on `BoxHandleAdornment` and `SphereHandleAdornment` use the newer `Shading` property. `XRay` and `XRayShaded` draw through occluding geometry, and `AlwaysOnTop` draws with no depth test. The legacy `AlwaysOnTop` property only works while `Shading = Default`.
- `ZIndex` goes from -1 to 10 and is only used when `AlwaysOnTop` is on. -1 returns to depth sorting.
- `AdornCullingMode = Automatic` culls by distance from the camera, and `Never` always renders. Use `Never` for ESP.
- `Transparency` is 0 visible and 1 invisible (unlike Drawing). `Size` is in studs, `CFrame` is relative to the `Adornee`, and `SizeRelativeOffset` is in units of the adornee's size.
- `SelectionBox` renders "when it is a descendant of the Workspace or anywhere where GUI objects are rendered". Its `LineThickness` is in studs, so it thins with distance. Adornments are the fallback when more targets need a through-wall effect than Highlight allows.

## Skeleton

- Bones join **joint points**, a part plus a height fraction (shoulders, hips, neck), resolved on bind. roblox-esp-math has the R6 and R15 tables. Part centers would draw an R6 arm as a flat line through the torso. Missing parts drop their bone.
- Project each distinct joint point once per frame, then draw lines between the points.
- Hide a bone when either end has `Z <= 0`. Lines with an outline cost double, so offer the outline as an option, off by default for skeletons.
- Give skeletons a shorter range than boxes. Their lines are unreadable far away and cost about 15 projections.

## Snaplines (Tracers)

- One `Line` per target, with the origin computed once per frame (bottom, center or mouse).
- Never project a target behind the camera: its point is mirrored. With `Tracer.OffScreen` (on in the template) an off-screen or behind target's tracer instead runs to the screen edge, toward it: take the direction from the camera-space position, `(p.X, -p.Y)`, which is right in front and behind, and scale it until it meets the screen rectangle, 2 px inside. The tracer then says where the target is, like an arrow, with no extra drawing.
- Off by default, since tracers are the most cluttering element. When on, keep them thin (1 px) and semi-transparent.

## OOF Arrows (Off-screen Arrows)

- One `Triangle` (Drawing) or a rotated `ImageLabel` (GUI) per target, shown only when the target's box is not shown.
- The direction comes from the camera-space position (roblox-esp-math), placed on a circle around the center.
- Fade with distance, and cap the count drawn (the nearest 10) in big servers.

## Head Dot, Look Line

- The head dot is one `Circle` with a radius from depth, at least 2 px. It is cheap.
- The look line is two projections and a `Line`, short (3 to 5 studs) and off by default.

## Fades

Nothing should pop. A target fades out when it dies, when its player leaves, and as it nears the max distance.

```lua
Fade = {
	OnDeath = true, OnLeave = true, OnDistance = true,
	Duration = 0.35,      -- seconds, death and leave
	DistanceStart = 0.75, -- fraction of MaxDistance where the distance fade starts
	MinOpacity = 0.15,
}
```

- Keep **one opacity per target**, `alpha = DistanceAlpha * FadeAlpha`. Each element's own opacity (fill, chams) is multiplied by it.
- Apply it only on change. Keep `AppliedAlpha` in the record, and when `alpha ~= AppliedAlpha`, write it to the target's elements once. A target that is not fading costs one comparison per frame.
- Round to steps of 0.05. That gives 20 visible levels and far fewer writes than a continuous value.
- The distance fade is computed on the slow tick as `clamp(1 - (d - start) / (max - start), MinOpacity, 1)` with `start = max * DistanceStart`.
- For the death fade, the slow tick sees `health <= 0` on a target that was alive, active and shown, sets `Dying` and a start time, and stops refreshing it. The body keeps its box at its last state while the per-frame pass lowers `FadeAlpha`. At 0 the target is deactivated and its opacity reset to 1 for the next spawn. A respawn or revive during the fade cancels it.
- For the leave fade, `PlayerRemoving` (or a model leaving the DataModel) marks `Leaving` instead of removing at once. The record is drawn at the last position read, since parts of a destroyed character still return their last `Position`, and the per-frame pass removes it when the fade ends. Off-screen or inactive targets skip the fade and are removed at once.
- **Iterate the targets backwards** in the per-frame pass, since a finished leave fade removes its record (swap-remove).
- Chams fade too, with `FillTransparency = 1 - (1 - base) * alpha`, and the same for the outline.
- Never call `IsA` per element to decide which transparency property to write. Each element knows its own property from when it was created. Drawing `Transparency` is opacity, while GUI uses `BackgroundTransparency`, `TextTransparency` and `UIStroke.Transparency`. Store the property name with the element at creation.

## Colors From State

Decide one `Color` per target on the slow tick, in this order, and all elements read it:

1. With the visible check on, the visible color or the hidden color.
2. With team color on, the player's `TeamColor`.
3. For a friend, the friend color.
4. Otherwise the element's own color.

## Element Cost Sheet

Typical cost per target per frame with the Drawing renderer:

| Element | Projections | Real writes when moving | Writes when standing still |
| --- | --- | --- | --- |
| Box + outline | shared (2) | 4 | 0 |
| Corner box + outline | shared | 32 | 0 |
| Health bar | shared | 4 | 0 |
| Name + distance + weapon | shared | 3 | 0 |
| Tracer | shared | 1 to 2 | 0 to 1 |
| Skeleton (R15) | 15 | 28 | 0 |
| Chams | 0 | 0 (slow tick only) | 0 |

"Shared" means the box's two projections give each element its anchor. Standing still costs nothing because the compare cache skips the writes.

## Checklist

- [ ] Each element created once, hidden, removed with the record.
- [ ] Per frame geometry only, with content and style on the slow tick.
- [ ] No layout instances in the text stack, and empty lines skipped.
- [ ] Chams capped and ranked nearest first, highlights parented to your own folder and destroyed when their target goes.
- [ ] Gradients and sequences built on change, animation advanced once per frame.
- [ ] Each element hidden when its points are behind the camera.
