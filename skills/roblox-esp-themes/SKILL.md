---
name: roblox-esp-themes
description: Visual themes for a Roblox / Luau ESP. Ten ready presets (clean, minimal, classic, high contrast, colorblind-safe, pastel, night, daylight, team colors, retro) as partial settings tables applied with ESP.Configure, how to write a new theme that stays readable, which keys a theme may and may not touch, switching themes live without rebuilding, theme pickers in a UI, per-map auto themes, and custom user themes saved to file. Use when the user wants ESP themes, presets, color schemes, a theme dropdown, a look for a specific game or map, or a colorblind or high-contrast mode. Also for French requests like « thèmes ESP », « couleurs de l'ESP », « mode daltonien ».
---

# Roblox ESP Themes

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Tell me the game or the look you want, and I'll give the ESP a theme that stays readable.

Otherwise, start on the request.

## What a Theme Is

A theme is a **partial settings table** that changes how the ESP looks, applied with `ESP.Configure(theme)` (roblox-esp-architecture). It names only the keys it changes; everything else keeps the player's value.

The ten presets are in [references/themes.lua](references/themes.lua):

| Theme | For |
| --- | --- |
| `Clean` | The default: neutral boxes, soft accent, readable text |
| `Minimal` | Least on screen: corners, thin bar, small text, quick fades |
| `Classic` | White boxes with dark fill, the look players expect |
| `HighContrast` | Any map, any eyes: yellow boxes, thick bar, bigger text |
| `ColorblindSafe` | Red-green color blindness: blue to orange instead of green to red |
| `Pastel` | Bright, colorful maps |
| `Night` | Dark maps: dimmed whites that do not glare |
| `Daylight` | Snow, sand, bright skies: dark boxes |
| `Team` | Team games: box color from the player's team |
| `Retro` | Monospace text, green corners |

## Hard Rules

1. **A theme changes looks, never behavior.** Colors, fonts, sizes, box style, thickness, transparency, fades. Never `Enabled` flags of features, `TeamCheck`, `MaxDistance`, `VisibleCheck.Enabled`, keybinds or anything that changes what the player sees *through* walls. Switching theme must never turn a feature on or off. (`UseTeamColor` is allowed: it only changes a color.)
2. **Every theme passes the readability tests** of roblox-esp-unslop: outlined text 12 px or more, the box visible on bright and dark maps, health readable at a glance.
3. **One accent per theme.** State colors (visible, hidden, health) are not accents.
4. **Health must read without color** too: the bar's height carries the value; color only reinforces it.
5. **Applying a theme costs nothing per frame.** It writes settings; the slow tick picks them up through the compare cache within 100 ms. No rebuild, no recreation of drawings.

## Applying

```lua
local Themes = loadstring(game:HttpGet(themesUrl))()
ESP.Configure(Themes.Clean)
```

Switching later is the same call. Because a theme is partial, apply a base first when switching between themes that touch different keys, or a key set by the old theme stays:

```lua
local function setTheme(name)
	ESP.Configure(Themes.Clean)       -- reset every look key to the base
	if name ~= "Clean" then ESP.Configure(Themes[name]) end
end
```

## Writing a Theme

```lua
Themes.MyGame = {
	Box = { Style = "Full", Color = Color3.fromRGB(230, 230, 230), Outline = true },
	HealthBar = { Full = Color3.fromRGB(110, 220, 100), Empty = Color3.fromRGB(220, 70, 70) },
	Name = { Color = Color3.fromRGB(255, 255, 255) },
	Chams = { Fill = Color3.fromRGB(255, 120, 60), FillTransparency = 0.65 },
}
```

Checklist for a new theme:

- [ ] Only look keys.
- [ ] Box color has contrast against the game's most common background (test on the brightest and darkest spots of the map).
- [ ] Box outline on unless the box is dark.
- [ ] Text 12 to 15 px, outlined, secondary text dimmer than names.
- [ ] Health colors distinguishable for red-green color blindness, or the `ColorblindSafe` variant offered.
- [ ] Chams fill transparency 0.5 or more (the player must stay visible inside).
- [ ] One accent.

## Key Reference

Keys a theme may set, from the reference ESP's settings:

| Group | Keys |
| --- | --- |
| `Box` | `Style`, `Color`, `Outline`, `WidthRatio`, `CornerRatio`, `Fill.Enabled`, `Fill.Color`, `Fill.Transparency` |
| `HealthBar` | `Width`, `Full`, `Empty` |
| `Name`, `Distance`, `Weapon` | `Color` (and `Distance.Unit` if the theme is about format) |
| `Tracer` | `Color`, `Thickness`, `Origin` |
| `Chams` | `Fill`, `FillTransparency`, `Outline`, `OutlineTransparency`, `AlwaysOnTop` |
| `VisibleCheck` | `Visible`, `Hidden` (colors only) |
| `Text` | `Font`, `Size` |
| `Fade` | `Duration`, `DistanceStart`, `MinOpacity` |
| root | `UseTeamColor` |

`Box.Fill.Enabled` is a look (a background behind the box), so a theme may set it; `Box.Enabled` is a feature, so it may not.

## Theme Picker in a UI

```lua
Section:CreateDropdown({
	Name = "Theme",
	Options = Themes.Order,
	Default = "Clean",
	Callback = function(name) setTheme(name) end,
})
```

- Show the theme names as they are; no emoji, no "(BEST)".
- After a theme is applied, the individual color pickers must show the new values: re-read `ESP.Settings` into the pickers, or the next picker change writes the old color back.
- A "Custom" entry appears when the player edits a color after picking a theme.

## Custom Themes Saved to File

Only looks are saved, as plain numbers (Color3 is not JSON):

```lua
local LOOK_GROUPS = { "Box", "HealthBar", "Name", "Distance", "Weapon", "Tracer", "Chams", "VisibleCheck", "Text", "Fade" }
```

Serialize with the helpers of roblox-esp-config (Color3 saved as `{ r, g, b }` from 0 to 255), keep only the keys of the table above, and load with `ESP.Configure`.

## Per-map or Per-game Themes

```lua
local byPlace = { [1234567890] = "Night", [9876543210] = "Daylight" }   -- your own PlaceIds
local name = byPlace[game.PlaceId]
if name then setTheme(name) end
```

For maps with a day and night cycle, check `Lighting.ClockTime` on a slow timer (every 10 seconds, not per frame) and switch between `Daylight` and `Night` with hysteresis (switch at 7 and 18, not at one threshold, so it never flips back and forth).

## Theme Slop to Avoid

- Rainbow or cycling "themes". A theme is a fixed palette.
- "Neon" themes with glow on every element.
- Saturated pure colors (`255, 0, 255`) for boxes.
- Themes that differ only by accent: offer one theme with an accent color picker instead.
- More than ~10 themes: each must have a reason to exist (a map type, a need, a style).
