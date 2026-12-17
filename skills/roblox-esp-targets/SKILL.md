---
name: roblox-esp-targets
description: Who and what a Roblox / Luau ESP tracks, and how it keeps track without leaking or freezing. Covers players through respawns, custom-character games, NPCs, items and objectives, teams and team colors, friends and groups cached once, dead and downed states, tools and weapons, streaming, and visibility raycasts on a budget. Use when an ESP misses players, shows teammates, sticks on dead bodies, loses players after respawn, shows a stale weapon, needs NPC or item ESP or a visible check, or when a game uses its own characters or teams.
---

# Roblox ESP Targets

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Tell me the game and what the ESP should track, and I'll wire the targets so they never go stale.

Otherwise, start on the request.

## Hard Rules

1. **Add at once, activate later.** A record is created, hidden and without yielding, the moment its player or model is known. It becomes active when the slow tick finds a usable character.
2. **The slow tick is the source of truth.** Character, parts, health, team, weapon and alive state are re-read there, through the Adapter. There is no per-character connection to forget and no `WaitForChild` thread to park.
3. **Remove on leave.** `PlayerRemoving` removes the record and all its visuals. Models are removed when they leave the DataModel.
4. **Never trust a cached part blindly.** On the slow tick, rebind if the character changed or the root's `Parent` is nil.
5. **Cache expensive answers per player.** Friend status, group rank and premium are asked once, in a background thread, and stored by `UserId`.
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
- With `Fade.OnLeave`, `PlayerRemoving` calls `leave(t)` instead of `removeTarget(t)`. The record fades out at its last position, then the per-frame pass removes it. Without the option, or when the target was not on screen, it is removed at once.
- `Player.Character` is nil until the first spawn, and right after a respawn it can briefly still point at the old model (with `Parent` nil). Check `Parent`, as the slow tick does.
- Never `CharacterAdded:Wait()` in `PlayerAdded`. A player who joins and leaves before spawning parks the thread forever, and the record is late for everyone else.

## Respawn

The slow tick, per record:

```lua
local character = Adapter.GetCharacter(t.Player)
if character ~= t.Character or not t.Root or not t.Root.Parent then
	bind(t, character)            -- resolves root, head, humanoid with FindFirstChild, no yield
end
if not t.Root then t.Active = false return end
```

Parts that are not there yet (character still loading) leave `Root` nil, and the next tick tries again. The visuals and the highlight are the same objects for the whole life of the record. Only references and the highlight's `Adornee` change.

If you prefer events, connect `CharacterAdded` to `bind`, store the connection in the record, and disconnect it on remove. Per-character connections (tool `ChildAdded`, humanoid `Died`) must be disconnected on each rebind, or they pile up one set per respawn.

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

- The default enemy test is a different `Team`, and anyone without a team is an enemy.
- For games with their own teams (attributes, values, folders), `Adapter.IsEnemy(target)` reads that on the slow tick.
- In free-for-all games, `TeamCheck = false` shows everyone.
- Team colors come from `player.TeamColor.Color`, read on the slow tick.
- The slow tick picks up team changes mid-round, with no `GetPropertyChangedSignal("Team")` per player.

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

`IsFriendsWithAsync` (and the deprecated `IsFriendsWith`), `GetRankInGroup` and any `*Async` call are web requests that yield. Call them once per player, in a background thread, never per frame or per tick.

## Alive, Dead, Downed

- Alive means `health > 0` from the Adapter. Dead targets are hidden unless `ShowDead` is on.
- When a target that was alive and on screen dies, it fades out over `Fade.Duration` instead of vanishing (roblox-esp-elements, "Fades"). Track `WasAlive` so the fade starts once, on the transition, and not on each tick a body lies there.
- Downed or ragdolled states (games with revives) are an attribute or a value the Adapter reads, shown as a flag, not as a hidden target.
- Per the docs, `Humanoid.Died` fires only while the Humanoid is in Workspace, and health is locked at 0 once dead. The slow tick's `health <= 0` is the reliable test, not the event.
- Bodies that stay after death become a new character only when the game respawns the player. Until then, `ShowDead = false` hides them.

## Weapons and Tools

- Read the equipped tool on the slow tick with `character:FindFirstChildOfClass("Tool")`. One call per target at 10 Hz stays correct after respawns.
- For games that hold weapons elsewhere (a viewmodel, an attribute, a folder), use `Adapter.GetWeapon(target)`.
- Weapon icons are a map `name -> image id`, looked up on the slow tick when the weapon name changes.

## NPCs, Items, Objectives

```lua
local npcs = workspace:WaitForChild("NPCs")                -- once, at load
for _, model in npcs:GetChildren() do ESP.AddModel(model, nil) end
local added = npcs.ChildAdded:Connect(function(model) ESP.AddModel(model, nil) end)
-- keep `added` in the cleanup list
```

- Watch the folder that holds them. Never scan `workspace:GetDescendants()` on a timer.
- For tagged NPCs and items, connect `CollectionService:GetInstanceAddedSignal(tag)` **first**, then iterate `GetTagged(tag)`, which is the order the docs give so nothing is missed. Use `GetInstanceRemovedSignal(tag)` to remove. Tags only exist on instances in the DataModel.
- Models leave by themselves. The slow tick sees `Parent == nil` and removes the record.
- For many static items (loot), a `BillboardGui` per item is cheaper than the per-frame ESP (roblox-esp-renderers).
- Each kind gets its own settings block (`Settings.Players`, `Settings.NPCs`, `Settings.Items`), selected by the record's `Kind`. Items usually want a name and a distance, with no box and no health.

## StreamingEnabled

In games with `Workspace.StreamingEnabled`, far characters are not on the client. `player.Character` can exist with no parts, or parts appear and disappear as you move.

- Per the docs, an instance that streams out "is parented to nil", streaming affects Workspace descendants only, and `StreamingTargetRadius` defaults to 1024 studs. A far player's parts lose their `Parent`, so the slow tick's `not root.Parent` check is the signal.
- This is normal, not an error. The record stays, `Root` is nil and the target is inactive. The slow tick binds it again when the parts stream in.
- Never `WaitForChild` the root, because it may never come.
- A range above the streaming radius shows nothing. Say so in the settings ("max distance is limited by the game's streaming").
- A character model can stream partially (root without head). The box then falls back to the root's top, as the template does.
- Characters with `ModelStreamingMode = Atomic` stream in whole, but still bind on the slow tick.
- **Dormant targets.** When a bound target streams out (its root loses its `Parent`), keep the last known position for a few seconds and draw it faded instead of dropping it, then hide it. Mark dormant targets with a flag so the player knows the position is stale.

## Vehicles, Seats, Mounts

- A seated player keeps the same character, and the root follows the seat. The head-to-feet box stays right. The feet offset may cut through the vehicle, which is fine.
- `Humanoid.SeatPart` (read on the slow tick) gives the vehicle. Show a "driving" flag, or an extra box around the vehicle model with `AddModel`.
- Vehicles as targets use `AddModel(vehicle, label)` with their own settings kind (`Settings.Vehicles`), and no health bar unless the game exposes one.

## Invisible, Spectating, Downed

- The ESP still sees game-side invisibility (parts with `Transparency = 1`). Show a flag if the game marks it.
- Spectators and players in a lobby often have no character, or one outside the map. Filter by the game's state (an attribute, a folder) in `Adapter.IsEnemy` or a new `Adapter.IsPlaying`.
- Downed or knocked targets get a flag from the Adapter. Keep the target active and change its color. Never fade it out as if dead.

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

- 8 rays per tick at 10 Hz is 80 rays a second, enough to refresh each target within a second in a full server. Raise the budget for small servers, and never cast per target per frame.
- The ray's length is its range (15,000 studs at most). Pass `aim - camPos`, not a unit vector.
- With `RespectCanCollide = false` (the default) the ray uses `CanQuery`, so parts with `CanQuery = false` are never hit. Set `CollisionGroup` if the game hides walls in a group that does not collide.
- Glass, invisible walls and `CanQuery = false` parts change results. Add the game's transparent folders to the filter in the Adapter if needed.
- For chams only, `Highlight.DepthMode = Occluded` is a visible check that costs nothing.

## Checklist

- [ ] Records created without yielding, and removed by `PlayerRemoving`.
- [ ] Character and parts re-resolved on the slow tick, with a rebind on change or when the root is gone.
- [ ] Game-specific character, health, team and weapon logic only in the Adapter.
- [ ] Friend and group checks once per player, in a background thread.
- [ ] NPCs and items watched by folder and removed when they leave.
- [ ] Visible check on a ray budget, round robin.
