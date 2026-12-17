# Engine Facts for ESPs

What the Roblox Creator Docs say about each engine feature an ESP touches, and what it means for an ESP. When a skill and this file disagree, this file wins. When the docs are silent, the entry says so and the skill says "verify".

Docs root: https://create.roblox.com/docs/reference/engine (append `.md` to any class page for the full text).

## Rendering and frame timing

| Fact (docs) | For an ESP |
| --- | --- |
| `BindToRenderStep(name, priority, fn)`. Lower priority runs sooner. Default scripts use Input 100 and Camera 200. Equal priorities run in random order | Bind at `Camera.Value + 1` (201) so boxes use this frame's camera. Never share a priority with another script on purpose |
| `RenderPriority`: First 0, Input 100, Camera 200, Character 300, Last 2000 | |
| `RenderStepped` is superseded by `PreRender`, and `Stepped` by `PreSimulation` | Neither runs after the camera, so use `BindToRenderStep` |
| The engine cannot start rendering a frame until `PreRender` / render-step code finishes | Each ms in the loop is a ms of frame time |
| `Heartbeat` fires at the end of the frame, after physics. `task.wait` and `task.delay` resume on Heartbeat | A `task.wait()` loop runs once per frame at Heartbeat, too late for camera-aligned geometry |
| `task.defer` runs at the end of the current resumption point, in the same frame | |
| Performance guide: 16.67 ms per frame at 60 FPS (8.33 at 120, 4.17 at 240). Invoke per-frame events "sparingly", prefer event-driven code, spread work with `task.wait()` | The slow tick and the compare cache follow this |
| `FindFirstChild` is about 8 times slower than a stored reference. Avoid it in Heartbeat and PreRender | Cache parts on bind |
| MicroProfiler opens with Ctrl+F6. On mobile, enable it in settings and open the shown IP on port 1338. The tag `Render/PreRender/fireBindToRenderSteppedCallbacks` is the render-step work | Where the ESP's cost shows up |
| MicroProfiler tag `GC`: "Pool tables ... reduce creating temporary tables" | Reuse tables (filter lists, frame tables, flag lists) |
| `Prepare/Pass3dAdorn` covers BillboardGuis and adorns: "Reduce the number of visible adorned objects" | Cap billboards and adornments, set `MaxDistance` |
| `debug.profilebegin(label)` / `debug.profileend()` nest like a stack | Label each element while auditing |
| `--!native` compiles natively only for server scripts and Android client scripts | No gain on Windows or iOS clients, do not rely on it |
| `LayerCollector` caches its appearance until a descendant changes | Keep the ESP in its own ScreenGui, separate from the hub, so per-frame ESP writes do not invalidate the hub's cache |

## Camera

| Fact (docs) | For an ESP |
| --- | --- |
| `WorldToViewportPoint` ignores the GUI inset and `WorldToScreenPoint` includes it. Both return `(Vector3, bool)` with `Z` = depth in studs | Viewport points for Drawing and for `IgnoreGuiInset` ScreenGuis |
| The bool means "within the bounds of the screen". There is no raycast, so it is true even when occluded | Never a visibility check |
| `ViewportSize` is the device safe area (includes the top bar, excludes notches), updated for the current camera during PreRender | Read it each frame inside the loop |
| `FieldOfView` is vertical, 1 to 120, default 70, measured on the fullscreen area, not `ViewportSize` | The one-projection scale is slightly off on notched devices. The two-projection box is accurate |
| `NearPlaneZ` is between -0.1 and -0.5 | Clip segments at a depth of 0.1 or more |
| `ViewportPointToRay` takes DeviceSafeInsets coordinates | Same space as viewport points |
| `GetPartsObscuringTarget(points, ignore)` returns parts between the camera and each point, with no hit data. Unsafe thread | An alternative batched vis check (several heads in one call). Raycasts give more control |
| Setting `CurrentCamera` destroys other cameras that are children of Workspace | Listen to `GetPropertyChangedSignal("CurrentCamera")` |

## GUI

| Fact (docs) | For an ESP |
| --- | --- |
| `ScreenGui.IgnoreGuiInset` defaults to false. Setting it true switches `ScreenInsets` from `CoreUISafeInsets` to `DeviceSafeInsets` | `IgnoreGuiInset = true` with `DeviceSafeInsets` matches viewport points |
| `ScreenInsets`: None (fullscreen, "noninteractive content" only), DeviceSafeInsets (avoids notches, not core UI), CoreUISafeInsets (default, avoids the top bar), TopbarSafeInsets | Do not use None or CoreUISafeInsets for a viewport-projected ESP |
| `GuiService:GetGuiInset()` only applies to ScreenGuis with `IgnoreGuiInset = false` | |
| `ZIndexBehavior` defaults to Sibling. With Global, descendants need a ZIndex at least their parent's | Set ZIndex on each layer explicitly |
| `ResetOnSpawn` defaults to true | False for the ESP holder |
| `UIStroke` has `BorderStrokePosition` Outer / Center / Inner, `BorderOffset`, `StrokeSizingMode` FixedSize (pixels) / ScaledSize, `LineJoinMode` Round (default) / Bevel / Miter, and `ZIndex`. Some properties may need the Improved UIStrokes beta | Set position, sizing and Miter explicitly, and verify |
| `UIGradient`: avoid more than 6 color stops. Setting `Color` or `Transparency` often rebuilds the sequence, which is expensive. Animate `Offset` or `Rotation` instead. It does not apply to descendants | Build sequences on change, animate offset or rotation only |
| `Path2D` is a stroked cubic spline under any GuiObject, with `Thickness` in pixels (0 to 100, default 1), `Color3`, `Visible`, `ZIndex`, and `SetControlPoints` with `Path2DControlPoint.new(UDim2)` | Real GUI lines for snaplines and skeletons |
| `CanvasGroup` uses extra texture memory capped by quality level and renders blank past the cap. Resizing needs a new texture | Never per target |
| `ImageLabel` has `ScaleType.Slice` with `SliceCenter` and `SliceScale` (9-slice), `ResampleMode` Default (bilinear) / Pixelated (nearest), and `ImageRectOffset`/`ImageRectSize` for sprite sheets | Glow images, weapon icon atlases |
| `TextService:GetTextSize(text, size, font, frame)` does not yield (Enum.Font only). `GetTextBoundsAsync` yields | Centering odd-width text on the slow tick |
| `TextLabel.TextStrokeTransparency` is rendered several times over, so it is multiplicative | Keep 0 for ESP text outlines |
| `BorderMode`: Outline / Middle / Inset | Plain frames with `BorderSizePixel = 0` are the precise option |
| `UIScale.Scale` multiplies the parent's absolute size | Never above an ESP holder |

## Highlight and adornments

| Fact (docs) | For an ESP |
| --- | --- |
| 255 Highlights per client at once. Extra ones are silently ignored, and disabled ones still use a slot | Cap, rank, destroy unused ones |
| Changing Highlight properties is lightweight, but adding or removing one can cause spikes. The first rendered highlight can cost up to 1 ms of GPU on mobile, cost grows with screen coverage, and disabled or fully transparent highlights cost nothing to render | Create once per target, toggle `Enabled`, never create and destroy per tick |
| DepthMode: AlwaysOnTop (through objects), Occluded (hidden behind objects) | Occluded is a free vis check for chams |
| FillTransparency defaults to 0. There is no outline width property | Set transparencies explicitly. Outline width is fixed |
| Documented placement is under the Model or BasePart, or in Workspace (and a few containers) with `Adornee` set | Executor ESPs usually parent to a folder under `gethui()` / CoreGui with `Adornee`. It works in practice but is not a documented location, so verify on your target |
| Avoid nesting highlighted objects in parent and child chains | One highlight per character, on the character |
| HandleAdornment has `AlwaysOnTop` ("on top of all 3D objects"), `ZIndex` -1 to 10 (only with AlwaysOnTop), `AdornCullingMode` Automatic (culls by distance) / Never, `CFrame` relative to the adornee, and `SizeRelativeOffset` in adornee sizes | `AlwaysOnTop = true`, `AdornCullingMode = Never` for ESP |
| Box and Sphere adornments have `Shading` Default, Shaded, XRay, XRayShaded, AlwaysOnTop. The legacy `AlwaysOnTop` only works with `Shading = Default` | |
| `SelectionBox` renders as a descendant of Workspace or "anywhere where GUI objects are rendered". `LineThickness` is in studs, `SurfaceTransparency` defaults to 1 | Thins with distance, no AlwaysOnTop property |
| BillboardGui `MaxDistance` of 0 or inf means no limit. Size offset is in pixels, scale in studs. `StudsOffsetWorldSpace` is world-aligned. `DistanceLowerLimit` / `DistanceUpperLimit` are deprecated. Without an Adornee in Workspace it sits at the origin | Always set `Adornee` and `MaxDistance` |

## Characters

| Fact (docs) | For an ESP |
| --- | --- |
| R15 height = 0.5 × RootPart.Size.Y + HipHeight. R6 height = LeftLeg.Size.Y + 0.5 × RootPart.Size.Y + HipHeight | Feet offset from the root. The docs do not name the reference point, so verify once |
| R15 `PrimaryPart` is the HumanoidRootPart. R6 `PrimaryPart` is the Head | Never use `PrimaryPart` as the root on R6 |
| Health is clamped to 0..MaxHealth and locked at 0 when dead. Default regen is 1 % of MaxHealth per second | `health <= 0` is a reliable death test |
| `Died` fires only if the Humanoid is in Workspace | Poll health on the slow tick instead of trusting `Died` |
| `HumanoidStateType.Dead` = 15, `Seated` 13, `Swimming` 4, `Freefall` 5, `Physics` 16 | Flags |
| `FloorMaterial` is Air when not standing on a floor. It cannot detect swimming | "in air" flag. Use the state for swimming |
| `SeatPart` is the seat or nil | "seated" flag, vehicle box |
| `MoveDirection` is a world-space unit vector or zero | "moving" flag |
| R15 avatars can be rescaled (BodyHeightScale and others under the Humanoid) | Refresh the feet offset on the slow tick |
| With `AvatarJointUpgrade` (default for new experiences), R15 characters use `AnimationConstraint` instead of `Motor6D` | Skeletons from part centers work everywhere. Motor6D-based joints do not |
| Bones: `TransformedWorldCFrame` is the posed world CFrame, `WorldCFrame` ignores animation | For skinned rigs |
| `GetBoundingBox` contains all BaseParts, oriented like the pivot, and may be inaccurate with physics constraints at runtime | Cache extents, refresh on the slow tick |
| `BasePart.ExtentsCFrame` / `ExtentsSize` are the physical center and size | Better than CFrame for box centers of odd parts |
| `CFrame:PointToObjectSpace` = inverse × point. `VectorToObjectSpace` ignores translation. `LookVector` = -Z | Radar and OOF arrows |

## Players, teams, discovery

| Fact (docs) | For an ESP |
| --- | --- |
| Iterate `GetPlayers()` first, then connect `PlayerAdded`, or players already present are missed | The template does both |
| `PlayerRemoving` fires just before the player leaves | Start the leave fade there |
| `Player.Character` is nil until the first spawn, and can still point at an old model whose `Parent` is nil | Check `Parent` |
| `CharacterAdded` fires before the character is in Workspace, and accessories may be missing | Bind on the slow tick, re-resolve parts |
| `Players.RespawnTime` defaults to 5 s | Typical gap before a rebind |
| `IsFriendsWith` is superseded by `IsFriendsWithAsync`. It yields, and results are cached and may be stale | Once per player, in `pcall`, in a background thread |
| `Neutral = true` means `Team` is nil and `TeamColor` white. The docs' team-kill pattern treats neutral players as not teammates | The template's enemy test |
| CollectionService: connect `GetInstanceAddedSignal(tag)` first, then iterate `GetTagged(tag)`. The removed signal fires on untag or on leaving the DataModel | Discover tagged NPCs and items without scanning |
| Streaming: streamed-out instances are "parented to nil", and only Workspace descendants stream. `StreamingTargetRadius` defaults to 1024, `StreamingMinRadius` to 64 | `not root.Parent` means streamed out or gone, handled as dormant |
| `ModelStreamingMode`: Default, Atomic, Persistent, PersistentPerPlayer, Nonatomic | Atomic characters stream whole |

## Raycasts

| Fact (docs) | For an ESP |
| --- | --- |
| `WorldRoot:Raycast(origin, direction, params?)`. The direction's length is the range, 15,000 studs max. It returns nil when nothing is hit | Pass `aim - camPos` |
| `ExcludeInstances` / `IncludeInstances` supersede `FilterType` + `FilterDescendantsInstances` | Use them, with the old pair as a fallback |
| Each member of `RaycastParams` can change without a new object | Reuse one |
| `RespectCanCollide` defaults to false, so `CanQuery` decides. Parts with `CanQuery = false` are never hit | Invisible walls with CanQuery off do not block the vis check |

## Data and colors

| Fact (docs) | For an ESP |
| --- | --- |
| `JSONEncode` keys must be strings or numbers. A table with both encodes as an array and the string keys are dropped. Nil values and cycles break it. Inf and nan encode but are not valid JSON | Encode Color3 and enums as tables with named keys only, and never save NaN |
| `Color3:GetLuminance()`, `GetContrastRatio(other)` (1 to 21), `GetContrastingColor(...)` | Pick readable text colors and validate themes |
| `Color3:Lerp(to, alpha)`, alpha 0 to 1 (clamping not stated) | Clamp health ratios before lerping |
| `ContentProvider:PreloadAsync(ids, callback?)` yields, does not error, and reports per asset | Preload weapon icons once, in a background thread |
| `Lighting.ClockTime` is in hours, with `GetMinutesAfterMidnight` | Day / night theme switching |

## Behavior on an executor

These rows are not in the docs. They were checked on Potassium, on a desktop viewport of 1920 by 1009, with a lossless window capture (roblox-esp-pixel, "Pixel Audit"). Rows about Drawing depend on the executor.

| Behavior | ESP consequence |
| --- | --- |
| A Drawing `Square` of size `w` at integer `x` covers `x .. x + w - 1`, and strokes are centered on that ring | Right and bottom edges are `x + w - 1`, `y + h - 1`, and corner arms start there |
| Odd stroke thicknesses are crisp, even ones (2, 4) are half-blended | Odd thicknesses only. Outline = inline + 2 × side |
| Half-pixel positions blend the stroke over 2 pixels, and the executor does not round | Round each coordinate yourself |
| In a ScreenGui with `IgnoreGuiInset = true`, offset `(x, y)` lands on Drawing's `(x, y)` | GUI glow and Drawing boxes share one grid |
| `GuiObject.AbsolutePosition` of that frame is 58 px lower in Y than its offset | Never mix `AbsolutePosition` with Drawing coordinates |
| `InputObject.Position` excludes the 58 px top bar, `GetMouseLocation()` includes it | Add `GuiService:GetGuiInset()` to input positions for Drawing hit tests |
| Characters replicate in pieces. A target can be bound with only `HumanoidRootPart` and no head or humanoid | Rebind on `ChildAdded` of parts and humanoids. Never bind once on the root |
| Highlights, `BoxHandleAdornment`s and ScreenGuis render from a folder under `gethui()` | Keep all instances there, nothing in the workspace |
| `SelectionBox` on a character model frames the model's own bounds (hats, tools) and is hidden by walls | Use `BoxHandleAdornment` on extents for an engine box |
| A radar redrawn at 30 Hz looks choppy while the camera turns | Redraw per frame. The compare cache keeps it cheap |
| Only one Highlight renders per adornee. With two on a model only the newest renders, even if it is disabled. A part's Highlight overrides the model's on that part, even when occluded | Clear `Adornee` when a Highlight is off. Split colors per part, not per pixel |
| No Highlight renders on parts with `Transparency` above 0 (0.5, 0.9, 0.99 and 1 all fail) | No invisible ghost for a second effect |
| A full-screen ViewportFrame whose camera copies `Camera.CFrame` and `FieldOfView` lines up with the 3D view to the pixel, and costs about 1.35 ms of render per frame | One shared viewport for viewport chams |
| `AssetService:CreateEditableImage` and `CreateEditableMesh` + `CreateMeshPartAsync` work on the client. `Texture.ColorMapContent` and `MeshPart.TextureContent` accept an EditableImage | Patterns and meshes generated in Luau, no asset ids |
| A `Texture` child does not render on a MeshPart. `MeshPart.Color` does not tint `TextureContent`. Textures on a `SpecialMesh` head show black bands | Colored copies through `TextureContent`. Rebuild the classic head as a mesh |
| `AssetService:CreateMeshPartAsync(Content.fromUri(meshId))` accepts an avatar's FileMesh id on the client (0.33 s for a hat) and returns a UV-mapped MeshPart. `MeshSize` is the mesh's own size | Texturable copies of hats and package parts that match the original |
| Semi-transparent parts in a ViewportFrame lose some faces' Textures depending on the camera angle (transparency sort) | Keep clones opaque. Fade the whole viewport with `ImageTransparency` |
| A MeshPart from `CreateMeshPartAsync` is centered on its bounds. A FileMesh SpecialMesh draws around the mesh origin | Offset the clone by the bounds center (from `CreateEditableMeshAsync` vertices) times Scale |
| A ViewportFrame renders all parts inside it, on screen or not. The cost is per moved part, on the engine side (the Lua writes for 131 parts take 0.05 ms). `WorldModel:BulkMoveTo` moves them far cheaper, from 9.3 ms to 2.9 ms for 173 parts | Cull off-screen targets. Move clones with one BulkMoveTo per frame |
| Drawing `Image.Data` (executor API) takes PNG or JPEG bytes, and PNG alpha is kept (Potassium) | Box images and icons from `readfile`, `HttpGet` or base64, shared between targets |
| EditableImages are not mipmapped, so a scrolling pattern on a small target shimmers | Flat colors under about 90 px of box height |
| On Potassium, `Drawing.new("Shader")` exists without `Compile`, and `"Mesh"` and `"RenderTarget"` return nil | Feature-detect any executor-specific Drawing class before using it |
| A Drawing `Line` covers `[min, max)` along its axis, so the pixel at the larger end is not drawn | Arms ending on the right or bottom edge run to `r + 1` / `b + 1` |
| With 44 targets (14 players, 30 dummies) and the template with all extensions, the ESP bracket is 0.60 ms on average and 1.74 ms at p99, adding 0.40 ms of frame time | The architecture holds a full server well under a millisecond |

## Not in the docs

Verify these on your executor and game.

- Pixel rounding of GUI strokes (`UIStroke`). Frames were checked, strokes were not.
- Whether a Highlight parented under CoreGui / `gethui()` renders on all engine versions. It does on the one checked.
- `UserInputService:GetMouseLocation` space relative to `DeviceSafeInsets` on notched devices.
- The reference point of the Humanoid "height" formulas.
- Drawing API behavior on other executors. Re-run the pixel audit on each.
