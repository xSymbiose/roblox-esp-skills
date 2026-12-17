---
name: roblox-esp-pixel
description: Pixel-perfect rendering for a Roblox / Luau ESP. Pixel snapping on one grid, edges rounded then sizes derived, symmetric boxes around a whole-pixel center, exact inline and outline geometry for Drawing and GUI, 1px strokes that stay crisp, health bars and corner arms that never drift by a pixel, text baselines and centering, snaplines and skeleton lines, temporal stability (no 1px jitter when a target moves slowly), safe insets, GUI inset and scale traps, and a pixel test harness to check it zoomed in. Use when an ESP looks blurry, soft, jittery, off by one, misaligned between box, bar and text, uneven in stroke width, or whenever the user asks for a crisp, clean, pixel-perfect ESP. Also for French requests like « ESP pixel perfect », « box floues », « l'ESP tremble d'un pixel ».
---

# Roblox ESP Pixel

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Show me the ESP or a zoomed screenshot, and I'll put every line on the pixel grid.

Otherwise, start on the request.

## Why It Matters

An ESP is mostly 1px lines on top of a moving 3D scene. A 1px line on a half pixel is rendered as two half-bright pixels: it looks soft, grey instead of white, and it shimmers as the target moves. A box whose width is rounded separately from its position grows and shrinks by a pixel every few frames. A health bar one pixel taller than the box, a name one pixel off center, an outline thicker on one side: each is small, together they are what makes an ESP look cheap. The fix is not effort per element, it is **one pixel grid and a few rules every element follows**.

## Vocabulary

| Term | Meaning |
| --- | --- |
| Pixel grid | Whole-pixel coordinates of the viewport. Every edge an ESP draws lands on it. |
| Pixel snapping | Rounding a coordinate to the grid: `math.floor(v + 0.5)`. |
| Subpixel | A coordinate between two grid lines; renders anti-aliased (soft). |
| Inline | The colored 1px line of a box. |
| Outline | The black line around the inline, 1px on each side. |
| Stroke alignment | Where a stroke sits relative to its rect: inside, centered, outside. |
| Padding | Space between the box and an element (bar, text): fixed whole pixels. |
| Jitter | A size or position flipping by 1px between frames while the target barely moves. |
| Baseline | The line text sits on; here, the top edge of a Drawing `Text`. |

The full ESP glossary is in [roblox-esp-unslop/references/glossary.md](../roblox-esp-unslop/references/glossary.md).

## Hard Rules

1. **Snap once, at the end.** Do every calculation in floats (projection, ratios, offsets), then snap. Never snap an intermediate value and keep computing from it.
2. **Snap edges, derive sizes.** `top = snap(top.Y)`, `bottom = snap(bottom.Y)`, `h = bottom - top`. Never `snap(height)` separately from `snap(y)`: the two roundings disagree and the bottom edge jitters.
3. **One center for everything.** Snap the box center `cx` once; the box is `cx - halfW` to `cx + halfW` with an integer `halfW`, so its width is always even and it is symmetric. Name, distance and weapon are centered on the same `cx`; snaplines end at it.
4. **Whole-pixel paddings and thicknesses.** Paddings (2, 3, 4 px), bar width (2 px), outline (1 px), arm minimum (2 px): integers, never ratios of the box.
5. **Odd stroke widths for centered strokes.** A Drawing `Square` stroke is centered on the rect edge: thickness 1 inline with thickness 3 outline gives exactly 1px of black on each side. Even thicknesses (2) straddle the grid and blur.
6. **Elements derive from the snapped box and its stroke edge.** With `edge` = pixels from the rect to the outline's outer pixel (1 for the default 1-3-1 stroke), the health bar background spans exactly the outline's rows, `y - edge` to `y + h - 1 + edge`; text sits 1 px past the outline. Nothing re-projects or re-rounds from the 3D position.
7. **Minimum sizes.** `h >= 4`, `halfW >= 2`, arms `>= 2`: a far target is a small clean box, never a smeared dot.
8. **No scale between the ESP and the viewport.** ScreenGui with `IgnoreGuiInset = true` (which sets `ScreenInsets` to `DeviceSafeInsets`, the same space `WorldToViewportPoint` and `ViewportSize` use), no `UIScale` ancestor, no `AutomaticSize`, no `AnchorPoint` other than what you computed for.
9. **Verify zoomed.** Check with the pixel test harness and a zoomed screenshot. "Looks fine" at 100 % is not a check.

## Measured on Drawing

Measured in a live server (Potassium, 1920×1009) with the lossless capture and the audit below. Re-measure on any other executor before trusting these numbers:

| Fact | Measured |
| --- | --- |
| `Square` at integer `Position (x, y)`, `Size (w, h)`, `Thickness 1` | Covers columns `x .. x + w - 1` and rows `y .. y + h - 1`: exactly `w` × `h` pixels |
| Stroke centering | A stroke of thickness `n` (odd) is centered on that 1 px ring: `Thickness 3` covers `x - 1 .. x + 1` |
| Odd thicknesses 1, 3, 5 | Crisp: every pixel pure color or pure black |
| Even thicknesses 2, 4 | Soft: the outer pixels are half-blended (gray instead of black, dull color) |
| `Position` at `x + 0.5` | The 1 px stroke spreads over 2 pixels at half intensity: dull color, gray outline. The executor does not snap for you |
| `Position` at `x + 0.3` / `y + 0.7` | Blended on every edge |
| Filled `Square` | Covers exactly `x .. x + w - 1` |
| ScreenGui `IgnoreGuiInset = true` frame at offset `(600, 600)` | Lands on the same pixel as a Drawing at `(600, 600)` |
| That frame's `AbsolutePosition` | `(600, 542)`: it excludes the 58 px top bar even with `IgnoreGuiInset` on; never feed it back into Drawing coordinates |
| `InputObject.Position` vs `GetMouseLocation()` | 58 px apart in Y: input positions exclude the top bar, Drawing and `GetMouseLocation` include it |

So: round every coordinate yourself, use odd thicknesses only, and the last pixel of a box of size `w` is `x + w - 1` (corner arms and anything placed on the right or bottom edge start there, not at `x + w`).

## Stroke Weights: Making the Box or Its Outline Thicker

Users ask for "a bolder box" or "a thicker black outline". Expose two settings and derive everything else:

| Setting | Meaning | Allowed |
| --- | --- | --- |
| `Box.Thickness` | Inline stroke, px | Odd: 1 or 3 (an even value is bumped to the next odd one) |
| `Box.OutlineWidth` | Black keyline on **each** side of the inline, px | 0 (off), 1 or 2 |

```lua
local inline = Thickness % 2 == 1 and Thickness or Thickness + 1
local side = Outline and OutlineWidth or 0
local outline = inline + side * 2          -- the black Square's Thickness: always odd too
local edge = (inline - 1) / 2 + side       -- px from the rect to the outline's outer pixel
```

| Look | Inline | OutlineWidth | Outline Thickness | Edge |
| --- | --- | --- | --- | --- |
| Default (1-3-1) | 1 | 1 | 3 | 1 |
| Heavy keyline | 1 | 2 | 5 | 2 |
| Bold | 3 | 1 | 5 | 2 |
| Bold, heavy keyline | 3 | 2 | 7 | 3 |
| No outline | 1 | 0 | n/a | 0 |

Everything around the box moves with `edge`, so gutters stay 1 px at every weight:

```lua
-- health bar background: as tall as the outline, 1 px gutter
local backX, backY, backH = x - edge - 1 - (barW + 2), y - edge, h + edge * 2
local fillMax = backH - 2
local fillH = snap(fillMax * hp)
square(back, backX, backY, barW + 2, backH)
square(fill, backX + 1, backY + 1 + fillMax - fillH, barW, fillH)
-- name above, texts below, flags to the right
name.Position = Vector2.new(cx, y - edge - 1 - textSize)
below = y + h + edge + 1
flags.Position = Vector2.new(x + w + edge + 2, y - edge)
```

Corner arms take `Thickness = inline` and outline lines `Thickness = outline`, extended `side` px past both ends. The reference ESP does all of this (`strokeWidths`, `Kit.StrokeWidths`, `frame.Edge`).

## Snapping the Box

```lua
local function snap(v) return math.floor(v + 0.5) end

-- after projecting the head top and the feet (roblox-esp-math)
local y = snap(top.Y)
local h = math.max(snap(bottom.Y) - y, 4)
local cx = snap((top.X + bottom.X) * 0.5)
local halfW = math.max(snap(h * widthRatio * 0.5), 2)
local x, w = cx - halfW, halfW * 2
```

For a dynamic box (min / max of projected corners): `x = snap(minX)`, `right = snap(maxX)`, `w = right - x`, same for y. Then, if symmetry matters more than hugging, recenter as above.

## Inline and Outline

### Drawing

| Layer | Object | Rect | Thickness | ZIndex |
| --- | --- | --- | --- | --- |
| Outline | `Square`, black | `(x, y, w, h)` | 3 | 1 |
| Inline | `Square`, color | `(x, y, w, h)` | 1 | 2 |
| Fill (optional) | `Square`, `Filled = true` | `(x, y, w, h)` | n/a | 0 |

Same rect for inline and outline, thicknesses 1 and 3: the outline shows 1px outside and 1px inside the inline. Never offset the outline rect by hand to fake it.

Corner boxes: each arm is a `Line` from a corner, length `max(snap(side * ratio), 2)`, computed **once** for both arms of a side so all four corners match. The outline line is the same segment extended 1px past both ends, thickness 3.

Executors differ on whether a 1px `Line` between integer points lands on a pixel row or between two. Check with the harness: if axis-aligned 1px lines look 2px wide and grey, offset both ends by 0.5 on the axis perpendicular to the line, for that executor only.

### GUI

`UIStroke` has a `BorderStrokePosition` (`Outer`, `Center`, `Inner`) and a `BorderOffset`; the docs note some UIStroke properties may need the Improved UIStrokes beta, and they give no pixel geometry. Set `BorderStrokePosition = Center` to match Drawing's centered stroke, or `Inner` to keep the stroke inside the box, and verify with the harness. When exactness matters everywhere, build lines from plain frames, which render exactly their rect:

```lua
-- one 1px rectangle outline from 4 frames (BorderSizePixel = 0, BackgroundTransparency = 0)
-- top    (x, y, w, 1)        bottom (x, y + h - 1, w, 1)
-- left   (x, y, 1, h)        right  (x + w - 1, y, 1, h)
-- the black outline is the same 4 frames for the rect (x - 1, y - 1, w + 2, h + 2), 3px thick,
-- drawn under the inline
```

Put the 8 frames in one holder positioned at `(x - 1, y - 1)` and size them in offset from it: per frame you write the holder's position and the four sizes only when `w` or `h` changed.

If you use `UIStroke`, set `BorderStrokePosition` explicitly (never rely on the default), keep `StrokeSizingMode` in pixels, `LineJoinMode = Miter` for square corners, an odd thickness, and verify it with the harness once per engine version.

## Health and Armor Bars

The geometry is in "Stroke Weights" above: the background spans exactly the outline's rows at any stroke weight, 1 px of gutter from it.

- The bar's top and bottom always line up with the box's outline (the audit checks it).
- `fillH` is snapped from the fill's full height, so a full bar is exactly full and an empty bar is 0, never 1px of leftover.
- Gradient bars (GUI): move the gradient's `Offset` from the snapped ratio `fillH / h`, not from the raw health.
- Horizontal (armor) bars under the box use the same rules on the other axis.

## Text

- **Position is integer**: `(cx, y - size - 2)` for the name, `(cx, y + h + 2)` then `+ size` per line below. Drawing text `Position.Y` is the top of the line.
- **Centering**: Drawing `Center = true` centers on `Position.X`; a text of odd pixel width ends up half a pixel off. When it matters (small fonts), read `TextBounds` on the slow tick and use `cx - snap(bounds.X / 2)` with `Center = false`.
- **Outline adds 1px around glyphs**: count it in the gap (2px gap visually becomes 1px between outline and box inline; keep 2 or 3).
- **One text size per role**, integers. Changing size per distance makes text swim; fade it instead (roblox-esp-elements, "Fades").
- **Pixel fonts** only at their design size (or integer multiples). Scaled pixel fonts blur.

## Snaplines and Skeleton

- Snap both endpoints. The snapline origin (bottom center, screen center, mouse) is snapped once per frame.
- Diagonal lines are always anti-aliased: that is correct, not a bug. Keep them 1px, and do not outline skeleton lines by default (an outlined diagonal reads as a smear at small sizes).
- GUI renderer: rotated frames blur at every angle. `Path2D` (a GuiBase placed under a GuiObject, `Thickness` in pixels, `Color3`, `ZIndex`, points set with `SetControlPoints({ Path2DControlPoint.new(UDim2.fromOffset(x1, y1)), Path2DControlPoint.new(UDim2.fromOffset(x2, y2)) })`) draws real lines and is the cleaner GUI option. Set control points only when an endpoint changed.

## Temporal Stability

Rounding can flip a value by 1px between frames when the target moves very slowly or the camera breathes (idle sway, head bob). On a static target this reads as the box "breathing".

```lua
-- per target, keep the last snapped height and only change it on a real move
local raw = bottom.Y - top.Y
if math.abs(raw - (t.LastRawH or raw)) >= 0.75 or not t.H then
	t.H, t.LastRawH = math.max(snap(raw), 4), raw
end
local h = t.H
```

- Apply this hysteresis to the **size** only (height, then width derived from it). Positions must follow the target exactly or the box lags.
- With symmetric boxes the width is derived from the height, so it never jitters on its own.

## Traps That Shift Pixels

| Trap | Effect | Fix |
| --- | --- | --- |
| `IgnoreGuiInset = false` with viewport points | Everything one top-bar height too low | `IgnoreGuiInset = true` |
| `ScreenInsets = None` or `CoreUISafeInsets` with viewport points | Shifted by the notch (None) or the top bar (CoreUISafeInsets) on some devices only | `IgnoreGuiInset = true` and `ScreenInsets = DeviceSafeInsets`: the viewport is the device safe area |
| `UIScale` on the holder or an ancestor | Box size and position scaled off the grid | No scale; compute in viewport pixels |
| `AnchorPoint` left at 0.5 on a frame you position by its corner | Element shifted by half its size | Set the anchor you compute for, once |
| `AutomaticSize` / `UIListLayout` around text | Text moves a pixel when another line changes | Positions computed by hand |
| Rounding `width` and `x` separately | Right edge jitters | Snap edges, derive size; or symmetric halves |
| Even stroke thickness | Soft 2px lines | Odd thicknesses for centered strokes |
| Outline drawn above the inline | Inline looks thinner, color dull | Outline lower `ZIndex` than inline |
| Text size from a float (`size * scale`) | Blurry glyphs | Integer sizes |
| `Transparency` treated as transparency on Drawing | Elements dimmer than intended | Drawing `Transparency` is opacity |

## Pixel Audit (lossless, automatic)

Never judge pixels on a shared screenshot: JPEG turns every black edge gray. Two scripts, run on the PC with the game window restored (it can stay behind other windows):

```powershell
python skills/roblox-esp-pixel/scripts/capture.py shot.png
python skills/roblox-esp-pixel/scripts/pixel-audit.py shot.png --marked marked.png
```

1. Give the box inline a key color nothing else uses (`Box.Color = Color3.fromRGB(255, 0, 255)`), chams and fill off.
2. `capture.py` reads the window with `PrintWindow` (works when it is covered) into a PNG.
3. `pixel-audit.py` finds every box in the key color and checks, per box: every stroke pixel exactly the key color (no gap, no blended pixel), the bands just outside and inside pure black `(0, 0, 0)`, no stray key pixels (doubled or thick edge), left side = right side and top = bottom in pixels, corner arms all the same length, and the health bar background flush with the outline. Thicker strokes: `--inline 3 --outline 2`.
4. `--marked` paints every failing pixel red for a zoomed look. Exit code 1 on any failure; overlapping boxes and boxes on the screen edge are skipped, not failed.

Validated against deliberately bad boxes: half-pixel positions and fractional sizes fail with "blended" and "not pure black (brightest 127)"; the reference ESP's boxes pass.

## Pixel Test Harness

[scripts/pixel-test.lua](scripts/pixel-test.lua) draws reference shapes at fixed whole-pixel positions in the top-left of the screen: an inline and outline box, a corner box, a health bar at 100, 50 and 0 %, centered text over a 1px center marker, horizontal, vertical and diagonal 1px lines, with and without the 0.5 offset. Take a screenshot and zoom to 400 % or more:

- Every axis-aligned 1px line must be exactly 1 pixel wide, fully colored, no grey neighbors.
- The outline shows exactly 1px black on both sides of the inline, on all four sides.
- The bar background is flush with the box outline top and bottom; the empty bar shows no fill pixel.
- The name's center marker is under the middle of the text.
- Note which line variant (integer or +0.5) is crisp on this executor.

Run it on each executor you support, and once with the GUI fallback (`drawing-gui.lua`) loaded.

## Checklist

- [ ] One snap per coordinate, at the end; edges snapped and sizes derived.
- [ ] Symmetric box around one snapped center; every element uses that center and that box.
- [ ] Integer paddings, thicknesses and text sizes; odd stroke widths.
- [ ] Outline under inline, same rect, thickness 3 vs 1.
- [ ] Bar flush with the box outline; fill snapped from the box height.
- [ ] Size hysteresis against jitter on slow targets.
- [ ] Holder: `IgnoreGuiInset = true`, `ScreenInsets = DeviceSafeInsets`, no `UIScale`, no layouts.
- [ ] Checked zoomed with the pixel test harness on each executor.
