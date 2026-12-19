# Optimization Log

Part of [roblox-esp-performance](../SKILL.md). The cases below come from the reference ESP and its extensions on a desktop client with 12 to 15 players, on Potassium. Each row gives the cost, its cause, the fix and the cost after it. Use the file as the method and as the list of places where frames are lost.

## How to Measure

Measure before cutting anything. Changes made by guess often save nothing. In the chams, textures, patterns and triangle counts had no measurable cost.

1. **The ESP's own Lua.** Bracket its render step. Bind one step at `Camera.Value` that stores `os.clock()` and one at `Camera.Value + 2` that adds the difference, then average over 2 seconds. This is the cost of everything bound at `Camera.Value + 1` ([esp-bench.lua](../../roblox-esp-audit/scripts/esp-bench.lua) does it).
2. **The frame.** Average `Heartbeat` `dt` over 2 to 3 seconds. This includes the engine's render cost of what the ESP creates, such as viewports and highlights.
3. **One thing at a time.** Turn a feature off, remove an extension's hooks or change a setting, and measure again. Note how many targets are on screen at each sample, because the count changes when the player moves, and the cost changes with it.
4. **Repeat each sample** 2 to 3 times. A single sample after a change can include a rebuild (respawn, new accessory).

## Case Studies

| # | Symptom | Before | Cause | Fix | After |
| --- | --- | --- | --- | --- | --- |
| 1 | Low FPS with designed chams on | Frame 18.3 ms, 1.8 ms without chams. The chams' Lua writes take 0.05 ms | The ViewportFrame's render, on the engine side, not Lua | Break it down (cases 2 to 5) | |
| 2 | Same | 18.5 ms with 7 of 12 targets off screen | A ViewportFrame renders everything inside it, on screen or not | Frustum culling. A target whose body is off screen, with its screen height as margin, leaves the viewport | 6.65 ms |
| 3 | Same | 9.3 ms for 9 targets on screen (173 parts) | One `CFrame` write per clone part per frame, and each moved part costs engine time | Clones in a `WorldModel`, moved by one `WorldModel:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)` per frame from two reused arrays | 2.9 ms |
| 4 | Same | Removing hands, feet and accessories saves 2 ms on 4 targets | Each rendered part costs, whatever its size on screen | Parts under 0.8 stud are not rendered on targets under 40 px tall, and the pose updates every 2nd or 3rd frame under 80 px | No visible change at those sizes |
| 5 | Tried and dropped | Textures, second layer, pattern, Neon, opacity and RenderFidelity Performance on 23 accessories all stay within noise | The cost is the moved part, not its look or triangles | Keep the look | Nothing lost |
| 6 | Disabled extensions still cost | Skeleton 0.09 ms, 3D box 0.09 ms, glow 0.06 ms, all disabled, 14 targets | Each re-hid its drawings every frame through the compare cache (28 or 24 calls per target) | A per-target "already off" flag, so once hidden the hook returns at once | ESP bracket from 0.50 to 0.23 ms with all extensions loaded |
| 7 | Same | Hooks looked up per extension per target per frame | `runHook` walked all extensions and indexed the hook by name | One list per hook name, built in `ESP.Use` | Part of case 6's gain |
| 8 | Corner lines cost in Full style | 16 hidden lines re-hidden per target per frame | The corner branch ran its hide loop every frame | Hide once and flag it | Part of case 6's gain |
| 9 | Chams Lua 0.75 ms | Every part recolored every animation frame | The color pass ran for all patterned looks | Only the `Flow` style recolors per frame, the rest on the slow tick | Chams and ESP Lua from 0.98 to 0.64 ms |
| 10 | Same | 12 Textures walked per part to find 6 | The animation loop scanned all Textures for the second layer | The second layer's Textures kept in their own list | Part of case 9's gain |
| 11 | A helper script costs about 1.3 ms | `GetDescendants()` of each character in `Stepped` | A tree walk per frame per player (an anti-fling) | Parts cached per character, list updated on `DescendantAdded` | About 0 |
| 12 | Chams stutter with several players close | 6 ms more with 4 per-target viewports | One full-screen ViewportFrame render per target | One shared viewport. Per-target viewports only on request, 1 or 2 | See cases 2 and 3 |
| 13 | Radar choppy while turning | Redrawn at 30 Hz | A throttle on something that moves with the camera | Redraw per frame. The compare cache keeps it cheap | Smooth, no measurable cost |
| 14 | Far players without chams | A cap of 10 targets on a 12-player server | A low cap on a fixed-cost path | Cap of 40 in the shared viewport. With culling, off-screen ones cost nothing | All players shown |

With all these fixes and 44 targets with all extensions, the ESP bracket is 0.60 ms on average. Designed chams add about 0.45 ms of frame per chams target on screen and nothing for those off screen.

## Rules From These Cases

- A disabled feature costs nothing per frame. Return before any work once its drawings are hidden.
- Per-frame hooks run from prebuilt lists, never by name lookup per target.
- Anything that renders whole (ViewportFrame, highlights) is culled. Off screen means out of it.
- Many moving parts move with `BulkMoveTo` in a `WorldModel`, never one `CFrame` write each.
- Small on screen means less work, with fewer parts, fewer pose updates and coarser patterns, but never a different look.
- A cache is checked per frame only when the value it protects changes per frame. Otherwise it lives on the slow tick.

## Anti-patterns in Public ESPs

Common in public ESP scripts, each with the rule that replaces it:

| Anti-pattern | Cost | Rule |
| --- | --- | --- |
| One `RenderStepped` connection per player, never disconnected | N dispatches per frame, and players who left keep a live loop | One loop bound at `Camera.Value + 1`. `PlayerRemoving` removes the target |
| `GetChildren` / `GetDescendants` of each character every frame | A table per player per frame | Resolve on bind, rebind on the slow tick or on `ChildAdded` |
| `FindFirstChild` / `WaitForChild` in the per-frame update | Tree lookups, and a yield in a render callback | Cached references from bind |
| `IsFriendsWith` (a web call) per frame | Hitches and throttling | `IsFriendsWithAsync` once per player, cached |
| `ColorSequence.new`, `string.format`, RichText per frame | Allocations and parsing for values that rarely change | Build when the setting or the value changes, text on the slow tick |
| `Parent`, alignment, colors written every frame | Engine writes of unchanged values | Parent once, style through the compare cache |
| `UIListLayout` / `AutomaticSize` around each target | A relayout per target per frame | Positions computed by hand |
| A dynamic box from 8 corners of each part, or `GetBoundingBox`, per frame | About 120 projections and many tables per player | Head-to-feet box, or 8 corners of extents cached on bind |
| Highlights parented to the character, uncapped | Lost at respawn, silently missing past the 255 limit | Own folder, `Adornee`, capped and ranked |
| A closure, a table and a coroutine per event to call the loop | Allocations per frame | Call the loop inside one `pcall` |
| Animation advanced inside each player's update | Speeds up with the player count | Advance once per frame, outside the target loop |
| Unrounded box positions | Soft, shimmering strokes | Pixel snapping |
| Two render connections, not bound after the camera | Boxes trail by a frame | One step at `Camera.Value + 1` |
| No unload, or a duplicate check by name | Each execute stacks another ESP | One unload in `getgenv()`, called first by a re-execute |
| Metatable proxies on each component in the hot path | A metamethod per access | Plain tables in the loop |
| Rainbow modes | Motion with no meaning, a color per frame | No rainbow |
| `RenderStepped:Connect(function() task.defer(render) end)` | The ESP draws after the frame it was computed for: one frame behind the camera, the box trails a turning view | Bind at `Camera.Value + 1` and draw in the callback |
| The name, health and distance string built and written every frame | A string and a text relayout per target per frame | Text on the slow tick, compared before writing |
| A part cache that expires every second (`FindFirstChild` again) | Every lookup, every second, for every target | Cache on bind and on `ChildAdded` / `ChildRemoved`, never on a timer |
| A model's extents from `GetDescendants` on a 0.5 s timer | A full walk twice a second per item | Extents on bind; items with fixed size read their `Size` once |
| One `pcall` per renderer per frame | A protected call per target per frame | One `pcall` around the whole step |
| A Highlight per player and per item, never capped | Past 255 Highlights (disabled ones count), the newest steal the slots | Rank nearest first and cap below 255 |

Hiding by re-parenting is an anti-pattern for drawings, highlights and GUI. Use `Visible`, `Enabled` or `Adornee` instead. The exception is clones in a ViewportFrame, where `Parent = nil` is what stops the render (case 2).
