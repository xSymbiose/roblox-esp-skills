---
name: roblox-esp-debug
description: Fix a broken Roblox / Luau executor ESP from its symptom. Boxes in the wrong place or offset by the top bar, mirrored boxes behind the camera, boxes that trail the camera, ESP gone after respawn, stuck on dead bodies or on players who left, doubled after re-execute, chams missing past some players or after respawn, stale weapon text, text unreadable or missing fonts on mobile, nothing drawn at all, errors spamming the console. A symptom to cause table, how to find the writer, and how to verify the fix. Use when something in an ESP is visibly wrong, not when it is only slow (use roblox-esp-audit for that). Also for French requests like « l'ESP bug », « les box sont décalées », « l'ESP reste après la mort », « ESP en double ».
---

# Roblox ESP Debug

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Tell me what the ESP does wrong, and I'll find the line that causes it.

Otherwise, start on the request.

## Method

1. **Reproduce** with the fewest targets: one player or one dummy (roblox-esp-audit spawns dummies).
2. **Find the symptom in the table** and check its cause in the code before changing anything.
3. **Find the writer**: search for every write to the property that is wrong (`Position =`, `Visible =`, `Adornee =`, `Text =`). An ESP usually has one per element; two writers fight.
4. **Fix the cause**, not the symptom: no `task.wait()` to "let it load", no second hide call after the first.
5. **Verify** with the same reproduction, then a respawn, a leave and rejoin, and a re-execute.

## Symptom → Cause

| Symptom | Cause | Fix |
| --- | --- | --- |
| Shifted only on notched phones | `ScreenInsets = None` or `CoreUISafeInsets` while projecting with `WorldToViewportPoint` | `IgnoreGuiInset = true`, `ScreenInsets = DeviceSafeInsets` |
| Everything ~36 px too low or high | Inset mismatch: `WorldToScreenPoint` with an `IgnoreGuiInset` ScreenGui, or `WorldToViewportPoint` without it | Viewport point + `IgnoreGuiInset = true`, or Drawing (viewport space) |
| Torso-sized box (2 studs) on some players only, for a whole life | Bound when only the root had loaded: no head, no humanoid, feet offset = half the root | Rebind when a part or humanoid is added (`ChildAdded` → dirty flag) and when the head is replaced (roblox-esp-boxes, "The load-order trap") |
| Box edges gray instead of black, colors dull | A coordinate at a half pixel, or an even stroke thickness | Round every coordinate; odd thicknesses only; verify with `pixel-audit.py` (roblox-esp-pixel) |
| Corner box 1 px wider than the full box | Right and bottom arms at `x + w` instead of `x + w - 1` | A Square of size `w` ends at `x + w - 1` |
| R6 skeleton arms drawn as one flat line | Bones between part centers | Joint points (part ends): roblox-esp-math, "Skeleton" |
| Health bar floating inside a 3D box | Bars framed on the hidden 2D box | Frame bars and texts on the bounds rect while a 3D box shows (`t.FlatBoxHidden`) |
| Radar choppy while turning | Redrawn at 30 Hz | Redraw every frame (`Rate = 0`); the compare cache keeps it cheap |
| Radar drag lands 58 px off | `InputObject.Position` excludes the top bar | Add `GuiService:GetGuiInset()` before hit-testing Drawing |
| Off-screen arrow labels unreadable | Dark label text on dark ground | Light text, black outline |
| Designed chams drop the FPS | Off-screen targets rendered, a CFrame write per clone part | Cull off-screen targets; one `WorldModel:BulkMoveTo` per frame (roblox-esp-chams, Step 2) |
| Chams missing on the farthest players | A target cap below the player count, or chams tied to the box's range | Cap at 40 in a shared viewport; chams follow the target, not the box (roblox-esp-chams) |
| A chams face flickers between patterned and plain as the camera moves | Semi-transparent clones (transparency sort) | Opaque clones, opacity on the viewport's `ImageTransparency` |
| Chams head with black side bands, flat top, or a hat inside the head | Textures on a SpecialMesh head; a cylinder stand-in; a MeshPart not offset from the mesh origin | roblox-esp-chams, "Step 3: every kind of part, exact" |
| Two Highlights on one player, only one shows | One Highlight per adornee, the newest wins even disabled | Clear `Adornee` when off; per-part Highlights for split colors |
| Huge or mirrored box when a player is behind you | Projected point with `Z <= 0` used | Hide when any point has `Z <= 0` (roblox-esp-math) |
| Box swims / trails when turning | Loop runs before the camera updates | `BindToRenderStep` at `Camera.Value + 1` |
| Box size wrong with zoom, scope or sprint FOV | Scale ignores `FieldOfView` | Two-point box, or FOV-correct scale |
| Box too tall (hats, tools) | Bounding box over all descendants | Head-to-feet box, or extents over body parts only |
| Box too short on R15 / scaled avatars | R6 offsets on R15 | Feet from `HipHeight + root.Size.Y / 2` |
| ESP gone after respawn | Parts cached from the first character, never rebound | Rebind when the character changes or the root's `Parent` is nil |
| Chams gone after respawn | Highlight parented to the old character, destroyed with it | Highlight in your folder, `Adornee` updated on rebind |
| Chams missing on some players | Over the engine's 255 Highlight limit (every script's highlights count, disabled ones too), or a cap you set | Cap and rank nearest first; destroy highlights you no longer need instead of disabling them forever |
| Weapon text stuck | Tool events bound to the first character only | Read the tool on the slow tick |
| Visuals stay where a player left | No `PlayerRemoving`, or remove does not hide / remove drawings | Remove record and every drawing |
| ESP vanishes abruptly on death or leave | No fade | `Fade.OnDeath` / `Fade.OnLeave` (roblox-esp-elements, "Fades") |
| Dead target fades again and again | Death detected every tick, not on the alive → dead transition | Track `WasAlive`, start the fade once |
| Leave fade leaves a ghost box forever | Fading record never removed, or the per-frame loop iterates forward and skips the swapped record | Remove when the fade ends; iterate backwards |
| Target stays faint after respawning | Opacity not reset when the fade ended or was cancelled | Reset to 1 (`applyAlpha(t, 1)`) on end and cancel |
| Stuck on dead bodies | No alive check, or dead state read once | `health > 0` on the slow tick, `ShowDead` option |
| Doubled after re-execute | No unload, or the new run does not call the old one | `getgenv().ESP.Unload()` first |
| Some boxes never appear | `PlayerAdded` waits for the character and the player spawned earlier, or the add failed once and never retried | Add at once; activate on the slow tick |
| Nothing drawn at all | No `Drawing` on this executor, holder parented nowhere, `Enabled` false, error in the step | Check `Drawing.new`, `gethui()` fallback, read the first warning |
| Console spams the same error | Error inside the render loop, printed every frame | One `pcall` around the step, warn once per distinct error; then fix it |
| Text boxes but no text | Font asset failed (`getcustomasset` on mobile) | Fallback font |
| Fill hides the player | Drawing `Transparency` treated as transparency | It is opacity: `1 - transparency` |
| Box shimmer, 1 px lines blurry | Sub-pixel positions | `math.floor` positions and sizes |
| Box frozen for a frame now and then | The update returns early when the character's part count changes | Never compare child counts per frame; rebind on the slow tick |
| Animated gradient gets faster with players | Global angle advanced per target | Advance once per frame |
| ESP breaks after a cutscene or spectate | `CurrentCamera` replaced; old camera still used | Listen to `GetPropertyChangedSignal("CurrentCamera")` |
| Teammates shown | Team check missing, or game uses its own teams | `Adapter.IsEnemy` reads the game's team |
| GUI ESP text overlaps itself | `UIListLayout` with `AutomaticSize` fighting the box size | Compute text positions, no layouts |

## Debug Overlay

A temporary counter, removed before shipping:

```lua
local debugText = Drawing.new("Text")
debugText.Position, debugText.Size, debugText.Outline, debugText.Visible = Vector2.new(10, 40), 13, true, true
-- on the slow tick
local active, shown = 0, 0
for _, t in targets do
	if t.Active then active += 1 end
	if t.Shown then shown += 1 end
end
debugText.Text = string.format("targets %d  active %d  shown %d", #targets, active, shown)
```

`targets` larger than the server: removal is broken. `active` 0 with players around: bind or the Adapter fails. `shown` 0 with active targets: projection, culling or `Visible` is wrong.

## Checklist

- [ ] Reproduced with one target, fixed, verified after respawn, leave and rejoin, re-execute.
- [ ] One writer per property.
- [ ] No `task.wait()` added as a fix.
- [ ] Debug overlay removed.
