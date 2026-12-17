# Optimization Log

Part of [roblox-esp-performance](../SKILL.md). Every case below was measured in a live server (desktop, 12 to 15 players, Potassium) on the reference ESP and its extensions, fixed, and measured again. Use it as the method and as the list of places frames are lost.

## How to Measure

Measure before cutting anything. Guessing removed nothing useful twice in this log (textures, patterns, triangles: no gain).

1. **The ESP's own Lua**: bracket its render step. Bind one step at `Camera.Value` that stores `os.clock()`, one at `Camera.Value + 2` that adds the difference; average over 2 seconds. This is the cost of everything bound at `Camera.Value + 1` ([esp-bench.lua](../../roblox-esp-audit/scripts/esp-bench.lua) does it).
2. **The frame**: average `Heartbeat` `dt` over 2 to 3 seconds. Includes the engine's render cost of what the ESP creates (viewports, highlights).
3. **Toggle one thing at a time** and measure again: the feature off, an extension's hooks removed, a setting changed. Note how many targets are on screen at each sample: when the player moves, the count changes and so does the cost.
4. **Repeat each sample** 2 to 3 times; a single sample after a change can include a rebuild (respawn, new accessory).

## Case Studies

| # | Symptom | Measured | Cause | Fix | After |
| --- | --- | --- | --- | --- | --- |
| 1 | Low FPS with designed chams on | Frame 18.3 ms, 1.8 ms without chams; the chams' Lua writes 0.05 ms | The ViewportFrame's render: engine side, not Lua | Measure the parts of it (cases 2 to 5) | |
| 2 | Same | 18.5 ms with 7 of 12 targets off screen | A ViewportFrame renders everything inside it, on screen or not | Frustum culling: a target whose body (its screen height as margin) is off screen leaves the viewport | 6.65 ms |
| 3 | Same | 9.3 ms for 9 targets on screen (173 parts) | One `CFrame` write per clone part per frame: each moved part costs engine time | Clones in a `WorldModel`, moved by one `WorldModel:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)` per frame from two reused arrays | 2.9 ms |
| 4 | Same | Removing hands, feet and accessories: −2 ms on 4 targets | Every rendered part costs, whatever its size on screen | Parts under 0.8 stud not rendered on targets under 40 px tall; pose every 2nd / 3rd frame under 80 px | No visible change at those sizes |
| 5 | Tried and dropped | Textures, second layer, pattern, Neon, opacity, RenderFidelity Performance on 23 accessories: within noise | The cost is the moved part, not its look or triangles | Kept the look | Nothing lost |
| 6 | Disabled extensions still cost | Skeleton 0.09 ms, 3D box 0.09 ms, glow 0.06 ms, all disabled, 14 targets | Each re-hid its drawings every frame through the compare cache (28 or 24 calls per target) | A per-target "already off" flag: once hidden, the hook returns at once | ESP bracket 0.50 → 0.23 ms with every extension loaded |
| 7 | Same | Hooks looked up per extension per target per frame | `runHook` walked every extension and indexed the hook by name | One list per hook name, built in `ESP.Use` | Part of case 6's gain |
| 8 | Corner lines cost in Full style | 16 hidden lines re-hidden per target per frame | The corner branch ran its hide loop every frame | Hide once, flag it | Part of case 6's gain |
| 9 | Chams Lua 0.75 ms | Every part recolored every animation frame | The color pass ran for every patterned look | Only the `Flow` style recolors per frame; the rest on the slow tick | Chams + ESP Lua 0.98 → 0.64 ms |
| 10 | Same | 12 Textures walked per part to find 6 | The animation loop scanned all Textures for the second layer | The second layer's Textures kept in their own list | Part of case 9's gain |
| 11 | A helper script cost ~1.3 ms | `GetDescendants()` of every character in `Stepped` | A tree walk per frame per player (an anti-fling) | Parts cached per character, list updated on `DescendantAdded` | ~0 |
| 12 | Chams stutter with several players close | +6 ms with 4 per-target viewports | One full-screen ViewportFrame render per target | One shared viewport; per-target viewports only on request, 1 or 2 | See cases 2 and 3 |
| 13 | Radar choppy while turning | Redrawn at 30 Hz | A throttle on something that moves with the camera | Per frame; the compare cache keeps it cheap | Smooth, no measurable cost |
| 14 | Far players without chams | A cap of 10 targets on a 12-player server | A low cap on a fixed-cost path | Cap 40 in the shared viewport (with culling, off-screen ones cost nothing) | Every player |

The full ESP after these cases, 44 targets, every extension: ESP bracket 0.60 ms average; with designed chams, about 0.45 ms of frame per chams target on screen, nothing for those off screen.

## Rules These Cases Added

- A disabled feature costs nothing per frame: return before any work once its drawings are hidden.
- Per-frame hooks run from prebuilt lists, never by name lookup per target.
- Anything that renders whole (ViewportFrame, highlights) is culled: off screen means out of it.
- Many moving parts move with `BulkMoveTo` in a `WorldModel`, never one `CFrame` write each.
- Small on screen means less work: fewer parts, fewer pose updates, coarser patterns; never a different look.
- A cache is checked per frame only when the value it protects changes per frame; otherwise it lives on the slow tick.

## Anti-patterns Seen in the Wild

Common in public ESP scripts, each with the rule that replaces it:

| Anti-pattern | Cost | Rule |
| --- | --- | --- |
| One `RenderStepped` connection per player, never disconnected | N dispatches per frame; players who left keep a live loop | One loop bound at `Camera.Value + 1`; `PlayerRemoving` removes the target |
| `GetChildren` / `GetDescendants` of every character every frame | A table per player per frame | Resolve on bind; rebind on the slow tick or on `ChildAdded` |
| `FindFirstChild` / `WaitForChild` in the per-frame update | Tree lookups, and a yield in a render callback | Cached references from bind |
| `IsFriendsWith` (a web call) per frame | Hitches and throttling | `IsFriendsWithAsync` once per player, cached |
| `ColorSequence.new`, `string.format`, RichText per frame | Allocations and parsing for values that rarely change | Build when the setting or the value changes; text on the slow tick |
| `Parent`, alignment, colors written every frame | Engine writes of unchanged values | Parent once; style through the compare cache |
| `UIListLayout` / `AutomaticSize` around every target | A relayout per target per frame | Positions computed by hand |
| A dynamic box from 8 corners of every part, or `GetBoundingBox`, per frame | ~120 projections and many tables per player | Head-to-feet box, or 8 corners of extents cached on bind |
| Highlights parented to the character, uncapped | Lost at respawn; silently missing past the 255 limit | Own folder, `Adornee`, capped and ranked |
| A closure, a table and a coroutine per event to call the loop | Allocations per frame | Call the loop inside one `pcall` |
| Animation advanced inside each player's update | Speeds up with the player count | Advance once per frame, outside the target loop |
| Unrounded box positions | Soft, shimmering strokes | Pixel snapping |
| Two render connections, not bound after the camera | Boxes trail by a frame | One step at `Camera.Value + 1` |
| No unload, or a duplicate check by name | Every execute stacks another ESP | One unload in `getgenv()`, called first by a re-execute |
| Metatable proxies on every component in the hot path | A metamethod per access | Plain tables in the loop |
| Rainbow modes | Motion with no meaning, a color per frame | No rainbow |

Hiding by re-parenting is an anti-pattern for drawings, highlights and GUI (use `Visible`, `Enabled`, `Adornee`). The exception, measured above: clones in a ViewportFrame, where `Parent = nil` is what stops the render (case 2).
