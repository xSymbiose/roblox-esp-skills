-- expect: ESP-HOT-01 ESP-HOT-04 ESP-HOT-05 ESP-HOT-08 ESP-HOT-09 ESP-LEAK-02 ESP-LEAK-03
local RunService = game:GetService("RunService")
local targets = {}
getgenv().Targets = targets

local function update(target)
	local parts = target.Model:GetDescendants()
	target.Box.Size = Vector2.new(#parts, #parts)
	target.Label.Parent = target.Holder
	target.Gradient.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0, 0, 0))
	task.spawn(function() end)
end

RunService.Heartbeat:Connect(function()
	for _, target in targets do
		update(target)
		local box = Drawing.new("Square")
		box.Visible = true
	end
end)
