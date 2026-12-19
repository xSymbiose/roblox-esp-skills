# Highlight Chams (the default)

Part of [roblox-esp-chams](../SKILL.md). The reference ESP implements this in `chamsPass` and `applyAlpha` ([esp-template.lua](../../roblox-esp-architecture/references/esp-template.lua)). The engine facts are in [engine-facts.md](../../roblox-esp-performance/references/engine-facts.md).

## Vocabulary

| Term | Meaning |
| --- | --- |
| Chams | The model drawn in a flat color, usually through walls |
| Fill | The color over the model's surfaces (`FillColor`, `FillTransparency`) |
| Outline | The silhouette line around it (`OutlineColor`, `OutlineTransparency`). Its width is fixed by the engine |
| Through walls | `DepthMode = AlwaysOnTop`, drawn over everything |
| Visible only | `DepthMode = Occluded`, drawn only where the model is visible. A free visibility cue |
| Dual chams | Two looks for the same target, one when visible and one when hidden |
| Glow | Chams with a soft, light fill and a bright outline. Reads as a glow on dark maps |
| Cap | How many targets get chams at once, nearest first |

## The Engine Rules (Highlight docs)

- The client renders **255 Highlights**. Past that, the rest are ignored without an error. Disabled highlights still use a slot, and the game's own highlights count too.
- Property changes are cheap. **Adding or removing a Highlight can cause a spike**, and on mobile the first one rendered can cost up to 1 ms of GPU.
- Disabled or fully transparent highlights cost nothing to render.
- A Highlight with no `Adornee` adorns its parent, so always set `Adornee` explicitly.

For an ESP, that means:

1. **One Highlight per target**, created with the record and destroyed with it. On respawn only `Adornee` changes.
2. **Parent it to your hidden folder** (`gethui()`), never to the character. A character's children die with it at each respawn.
3. **A design cap**, ranked nearest first on the slow tick. The template uses 31, and the cap never goes above 255 minus the game's own. The others get `Enabled = false`.
4. **Each property goes through the compare cache**, on the slow tick, so an unchanged color costs one table lookup.

## The Ranking Pass

```lua
-- slow tick: nearest first, cap, everything else disabled
table.clear(ranked)
for _, t in targets do
	if chams.Enabled and t.Active and t.Root and t.Distance <= Settings.MaxDistance then
		ranked[#ranked + 1] = t
	else
		set(t.Highlight, "Enabled", false)
	end
end
table.sort(ranked, byDistance)
for i, t in ranked do
	local on = i <= cap
	if on then
		set(t.Highlight, "FillColor", fillColor)
		set(t.Highlight, "FillTransparency", 1 - (1 - chams.FillTransparency) * t.AppliedAlpha)
		set(t.Highlight, "OutlineColor", outlineColor)
		set(t.Highlight, "OutlineTransparency", 1 - (1 - chams.OutlineTransparency) * t.AppliedAlpha)
		set(t.Highlight, "DepthMode", depth)
	end
	set(t.Highlight, "Enabled", on)
end
```

Reuse `ranked` so no table is made per tick, and keep `byDistance` a named function so no closure is made per tick.

## Looks

| Look | Settings |
| --- | --- |
| Classic through-wall | `AlwaysOnTop`, fill 0.5 to 0.7 transparent, outline 0 to 0.2 |
| Outline only | `FillTransparency = 1`, outline 0 |
| Fill only | `OutlineTransparency = 1` |
| Glow | Light fill (0.75 to 0.85), outline 0, both the same hue; dark maps |
| Visible only | `Occluded`: shows where the model is actually seen |
| Ghost | Fill 0.85, outline 0.6: present but quiet, for teammates |

Pick one accent color for enemies (roblox-esp-unslop). Teammates, when shown, get a cool muted color and never the enemy color.

## Dual Chams (visible vs hidden)

There are two ways, by cost.

1. **Swap the color from the visible check.** This is cheap and uses one Highlight. The slow tick's raycast sets `t.IsVisible`, and the fill color is `Visible` or `Hidden`. Round-robin the raycasts (`RaysPerTick`) so a big server stays cheap. The one tick of latency does not show in play.
2. **Two Highlights per target**, for a per-pixel cut. An `Occluded` one in the visible color sits over an `AlwaysOnTop` one in the hidden color. It doubles the slot count, so keep it for the nearest few (15 at most).

## Breathing

Compute one sine per frame (`0.5 + 0.5 * math.sin(clock * speed)`), at 30 Hz at most. Write it to the **enabled** highlights only, through the compare cache, quantized to 0.05 steps so most frames write nothing.

The template has it built in: `Chams.Animation = "Breathe"` (a slow sine) or `"Pulse"` (the sine to the 6th power: a short beat, long rests), `AnimationSpeed` in cycles per second and `AnimationDepth`, how far both transparencies rise at the low point. The wave is computed once per frame in steps of 1/40 and written only to the Highlights the ranking pass enabled, only when the step changes. Item chams (items.lua) take the item's color as fill and outline (`t.ChamsFill`, `t.ChamsOutline`), and `ESP.Flash` turns a target's chams to the flash color for its duration.

## Colors by State

Decide the color on the slow tick, in one place.

| Source | Color |
| --- | --- |
| Visible check on | `Visible` / `Hidden` |
| `UseTeamColor` | `Player.TeamColor.Color` |
| Category (`Adapter.GetCategory`) | `Enemy`, `Team`, `Friend`, `NPC` colors |
| Otherwise | the theme's chams color |

For a low health tint, lerp toward the theme's danger color below 30%, quantized.

## Fades

Chams follow the target's opacity (`AppliedAlpha`) with `transparency = 1 - (1 - base) * alpha`, written only when alpha changes. On death the body fades with the box and is then disabled. On leave the highlight fades at the last pose, then the record and its highlight are destroyed.

## Past the Limit: Adornment Chams

When more targets need a through-wall cue than the cap allows, use adornments.

| Adornment | Use |
| --- | --- |
| `BoxHandleAdornment` | Body volume from cached extents; see roblox-esp-boxes |
| `SphereHandleAdornment` (`Radius`) | A dot on the head, items, objectives |
| `CylinderHandleAdornment` (`Height`, `Radius`) | Pillars on objectives, ground rings |

- Set `AlwaysOnTop = true` (it works while `Shading = Default`, and `XRay` / `XRayShaded` are the newer through-geometry modes), `ZIndex` 0 to 10, and `AdornCullingMode = Never`.
- `Transparency` 0 is visible and 1 is invisible, the opposite of Drawing.
- Adornments have no limit like Highlight's, but each one is an instance. Create it once, toggle `Visible`, and destroy it with the target.

A typical split is Highlight chams for the nearest 31 and a head sphere or box adornment for the rest.

## Mobile

- On mobile GPUs the first rendered Highlight is the expensive one, and the rest are cheap. Still lower the cap to 15 on touch devices.
- Never rebuild highlights on a settings change. Write the properties.

## Debug

| Symptom | Cause |
| --- | --- |
| Chams stop after N players | The 255 limit, with the game's highlights and disabled ones counted; or the design cap working as intended |
| Chams on the wrong model or on the folder | `Adornee` not set; a Highlight adorns its parent by default |
| Chams gone after respawn | Highlight parented to the character |
| Spike when someone joins | Creating highlights in a burst; create one per new record, never recreate all |
| Chams stay on dead players | Disable on the death fade's end (`Active = false` → `Enabled = false` next tick) |

## Checklist

- [ ] One Highlight per target, in the hidden folder, `Adornee` set, destroyed with the record.
- [ ] Capped below 255 minus the game's own, ranked nearest first on the slow tick.
- [ ] `Enabled` toggled, never created and destroyed per tick.
- [ ] Properties through the compare cache, and colors decided in one place.
- [ ] Fades through `AppliedAlpha`, disabled after a death fade.
- [ ] No highlight left after unload.
- [ ] Adornments for targets past the cap, if needed.
