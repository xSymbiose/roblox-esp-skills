# Chams Mistakes to Avoid

Part of [roblox-esp-chams](../SKILL.md). Check a new chams system against the whole list.

1. **Never put two Highlights on one character for two colors.** Only the newest renders. Use per-part Highlights or a viewport.
2. **Clear `Adornee` when a Highlight is off.** A disabled Highlight that keeps its `Adornee` still owns the model and hides other highlights.
3. **Never put a Highlight on a transparent "ghost".** Nothing renders at any transparency above 0.
4. **Share one ViewportFrame instead of one full-screen viewport per target.** Each one costs about 1.35 ms, and 4 of them stutter.
5. **Do not fake a glow with inflated copies.** Up close they give stepped outlines, nothing like a blur. Chams have no halo by default.
6. **Never put a rectangle glow (box glow) under chams.** A glow follows the silhouette or is absent.
7. **Do not animate with `Texture.OffsetStuds` alone.** Meshes ignore it and stay frozen. Scroll the image itself.
8. **Never add `Texture` children to MeshParts.** They are invisible there. Use `TextureContent` with a colored copy.
9. **Never put a `Texture` on the classic head's SpecialMesh.** It shows black bands on the sides. Rebuild the head as a real mesh.
10. **Do not keep a cylinder as the head.** Its flat top gives the wrong silhouette. Fit the real shape and check it on a capture.
11. **Reset cached colors whenever textures are rebuilt.** A tint applied before the textures exist is cached and never reaches them, and the chams come out gray.
12. **Do not show a fine pattern on a target a few pixels tall.** EditableImages have no mipmaps, so the scrolling pattern shimmers, and far arms look like they flicker. Below `PatternMinHeight` (90 px) the tiles grow coarser.
13. **No string keys or new tables per frame in the color pass.** It runs each frame while animating, so its work stays to compares and writes.
14. **Never call an executor-only API by default** (`Drawing.new("Mesh")`). It errors on executors without it. Detect it and fall back.
15. **Never trust a JPEG screenshot for pixel checks.** Its edges come out gray. Use `capture.py`, which is lossless.
16. **Keep clones opaque.** With semi-transparent clones (Opacity 0.9 as part Transparency 0.1), the engine's transparency sort drops the Textures of some faces depending on the camera angle, and a leg flickers between patterned and plain as the camera moves. Opacity is the viewport's `ImageTransparency`.
17. **Do not turn far targets flat by default.** Far players lose the look. They keep the pattern with tiles 1.5× to 3× larger, and go flat only if the user sets `FlatBelow`, which is off by default because a flat far target reads as "no chams".
18. **Offset a MeshPart made from a FileMesh by its bounds center.** A MeshPart is centered on its bounds and a SpecialMesh on the mesh origin, so placing it at the part's CFrame puts the hat inside the head. Shift by the bounds center (from the vertices) times Scale, plus `Offset`. That lands within 2 to 3 px in a 30° close-up and under 1 px at play distance.
19. **Give hats and tools the chams too.** A file mesh takes no Texture, but `CreateMeshPartAsync` on its MeshId gives a MeshPart that does. Everything on the body gets the chams, tools included.
20. **Find worn items with `FindFirstAncestorWhichIsA`, not `part.Parent:IsA("Accessory")`.** The parent check misses nested handles and tools.
21. **Cap high on a fixed-cost renderer.** The shared viewport costs the same for 1 or 40 targets, and `MaxTargets = 10` in Shared mode leaves the farthest players of a 12-player server without chams. Use 40, and cap low only where each target costs a render (PerTarget).
22. **Cull targets that are off screen.** A ViewportFrame draws everything inside it. Culling them takes a frame from 18.5 ms to 6.65 ms with no visible change.
23. **Move clones with one `WorldModel:BulkMoveTo` per frame, not a `CFrame` write per part.** Each moved part costs engine time, and for the same 9 targets BulkMoveTo takes 2.9 ms against 9.3 ms.
24. **Find the real cost before cutting quality.** Removing textures, layers, patterns, Neon, opacity or triangles changes almost nothing. The cost is the moved parts on screen.
25. **No `GetDescendants` per frame in helper scripts**, such as an anti-fling over all characters. Cache the parts per character and update the list on `DescendantAdded`.
26. **Animate Part faces with Texture offsets, not by scrolling the image.** An image shifts by whole texture pixels, and on a slow axis those steps read as a vibration. Offsets are sub-pixel. Only MeshParts, which cannot offset a texture, scroll their image, at 256 px for finer steps.
27. **Give each generated pattern hash the period of its own grid.** Stars placed on a 32-cell grid with a hash that wraps at 8 repeat every two cells and line up in a visible lattice.
28. **Do not let the pattern restart on every body part.** Per-part UVs make the body read as separate pieces moving on their own. Project the pattern once in the character's rest pose and carry the gradient in vertex colors (the skin).
29. **Do not show a target before its look is ready.** Hide it until the pattern is generated and the skin is built: a flash of plain colors at load looks broken.
30. **Do not try to match the real mesh edge by growing the clone.** Far meshes render at a lower detail level whose edge no clone matches, and growing an open mesh such as hair along its normals moves it to one side. Hide the covered real parts while the chams show (`LocalTransparencyModifier`), except when a Highlight outline needs them.
31. **Do not offset a MeshPart made from an EditableMesh by its bounds center.** Unlike an asset MeshPart, it keeps the mesh's own origin.
32. **Do not project each triangle from its dominant axis alone.** The pattern jumps wherever the axis changes, in a zigzag across round heads. Unwrap each part from the front: sides wrap around a box, and fold mirrored on round parts.
33. **Sample noise at a scale only with the matching period.** `fbm(u * 0.5, v * 0.5)` with the default period ends the tile mid-period: a straight line at every tile edge, across the whole body.
34. **Do not let the real body show through the chams.** At 90% opacity its face and part edges read as lines across the look. Hide it, or, with an outline, fill the Highlight solid.
