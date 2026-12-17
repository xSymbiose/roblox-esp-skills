---
name: roblox-esp-chams
description: Chams for a Roblox / Luau ESP, every system tested in a live server. Highlight chams by default (any executor) with the 255 limit and nearest-first cap; split chams that color visible and hidden body parts apart; designed chams in pure Luau through one shared ViewportFrame, with animated patterns generated in Luau (lava, ocean, lightning, galaxy, ice, flames, plasma, circuits, scales, ripples, stripes), two-tone splits, flow, ForceField rims, every head, hat and tool cloned exactly, 50 presets and a tuning guide for speed, colors, tile size, opacity, range and cost; the measured engine rules and 21 mistakes not to repeat. Use when the user wants chams, glow chams, wallhack colors, visible or hidden colors, animated or textured chams, chams themes or presets, wants to reproduce a chams look from a screenshot or script, or when chams vanish, flicker, miss players, sit wrong on heads or hats, or cost FPS. Also for French requests like « chams », « chams animés », « chams visible only », « thèmes de chams », « refaire ces chams ».
---

# Roblox ESP Chams

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Tell me the chams look you want (through walls, visible only, animated pattern, a preset, or a screenshot to reproduce), or paste the chams code to fix.

Otherwise, start on the request.

## Map of This Skill

| You need | Read |
| --- | --- |
| Which system to build | "Pick a System" below |
| Plain chams (fill, outline, through walls, visible only) | [references/highlight.md](references/highlight.md) |
| Green when visible, red when hidden | "Split Chams" below |
| Animated, textured, two-tone chams | "Designed Chams" below, then [references/presets.md](references/presets.md) |
| A preset, or changing speed, colors, size, range | [references/presets.md](references/presets.md) |
| Why something broke before | [references/mistakes.md](references/mistakes.md) |
| The code | [viewport-chams.lua](../roblox-esp-architecture/references/extensions/viewport-chams.lua), [chams-themes.lua](../roblox-esp-architecture/references/extensions/chams-themes.lua), [split-chams.lua](../roblox-esp-architecture/references/extensions/split-chams.lua) |

## Pick a System

**Default to Highlight chams**: they work on every executor. Offer the others only when the user asks for what they add, and say what they cost.

| System | Gives | Works on | Cost (measured, desktop) |
| --- | --- | --- | --- |
| Highlight (default) | Fill and outline, through walls or visible only | Every executor | ~0 (engine) |
| Split chams | Visible parts one color, hidden parts another | Every executor | 1 + parts Highlights per target, raycasts on the slow tick |
| Designed chams, Shared (default mode) | Animated patterns, two-tone, flow, rims, presets, on every player | Every executor (pure Luau) | ~0.1 ms per target on screen (culled, BulkMoveTo); off-screen targets cost nothing |
| Designed chams, PerTarget | The same, split and gradient cut through the body at any height | Every executor | ~1.35 ms per target: 1 or 2 targets only |

Rules for every system:

- **Never default to an executor-only API.** Every system here runs on any executor with the standard Roblox API and Drawing. Some executors add GPU drawing (meshes, shaders, render targets); a system built on it must detect every call it uses and fall back. Potassium v2.7.3, for one, has `Drawing.new("Shader")` without `Compile` and no `Mesh` or `RenderTarget`: scripts written for that pipeline error there on `Mesh.Vertices`.
- **One look per model.** Systems that adorn the character turn the core's Highlight chams off while they run.
- **Every player by default.** `MaxDistance` is unlimited unless the user asks for a range ("only within 20 studs" → `MaxDistance = 20`). Chams follow the target, not the box: a target past the box's range still has chams.
- **Measure, do not eyeball.** Silhouettes and placement are checked with lossless captures (roblox-esp-pixel, "Pixel Audit"), never with JPEG screenshots.

## Measured Engine Rules

Tested in a live server, lossless captures (roblox-esp-pixel, "Pixel Audit"):

| Rule | Consequence |
| --- | --- |
| **One Highlight per adornee.** Two on the same model: only the newest renders | Two-color chams cannot be two Highlights on the character |
| **A disabled Highlight keeps its adornee.** It still blocks an older one until destroyed or its `Adornee` is cleared | Set `Adornee = nil` whenever yours is off (the template does), or it hides the game's own highlight |
| **A Highlight on a body part overrides the model's on that part**, even when its `Occluded` mode hides it | Per-part colors work (split chams); per-pixel visible / hidden inside one part does not |
| **`Occluded` hides fill and outline behind walls** | "Fill when visible, outline through walls" needs two adornees |
| **No Highlight on transparent parts**: at `Transparency` 0.5, 0.9, 0.99 and 1, nothing renders | A see-through "ghost" copy cannot carry a Highlight |
| A Highlight's silhouette is ~1 px wider than the body, with rounded corners (anti-aliased rim) | Expect that rim when comparing with a box or a viewport |
| A full-screen ViewportFrame (`IgnoreGuiInset = true`) with its camera copying `Camera.CFrame` and `FieldOfView` | Clones land on the body's pixels, within the Highlight's 1 px rim |
| Each full-screen ViewportFrame costs ~1.35 ms of render per frame | 4 per-target viewports stuttered (+6 ms); one shared viewport is fixed cost |
| `Texture.ColorMapContent = Content.fromObject(editableImage)` works; `AssetService:CreateEditableImage` works on the client | Patterns are generated in Luau, no asset ids |
| A `SpecialMesh` maps Textures badly (black bands on the classic head's sides) | The classic head is rebuilt as a fitted mesh; file meshes are reloaded as MeshParts |
| A `Texture` child does not render on a MeshPart; `MeshPart.Color` does not tint `TextureContent` | MeshParts take a colored copy of the pattern through `TextureContent` |
| Semi-transparent parts in a ViewportFrame lose some faces' Textures depending on the view angle | Clones stay opaque; opacity is the viewport's `ImageTransparency` |
| `CreateMeshPartAsync(Content.fromUri(meshId))` loads an avatar's hat on the client; the MeshPart is centered on its bounds | Exact hats, offset by the bounds center |

## Split Chams (visible / hidden by body part)

[split-chams.lua](../roblox-esp-architecture/references/extensions/split-chams.lua). One Highlight on the character in the **Hidden** color (`AlwaysOnTop`), and one Highlight on each **visible** part in the **Visible** color. Part visibility is a raycast from the camera to the part, round robin over every (target, part) pair, `RaysPerTick` per slow tick, ignoring the target's own body; accessories follow their own line of sight.

- Measured: head above a wall green, body behind it red; the cut falls on part boundaries.
- Slots: 1 + parts per target (7 to 10 on R6, 16 to 20 on R15); `MaxTargets` keeps the total far under 255, and part Highlights exist only while ranked.
- A part Highlight that turns off releases its `Adornee`, or the hidden color would vanish from that part.
- **Per pixel** (the "ghost" method, on request only): an opaque copy of the body shrunk to 96 % inside the real one carries an `AlwaysOnTop` hidden-color Highlight under an `Occluded` visible-color Highlight on the real body. Pixel-exact cut at walls, measured; costs a cloned body in the Workspace (the game can see it) and CFrame writes per part per frame, and the hidden silhouette is 4 % smaller.

## Designed Chams: How to Reproduce the Look

Flowing lava, water, lightning, nebula, two colors top and bottom: the look usually made with GPU shaders, built here from engine features any executor has. [viewport-chams.lua](../roblox-esp-architecture/references/extensions/viewport-chams.lua) does all of it; to rebuild it elsewhere, follow these steps in order.

### Step 1: a viewport that lines up with the world

- A `ScreenGui` with `IgnoreGuiInset = true`, in `gethui()`, holding **one** full-screen `ViewportFrame` (`BackgroundTransparency = 1`, `Ambient` white, `LightColor` black for flat colors).
- Its own `Camera`; every frame: `viewportCamera.CFrame = Camera.CFrame`, `viewportCamera.FieldOfView = Camera.FieldOfView`. Measured: the clones land on the body's pixels.
- A ViewportFrame is GUI: it draws over the world, so the chams show through walls. It cannot be cut by walls.
- One viewport for every target: each full-screen viewport costs ~1.35 ms of render; one per target stuttered at 4 players.

### Step 2: clones made once, moved every frame

- On bind (and when the core rebinds for a new part, accessory or tool), clone each body part into the target's `Model` inside the viewport: `Anchored`, `CanCollide = false`, children cleared, avatar textures removed.
- The clones live in a **`WorldModel`** inside the viewport, and every frame **one `WorldModel:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)`** moves all of them (`part.CFrame`, times a local offset where Step 3 sets one), from two arrays reused every frame. Measured, 9 targets on screen: 9.3 ms per frame with a `CFrame` write per part, 2.9 ms with BulkMoveTo. The cost of a moved part is engine side (the Lua writes took 0.05 ms).
- **Frustum culling**: a ViewportFrame renders everything inside it, on screen or not. A target whose body (its screen height as margin) is off screen leaves the viewport (`Parent = nil`). Measured: 18.5 ms with 7 of 12 targets off screen rendered, 6.65 ms without them.
- **Small targets, less work**: under `SmallPartsMinHeight` (40 px) the parts under 0.8 stud (hands, feet, small accessories, a pixel or two at that size) are not rendered; under `PoseFullHeight` (80 px) the pose updates every 2nd frame, under half of it every 3rd, phased per target.
- **Clones stay opaque.** Opacity is the viewport's `ImageTransparency`; a part's own `Transparency` is used only during a fade. Semi-transparent clones lose Textures on some faces depending on the camera angle.

### Step 3: every kind of part, exact

Every part is cloned by kind, so every head keeps its exact shape (verified with lossless captures against a Highlight of the real head):

| Part | Clone | Pattern | Why |
| --- | --- | --- | --- |
| `Part` (R6 limbs, blocks) | as is | `Texture` on its 6 faces, tinted by `Texture.Color3` | Textures render on Part faces |
| `MeshPart` (every R15 / dynamic head and body part) | as is: exact | `MeshPart.TextureContent` = a **colored copy** of the pattern, through the mesh's UVs | Measured: a `Texture` child does not render on a MeshPart, and `Color` does not tint `TextureContent` |
| Classic R6 head (`SpecialMesh`, `MeshType.Head`) | rebuilt: a revolution mesh with elliptical rounded edges, built once with `AssetService:CreateEditableMesh` + `CreateMeshPartAsync`, UV mapped by surface length | `TextureContent` like a MeshPart | Its SpecialMesh shows Textures as black bands, the docs say Head meshes "scale in a non standard manner", and the shape was fitted in game: size 1.213 × 1.225 × 1.213 studs at the default Scale 1.25, edges 0.30 × 0.26 of the unit mesh, within 1 px of the real silhouette |
| `SpecialMesh` Sphere / Brick / Cylinder | the matching `Part.Shape`, `Size = part.Size * Scale` (docs: these scale with Size) | `Texture` | Plain shapes take Textures |
| `SpecialMesh` FileMesh (classic hats, hair, R6 packages) | a MeshPart from `AssetService:CreateMeshPartAsync(Content.fromUri(mesh.MeshId))`, once per MeshId in the background, `Size = MeshSize * Scale`, `SpecialMesh.Offset` kept as a local offset: exact shape | `TextureContent` like a MeshPart | Measured: it accepts an avatar's hat mesh on the client (0.33 s). `CreateEditableMeshAsync` would not: the docs allow only assets owned by or shared with the game, the Studio user or the player |
| Still loading, or the load failed | the SpecialMesh clone, exact shape | the theme color, steady, 20 % darker (a pulse there read as blinking) | Rebuilt with the MeshPart when it is ready |
| Worn and held items | every BasePart under an `Accessory` (`Accessories`) or a `Tool` (`Tools`), any depth | by the rules above | The core rebinds when an accessory or a tool is added or removed, so equipping a tool updates the chams |
| While the head mesh builds, or where meshes cannot be built | an upright `Part` cylinder of the same size | `Texture` | Flat top: close, not exact; replaced as soon as the mesh is ready |

### Step 4: the pattern, generated in Luau

- A 128×128 grayscale tile in an `EditableImage` (`AssetService:CreateEditableImage`), from value noise, fbm and domain warp, tileable because the noise hashes wrap at an integer period. Generated once, 16 rows per frame in a background thread: no hitch.
- Grayscale on purpose: the color comes from the preset, so every pattern serves every theme.
- `Part` faces: six `Texture`s with `ColorMapContent = Content.fromObject(image)`, tinted by `Texture.Color3`.
- MeshParts: `TextureContent` set to a **colored copy** of the tile (colors rounded to 1/8 per channel, so copies are shared).

### Step 5: animation that moves everything

- Scroll the **image itself**: each frame, shift the tile with one `buffer.copy` per row into an output buffer, then one `WritePixelsBuffer`. Every surface that shows it moves: faces, MeshParts, the rebuilt head. (`Texture.OffsetStuds` alone leaves meshes frozen.)
- Speed in pixels per frame: `TextureSpeed (studs/s) × 128 / TextureStuds × dt`; skip the write when the shift is under a pixel.
- Churn: a second Texture layer, 1.7× larger, half transparent, flowing the other way through `OffsetStudsU/V`.
- Flow styles: recolor parts each animation step along their height (`sin(height − time × FlowSpeed)`).

### Step 6: colors

- **Shared** mode colors each part from its height on the body (0 at the head's top, 1 at the feet): `Solid`, `TwoTone` (split at `Split`), `Gradient`, `Flow`.
- **PerTarget** mode instead puts a `UIGradient` on the target's own viewport, fitted to its box every frame: `Scale = boxHeight / screenHeight`, `Offset.Y = boxCenterY / screenHeight − 0.5`. The split then cuts through the torso, at a render cost per target.
- Visible / hidden: swap to `HiddenColor` / `HiddenSecond` from the core's visible check (whole target).

### Step 7: level of detail and range

- EditableImages have no mipmaps: a fine pattern on a small target shimmers. Below `PatternMinHeight` (90 px of screen height, computed from distance and FOV, not from the box) the tiles grow 1.5×, 2× then 3×.
- Flat colors only if the user sets `FlatBelow` (0 by default: a flat far target reads as "no chams").
- Cost model (measured): the render cost is per moved part on screen; textures, patterns, materials, opacity and triangle counts barely change it. Optimize by moving fewer parts (culling, small-part LOD, BulkMoveTo), never by dropping the look.
- Ranking: nearest first, `MaxTargets = 40` in Shared (fixed render cost; a cap of 10 left players bare), `PerTargetMax = 2` in PerTarget, `MaxDistance` unlimited.

### Step 8: lifecycle

- Clones rebuilt on bind; the target's `Model` (or viewport) destroyed on remove; the viewport, patterns, colored copies, head template and mesh templates destroyed on unload.
- Every look field changes live through `ESP.Configure`; a preset is one such patch ([references/presets.md](references/presets.md)).

### Reproducing a look from a screenshot

1. Name the pattern: warped bands (Marble), lines (Waves), thin bright ridges (Veins), soft clouds (Clouds), dots of light (Stars), cracked cells (Cells). Nothing fits: write a generator (presets.md, "A New Pattern").
2. Name the color layout: one color (Solid), a hard top / bottom split (TwoTone, find `Split` from where it falls on the body), top to bottom (Gradient), moving bands (Flow).
3. Pick the finish: exact colors (SmoothPlastic, Flat lighting), a shell with bright edges (ForceField), glassy (Glass, Shaded).
4. Match the motion: direction and speed of the flow (`TextureSpeed`), size of the shapes (`TextureStuds`), churning or sliding (`Layers`).
5. Start from the closest preset with `Presets.With(preset, changes)`, compare side by side in game, adjust one field at a time.


## Checklist

- [ ] Highlight chams by default; other systems on request, with their cost said.
- [ ] Every player by default; a range only when asked.
- [ ] One shared viewport; clones made on bind, moved per frame, opaque.
- [ ] Every kind of part handled (Part, MeshPart, classic head, file mesh, simple shapes), hats and tools included.
- [ ] The pattern image scrolls; colored copies on MeshParts; no Texture children on MeshParts.
- [ ] Level of detail from distance and FOV; no flat far targets unless asked.
- [ ] No executor-only API without detection and fallback.
- [ ] Checked against [references/mistakes.md](references/mistakes.md) and measured with lossless captures.
