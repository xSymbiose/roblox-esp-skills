<p align="center">
  <img src="assets/chams-showcase.png" width="840" alt="Eight rigs with animated chams made with the skills: Lilac, Ocean, Amethyst, Galaxy, Arcane, Gold, Blaze and Cyber">
</p>

<h1 align="center">Roblox ESP Skills</h1>

<p align="center">
  <b>Optimize your ESP.</b> Teach your AI agent what costs frames in a Roblox ESP, how to draw it right, and the mistakes never to make.
</p>

<p align="center">
  <a href="#install">Install</a>&nbsp;&nbsp;&nbsp;
  <a href="#skills">Skills</a>&nbsp;&nbsp;&nbsp;
  <a href="#results">Results</a>&nbsp;&nbsp;&nbsp;
  <a href="#tools">Tools</a>&nbsp;&nbsp;&nbsp;
  <a href="CHANGELOG.md">Changelog</a>
</p>

---

Skills for any agent that writes Roblox / Luau ESPs on an executor: boxes, health bars, names, distance, weapons, tracers, chams, skeletons, NPC and item ESP, with the Drawing API or GUI.

Once installed, the agent knows **what costs frames** in an ESP, **how to build it instead**, and **the mistakes never to make**, whether it writes a new ESP, reviews yours, or hunts down an FPS drop.

## What the agent learns

**What costs frames.** The patterns that turn an ESP into an FPS drop, and how to spot them in code:

- one `RenderStepped` connection per player, never disconnected when they leave
- `GetChildren`, `GetDescendants`, `FindFirstChild`, `WaitForChild` every frame, for every player
- `ColorSequence.new`, `string.format`, RichText, `Parent` and style rewritten every frame
- web calls like `IsFriendsWith` inside the render loop
- `UIListLayout` and `AutomaticSize` around every target, laid out again every frame
- dynamic boxes projecting 8 corners of every part

**What to do.** One loop bound right after the camera, objects created once and reused across respawns, a compare cache so unchanged values cost nothing, a slow tick for text, health, team, weapon, visibility and chams ranking, culling before projection, a game Adapter, and one unload that a re-execute calls first.

**The geometry.** Viewport vs screen space, points behind the camera, head-to-feet and FOV-correct boxes, cached extents, 3D and corner boxes, skeletons, tracers, off-screen arrows.

**The lifecycle.** A player dies, leaves, respawns, streams out, sits in a vehicle, joins mid-round, or the script is re-executed. The ESP fades, rebinds or cleans up, and never sticks or doubles.

**The mistakes never to make.** Mirrored boxes behind you, chams lost after respawn or past the Highlight limit, stale weapons, a doubled ESP after re-execute, and the design ones: rainbow colors, glow everywhere, every element on, unreadable text.

**How to prove it.** A bench that times the ESP per frame, a pixel audit for the boxes, and a linter that catches the per-frame mistakes before review:

```bash
node skills/roblox-esp-review/scripts/esp-lint.mjs path/to/esp.lua
```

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

- **[roblox-esp-performance](skills/roblox-esp-performance/SKILL.md)**: the main skill. Hard rules, what costs what, the per-frame pass, the compare cache, the slow tick, a symptom table, and a review checklist. With an [optimization log](skills/roblox-esp-performance/references/optimization-log.md) of the fixes and what each one saved, [before and after examples](skills/roblox-esp-performance/references/examples.md), and [engine facts](skills/roblox-esp-performance/references/engine-facts.md) checked against the Roblox Creator Docs.
- **[roblox-esp-architecture](skills/roblox-esp-architecture/SKILL.md)**: the structure of a complete ESP, and **[esp-template.lua](skills/roblox-esp-architecture/references/esp-template.lua)**, a reference ESP to start from. Box, corner box, fill, health bar, name, distance, weapon, tracer, chams capped and ranked nearest first, visible check, team check, NPCs, fades on death, leave and distance, live settings, `Configure` for themes and configs, `Use` for [extensions](skills/roblox-esp-architecture/references/extensions) (skeleton, flags, OOF arrows, radar, 3D box, engine box, glow, split chams, designed chams and presets, box image), and a full unload. With [adapter examples](skills/roblox-esp-architecture/references/adapters.md) for games with their own characters, health, teams and weapons.
- **[roblox-esp-math](skills/roblox-esp-math/SKILL.md)**: projection and geometry, correct and cheap.
- **[roblox-esp-pixel](skills/roblox-esp-pixel/SKILL.md)**: pixel-perfect rendering. One pixel grid, snapped edges, symmetric boxes, inline and outline at the right width, stroke weights, bars flush with the box, no 1px jitter, Drawing's own pixel rules, a [pixel test harness](skills/roblox-esp-pixel/scripts/pixel-test.lua) and an automatic [pixel audit](skills/roblox-esp-pixel/scripts/pixel-audit.py).
- **[roblox-esp-boxes](skills/roblox-esp-boxes/SKILL.md)**: the box types. Rig, bounds, corner, filled, 3D with near-plane clipping, engine boxes, glow (layered rings, 9-slice image, model glow), an image inside the box (each player's avatar, or any image), stroke weights, gutters.
- **[roblox-esp-chams](skills/roblox-esp-chams/SKILL.md)**: the chams systems. Highlight chams by default (any executor), split visible / hidden chams, and designed chams in pure Luau with animated patterns (lava, ocean, lightning, galaxy, ice, flames, plasma, circuits, scales). With [53 presets](skills/roblox-esp-chams/references/presets.md), a tuning guide, the engine rules they depend on, and the mistakes to avoid.
- **[roblox-esp-elements](skills/roblox-esp-elements/SKILL.md)**: the contract and the traps of each element, with a cost sheet.
- **[roblox-esp-renderers](skills/roblox-esp-renderers/SKILL.md)**: Drawing, GUI, Highlight, adornments, BillboardGui, fonts, mobile executors, and [drawing-gui.lua](skills/roblox-esp-renderers/references/drawing-gui.lua), a Drawing API on GUI for executors without Drawing.
- **[roblox-esp-targets](skills/roblox-esp-targets/SKILL.md)**: players, respawns, death, leave, custom characters, StreamingEnabled, vehicles, teams, friends, NPCs, items, visible check.
- **[roblox-esp-radar](skills/roblox-esp-radar/SKILL.md)**: radar and off-screen arrows, themable. Square or round, draggable and anchored, categories with their own colors, names, custom markers, arrows on a ring or the screen edge.
- **[roblox-esp-config](skills/roblox-esp-config/SKILL.md)**: saved configs, per-game profiles, keybinds, a panic key, and wiring to a UI.

### Make it look designed

- **[roblox-esp-unslop](skills/roblox-esp-unslop/SKILL.md)**: readable and calm. Palette, typography, layout, defaults, five tests.
- **[roblox-esp-themes](skills/roblox-esp-themes/SKILL.md)**: ten ready themes in [themes.lua](skills/roblox-esp-themes/references/themes.lua) (clean, minimal, classic, high contrast, colorblind-safe, pastel, night, daylight, team, retro), and how to write your own.

### Check and fix

- **[roblox-esp-debug](skills/roblox-esp-debug/SKILL.md)**: a symptom to cause table for what is visibly wrong.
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
    references/extensions/   the add-ons for the template, plugged in with ESP.Use:
                             skeleton, flags, arrows, radar, box3d, box-adornment, glow,
                             split-chams, viewport-chams, chams-themes (53 presets), box-image
  roblox-esp-math/           projection and geometry
  roblox-esp-pixel/          pixel-perfect rules; scripts: pixel-test.lua, capture.py, pixel-audit.py
  roblox-esp-boxes/          box types
  roblox-esp-chams/          chams systems; references: highlight, presets, mistakes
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

Each skill is a `SKILL.md` with its own references and scripts beside it. The Luau code that runs in the executor lives in `roblox-esp-architecture/references` (the template and its extensions), so one `ESP.Use` loads any of it.

## Checked against the docs

The engine facts the skills rely on come from the Roblox Creator Docs: Highlight's 255 limit and its cost, adornment shading and culling, `IgnoreGuiInset` and `ScreenInsets`, `BindToRenderStep` priorities, Humanoid heights, streaming, raycast params, UIStroke and UIGradient behavior. Each one is listed with what it means for an ESP in [engine-facts.md](skills/roblox-esp-performance/references/engine-facts.md). What the docs do not say is listed too, marked "verify in game". The skills use the words ESP designers use, collected in the [glossary](skills/roblox-esp-unslop/references/glossary.md).

## Results

The reference ESP on a desktop executor client, timed with `esp-bench.lua`:

| Scenario | ESP cost per frame |
| --- | --- |
| 44 targets (14 players + 30 dummies), template with every extension | 0.60 ms average, 1.74 ms p99, no frame over 20 ms; +0.40 ms frame time |
| 15 targets, every extension loaded, after the optimization pass | ESP Lua 0.23 ms per frame (0.50 before) |
| Designed (animated) chams, 9 targets on screen | ~0.8 ms of frame over the ESP without chams (13.5 ms before culling and BulkMoveTo) |

The fixes behind these numbers are in [optimization-log.md](skills/roblox-esp-performance/references/optimization-log.md).

All boxes of the reference ESP pass the pixel audit: pure black outline, no missing pixel, equal sides. Boxes placed on half pixels fail it, as they should.

Run the same bench on your own ESP before and after a change.

## Tools

**A linter** that finds the per-frame callbacks, follows the functions they call, and flags what should never run there. No dependencies:

```bash
node skills/roblox-esp-review/scripts/esp-lint.mjs path/to/esp.lua
```

It catches tree walks, yields, web calls and bounding-box walks per frame, leaks and lifecycle gaps. The reference template and the shipped files pass it. Its own tests run with `node skills/roblox-esp-review/scripts/tests/run-tests.mjs`.

**CI** ([check.yml](.github/workflows/check.yml)) runs the linter tests, `luau-compile` on each shipped `.lua` file, and `selene` with an [executor globals](executor.yml) standard for undefined variables.

**Evals** ([evals/evals.json](evals/evals.json)) are prompts in English and French to compare an agent with and without the skills.

**A pixel audit** for the PC. [capture.py](skills/roblox-esp-pixel/scripts/capture.py) grabs the game window losslessly, even behind other windows, and [pixel-audit.py](skills/roblox-esp-pixel/scripts/pixel-audit.py) checks each box for missing or blended pixels, a pure black outline, equal sides, even corner arms and a flush health bar:

```bash
python skills/roblox-esp-pixel/scripts/capture.py shot.png
python skills/roblox-esp-pixel/scripts/pixel-audit.py shot.png --marked marked.png
```

**A benchmark** to run in the executor after your ESP: [esp-bench.lua](skills/roblox-esp-audit/scripts/esp-bench.lua). It times the render step between two bound brackets, compares frame time with the ESP on and off, and can spawn local dummy rigs to simulate a full server.

## Works with

Any executor with the Drawing API, or the GUI renderer where Drawing is missing. Nothing depends on one game: game-specific characters, health, teams and weapons go in a small Adapter.

## Related

- [Roblox UI Skills](https://github.com/xSymbiose/roblox-ui-skills): the same approach for hubs and menus, to build the settings UI of your ESP.

## License

MIT.
