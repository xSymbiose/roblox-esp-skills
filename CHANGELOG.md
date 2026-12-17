# Changelog

## 1.0.0

First release.

### Skills

- `roblox-esp-performance`: the per-frame rules, cost table, symptom table, compare cache, slow tick, executor notes, review checklist, optimization log (measured cases, method, anti-patterns)
- `roblox-esp-architecture`: registry, records, Adapter, lifecycle, settings, UI wiring, unload, and `esp-template.lua`, a complete reference ESP with fades on death, leave and distance and `Configure`
- `roblox-esp-math`: viewport vs screen space, behind the camera and near-plane clipping, head-to-feet, FOV-correct, extents and 3D boxes, corner boxes, skeleton, tracers, off-screen arrows
- `roblox-esp-elements`: box, bars, text stack, flags, weapon icons, level of detail, chams variants and the Highlight limit, skeleton, tracers, arrows, fades, state colors, cost sheet
- `roblox-esp-renderers`: Drawing, GUI, Highlight, BillboardGui, fonts with fallback, renderer interface
- `roblox-esp-targets`: players, respawns, death and leave fades, custom characters, StreamingEnabled, vehicles, downed and spectators, teams, friends, NPCs, items, visible check on a budget
- `roblox-esp-unslop`: readable, calm ESP design, palette, defaults, five tests
- `roblox-esp-themes`: ten themes in `themes.lua`, theme rules, picker, per-map themes, custom themes
- `roblox-esp-config`: JSON configs with Color3 / Enum / Vector2 encoding, autosave, per-game profiles, keybinds, panic key, UI wiring
- `roblox-esp-radar`: rotating or fixed radar, height cues, edge clamping, off-screen arrows, pooled and capped
- `roblox-esp-debug`: symptom to cause table, debug overlay
- `roblox-esp-audit`: `esp-bench.lua` (render-step bracket, on / off frame time, local dummies), report template
- `roblox-esp-review`: strict review by severity, and `esp-lint.mjs`, a dependency-free linter that traces per-frame code
- `roblox-esp-pixel`: pixel snapping, symmetric boxes, inline and outline geometry, bars and text on the grid, jitter hysteresis, inset traps, `pixel-test.lua`
- `roblox-esp-boxes`: every box, tested in game: rig, bounds, corner, filled, 3D with near-plane clipping, engine boxes, glow, stroke weights, gutters, the character load-order trap
- `roblox-esp-chams`: every chams system (Highlight default, split, designed in pure Luau), measured engine rules, heads and meshes table, 15 mistakes not to repeat, `presets.md` with 50 presets and every knob
- `ask-roblox-esp`: router over the skills

### References and tools

- `engine-facts.md`: every engine fact checked against the Roblox Creator Docs (Highlight 255 limit and cost, adornment shading and culling, insets, render priorities, Humanoid heights, streaming, raycast params, GUI classes)
- Extensions for the template (`ESP.Use`): skeleton on joint points, flags, OOF arrows (ring or edge, triangle or chevron, distance scale, pulse, categories), radar (square or round, draggable, anchored, categories, names, custom markers), 3D box, engine box, glow (layered rings or 9-slice image)
- Template: `Box.Mode` Rig or Bounds, stroke weights (`Box.Thickness`, `Box.OutlineWidth`) with gutters that follow, categories (`Adapter.GetCategory`, cached friends), rebind while a character loads, `Remove` hook, `Kit.SetLine`, `Kit.StrokeWidths`, `Kit.Folder`
- `box-image.lua`: an image inside each box with Drawing Image: each player's avatar headshot, or a file, URL or base64 image; Fit or Fill, inside the stroke
- Chams extensions: `split-chams.lua`, `viewport-chams.lua` (shared viewport, Luau-generated animated patterns, colored copies for MeshParts, fitted classic head mesh, LOD), `chams-themes.lua` (50 presets, 12 Luau-generated patterns)
- Optimization pass, measured: per-hook prebuilt lists and a zero-cost disabled path for every extension (ESP Lua 0.50 → 0.23 ms); designed chams culled off screen, moved with one `WorldModel:BulkMoveTo`, fewer parts and pose updates on small targets (13.5 → ~0.8 ms for 9 targets on screen); `optimization-log.md` replaces the third-party source lessons
- `capture.py` and `pixel-audit.py`: lossless window capture and an automatic per-box pixel audit
- Tested in a live server: template, every extension, fades, unload, bench (44 targets, 0.60 ms average ESP cost); Drawing pixel rules measured and recorded in `engine-facts.md`
- `drawing-gui.lua`: a Drawing API built on GUI, one flush per frame
- `adapters.md`, `examples.md`, `glossary.md`
- Linter rules for bounding-box walks per frame and pixel traps, linter tests, evals
- CI: linter and its tests, luau-compile on every shipped .lua, selene, broken links and skill frontmatter, the Python pixel tools
