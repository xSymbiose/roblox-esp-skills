# Highlight Chams (the default)

Part of [roblox-esp-chams](../SKILL.md). The reference ESP implements this in `chamsPass` and `applyAlpha` ([esp-template.lua](../../roblox-esp-architecture/references/esp-template.lua)). Engine facts: [engine-facts.md](../../roblox-esp-performance/references/engine-facts.md).

## Vocabulary

| Term | Meaning |
| --- | --- |
| Chams | The model drawn in a flat color, usually through walls |
| Fill | The color over the model's surfaces (`FillColor`, `FillTransparency`) |
| Outline | The silhouette line around it (`OutlineColor`, `OutlineTransparency`); fixed width, set by the engine |
| Through walls | `DepthMode = AlwaysOnTop`: drawn over everything |
| Visible only | `DepthMode = Occluded`: drawn only where the model is visible; a free visibility cue |
| Dual chams | Two looks for the same target: one when visible, one when hidden |
| Glow | Chams with a soft, light fill and a bright outline; reads as a glow on dark maps |
| Cap | How many targets get chams at once, nearest first |

## The Engine Rules (Highlight docs)

- **255 Highlights per client** are rendered; past that they are silently ignored. **Disabled highlights still use a slot**, and the game's own highlights count too.
- Property changes are cheap. **Adding or removing a Highlight can cause a spike**, and the first one rendered can cost up to 1 ms of GPU on mobile.
- Disabled or fully transparent highlights cost nothing to render.
- A Highlight with no `Adornee` adorns its parent: always set `Adornee` explicitly.

What that means for an ESP:

1. **One Highlight per target, created with the record, destroyed with it.** On respawn only `Adornee` changes.
2. **Parent it to your hidden folder** (`gethui()`), never to the character: a character's children die with it at every respawn.
3. **A design cap** (31 by default in the template, never above 255 minus the game's own), **ranked nearest first on the slow tick**. The others get `Enabled = false`.
4. **Every property through the compare cache**, on the slow tick: an unchanged color costs one table lookup.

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

Reuse `ranked` (no table per tick). `byDistance` is a named function (no closure per tick).

## Looks

| Look | Settings |
| --- | --- |
| Classic through-wall | `AlwaysOnTop`, fill 0.5 to 0.7 transparent, outline 0 to 0.2 |
| Outline only | `FillTransparency = 1`, outline 0 |
| Fill only | `OutlineTransparency = 1` |
| Glow | Light fill (0.75 to 0.85), outline 0, both the same hue; dark maps |
| Visible only | `Occluded`: shows where the model is actually seen |
| Ghost | Fill 0.85, outline 0.6: present but quiet, for teammates |

Pick one accent color for enemies (roblox-esp-unslop). Teammates, when shown, get a cool muted color, never the enemy color.

## Dual Chams (visible vs hidden)

Two ways, by cost:

1. **Color swap from the visible check** (cheap, one Highlight): the slow tick's raycast sets `t.IsVisible`; the fill color is `Visible` or `Hidden`. Round-robin the raycasts (`RaysPerTick`), so a big server stays cheap. One tick of latency, invisible in practice.
2. **Two Highlights per target** (exact, per pixel): an `Occluded` one in the visible color over an `AlwaysOnTop` one in the hidden color. Doubles the slot count: only for the nearest few (≤ 15).

## Breathing

One sine per frame (`0.5 + 0.5 * math.sin(clock * speed)`), at 30 Hz at most, written to the **enabled** highlights only, through the compare cache, and quantized to 0.05 steps so most frames write nothing.

## Colors by State

Decide the color on the slow tick, in one place:

| Source | Color |
| --- | --- |
| Visible check on | `Visible` / `Hidden` |
| `UseTeamColor` | `Player.TeamColor.Color` |
| Category (`Adapter.GetCategory`) | `Enemy`, `Team`, `Friend`, `NPC` colors |
| Otherwise | the theme's chams color |

Low health tint, if wanted: lerp toward the theme's danger color below 30 %, quantized.

## Fades

Chams follow the target's opacity (`AppliedAlpha`): `transparency = 1 - (1 - base) * alpha`, written only when alpha changes. On death the body fades with the box and is then disabled; on leave the highlight fades at the last pose, then the record (and its highlight) is destroyed.

## Past the Limit: Adornment Chams

When more targets need a through-wall cue than the cap allows:

| Adornment | Use |
| --- | --- |
| `BoxHandleAdornment` | Body volume from cached extents; see roblox-esp-boxes |
| `SphereHandleAdornment` (`Radius`) | A dot on the head, items, objectives |
| `CylinderHandleAdornment` (`Height`, `Radius`) | Pillars on objectives, ground rings |

- `AlwaysOnTop = true` (works while `Shading = Default`; `XRay` / `XRayShaded` are the newer through-geometry modes), `ZIndex` 0 to 10, `AdornCullingMode = Never`.
- `Transparency`: 0 visible, 1 invisible (the opposite of Drawing).
- No limit like Highlight's, but each is an instance: create once, toggle `Visible`, destroy with the target.

Typical split: Highlight chams for the nearest 31, a head sphere or box adornment for the rest.

## Mobile

- The first rendered Highlight is the expensive one on mobile GPUs; the rest are cheap. Still lower the cap (15) on touch devices.
- Never rebuild highlights on a settings change: write the properties.

## Debug

| Symptom | Cause |
| --- | --- |
| Chams stop after N players | The 255 limit, with the game's highlights and disabled ones counted; or the design cap working as intended |
| Chams on the wrong model or on the folder | `Adornee` not set; a Highlight adorns its parent by default |
| Chams gone after respawn | Highlight parented to the character |
| Spike when someone joins | Creating highlights in a burst; create one per new record, never recreate all |
| Chams stay on dead players | Disable on the death fade's end (`Active = false` → `Enabled = false` next tick) |

## Tested in Game

Live server, Potassium: one Highlight per target in the `gethui()` folder (counted: one per record), nearest-first cap, through-wall fill and outline readable on the baseplate, death and leave fades applied to fill and outline, all highlights destroyed on unload (counted 0 after).

## Checklist

- [ ] One Highlight per target, in the hidden folder, `Adornee` set, destroyed with the record.
- [ ] Capped below 255 minus the game's own, ranked nearest first on the slow tick.
- [ ] `Enabled` toggled, never created and destroyed per tick.
- [ ] Properties through the compare cache; colors decided in one place.
- [ ] Fades through `AppliedAlpha`; disabled after a death fade.
- [ ] Adornments for targets past the cap, if needed.
