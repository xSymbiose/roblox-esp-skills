---
name: roblox-esp-unslop
description: Make a Roblox / Luau ESP look designed instead of generated. Readable outlined text at the right size, one accent plus state colors, thin boxes, health colors read at a glance, a calm text stack, distance fade instead of popping, sensible defaults, no rainbow, glow, emoji or clutter at range. Use when an ESP looks cheap, noisy, hard to read or AI-made, or when choosing default colors, fonts, sizes and which elements start on.
---

# Roblox ESP Unslop

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Show me the ESP or a screenshot, and I'll make it clean and readable.

Otherwise, start on the request.

## The Goal

An ESP is read in a fraction of a second, mid-fight, over any background, and each pixel of it competes with the game. A good ESP shows the least that answers where the target is, how far, how hurt and with what weapon, and nothing else.

## Vocabulary

Use the words ESP designers use ([references/glossary.md](references/glossary.md)): inline, outline, fill, chams, snaplines, OOF arrows, flags, text stack, render distance, dormant, visual hierarchy, secondary text, accent. Settings and UI labels use the same words.

## Visual Hierarchy

The eye should read the **box** first (where), then the name (who), then the health bar (how hurt), then the secondary text (distance, weapon, flags). Each step is quieter than the one before it. The name is brighter and larger than the distance, and the distance brighter than the flags. Chams and snaplines sit outside this order. They are emphasis, and off by default.

## Signs of a Slop ESP

| Sign | Why it hurts | Instead |
| --- | --- | --- |
| Rainbow or cycling colors | Carries no meaning, pulls the eye constantly | Fixed colors; color means state |
| Glow on every box | Blurs the edge, doubles cost | Thin box with a 1 px black outline |
| Every element on by default | A wall of lines in a full server | Box, health bar, name, distance on; tracers, skeleton, flags off |
| Snaplines to everyone from screen bottom | The screen fills with lines | Off by default; if on, thin, faint, nearest only |
| Thick boxes (2 to 3 px colored) | Hides the player you are looking at | 1 px color, 1 px outline each side |
| Text without outline | Unreadable on bright maps | Outline always on |
| Text 8 to 10 px in a normal font | Unreadable at 1080p | 12 to 14 px (pixel fonts can be smaller) |
| Emoji and symbols in labels (`💀`, `⚔`, `»`) | Inconsistent rendering, noise | Words, or nothing |
| `[E] Name [120m] [AK-47] [100HP]` on one line | A sentence to parse per target | Name above; distance and weapon below, one per line |
| Capitals everywhere (`PLAYERNAME 120 STUDS`) | Shouts, takes more width | Lowercase or as-is; numbers plain |
| Pure red / green / blue on everything | Harsh, poor contrast with each other | Softened colors (see palette) |
| Fill at 50 % opacity | Hides the target | No fill, or 15 to 25 % opacity dark fill |
| Elements popping at max distance | Visual noise at the range edge | Fade over the last 20 to 30 % of the range |
| Health text always shown | Clutter at full health | Only when damaged |
| Different fonts per element | Looks assembled | One font, two sizes at most |

## Default Palette

| Role | Color |
| --- | --- |
| Box, tracer (neutral) | `235, 235, 235` |
| Accent (chams fill, one highlight) | one color only, for example `235, 90, 120` |
| Visible | `120, 230, 90` |
| Hidden / behind wall | the neutral color, or `235, 235, 235` |
| Friend | `110, 180, 255` |
| Health full → empty | `120, 230, 90` → `230, 200, 70` → `230, 70, 70` |
| Secondary text (distance, weapon) | `190, 190, 190` |
| Outline | `0, 0, 0` |

Use one accent. State colors (visible, friend, team) replace the neutral color. They never add a second outline or a glow.

## Contrast

`Color3` has `GetLuminance()`, `GetContrastRatio(other)` (1 to 21) and `GetContrastingColor(...)`, all documented. Use them to validate a theme. The name color should stay readable against black (the text outline) and against a mid-grey scene. Use `GetContrastingColor` for text drawn over a colored fill or a health bar.

## Typography

- One font. With Drawing, `Plex` (2) reads best at small sizes. With GUI, a plain sans or one pixel font.
- Name at 13 px, secondary text at 12 to 13 px. Never `TextScaled`.
- Show the display name by default, the username as an option.
- Distance as `120 studs` or `34m`, without brackets or decimals.
- The weapon is the tool name as the game shows it. When there is none, show nothing.
- Lowercase is an option, not a default. Never all caps.

## Layout

- The name sits centered above the box, with a 2 px gap.
- The health bar sits 3 px left of the box, at the same height, on a black background 1 px larger.
- Distance, then weapon, centered below the box, one line each, with no gap left for an empty line.
- Flags go right of the box, top aligned, one per line, small and in the secondary color.
- Nothing overlaps the box itself except the fill.

## Range and Density

- Fade over the last 20 to 30 % of `MaxDistance`, down to a minimum opacity of 0.15. Never pop.
- Past about 60 % of the range, hide secondary text and keep the box and name.
- Skeleton, flags and look lines show only within a short range.
- In big servers, limit tracers and arrows to the nearest few.

## Defaults That Ship

```lua
Box = { Enabled = true, Style = "Full", Outline = true, Fill = { Enabled = false } }
HealthBar = { Enabled = true }
Name = { Enabled = true, UseDisplayName = true }
Distance = { Enabled = true }
Weapon = { Enabled = true }
Tracer = { Enabled = false }
Skeleton = { Enabled = false }
Chams = { Enabled = false }    -- strong effect, the player opts in
```

## UI Labels for ESP Settings

- Name the feature, not the order: "Boxes", "Box style", "Health bar", not "Enable boxes".
- Group them as Players (box, health, name, distance, weapon), Visuals (chams, tracers, skeleton), Filters (team check, max distance, visible check) and Colors.
- Sentence case. No `[NEW]`, no `OP`, no emoji in section titles.

## Five Tests

| Test | Question |
| --- | --- |
| Screenshot | On a bright map and a dark map, can you read each name at 100 studs? |
| Crowd | With 20 players on screen, can you still see the players behind the boxes? |
| Glance | In half a second, can you tell who is hurt and who is close? |
| Calm | Standing still, does anything move or change color by itself? It should not |
| Defaults | A new user runs it with no settings changed. Does it look finished? |

## Checklist

- [ ] One font, an outline on all text, 12 to 14 px
- [ ] One accent; color only means state
- [ ] 1 px boxes with a 1 px outline; no glow by default; fill off or faint
- [ ] Text stack one item per line, empty lines skipped, no brackets or separators
- [ ] Fade near max distance; density reduced at range
- [ ] Defaults: box, health, name, distance, weapon on; the rest opt-in
