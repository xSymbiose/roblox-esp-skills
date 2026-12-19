# Changelog

## 1.0.0

First release.

### Skills

- `roblox-esp-performance`: per-frame rules, cost table, symptom table, compare cache, slow tick, executor notes, review checklist, optimization log with cases, method and anti-patterns
- `roblox-esp-architecture`: registry, records, Adapter, lifecycle, settings, UI wiring, unload, and `esp-template.lua`, a complete reference ESP with fades on death, leave and distance, and `Configure`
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
- `roblox-esp-boxes`: rig, bounds, corner, filled, 3D with near-plane clipping, engine boxes, glow, stroke weights, gutters, the character load-order trap
- `roblox-esp-chams`: Highlight by default, split chams, designed chams in pure Luau, engine rules, heads and meshes table, 15 mistakes to avoid, `presets.md` with 53 presets and their settings
- `ask-roblox-esp`: router over the skills

### References and tools

- `engine-facts.md`: engine facts checked against the Roblox Creator Docs (Highlight 255 limit and cost, adornment shading and culling, insets, render priorities, Humanoid heights, streaming, raycast params, GUI classes), and Drawing's pixel rules
- Extensions for the template (`ESP.Use`): skeleton on joint points, flags, OOF arrows (ring or edge, triangle or chevron, distance scale, pulse, categories), radar (square or round, draggable, anchored, categories, names, custom markers), 3D box, engine box, glow (layered rings or 9-slice image)
- Template: `Box.Mode` Rig or Bounds, stroke weights (`Box.Thickness`, `Box.OutlineWidth`) with gutters that follow, categories (`Adapter.GetCategory`, cached friends), rebind while a character loads, `Remove` hook, `Kit.SetLine`, `Kit.StrokeWidths`, `Kit.Folder`
- `box-image.lua`: an image inside each box with Drawing Image, either each player's avatar headshot or a file, URL or base64 image, Fit or Fill, inside the stroke
- `box-gradient.lua`: the 2D box in GUI with one gradient across fill, inline and corners (Fade, Mirror, FadeOut, Solid), still, spinning or swaying
- `items.lua`: items from a folder as targets, with a label, color, filter and group per watch, added a few per frame
- Template: off-screen tracers to the screen edge, breathing and pulsing Highlight chams, `ESP.Flash`, per-target colors and bounds boxes, a part as a target
- Chams extensions: `split-chams.lua`, `viewport-chams.lua` (shared viewport, Luau-generated animated patterns, colored copies for MeshParts, fitted classic head mesh, LOD), `chams-themes.lua` (53 presets, 13 Luau-generated patterns)
- Faster extensions: prebuilt lists per hook and a disabled path that costs nothing (ESP Lua from 0.50 to 0.23 ms per frame)
- Faster designed chams: culled off screen, moved with one `WorldModel:BulkMoveTo`, fewer parts and pose updates on small targets (from 13.5 to about 0.8 ms for 9 targets on screen)
- `optimization-log.md`, in place of the lessons taken from third-party sources
- `capture.py` and `pixel-audit.py`: lossless window capture and an automatic per-box pixel audit
- `drawing-gui.lua`: a Drawing API built on GUI, one flush per frame
- `adapters.md`, `examples.md`, `glossary.md`
- Linter rules for bounding-box walks per frame and pixel traps, linter tests
- CI: linter and its tests, luau-compile on each shipped .lua, selene, broken links and skill frontmatter, the Python pixel tools
