# Designed Chams: Presets and Tuning

For [viewport-chams.lua](../../roblox-esp-architecture/references/extensions/viewport-chams.lua). The presets live in [chams-themes.lua](../../roblox-esp-architecture/references/extensions/chams-themes.lua), and each one is a `ViewportChams` patch for `ESP.Configure`.

```lua
local Presets = loadstring(game:HttpGet(themesUrl))()
ESP.Configure(Presets.Lava)                                         -- as is
ESP.Configure(Presets.With(Presets.Lava, { TextureSpeed = Vector2.new(0.1, 0.7) }))  -- a slower lava
for _, name in Presets.Order do print(name) end                     -- for a dropdown
```

A preset sets each look field, and the ones it leaves out take the defaults below. Switching presets never keeps a value from the previous one.

## The Presets (53)

| Preset | Pattern | Style | Colors (top → bottom) | Material | Motion |
| --- | --- | --- | --- | --- | --- |
| Lava | Marble | Gradient | molten orange → deep red | SmoothPlastic | slow rise (0.2, 1.4) |
| Inferno | Clouds | Flow | yellow → red | SmoothPlastic | fast rise (0, 2.2), colors cycle |
| Ember | Stars | Gradient | orange → near black | SmoothPlastic | drift (0.3, 0.9) |
| Ocean | Waves | Gradient | cyan → navy | SmoothPlastic | sideways roll (1.2, 0.3) |
| Abyss | Waves | TwoTone 0.35 | cyan → abyss blue | SmoothPlastic | slow roll (0.6, 0.2) |
| Frost | Cells | Gradient | white → ice blue | SmoothPlastic | barely moving (0.2, -0.3) |
| Glacier | Marble | Gradient | pale ice → steel blue | Glass | very slow (0.1, 0.2) |
| Storm | Veins | TwoTone 0.3 | yellow sparks → violet | SmoothPlastic | crackle (1.6, -0.8) |
| Arc | Veins | Flow | pink → blue | SmoothPlastic | fast diagonal (-1.2, 1.4) |
| Venom | Veins | TwoTone 0.5 | green → purple | SmoothPlastic | diagonal (-1, 1.2) |
| Toxic | Cells | Flow | acid green → dark green | SmoothPlastic | rise (0, 1.5) |
| Matrix | Veins | Solid | code green | SmoothPlastic | falling (0, -3), small tile |
| Galaxy | Stars | Gradient | violet → cyan | SmoothPlastic | drift (0.3, 0.5) |
| Nebula | Clouds | Flow | pink → indigo | SmoothPlastic | slow drift, slow cycle |
| Void | Stars | Solid | violet | SmoothPlastic | drift |
| Sunset | Marble | TwoTone 0.42 | orange → blue | SmoothPlastic | (0.5, 1) |
| Duo | none | TwoTone 0.45 | green → red | Neon | static split |
| Royal | Marble | TwoTone 0.4 | gold → purple | SmoothPlastic | (0.4, 0.6) |
| Gold | Marble | Gradient | light gold → bronze | SmoothPlastic | (0.6, 0.6) |
| Chrome | Waves | Gradient | white → steel, shaded | Glass | sideways sheen (0.8, 0) |
| Rose | Clouds | Gradient | pink → crimson | SmoothPlastic | (0.4, 0.8) |
| Ghost | none | Gradient | pale blue, rim only | ForceField | the material shimmers |
| Hologram | Waves | Solid | cyan scanlines | ForceField | scan (0, 1.5), small tile |
| Sonar | Rings | Gradient | aqua → deep teal | SmoothPlastic | ripples drift (0.8, 0.8) |
| Hypno | Rings | Flow | pink → violet | SmoothPlastic | rings rise (0, 1.6), colors cycle |
| Shockwave | Rings | TwoTone 0.4 | white → blue | SmoothPlastic | rings sweep sideways (1.5, 0) |
| Hazard | Stripes | Solid | warning yellow | SmoothPlastic | stripes slide (1.2, 0) |
| Candy | Stripes | TwoTone 0.45 | pink → sky blue | SmoothPlastic | diagonal slide (0.8, 0.8) |
| Scanner | Stripes | Gradient | green → dark green | SmoothPlastic | scan lines fall (0, -2.4) |
| Retro | Plasma | Gradient | magenta → cyan | SmoothPlastic | (0.6, 0.9) |
| Oil | Plasma | Flow | mint → violet | SmoothPlastic | slow swirl, slow cycle |
| Aurora | Plasma | Gradient | green → indigo | SmoothPlastic | curtains sweep (0.9, 0.2) |
| Blaze | Flames | Gradient | yellow → red | SmoothPlastic | flames rise (0, 2.6) |
| Hellfire | Flames | TwoTone 0.5 | orange → blood red | SmoothPlastic | fast rise (0.2, 3) |
| SoulFire | Flames | Gradient | cyan → blue | SmoothPlastic | rise (0, 2.2) |
| Cyber | Circuit | Gradient | cyan → navy | SmoothPlastic | traces drift (0.5, 0.5) |
| Mainframe | Circuit | Solid | terminal green | SmoothPlastic | falls (0, -1.2), small tile |
| Overclock | Circuit | Flow | red → amber | SmoothPlastic | sideways (1, 0), colors cycle |
| Dragon | Scales | Gradient | green → dark green | SmoothPlastic | slow rise (0, 0.4) |
| Serpent | Scales | Flow | gold → brown | SmoothPlastic | (0, 0.8), colors cycle |
| Mermaid | Scales | Gradient | aqua → violet | SmoothPlastic | drift (0.3, 0.3) |
| Magma | Cells | Gradient | orange → near black | SmoothPlastic | cracked crust (0.1, 0.6) |
| Thunder | Veins | Solid | pale blue-white | SmoothPlastic | fast crackle (2.2, -1.4) |
| Poison | Clouds | TwoTone 0.4 | acid green → purple | SmoothPlastic | (0.6, 1) |
| Bloodmoon | Marble | Gradient | red → near black | SmoothPlastic | (0.3, 0.8) |
| DeepSea | Waves | Flow | blue → abyss | SmoothPlastic | slow, slow cycle |
| Starlight | Stars | Solid | warm white | SmoothPlastic | very slow drift |
| Cosmic | Stars | Flow | pink → cyan | SmoothPlastic | drift, colors cycle |
| Emerald | Cells | Gradient | mint → deep green, shaded | Glass | barely moving |
| Lilac | Marble | Gradient | lavender → dusk violet, lilac outline | SmoothPlastic | (0.6, 0.9) |
| Amethyst | Clouds | Gradient | orchid → plum, black outline | SmoothPlastic | slow drift (0.3, 0.4) |
| Arcane | Caustics | Gradient | bright pink veins on violet, black outline | SmoothPlastic | (0.7, 0.5) |
| Flat | none | Solid | one color, matte, 75% | SmoothPlastic | none: the calm default |

## Settings

| Field | Default | What it does | Turn it |
| --- | --- | --- | --- |
| `Pattern` | `"Marble"` | The generated tile: `Marble` (warped bands: lava, gold), `Waves` (water lines), `Veins` (lightning ridges), `Clouds` (nebula), `Stars` (nebula + stars), `Cells` (ice, crust), `Rings` (ripples), `Stripes` (diagonal bands), `Plasma` (interfering waves), `Flames` (rising tongues), `Circuit` (traces and nodes), `Scales` (round scales), `Caustics` (bright veins over a colored body), `""` (flat color) | Change the material of the look |
| `Texture` | `""` | A tileable `rbxassetid://` of your own, used instead of `Pattern` | For a pattern the generators cannot make |
| `TextureStuds` | `3` | Size of one tile in studs | Smaller = finer, busier pattern; larger = bigger shapes |
| `TextureSpeed` | `(0.4, 1.2)` | Studs per second the pattern flows, `X` sideways, `Y` up | **Speed**: multiply both (×0.5 slower, ×2 faster). **Direction**: the sign (`Y < 0` flows down). **Still**: `(0, 0)` |
| `Layers` | `2` | `2` adds a 1.7× larger copy flowing the other way at 60% speed | `1` for a clean slide, `2` for churning lava or water |
| `SecondLayerOpacity` | `0.5` | Strength of that second layer | Lower = calmer |
| `Style` | `"TwoTone"` | `Solid`, `TwoTone` (hard split), `Gradient` (top to bottom), `Flow` (colors cycle along the body) | The color layout |
| `Color`, `Second` | orange, blue | Top and bottom colors (the pattern's bright parts take them; dark parts stay dark) | The theme |
| `Split` | `0.45` | `TwoTone`: where the colors meet, 0 at the head's top, 1 at the feet | 0.3 = chest, 0.5 = waist |
| `FlowSpeed` | `0.35` | `Flow`: color cycles per second | Same as speed: ×0.5, ×2 |
| `Material` | `"Neon"` | `SmoothPlastic` (exact colors under Flat lighting; every patterned preset uses it), `Neon` (bright, for flat colors), `ForceField` (bright rim shell, shimmers), `Glass` | The finish |
| `Lighting` | `"Flat"` | `Flat`: exact colors. `Shaded`: the viewport's light gives volume | `Shaded` for Chrome, Ghost |
| `Opacity` | `0.9` | How solid the chams are | 0.6 to 0.75 lets the avatar show through |
| `UseVisibility`, `HiddenColor`, `HiddenSecond` | off | Swap colors while the core's visible check says the target is hidden | Whole-target visible / hidden |
| `PoseFullHeight` | 80 | Screen height in px from which a target's pose updates every frame; below, every 2nd frame, below half every 3rd | 0 = every target every frame |
| `SmallPartsMinHeight` | 40 | Under this screen height, parts under 0.8 stud are not rendered | 0 = always render every part |
| `AnimationRate` | `60` | Pattern scroll and flow updates per second | 30 halves the writes on weak devices; below 24 the motion steps |
| `Mode` | `"Shared"` | `Shared`: one viewport, colors per part. `PerTarget`: a viewport each, split and gradient cut through the body | `PerTarget` only for 1 or 2 targets |
| `MaxTargets`, `PerTargetMax` | 40, 2 | Nearest-first caps | Raise `MaxTargets` freely in Shared; keep `PerTargetMax` low |
| `MaxDistance` | unlimited (`math.huge`) | Studs; every player by default | Set it only when asked, for example 20 for near players only |
| `Accessories` | `true` | Hats, hair and every worn item get the chams | Off for a cleaner silhouette |
| `Tools` | `true` | Held tools get the chams | Off to keep the weapon readable |
| `Outline` | off | `{ Enabled, Color, Transparency }`: a thin line around the silhouette, from a no-fill Highlight on the real character (about 1 px shows outside the body) | On for a defined, sticker-like look; black on light patterns, a tint of the color on dark ones |
| `Skin` | true | One connected skin: the pattern and the gradient run across the whole body (see the skill's "One connected skin") | `false` for plain clones: smoother flow on R6 parts, but the pattern restarts on each part |
| `HideReal` | true | Hides the real parts under the chams while they show (this client only), so no rim of the avatar's colors shows at the edges. Ignored while `Outline` is on | `false` to keep the real body drawn under the chams |
| `TimeScale` | 1 | Animation speed of every look, in real time otherwise | 0.25 for a slow-motion recording, 0 to freeze for a screenshot |
| `PatternMinHeight` | 90 | Box height in pixels under which the pattern switches to coarser tiles (1.5×, 2×, 3×) | Raise it if far targets shimmer |
| `FlatBelow` | 0 | Box height in pixels under which the target shows flat colors; 0 = never | 16 to 24 if tiny targets shimmer |

## Recipes

- For a slower animation, set `TextureSpeed = TextureSpeed * 0.5`, and `FlowSpeed * 0.5` for Flow styles.
- For a faster one, multiply by 2. Above about 3 studs per second the pattern reads as noise.
- To reverse it, negate `TextureSpeed`.
- To pause it, set `TextureSpeed = Vector2.zero` with a `Style` other than `"Flow"`.
- On weak PCs, `AnimationRate = 30` and `Layers = 1` keep it smooth.
- For a calmer look, use `Layers = 1`, `Opacity = 0.75` and `Material = "SmoothPlastic"`.
- For a brighter one, use `Material = "Neon"`, `Lighting = "Flat"` and a lighter `Color`.
- To make a new look from an existing one, patch it: `Presets.With(Presets.Storm, { Color = Color3.fromRGB(80, 255, 255), Second = Color3.fromRGB(20, 40, 120) })`.

## A New Pattern

Add a generator to `Generators` in viewport-chams.lua. It is a function `(u, v) -> brightness 0..1`, with `u` and `v` from 0 to `PERIOD` (8). Build it from `noise` and `fbm`, whose hashes wrap at `PERIOD`, so the tile repeats with no seam. Keep it under about 50 noise calls per pixel, since the 256×256 tile is generated once in the background, 16 rows per frame.

```lua
Generators.Rings = function(u, v)
	local w = fbm(u, v, 3)
	local d = math.sqrt((u - 4) ^ 2 + (v - 4) ^ 2) + w * 2
	return 0.5 + 0.5 * math.sin(d * 4)
end
```

Each term of a generator must repeat over the tile. Use `sin(k * u * 2π / PERIOD)` with an integer `k`, hashed noise (it wraps), and distances measured on the wrapped tile (`min(d, PERIOD - d)`). A term like `sqrt(u² + v²)` or `1 - v / PERIOD` leaves a seam where the tile repeats. Noise sampled at a scale `k` covers `k × PERIOD` cells, so pass that period: `fbm(u * 0.5, v * 0.5, 3, PERIOD * 0.5)`, or one per axis, `fbm(u * 1.5, v * 0.5, 4, PERIOD * 1.5, PERIOD * 0.5)`. With the default period the tile ends mid-period and the skin shows a straight line at every tile edge.

A pattern is grayscale on purpose. The colors come from the preset, so any pattern works with any theme.

## Cost Budget

The cost is the moved parts on screen. On desktop with 12 players, culling, BulkMoveTo and the small-target LOD bring 9 targets on screen to about 0.8 ms of frame time over the ESP without chams (2.9 ms against 2.1 ms). Without them the same scene costs 13.5 ms.

| Setup | Frame cost |
| --- | --- |
| Shared viewport, culled, BulkMoveTo | ~0.1 ms per target on screen; off-screen targets cost nothing |
| Before culling and BulkMoveTo | ~1.5 ms per target, on screen or not |
| PerTarget, 1 target | ~1.35 ms |
| PerTarget, 4 targets | +6 ms, visible stutter |
| Pattern scroll | one 64 KB `WritePixelsBuffer` per frame per image: the gray one plus one colored copy per color in use (MeshParts) |
| Colored copies | made once per pattern and color (colors rounded to 1/8 per channel), ~16k pixels each |
| Pattern generation | ~0.14 s once, spread over frames |
