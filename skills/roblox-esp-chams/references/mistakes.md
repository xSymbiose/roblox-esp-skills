# Chams: Mistakes Not to Repeat

Part of [roblox-esp-chams](../SKILL.md). Each was made, seen in a live server, and fixed. Check every new chams system against the whole list.

Each of these was made, seen in game, and fixed. Check every new chams system against them:

1. **Two Highlights on one character** for two colors: only the newest renders. Use per-part Highlights or a viewport.
2. **Disabling a Highlight and keeping its `Adornee`**: it still owns the model and hides others. Clear `Adornee` when off.
3. **A Highlight on a transparent "ghost"**: nothing renders at any transparency above 0.
4. **One full-screen ViewportFrame per target**: ~1.35 ms each; 4 of them stuttered. Share one viewport.
5. **Inflated copies as a glow**: stepped outlines up close, nothing like a blur. No halo by default.
6. **A rectangle glow (box glow) under chams**: the glow must follow the silhouette, or be absent.
7. **Animating with `Texture.OffsetStuds` only**: meshes ignore it and stay frozen. Scroll the image itself.
8. **`Texture` children on MeshParts**: invisible. Use `TextureContent` with a colored copy.
9. **`Texture` on the classic head's SpecialMesh**: black bands on its sides. Rebuild the head as a real mesh.
10. **A cylinder standing in for the head**: flat top, wrong silhouette. Fit the real shape and measure it.
11. **Tinting before the textures exist**: the tint is cached and never applied (gray chams). Reset cached colors whenever textures are rebuilt.
12. **A pattern on a target a few pixels tall**: EditableImages have no mipmaps, the scrolling pattern shimmers ("flickering arms" far away). Flat colors under `PatternMinHeight` (90 px).
13. **Per-frame string keys or tables**: the color pass runs every frame while animating; keep its work to compares and writes.
14. **Calling an executor-only API by default** (`Drawing.new("Mesh")`): errors on executors without it. Detect, fall back, never default.
15. **Trusting a JPEG screenshot** for pixel checks: edges come out gray. Use `capture.py` (lossless).
16. **Semi-transparent clones** (Opacity 0.9 as part Transparency 0.1): the engine's transparency sort drops some faces' Textures depending on the camera angle; a leg flickered between patterned and plain as the camera moved. Clones stay opaque; opacity is the viewport's `ImageTransparency`.
17. **Flat colors for every far target**: players far away lost the look. Far targets keep the pattern with tiles 1.5× to 3× larger; flat colors only if the user sets `FlatBelow` (off by default: a flat far target reads as "no chams").
18. **Placing a MeshPart made from a FileMesh at the part's CFrame**: a MeshPart is centered on its bounds, a SpecialMesh on the mesh origin; the hat sat inside the head. Shift by the bounds center (from the vertices) times Scale, plus `Offset`. Measured after the fix: within 2 to 3 px at a 30° close-up, under 1 px at play distance.
19. **Leaving hats untextured or out**: a file mesh takes no Texture, but `CreateMeshPartAsync` on its MeshId gives a texturable MeshPart. Everything on the body gets the chams, tools included.
20. **Filtering worn items by `part.Parent:IsA("Accessory")`**: misses nested handles and tools. Use `FindFirstAncestorWhichIsA`.
21. **A low cap on a fixed-cost renderer**: `MaxTargets = 10` in Shared mode left the farthest players of a 12-player server without chams. The shared viewport costs the same for 1 or 40 targets: cap high (40), cap low only where each target costs a render (PerTarget).
22. **Rendering targets that are off screen**: a ViewportFrame draws everything inside it. Culling them took 18.5 ms down to 6.65 ms with no visible change.
23. **A `CFrame` write per clone part**: each moved part costs engine time. One `WorldModel:BulkMoveTo` per frame took 9.3 ms down to 2.9 ms for the same 9 targets.
24. **Optimizing the wrong thing**: removing textures, layers, patterns, Neon, opacity or triangles changed almost nothing (measured). Measure each piece before cutting quality.
25. **A per-frame `GetDescendants`** in a helper script (an anti-fling over every character): cache the parts per character and update the list on `DescendantAdded`.
