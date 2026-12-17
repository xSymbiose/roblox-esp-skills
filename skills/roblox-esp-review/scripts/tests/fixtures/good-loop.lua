-- expect:
local Env = getgenv()
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local Camera = Workspace.CurrentCamera
local W2V = Camera.WorldToViewportPoint
local targets, byKey, connections = {}, {}, {}

local function set(w, key, value)
	if w.Shadow[key] ~= value then
		w.Shadow[key] = value
		w.Object[key] = value
	end
end

-- esp-lint: slow
local function slowTick()
	for _, t in targets do
		local character = t.Player.Character
		t.Root = character and character:FindFirstChild("HumanoidRootPart")
	end
end

local clock = 0
local function step(dt)
	clock += dt
	if clock > 0.1 then
		clock = 0
		slowTick()
	end
	for _, t in targets do
		if t.Root then
			local p = W2V(Camera, t.Root.Position)
			if p.Z > 0 then
				set(t.Label, "Position", Vector2.new(math.floor(p.X), math.floor(p.Y)))
			end
			set(t.Label, "Visible", p.Z > 0)
		end
	end
end

RunService:BindToRenderStep("esp", Enum.RenderPriority.Camera.Value + 1, step)
connections[#connections + 1] = Players.PlayerAdded:Connect(function(player)
	local t = { Player = player, Label = { Object = Drawing.new("Text"), Shadow = {} } }
	byKey[player] = t
	targets[#targets + 1] = t
end)
connections[#connections + 1] = Players.PlayerRemoving:Connect(function(player)
	local t = byKey[player]
	if t then
		t.Label.Object:Remove()
		byKey[player] = nil
		table.remove(targets, table.find(targets, t))
	end
end)
connections[#connections + 1] = Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	Camera = Workspace.CurrentCamera
end)
Env.ESP = {
	Unload = function()
		RunService:UnbindFromRenderStep("esp")
		for _, c in connections do
			c:Disconnect()
		end
	end,
}
