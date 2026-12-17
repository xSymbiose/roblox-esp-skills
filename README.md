<h1 align="center">Roblox ESP Skills</h1>

<p align="center">
  <b>Fast, clean ESPs.</b> Teach your AI agent to build Roblox ESPs that cost almost nothing per frame, draw exactly, and never leak.
</p>

<p align="center">
  <a href="#install">Install</a>&nbsp;&nbsp;&nbsp;
  <a href="#skills">Skills</a>&nbsp;&nbsp;&nbsp;
  <a href="#tools">Tools</a>&nbsp;&nbsp;&nbsp;
  <a href="CHANGELOG.md">Changelog</a>
</p>

---

Skills for any agent that writes Roblox / Luau ESPs on an executor: boxes, health bars, names, distance, weapons, tracers, chams, skeletons, NPC and item ESP, with the Drawing API or GUI.

Once installed, the agent knows **what costs frames** in an ESP, **how to build it instead**, and **the mistakes never to make**, whether it writes a new ESP, reviews yours, or hunts down an FPS drop.

## What the agent learns

**What costs frames.** The patterns that turn an ESP into an FPS drop, and how to spot them:

- one `RenderStepped` connection per player, never disconnected when they leave
- `GetChildren`, `GetDescendants`, `FindFirstChild`, `WaitForChild` every frame, for every player
- `ColorSequence.new`, `string.format`, RichText, `Parent` and style rewritten every frame
- web calls like `IsFriendsWith` inside the render loop
- `UIListLayout` and `AutomaticSize` around every target, relaid out every frame
- dynamic boxes projecting 8 corners of every part

**What to do.** One loop bound right after the camera, objects created once and reused across respawns, a compare cache so unchanged values cost nothing, a slow tick for text, health, team, weapon, visibility and chams ranking, culling before projection, a game Adapter, one unload a re-execute calls first.

**Exact geometry.** Viewport vs screen space, points behind the camera, head-to-feet and FOV-correct boxes, cached extents, 3D and corner boxes, skeletons, tracers, off-screen arrows.

**Every situation handled.** A player dies, leaves, respawns, streams out, sits in a vehicle, joins mid-round, or the script is re-executed: the ESP fades, rebinds or cleans up, never sticks or doubles.

**The mistakes never to make.** Mirrored boxes behind you, chams lost after respawn or past the Highlight limit, stale weapons, doubled ESP after re-execute, and the design ones: rainbow, glow everywhere, every element on, unreadable text.

## Install

```bash
npx skills@latest add xSymbiose/roblox-esp-skills
```

Or, in Claude Code, install it as a plugin:

```
/plugin marketplace add xSymbiose/roblox-esp-skills
/plugin install roblox-esp@xsymbiose-esp
```

Plugin skills are namespaced, so you call them as `/roblox-esp:roblox-esp-architecture`, `/roblox-esp:roblox-esp-audit`, and so on. The agent also picks them up on its own when your request matches, like "make me an ESP", "my ESP drops FPS with 30 players" or "boxes are mirrored when players are behind me".

## Skills

### Build it right

- **[roblox-esp-performance](skills/roblox-esp-performance/SKILL.md)**: the main skill. Hard rules, what costs what, the per-frame pass, the compare cache, the slow tick, a symptom table, and a review checklist. With an [optimization log](skills/roblox-esp-performance/references/optimization-log.md) of every measured fix, [before and after examples](skills/roblox-esp-performance/references/examples.md), and [engine facts](skills/roblox-esp-performance/references/engine-facts.md) checked against the Roblox Creator Docs.
- **[roblox-esp-architecture](skills/roblox-esp-architecture/SKILL.md)**: the structure of a complete ESP, and **[esp-template.lua](skills/roblox-esp-architecture/references/esp-template.lua)**, a reference ESP to start from: box, corner box, fill, health bar, name, distance, weapon, tracer, chams capped and ranked nearest first, visible check, team check, NPCs, fades on death, leave and distance, live settings, `Configure` for themes and configs, `Use` for [extensions](skills/roblox-esp-architecture/references/extensions) (skeleton, flags, OOF arrows, radar, 3D box, engine box, glow, split chams, designed chams and presets, box image), full unload. Tested in a live server. With [adapter examples](skills/roblox-esp-architecture/references/adapters.md) for games with their own characters, health, teams and weapons.
- **[roblox-esp-math](skills/roblox-esp-math/SKILL.md)**: projection and geometry, done exact and cheap.
- **[roblox-esp-pixel](skills/roblox-esp-pixel/SKILL.md)**: pixel-perfect rendering. One pixel grid, snapped edges, symmetric boxes, exact inline and outline, stroke weights, bars flush with the box, no 1px jitter, Drawing's pixel rules measured in game, a [pixel test harness](skills/roblox-esp-pixel/scripts/pixel-test.lua) and an automatic [pixel audit](skills/roblox-esp-pixel/scripts/pixel-audit.py).
- **[roblox-esp-boxes](skills/roblox-esp-boxes/SKILL.md)**: every box, tested in game. Rig, bounds, corner, filled, 3D with near-plane clipping, engine boxes, glow (layered rings, 9-slice image, model glow), an image inside the box (each player's avatar, or any image), stroke weights, gutters.
- **[roblox-esp-chams](skills/roblox-esp-chams/SKILL.md)**: every chams system, tested in game. Highlight chams by default (any executor), split visible / hidden chams, designed chams in pure Luau with animated patterns (lava, ocean, lightning, galaxy, ice, flames, plasma, circuits, scales) and [50 presets](skills/roblox-esp-chams/references/presets.md) with a tuning guide the measured engine rules and the mistakes not to repeat.
- **[roblox-esp-elements](skills/roblox-esp-elements/SKILL.md)**: the contract and the traps of every element, with a cost sheet.
- **[roblox-esp-renderers](skills/roblox-esp-renderers/SKILL.md)**: Drawing, GUI, Highlight, adornments, BillboardGui, fonts, mobile executors, and [drawing-gui.lua](skills/roblox-esp-renderers/references/drawing-gui.lua), a Drawing API on GUI for executors without Drawing.
- **[roblox-esp-targets](skills/roblox-esp-targets/SKILL.md)**: players, respawns, death, leave, custom characters, StreamingEnabled, vehicles, teams, friends, NPCs, items, visible check.
- **[roblox-esp-radar](skills/roblox-esp-radar/SKILL.md)**: radar and off-screen arrows, fully themable: square or round, draggable and anchored, categories with their own colors, names, custom markers, arrows on a ring or the screen edge.
- **[roblox-esp-config](skills/roblox-esp-config/SKILL.md)**: saved configs, per-game profiles, keybinds, a panic key, and wiring to a UI.

### Make it look designed

- **[roblox-esp-unslop](skills/roblox-esp-unslop/SKILL.md)**: readable and calm. Palette, typography, layout, defaults, five tests.
- **[roblox-esp-themes](skills/roblox-esp-themes/SKILL.md)**: ten ready themes in [themes.lua](skills/roblox-esp-themes/references/themes.lua) (clean, minimal, classic, high contrast, colorblind-safe, pastel, night, daylight, team, retro), and how to write your own.

### Check and fix

- **[roblox-esp-debug](skills/roblox-esp-debug/SKILL.md)**: a symptom to cause table for everything visibly wrong.
- **[roblox-esp-audit](skills/roblox-esp-audit/SKILL.md)**: measure with the bench, name the cause, fix, measure again, report.
- **[roblox-esp-review](skills/roblox-esp-review/SKILL.md)**: a strict review with findings by severity and a verdict.

### Not sure?

- **[ask-roblox-esp](skills/ask-roblox-esp/SKILL.md)**: describe your situation and it points you to the right skill.

## Repository layout

```
skills/
  ask-roblox-esp/            router: which skill for which situation
  roblox-esp-performance/    the rules; references: engine-facts, optimization-log, examples
  roblox-esp-architecture/   the structure; references: esp-template.lua, adapters, extensions/
    references/extensions/   every add-on for the template, plugged in with ESP.Use:
                             skeleton, flags, arrows, radar, box3d, box-adornment, glow,
                             split-chams, viewport-chams, chams-themes (50 presets), box-image
  roblox-esp-math/           projection and geometry
  roblox-esp-pixel/          pixel-perfect rules; scripts: pixel-test.lua, capture.py, pixel-audit.py
  roblox-esp-boxes/          every box type
  roblox-esp-chams/          every chams system; references: highlight, presets, mistakes
  roblox-esp-elements/       bars, text, flags, skeleton, tracers, fades
  roblox-esp-renderers/      Drawing, GUI, Highlight, adornments, ViewportFrame; references: drawing-gui.lua
  roblox-esp-targets/        players, NPCs, items, respawns, streaming, teams
  roblox-esp-radar/          radar and off-screen arrows
  roblox-esp-config/         saved configs, profiles, keybinds
  roblox-esp-unslop/         design; references: glossary
  roblox-esp-themes/         ten ESP themes; references: themes.lua
  roblox-esp-debug/          symptom to cause
  roblox-esp-audit/          measuring; scripts: esp-bench.lua
  roblox-esp-review/         strict review; scripts: esp-lint.mjs and its tests
evals/                       prompts to compare an agent with and without the skills
.github/workflows/check.yml  CI: linter, Luau compile, selene, links, Python tools
```

Every skill is a `SKILL.md` with its own references and scripts beside it. All Luau code that runs in game lives in `roblox-esp-architecture/references` (the template and its extensions), so one `ESP.Use` loads any of it.

## Checked against the docs

Every engine fact the skills rely on (Highlight's 255 limit and its cost, adornment shading and culling, `IgnoreGuiInset` and `ScreenInsets`, `BindToRenderStep` priorities, Humanoid heights, streaming, raycast params, UIStroke and UIGradient behavior) was read from the Roblox Creator Docs and is listed with its consequence for an ESP in [engine-facts.md](skills/roblox-esp-performance/references/engine-facts.md). What the docs do not say is listed too, marked "verify in game". The words used everywhere are the ones ESP designers use: see the [glossary](skills/roblox-esp-unslop/references/glossary.md).

## Tools

**A linter** that finds the per-frame callbacks, follows the functions they call, and flags what should never run there, plus leaks and lifecycle gaps. No dependencies:

```bash
node skills/roblox-esp-review/scripts/esp-lint.mjs path/to/esp.lua
```

It catches tree walks, yields, web calls and bounding-box walks per frame, leaks and lifecycle gaps; the reference template and every shipped file lint clean. Its own tests: `node skills/roblox-esp-review/scripts/tests/run-tests.mjs`.

**CI** ([check.yml](.github/workflows/check.yml)): linter tests, `luau-compile` on every shipped `.lua` file, and `selene` with an [executor globals](executor.yml) standard for undefined variables.

**Evals** ([evals/evals.json](evals/evals.json)): prompts in English and French to compare an agent with and without the skills.

**A pixel audit** for the PC: [capture.py](skills/roblox-esp-pixel/scripts/capture.py) grabs the game window losslessly (even behind other windows), [pixel-audit.py](skills/roblox-esp-pixel/scripts/pixel-audit.py) checks every box: no missing or blended pixel, pure black outline, equal sides, even corner arms, health bar flush:

```bash
python skills/roblox-esp-pixel/scripts/capture.py shot.png
python skills/roblox-esp-pixel/scripts/pixel-audit.py shot.png --marked marked.png
```

**A benchmark** to run in the executor after your ESP: it times the render step between two bound brackets, compares frame time with the ESP on and off, and can spawn local dummy rigs to simulate a full server: [esp-bench.lua](skills/roblox-esp-audit/scripts/esp-bench.lua).

## Results

The reference ESP, measured with `esp-bench.lua` in a live server (Potassium, desktop):

| Scenario | ESP cost per frame |
| --- | --- |
| 44 targets (14 players + 30 dummies), template with every extension | 0.60 ms average, 1.74 ms p99, no frame over 20 ms; +0.40 ms frame time |
| 15 targets, every extension loaded, after the optimization pass | ESP Lua 0.23 ms per frame (0.50 before) |
| Designed (animated) chams, 9 targets on screen | ~0.8 ms of frame over the ESP without chams (13.5 ms before culling and BulkMoveTo) |

Every fix behind these numbers, and how it was measured: [optimization-log.md](skills/roblox-esp-performance/references/optimization-log.md).

Pixel audit of the live ESP's boxes: every audited box passed (pure black outline, no missing pixel, equal sides). Deliberately misplaced boxes (half-pixel positions) fail it, as they should.

Measure your own ESP before and after with the same bench.

## Works with

Any executor with the Drawing API, or the GUI renderer where Drawing is missing. Nothing depends on one game: game-specific characters, health, teams and weapons go in a small Adapter.

## Related

- [Roblox UI Skills](https://github.com/xSymbiose/roblox-ui-skills): the same approach for hubs and menus, to build the settings UI of your ESP.

## License

MIT.
