---
name: roblox-esp-chams
description: Chams for a Roblox / Luau ESP. Covers Highlight chams (the default, any executor) with the 255 limit and a nearest-first cap, split chams that color visible and hidden body parts apart, and designed chams in pure Luau through one shared ViewportFrame, with generated animated patterns (lava, ocean, lightning, galaxy, ice, flames, plasma, circuits, scales, ripples, stripes), two-tone splits, flow, ForceField rims, heads, hats and tools cloned to their real shape, 53 presets and a tuning guide for speed, colors, tile size, opacity, range and cost. Use when the user wants chams, glow chams, wallhack colors, visible or hidden colors, animated or textured chams, chams themes or presets, wants to reproduce a chams look from a screenshot or script, or when chams vanish, flicker, miss players, sit wrong on heads or hats, or cost FPS.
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
| What breaks chams and why | [references/mistakes.md](references/mistakes.md) |
| The code | [viewport-chams.lua](../roblox-esp-architecture/references/extensions/viewport-chams.lua), [chams-themes.lua](../roblox-esp-architecture/references/extensions/chams-themes.lua), [split-chams.lua](../roblox-esp-architecture/references/extensions/split-chams.lua) |

## Pick a System

Default to **Highlight chams**. They work on any executor. Offer the others only when the user asks for what they add, and say what they cost.

| System | Gives | Works on | Cost on desktop |
| --- | --- | --- | --- |
| Highlight (default) | Fill and outline, through walls or visible only | Every executor | About zero, the engine does the work |
| Split chams | Visible parts one color, hidden parts another | Every executor | 1 + parts Highlights per target, raycasts on the slow tick |
| Designed chams, Shared (default mode) | Animated patterns, two-tone, flow, rims and presets on every player | Every executor (pure Luau) | About 0.1 ms per target on screen (culled, BulkMoveTo). Off-screen targets cost nothing |
| Designed chams, PerTarget | The same, with the split and gradient cut through the body at any height | Every executor | About 1.35 ms per target, so 1 or 2 targets only |

Rules for all of them:

- **Never default to an executor-only API.** Each system here runs on any executor with the standard Roblox API and Drawing. Some executors add GPU drawing (meshes, shaders, render targets). A system built on it must detect each call it uses and fall back. Potassium, for one, has `Drawing.new("Shader")` without `Compile` and no `Mesh` or `RenderTarget`, so scripts written for that pipeline error there on `Mesh.Vertices`.
- **One look per model.** Systems that adorn the character turn the core's Highlight chams off while they run.
- **All players by default.** `MaxDistance` is unlimited unless the user asks for a range ("only within 20 studs" becomes `MaxDistance = 20`). Chams follow the target, not the box, so a target past the box's range still has chams.
- **Check silhouettes on lossless captures** (roblox-esp-pixel, "Pixel Audit"), never on JPEG screenshots. Placement is judged by pixels, not by eye.

## Engine Rules

These hold on lossless captures (roblox-esp-pixel, "Pixel Audit"):

| Rule | Consequence |
| --- | --- |
| **One Highlight per adornee.** With two on the same model, only the newest renders | Two-color chams cannot be two Highlights on the character |
| **A disabled Highlight keeps its adornee.** It still blocks an older one until it is destroyed or its `Adornee` is cleared | Set `Adornee = nil` whenever yours is off (the template does), or it hides the game's own highlight |
| **A Highlight on a body part overrides the model's on that part**, even when its `Occluded` mode hides it | Per-part colors work (split chams). Per-pixel visible and hidden inside one part does not |
| **`Occluded` hides fill and outline behind walls** | "Fill when visible, outline through walls" needs two adornees |
| **No Highlight on transparent parts.** At `Transparency` 0.5, 0.9, 0.99 and 1, nothing renders | A see-through "ghost" copy cannot carry a Highlight |
| A Highlight's silhouette is about 1 px wider than the body, with rounded corners (an anti-aliased rim) | Expect that rim when comparing with a box or a viewport |
| A full-screen ViewportFrame (`IgnoreGuiInset = true`) whose camera copies `Camera.CFrame` and `FieldOfView` | Clones land on the body's pixels, within the Highlight's 1 px rim |
| Each full-screen ViewportFrame costs about 1.35 ms of render per frame | 4 per-target viewports stutter (+6 ms). One shared viewport is a fixed cost |
| `Texture.ColorMapContent = Content.fromObject(editableImage)` works, and `AssetService:CreateEditableImage` works on the client | Patterns are generated in Luau, with no asset ids |
| A `SpecialMesh` maps Textures badly (black bands on the sides of the classic head) | The classic head is rebuilt as a fitted mesh, and file meshes are reloaded as MeshParts |
| A `Texture` child does not render on a MeshPart, and `MeshPart.Color` does not tint `TextureContent` | MeshParts take a colored copy of the pattern through `TextureContent` |
| Semi-transparent parts in a ViewportFrame lose the Textures of some faces depending on the view angle | Clones stay opaque. Opacity is the viewport's `ImageTransparency` |
| `CreateMeshPartAsync(Content.fromUri(meshId))` loads an avatar's hat on the client, and the MeshPart is centered on its bounds | Hats keep their real shape, offset by the bounds center |

## Split Chams (visible / hidden by body part)

[split-chams.lua](../roblox-esp-architecture/references/extensions/split-chams.lua) puts one Highlight on the character in the **Hidden** color (`AlwaysOnTop`), and one Highlight on each visible part in the Visible color. A part is visible when a raycast from the camera reaches it, ignoring the target's own body. The raycasts go round robin over all (target, part) pairs, `RaysPerTick` per slow tick, and accessories follow their own line of sight.

- With the head above a wall and the body behind it, the head is green and the body red. The cut falls on part boundaries.
- Each target takes 1 + parts slots (7 to 10 on R6, 16 to 20 on R15). `MaxTargets` keeps the total far under 255, and part Highlights exist only while the target is ranked.
- A part Highlight that turns off releases its `Adornee`, or the hidden color would vanish from that part.
- The per-pixel "ghost" method is for explicit requests only. An opaque copy of the body, shrunk to 96% inside the real one, carries an `AlwaysOnTop` hidden-color Highlight, under an `Occluded` visible-color Highlight on the real body. The cut at walls is pixel-exact. The price is a cloned body in the Workspace (the game can see it), CFrame writes per part per frame, and a hidden silhouette 4% smaller.

## Designed Chams

Flowing lava, water, lightning, nebula, two colors top and bottom: this look is usually made with GPU shaders, and here it is built from engine features any executor has. [viewport-chams.lua](../roblox-esp-architecture/references/extensions/viewport-chams.lua) does all of it. To rebuild it elsewhere, follow these sections in order.

### The viewport

- A `ScreenGui` with `IgnoreGuiInset = true`, in `gethui()`, holds **one** full-screen `ViewportFrame` (`BackgroundTransparency = 1`, `Ambient` white, `LightColor` black for flat colors).
- The viewport has its own `Camera`. Each frame, set `viewportCamera.CFrame = Camera.CFrame` and `viewportCamera.FieldOfView = Camera.FieldOfView`, and the clones land on the body's pixels.
- A ViewportFrame is GUI. It draws over the world, so the chams show through walls, and walls cannot cut them.
- All targets share the one viewport. Each full-screen viewport costs about 1.35 ms of render, and one per target stutters at 4 players.

### Clones

- On bind, and when the core rebinds for a new part, accessory or tool, clone each body part into the target's `Model` inside the viewport: `Anchored`, `CanCollide = false`, children cleared, avatar textures removed.
- The clones live in a **`WorldModel`** inside the viewport. Each frame, one `WorldModel:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)` moves all of them (`part.CFrame`, times a local offset where the part table below sets one), from two arrays reused each frame. With 9 targets on screen, a `CFrame` write per part costs 9.3 ms per frame and BulkMoveTo costs 2.9 ms. The cost of a moved part is on the engine side, the Lua writes take 0.05 ms.
- **Frustum culling.** A ViewportFrame renders everything inside it, on screen or not. A target whose body is off screen, with its screen height as margin, leaves the viewport (`Parent = nil`). With 12 targets and 7 of them off screen, rendering them all costs 18.5 ms and culling the 7 brings it to 6.65 ms.
- **Less work for small targets.** Under `SmallPartsMinHeight` (40 px), parts under 0.8 stud (hands, feet, small accessories, a pixel or two at that size) are not rendered. Under `PoseFullHeight` (80 px) the pose updates every 2nd frame, under half of it every 3rd, phased per target.
- **Clones stay opaque.** Opacity is the viewport's `ImageTransparency`, and a part's own `Transparency` is used only during a fade. Semi-transparent clones lose Textures on some faces depending on the camera angle.

### Each kind of part

Each part is cloned by kind, so heads keep their real shape. The shapes below match a Highlight of the real head on lossless captures.

| Part | Clone | Pattern | Why |
| --- | --- | --- | --- |
| `Part` (R6 limbs, blocks) | as is | `Texture` on its 6 faces, tinted by `Texture.Color3` | Textures render on Part faces |
| `MeshPart` (R15 and dynamic heads and body parts) | as is, same shape | `MeshPart.TextureContent` = a **colored copy** of the pattern, through the mesh's UVs | A `Texture` child does not render on a MeshPart, and `Color` does not tint `TextureContent` |
| Classic R6 head (`SpecialMesh`, `MeshType.Head`) | rebuilt as a revolution mesh with elliptical rounded edges, built once with `AssetService:CreateEditableMesh` + `CreateMeshPartAsync`, UV mapped by surface length | `TextureContent` like a MeshPart | Its SpecialMesh shows Textures as black bands, and the docs say Head meshes "scale in a non standard manner". The fitted shape is 1.213 × 1.225 × 1.213 studs at the default Scale 1.25, with edges 0.30 × 0.26 of the unit mesh, within 1 px of the real silhouette |
| `SpecialMesh` Sphere / Brick / Cylinder | the matching `Part.Shape`, `Size = part.Size * Scale` (the docs say these scale with Size) | `Texture` | Plain shapes take Textures |
| `SpecialMesh` FileMesh (classic hats, hair, R6 packages) | a MeshPart from `AssetService:CreateMeshPartAsync(Content.fromUri(mesh.MeshId))`, once per MeshId in the background, `Size = MeshSize * Scale`, `SpecialMesh.Offset` kept as a local offset, same shape | `TextureContent` like a MeshPart | It accepts an avatar's hat mesh on the client (0.33 s). `CreateEditableMeshAsync` does not, since the docs allow only assets owned by or shared with the game, the Studio user or the player |
| Still loading, or the load failed | the SpecialMesh clone, same shape | the theme color, steady, 20% darker (a pulse there reads as blinking) | Rebuilt with the MeshPart when it is ready |
| Worn and held items | each BasePart under an `Accessory` (`Accessories`) or a `Tool` (`Tools`), at any depth | by the rules above | The core rebinds when an accessory or a tool is added or removed, so equipping a tool updates the chams |
| While the head mesh builds, or where meshes cannot be built | an upright `Part` cylinder of the same size | `Texture` | The top is flat, so it is close but not the real shape. It is replaced as soon as the mesh is ready |

### The pattern

- The pattern is a 256×256 grayscale tile in an `EditableImage` (`AssetService:CreateEditableImage`), made from value noise, fbm and domain warp. It tiles because the noise hashes wrap at an integer period. It is generated once, 16 rows per frame in a background thread, so there is no hitch.
- The tile is grayscale on purpose. The color comes from the preset, so each pattern serves each theme.
- `Part` faces get six `Texture`s with `ColorMapContent = Content.fromObject(image)`, tinted by `Texture.Color3`.
- MeshParts get `TextureContent` set to a **colored copy** of the tile. Colors are rounded to 1/8 per channel, so copies are shared.

### One connected skin

With `Skin = true` (the default), the body reads as one surface instead of separate pieces. Each part maps a texture through its own UVs, so on plain clones the pattern starts over at every limb and each part seems to move on its own. The skin rebuilds every clone as a mesh made for the look:

- **Geometry.** R15 MeshParts and file meshes (hats, hair) are read once per MeshId with `CreateEditableMeshAsync` and cached. R6 boxes are generated. The rebuilt classic head uses its own mesh.
- **UVs.** Each part is unwrapped around its center in the character's rest pose, divided by `TextureStuds`. The front (facing -Z) keeps the body's X and Y, so the pattern runs across the torso, arms and legs. The sides, top and bottom continue from the front's edge, so they meet it with no jump. Box parts wrap around their edges. Round parts (heads, hats, hair) meet the front where their normals turn 45 degrees, which only a mirrored fold matches; on a box that fold reads as an ink blot. One seam is left, at the back. A face counts as a side, top or bottom only when it nearly faces that way (its normal more than twice that axis), so the bevels along R15 edges follow the front they lean from; round parts keep the 45 degree turn. Picking a projection per triangle by its dominant axis instead cuts the pattern in a zigzag across a round head. The rest pose comes from the joints' `C0 * C1:Inverse()` walked from the root, so the mapping does not depend on the pose the character was in when it was built.
- **Colors.** Vertex colors carry the gradient by height across the whole body, in 12 bands. Vertex colors multiply the texture, so every target shares one white copy of the pattern, and Flow rewrites 12 colors per part instead of any vertex.
- **Build.** `CreateMeshPartAsync(Content.fromObject(mesh))` per part, in a background thread, then all parts are swapped in at once. A target stays hidden until its pattern is generated and its skin is built, so it never shows in plain colors first. The EditableMeshes stay alive (the parts update from them) and are destroyed with the clones.
- **Placement.** A MeshPart made from an EditableMesh keeps the mesh's own origin, unlike an asset MeshPart, which is centered on its bounds. Write the vertices in the source part's space and place the clone at the part's CFrame, with no extra offset.
- **Outline.** With `Outline` on, the real body stays drawn for the Highlight, so the Highlight's fill is solid (`FillTransparency = 0`, the look's `Second` color): the face and part edges of the avatar would otherwise show through the chams' opacity as lines.
- **The real body.** Far away the engine draws a lower detail level of each mesh, and no clone matches its edge, so a rim of the avatar's own colors shows around the chams (pink hair around a gold head). `HideReal` (on by default) sets `LocalTransparencyModifier = 1` on the covered parts while the chams show, on this client only, and restores them when the chams hide or the ESP unloads. It stays off while `Outline` is on, because a Highlight draws nothing around hidden parts.
- **Limits.** Meshes cannot offset a texture, so the skin flows by scrolling the image in whole texture pixels, with one layer. `Skin = false` gives the plain clones: smooth Texture offsets and the second layer on Part faces, but a pattern that restarts on each part.

### Animation

- Part faces move the pattern with `Texture.OffsetStudsU/V`, which are sub-pixel, so the flow is smooth at any speed.
- MeshParts and the rebuilt head cannot offset a texture, so their colored copies scroll the **image itself**: each frame, one `buffer.copy` per row into an output buffer, then one `WritePixelsBuffer`. The shift moves by whole texture pixels; on a slow axis those steps read as a vibration, which is why the tile is 256 px (finer steps) and why the gray image used by Part faces never scrolls (it would add the steps to the smooth offsets).
- The speed in pixels per frame is `TextureSpeed (studs/s) × 256 / TextureStuds × dt`. Skip the write when the shift is under a pixel.
- Churn comes from a second Texture layer, 1.7× larger and half transparent, flowing the other way through `OffsetStudsU/V`.
- Flow styles recolor parts at each animation step along their height (`sin(height − time × FlowSpeed)`).

### Colors

- **Shared** mode colors each part from its height on the body, 0 at the top of the head and 1 at the feet. The styles are `Solid`, `TwoTone` (split at `Split`), `Gradient` and `Flow`.
- **PerTarget** mode puts a `UIGradient` on the target's own viewport instead, fitted to its box each frame: `Scale = boxHeight / screenHeight`, `Offset.Y = boxCenterY / screenHeight − 0.5`. The split then cuts through the torso, at a render cost per target.
- For visible and hidden, swap to `HiddenColor` / `HiddenSecond` from the core's visible check, for the whole target.

### Level of detail and range

- EditableImages have no mipmaps, so a fine pattern on a small target shimmers. Below `PatternMinHeight` (90 px of screen height, computed from distance and FOV, not from the box) the tiles grow 1.5×, 2× then 3×.
- Far targets go flat only if the user sets `FlatBelow`. It is 0 by default, because a flat far target reads as "no chams".
- The render cost is per moved part on screen. Textures, patterns, materials, opacity and triangle counts barely change it. Optimize by moving fewer parts (culling, small-part LOD, BulkMoveTo), never by dropping the look.
- Ranking is nearest first, with `MaxTargets = 40` in Shared (the render cost is fixed, and a cap of 10 leaves players bare), `PerTargetMax = 2` in PerTarget, and `MaxDistance` unlimited.

### Lifecycle

- Clones are rebuilt on bind. The target's `Model` (or viewport) is destroyed on remove. The viewport, patterns, colored copies, head template and mesh templates are destroyed on unload.
- Each look field changes live through `ESP.Configure`, and a preset is one such patch ([references/presets.md](references/presets.md)).

### Outline

`Outline = { Enabled = true, Color = ..., Transparency = 0 }` draws a thin line around the silhouette. It is a Highlight on the real character with no fill, `AlwaysOnTop`, under the viewport: the clones cover the inside and only the Highlight's rim outside the body shows, about 1 px. One Highlight per target while it is shown; it releases its `Adornee` when the target is hidden, and the core's Highlight chams stay off (one Highlight per adornee).

### One look per target

`ViewportChams.SetLook(playerOrModel, preset)` gives one target its own look, a preset from chams-themes.lua or any table of ViewportChams fields, laid over the settings; `ViewportChams.ClearLooks()` removes them. Mode, lighting and opacity stay global, since every target shares one viewport. Use it for a color per team, a look for a friend, or a showcase of several presets side by side (the image at the top of the README is eight rigs, one preset each).

```lua
local Viewport = loadstring(game:HttpGet(viewportChamsUrl))()
ESP.Use(Viewport)
Viewport.SetLook(somePlayer, Presets.Lava)
Viewport.SetLook(someModel, Presets.With(Presets.Ocean, { TextureSpeed = Vector2.new(0.5, 0.5) }))
```

### Reproducing a look from a screenshot

1. Name the pattern. Warped bands are Marble, lines are Waves, thin bright ridges are Veins, soft clouds are Clouds, dots of light are Stars, cracked cells are Cells. If nothing fits, write a generator (presets.md, "A New Pattern").
2. Name the color layout. One color is Solid, a hard top and bottom split is TwoTone (find `Split` from where it falls on the body), top to bottom is Gradient, moving bands are Flow.
3. Pick the finish. SmoothPlastic with Flat lighting gives the colors as set, ForceField gives a shell with bright edges, Glass with Shaded gives a glassy look.
4. Match the motion: the direction and speed of the flow (`TextureSpeed`), the size of the shapes (`TextureStuds`), churning or sliding (`Layers`).
5. Start from the closest preset with `Presets.With(preset, changes)`, compare side by side in the game, and adjust one field at a time.


## Checklist

- [ ] Highlight chams by default. Other systems on request, with their cost said.
- [ ] All players by default. A range only when asked.
- [ ] One shared viewport, with clones made on bind, moved per frame and kept opaque.
- [ ] All kinds of part handled (Part, MeshPart, classic head, file mesh, simple shapes), hats and tools included.
- [ ] The pattern image scrolls. MeshParts get colored copies, never Texture children.
- [ ] Level of detail from distance and FOV. No flat far targets unless asked.
- [ ] No executor-only API without detection and fallback.
- [ ] Checked against [references/mistakes.md](references/mistakes.md) and on lossless captures.
