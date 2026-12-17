# Adapter Examples

Ready Adapter overrides for the common ways games build characters, for the reference ESP. Each replaces only what differs. Before using one, look at the game (an explorer, a decompiler, or a few `get-data-by-code`-style probes) and replace every name in quotes with the real one: never guess an instance path, attribute or folder name.

All of them run on bind or on the slow tick, never per frame, never yield, and return `nil` instead of erroring.

## Characters in a folder

The game keeps player characters in a folder instead of `Player.Character`.

```lua
local folder = workspace:FindFirstChild("Characters")   -- the real folder name

ESP.Adapter.GetCharacter = function(player)
	if not folder or not folder.Parent then
		folder = workspace:FindFirstChild("Characters")
	end
	return folder and (folder:FindFirstChild(player.Name) or folder:FindFirstChild(tostring(player.UserId)))
end
```

## Health in an attribute or a value

No Humanoid health, or a Humanoid that the game keeps at full while the real health lives elsewhere.

```lua
ESP.Adapter.GetHealth = function(target)
	local character = target.Character
	if not character then return 0, 1 end
	local health = character:GetAttribute("Health")         -- or a NumberValue: character:FindFirstChild("Health")
	local maxHealth = character:GetAttribute("MaxHealth") or 100
	if type(health) ~= "number" then
		local humanoid = target.Humanoid
		if humanoid then return humanoid.Health, humanoid.MaxHealth end
		return 1, 1
	end
	return health, maxHealth
end
```

## Teams the game manages itself

Teams as an attribute on the player or the character, not Roblox `Team` objects.

```lua
ESP.Adapter.IsEnemy = function(target)
	local player = target.Player
	if not player or not ESP.Settings.TeamCheck then return true end
	local mine = LocalPlayer:GetAttribute("Team")             -- the real attribute name
	local theirs = player:GetAttribute("Team")
	if mine == nil or theirs == nil then return true end
	return mine ~= theirs
end
```

## Custom rigs without a HumanoidRootPart

```lua
ESP.Adapter.GetParts = function(character)
	local root = character:FindFirstChild("Root") or character.PrimaryPart or character:FindFirstChildWhichIsA("BasePart")
	local head = character:FindFirstChild("Head")
	return root, head, character:FindFirstChildOfClass("Humanoid")
end
```

Without a Humanoid, the feet offset falls back to half the root's height; set the box ratio for the rig's shape (`Settings.Box.WidthRatio`).

## Weapons held elsewhere

The equipped weapon is an attribute, a value, or a model welded to the hand instead of a `Tool`.

```lua
ESP.Adapter.GetWeapon = function(target)
	local character = target.Character
	if not character then return nil end
	local name = character:GetAttribute("EquippedWeapon")     -- the real attribute name
	if type(name) == "string" and name ~= "" then return name end
	local tool = character:FindFirstChildOfClass("Tool")
	return tool and tool.Name or nil
end
```

## NPCs by tag

```lua
local CollectionService = game:GetService("CollectionService")
local TAG = "Enemy"                                             -- the real tag
connections[#connections + 1] = CollectionService:GetInstanceAddedSignal(TAG):Connect(function(model)
	ESP.AddModel(model)
end)
for _, model in CollectionService:GetTagged(TAG) do             -- after connecting: nothing missed
	ESP.AddModel(model)
end
```

## Downed or spectating states

```lua
local baseIsEnemy = ESP.Adapter.IsEnemy
ESP.Adapter.IsEnemy = function(target)
	local character = target.Character
	if character and character:GetAttribute("Spectating") then return false end   -- the real state
	return baseIsEnemy(target)
end
```

Downed players stay active; show the state as a flag (flags extension) with the Adapter reading the game's attribute.

## Checklist for a new Adapter

- [ ] Every name verified in the game, none guessed.
- [ ] Runs on bind or the slow tick only; no yield; no web call.
- [ ] Returns `nil` (or a safe default) when something is missing.
- [ ] Re-finds cached folders if they were replaced (`not folder.Parent`).
- [ ] Tested through respawn, death, team change, leave and rejoin.
