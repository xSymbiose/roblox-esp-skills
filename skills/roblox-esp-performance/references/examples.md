# Before and After

Short cases of the mistakes these skills exist for, each with the fix. Written for these skills, not copied from any ESP. Every "before" is flagged by `esp-lint.mjs`.

## 1. One loop per player

Before:

```lua
local function esp(player)
	local label = Drawing.new("Text")
	RunService.RenderStepped:Connect(function()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not root then label.Visible = false return end
		local p, on = camera:WorldToViewportPoint(root.Position)
		label.Position = Vector2.new(p.X, p.Y)
		label.Visible = on
	end)
end
Players.PlayerAdded:Connect(esp)
```

N connections, a lookup per player per frame, never disconnected when the player leaves, mirrored when behind the camera, subpixel positions.

After:

```lua
local targets, byKey = {}, {}
local function step()
	for i = #targets, 1, -1 do
		local t = targets[i]
		local root = t.Root                               -- cached on the slow tick
		if root then
			local p = W2V(Camera, root.Position)
			local on = p.Z > 0
			if on then set(t.Label, "Position", Vector2.new(math.floor(p.X + 0.5), math.floor(p.Y + 0.5))) end
			set(t.Label, "Visible", on)
		end
	end
end
RunService:BindToRenderStep(NAME, Enum.RenderPriority.Camera.Value + 1, step)
-- PlayerAdded creates the record, PlayerRemoving removes it and its drawing
```

## 2. The tree walked every frame

Before:

```lua
for _, part in character:GetDescendants() do
	if part:IsA("BasePart") then
		-- 8 corners per part, projected, every frame
	end
end
```

After: on bind, cache the root, the head and the extents (`character:GetBoundingBox()` relative to the root); per frame, project the head top and the feet (two projections), or the 8 corners of the cached box.

## 3. Style rebuilt every frame

Before:

```lua
gradient.Color = ColorSequence.new(settings.ColorA, settings.ColorB)
label.Parent = holder
label.TextColor3 = settings.TextColor
```

After: build the sequence when `ColorA` or `ColorB` changes (compare with the last built pair on the slow tick), parent once at creation, write colors through the compare cache. The docs warn that setting `UIGradient.Color` rebuilds the sequence.

## 4. A web call in the loop

Before:

```lua
if LocalPlayer:IsFriendsWith(player.UserId) then label.Color = FRIEND end
```

After:

```lua
-- once per player, on add, in a background thread
task.spawn(function()
	local ok, friend = pcall(LocalPlayer.IsFriendsWithAsync, LocalPlayer, player.UserId)
	friends[player.UserId] = ok and friend or false
end)
-- slow tick: t.Color = friends[player.UserId] and FRIEND or NEUTRAL
```

## 5. Waiting for parts

Before:

```lua
Players.PlayerAdded:Connect(function(player)
	local character = player.CharacterAdded:Wait()
	local root = character:WaitForChild("HumanoidRootPart")
	addEsp(player, root)
end)
```

A thread parked per joining player, forever if they leave first; nothing after the first respawn.

After: add the record at once; the slow tick resolves `Adapter.GetCharacter(player)` and its parts with `FindFirstChild`, rebinds when the character changes or the root's `Parent` is nil (respawn, streaming).

## 6. Chams that vanish

Before:

```lua
local hl = Instance.new("Highlight")
hl.Parent = character          -- destroyed with the character at respawn
```

After: one Highlight per target in your own folder, `Adornee = character`, updated on rebind, capped and ranked nearest first, destroyed when the target is removed (disabled highlights still use one of the 255 slots).

## 7. The box that breathes

Before:

```lua
local x = math.floor(cx - w / 2)
local w = math.floor(w)
```

The right edge flips by a pixel as the target moves; the name is half a pixel off center.

After:

```lua
local y = snap(top.Y)
local h = math.max(snap(bottom.Y) - y, 4)        -- with size hysteresis on slow targets
local cx = snap((top.X + bottom.X) / 2)
local halfW = math.max(snap(h * ratio / 2), 2)
local x, w = cx - halfW, halfW * 2               -- symmetric, even width, text centered on cx
```

## 8. No way out

Before: a script that connects, draws, and has no unload. A second execute doubles everything.

After:

```lua
local Env = getgenv()
if Env.ESP and Env.ESP.Unload then pcall(Env.ESP.Unload) end
-- build ...
Env.ESP = { Unload = function()
	RunService:UnbindFromRenderStep(NAME)
	for _, c in connections do c:Disconnect() end
	for i = #targets, 1, -1 do removeTarget(targets[i]) end
end }
```

## 9. Rainbow everything

Before: hue cycling on every box, glow on every element, every element on by default.

After: neutral boxes, one accent for chams, state colors only (visible, friend, health), box, health, name, distance and weapon on, the rest opt-in (roblox-esp-unslop).
