---
name: ask-roblox-esp
description: Ask which skill fits your situation when building, optimizing, fixing or reviewing a Roblox / Luau ESP. A router over the skills in this repo.
disable-model-invocation: true
---

# Ask Roblox ESP

Before stating what a skill does or recommending one, read that skill's SKILL.md: the summaries here are for orientation only. Engine facts are in `roblox-esp-performance/references/engine-facts.md`, the vocabulary in `roblox-esp-unslop/references/glossary.md`. Then recommend **one** skill (or one short sequence) for the user's situation, say why in a sentence, and name the skill they would reach for next. Do not list the whole map back at them.

## The skills

Build it right:

- **`roblox-esp-performance`**: the rules. One loop, objects created once, compare cache, slow tick, no tree walks or yields per frame, culling, the checklist. Read it whenever you write or change ESP code.
- **`roblox-esp-architecture`**: the structure, with a complete reference ESP to start from. Registry, records, Adapter, lifecycle, settings, UI wiring, unload.
- **`roblox-esp-math`**: projection, behind the camera, boxes, FOV, 3D and corner boxes, skeleton, snaplines, OOF arrows.
- **`roblox-esp-pixel`**: pixel-perfect drawing. Snapping, symmetric boxes, inline and outline, flush bars, no jitter, the pixel harness.
- **`roblox-esp-elements`**: one element at a time. Box, bars, text stack, chams and the Highlight limit, skeleton, tracers, arrows, fade, colors.
- **`roblox-esp-boxes`**: the box types. Rig, bounds, corner, filled, 3D with near-plane clipping, engine boxes, glow, stroke weights, gutters, the load-order trap.
- **`roblox-esp-chams`**: chams. Highlight by default, split visible / hidden, designed animated chams with 50 presets and a tuning guide, the engine rules and the mistakes to avoid.
- **`roblox-esp-renderers`**: Drawing vs GUI vs Highlight vs BillboardGui, fonts, executor support, the renderer interface.
- **`roblox-esp-targets`**: players, respawns, death, leave, custom characters, streaming, vehicles, teams, friends, NPCs, items, visible check.
- **`roblox-esp-radar`**: radar and off-screen arrows. Shapes, drag and anchors, categories, markers, arrow styles, all themable.
- **`roblox-esp-config`**: saved configs, per-game profiles, keybinds, panic key, UI wiring.

Make it look designed:

- **`roblox-esp-unslop`**: readable and calm, one accent, sensible defaults.
- **`roblox-esp-themes`**: ten ready themes, writing your own, theme pickers, per-map themes.

Check and fix:

- **`roblox-esp-debug`**: something is visibly wrong.
- **`roblox-esp-audit`**: it costs FPS. Measure with the bench, name the cause, fix, measure again.
- **`roblox-esp-review`**: strict review with the linter, findings by severity and a verdict.

## The flow

1. **New ESP** → `roblox-esp-architecture` (start from the template), with `roblox-esp-performance` open, `roblox-esp-targets` for the game's characters, `roblox-esp-elements` per element, `roblox-esp-boxes` and `roblox-esp-chams` for those two, `roblox-esp-unslop` for defaults, `roblox-esp-themes` for presets, `roblox-esp-config` to save settings and bind keys, `roblox-esp-radar` if it needs a radar or arrows.
2. **It is wrong on screen** → `roblox-esp-debug`, then `roblox-esp-math` if it is geometry, `roblox-esp-pixel` if it is soft, off by one or jittery (check it with `pixel-audit.py`).
3. **It drops FPS** → `roblox-esp-audit` to measure, with `roblox-esp-performance/references/optimization-log.md` for the known fixes.
4. **It looks cheap** → `roblox-esp-unslop`.
5. **Before shipping** → `roblox-esp-review`, then `roblox-esp-audit` on a full server or 30 dummies.
