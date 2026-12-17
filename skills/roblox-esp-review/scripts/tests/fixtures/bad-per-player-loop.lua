-- expect: ESP-LOOP-02 ESP-HOT-02 ESP-HOT-03 ESP-HOT-06 ESP-HOT-10 ESP-LEAK-01 ESP-LEAK-04 ESP-CODE-01 ESP-CODE-03
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local camera = workspace.CurrentCamera

local function esp(player)
	local label = Drawing.new("Text")
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root then
			label.Visible = false
			return
		end
		local humanoid = character:WaitForChild("Humanoid")
		local position, onScreen = camera:WorldToViewportPoint(root.Position)
		label.Visible = onScreen
		label.Position = Vector2.new(position.X, position.Y)
		if Players.LocalPlayer:IsFriendsWith(player.UserId) then
			label.Color = Color3.new(0, 1, 0)
		end
		label.Text = tostring(math.floor(humanoid.Health)) .. " " .. tostring(tick())
	end)
	player.AncestryChanged:Connect(function()
		connection:Disconnect()
		label:Remove()
	end)
end

for _, player in Players:GetPlayers() do
	esp(player)
end
Players.PlayerAdded:Connect(esp)
