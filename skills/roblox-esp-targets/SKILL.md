---
name: roblox-esp-targets
description: Who and what a Roblox / Luau ESP tracks, and how it keeps track without leaking or freezing. Players and their characters through respawns, custom-character games, NPCs, items and objectives, the local player, teams and team colors, friends and groups cached once, dead and downed states, tools and weapons, visibility raycasts on a budget, and per-kind settings. Use when an ESP misses players, shows teammates, sticks on dead bodies, loses players after respawn, shows a stale weapon, needs NPC or item ESP, needs a visible check, or a game uses its own characters or teams.
---

# Roblox ESP Targets

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Tell me the game and what the ESP should track, and I'll wire the targets so they never go stale.

Otherwise, start on the request.

## Hard Rules

1. **Add at once, activate later.** A record is created the moment its player or model is known, hidden, with no yield. It becomes active when the slow tick finds a usable character.
2. **The slow tick is the source of truth.** Character, parts, health, team, weapon, alive: re-read there, through the Adapter. No per-character connection to forget, no `WaitForChild` thread to park.
3. **Remove on leave.** `PlayerRemoving` removes the record and all its visuals. Models are removed when they leave the DataModel.
4. **Never trust a cached part blindly.** On the slow tick: if the character changed, or the root's `Parent` is nil, rebind.
5. **Expensive answers are cached per player.** Friend status, group rank, premium: asked once, in a background thread, stored by `UserId`.
6. **Raycasts have a budget.** A fixed number per slow tick, round robin over the targets.

## Players

```lua
for _, player in Players:GetPlayers() do addPlayer(player) end
connect(Players.PlayerAdded, addPlayer)
connect(Players.PlayerRemoving, function(player)
	local t = byKey[player]
	if t then removeTarget(t) end
end)
```

- `addPlayer` skips `LocalPlayer` unless a "show self" option asks for it.
- With `Fade.OnLeave`, `PlayerRemoving` calls `leave(t)` instead of `removeTarget(t)`: the record fades out at its last position, then the per-frame pass removes it. Without the option, or when the target was not on screen, it is removed at once.
- `Player.Character` is nil until the first spawn, and can briefly still point at the old model (with `Parent` nil) after a respawn: check `Parent`, as the slow tick does.
- Never `CharacterAdded:Wait()` in `PlayerAdded`: a player who joins and leaves before spawning parks the thread forever, and the record is late for everyone else.

## Respawn

The slow tick, per record:

```lua
local character = Adapter.GetCharacter(t.Player)
if character ~= t.Character or not t.Root or not t.Root.Parent then
	bind(t, character)            -- resolves root, head, humanoid with FindFirstChild, no yield
end
if not t.Root then t.Active = false return end
```

Parts that are not there yet (character still loading) leave `Root` nil; the next tick tries again. Visuals and highlight are the same objects for the whole life of the record; only references and the highlight's `Adornee` change.

If you prefer events, connect `CharacterAdded` to `bind`, store the connection in the record, and disconnect it on remove. Per-character connections (tool `ChildAdded`, humanoid `Died`) must be disconnected on every rebind, or they pile up one set per respawn.

## Custom Characters

Some games keep characters outside `Player.Character` (a folder in `workspace`, a model named by `UserId`), or use no Humanoid. Only the Adapter changes:

```lua
ESP.Adapter.GetCharacter = function(player)
	return charactersFolder:FindFirstChild(player.Name)    -- cache charactersFolder once, outside
end
ESP.Adapter.GetParts = function(character)
	local root = character:FindFirstChild("Root") or character.PrimaryPart
	return root, character:FindFirstChild("Head"), nil   -- no humanoid: health from the adapter
end
ESP.Adapter.GetHealth = function(target)
	return target.Character:GetAttribute("Health") or 100, 100
end
```

Find the game's structure once (with an explorer or a decompiler) and write it into the Adapter, never into the loop.

## Teams

- Default enemy test: different `Team`, and anyone without a team is an enemy.
- Games with their own teams (attributes, values, folders): `Adapter.IsEnemy(target)` reads that, on the slow tick.
- Free-for-all games: `TeamCheck = false` shows everyone.
- Team colors: `player.TeamColor.Color`, read on the slow tick.
- Team changes mid-round are picked up by the slow tick, with no `GetPropertyChangedSignal("Team")` per player.

## Friends and Groups

```lua
local friends = {}   -- [userId] = true / false
local function checkFriend(player)
	local id = player.UserId
	if friends[id] ~= nil then return end
	friends[id] = false
	task.spawn(function()
		local check = LocalPlayer.IsFriendsWithAsync or LocalPlayer.IsFriendsWith   -- IsFriendsWith is deprecated for IsFriendsWithAsync
		local ok, result = pcall(check, LocalPlayer, id)
		friends[id] = ok and result or false
	end)
end
-- call checkFriend in addPlayer; read friends[player.UserId] on the slow tick
```

`IsFriendsWithAsync` (and the deprecated `IsFriendsWith`), `GetRankInGroup` and every `*Async` are web requests that yield. Once per player, in a background thread, never per frame or per tick.

## Alive, Dead, Downed

- Alive: `health > 0` from the Adapter. Hidden when dead unless `ShowDead`.
- Death fade: when a target that was alive and on screen dies, it fades out over `Fade.Duration` instead of vanishing (roblox-esp-elements, "Fades"). Track `WasAlive` so the fade starts once, on the transition, not every tick a body lies there.
- Downed or ragdolled states (games with revives): an attribute or a value the Adapter reads, shown as a flag, not as a hidden target.
- `Humanoid.Died` fires only while the Humanoid is in Workspace, and health is locked at 0 once dead (docs): the slow tick's `health <= 0` is the reliable test, not the event.
- Bodies that stay after death are a new character only when the game respawns the player; until then, `ShowDead = false` hides them.

## Weapons and Tools

- Read the equipped tool on the slow tick: `character:FindFirstChildOfClass("Tool")`. One call per target at 10 Hz, always correct after respawns.
- Games that hold weapons elsewhere (a viewmodel, an attribute, a folder): `Adapter.GetWeapon(target)`.
- Weapon icons: a map `name -> image id`, looked up on the slow tick when the weapon name changes.

## NPCs, Items, Objectives

```lua
local npcs = workspace:WaitForChild("NPCs")                -- once, at load
for _, model in npcs:GetChildren() do ESP.AddModel(model, nil) end
local added = npcs.ChildAdded:Connect(function(model) ESP.AddModel(model, nil) end)
-- keep `added` in the cleanup list
```

- Watch the folder that holds them; never scan `workspace:GetDescendants()` on a timer.
- Tagged NPCs and items: `CollectionService:GetInstanceAddedSignal(tag)` connected **first**, then `GetTagged(tag)` iterated (the order the docs give, so nothing is missed), and `GetInstanceRemovedSignal(tag)` to remove. Tags only exist on instances in the DataModel.
- Models leave by themselves: the slow tick sees `Parent == nil` and removes the record.
- Many static items (loot): a `BillboardGui` per item is cheaper than the per-frame ESP (roblox-esp-renderers).
- Each kind gets its own settings block (`Settings.Players`, `Settings.NPCs`, `Settings.Items`), selected by the record's `Kind`. Items usually want a name and a distance, no box and no health.

## StreamingEnabled

In games with `Workspace.StreamingEnabled`, far characters are not on the client: `player.Character` can exist with no parts, or parts appear and disappear as you move.

- The docs: an instance that streams out "is parented to nil", and streaming affects Workspace descendants only; `StreamingTargetRadius` defaults to 1024 studs. So a far player's parts lose their `Parent`: the slow tick's `not root.Parent` check is exactly the signal.
- This is normal, not an error: the record stays, `Root` is nil, the target is inactive. The slow tick binds it again when the parts stream in.
- Never `WaitForChild` the root: it may never come.
- Range above the streaming radius shows nothing; say so in the settings ("max distance is limited by the game's streaming").
- A character model can stream partially (root without head): the box falls back to the root's top (the template does).
- `ModelStreamingMode = Atomic` characters stream in whole: still bind on the slow tick.
- **Dormant targets**: when a bound target streams out (its root loses its `Parent`), keep the last known position for a few seconds and draw it faded ("dormant") instead of dropping it, then hide it. Mark dormant targets with a flag so the player knows the position is stale.

## Vehicles, Seats, Mounts

- A seated player keeps the same character; the root follows the seat. The head-to-feet box stays right; the feet offset may cut through the vehicle, which is fine.
- `Humanoid.SeatPart` (read on the slow tick) gives the vehicle: show a "driving" flag, or an extra box around the vehicle model with `AddModel`.
- Vehicles as targets: `AddModel(vehicle, label)` with their own settings kind (`Settings.Vehicles`), no health bar unless the game exposes one.

## Invisible, Spectating, Downed

- Game-side invisibility (parts with `Transparency = 1`): the ESP still sees them; show a flag if the game marks it.
- Spectators and players in a lobby: often no character or a character outside the map. Filter by the game's state (an attribute, a folder) in `Adapter.IsEnemy` or a new `Adapter.IsPlaying`.
- Downed / knocked: a flag from the Adapter; keep the target active, change its color, never fade it out as if dead.

## Visible Check

```lua
local params = RaycastParams.new()   -- reuse one: every member can change without a new object
local filter, index = {}, 0

-- on the slow tick
for _ = 1, math.min(Settings.VisibleCheck.RaysPerTick, #targets) do
	index = index % #targets + 1
	local t = targets[index]
	if t.Active and t.Root then
		table.clear(filter)
		if LocalPlayer.Character then filter[1] = LocalPlayer.Character end
		filter[#filter + 1] = t.Character
		params.ExcludeInstances = filter   -- supersedes FilterType + FilterDescendantsInstances; use those on older clients
		local aim = t.Head and t.Head.Position or t.Root.Position
		t.IsVisible = workspace:Raycast(camPos, aim - camPos, params) == nil
	end
end
```

- 8 rays per tick at 10 Hz is 80 rays a second, every target refreshed within a second in a full server. Raise the budget for small servers, never cast per target per frame.
- The ray's length is its range (15,000 studs at most): pass `aim - camPos`, not a unit vector.
- `RespectCanCollide = false` (default) uses `CanQuery`; parts with `CanQuery = false` are never hit. Set `CollisionGroup` if the game hides walls in a group that does not collide.
- Glass, invisible walls and `CanQuery = false` parts change results: add the game's transparent folders to the filter in the Adapter if needed.
- For chams only, `Highlight.DepthMode = Occluded` is a visible check that costs nothing.

## Checklist

- [ ] Records created without yielding; `PlayerRemoving` removes them.
- [ ] Character and parts re-resolved on the slow tick; rebind on change or when the root is gone.
- [ ] Game-specific character, health, team and weapon logic only in the Adapter.
- [ ] Friend and group checks once per player, in a background thread.
- [ ] NPCs and items watched by folder, removed when they leave.
- [ ] Visible check on a ray budget, round robin.
