--!optimize 2
--[[
	esp-bench: measures what an ESP costs, from roblox-esp-skills.

	Run it after the ESP is loaded. It reports two things:
	1. Bracket cost: the time spent between two render steps bound right before and right after
	   Camera + 1, which is where a well-built ESP binds its loop. Exact for that ESP, zero for an
	   ESP that uses RenderStepped:Connect (then read the on / off comparison instead).
	2. Frame time with the ESP on and off, when the ESP exposes Settings.Enabled (getgenv().ESP).

	Optional: spawns local dummy rigs so the test has as many targets as a full server.
	Dummies exist only on this client and are removed at the end.
]]

local Config = {
	Duration = 8, -- seconds per phase
	Dummies = 0, -- local dummy rigs to add as targets (needs ESP.AddModel), 0 to skip
	Radius = 60, -- studs, ring the dummies stand on
	SpikeMs = 20, -- a frame over this counts as a spike
}

local Env = (getgenv and getgenv()) or _G
if type(Env.ESPBenchConfig) == "table" then -- optional override, set before running
	for key, value in Env.ESPBenchConfig do
		if type(Config[key]) == type(value) then
			Config[key] = value
		end
	end
end
local cloneref = cloneref or function(object)
	return object
end
local RunService = cloneref(game:GetService("RunService"))
local Players = cloneref(game:GetService("Players"))
local Workspace = cloneref(game:GetService("Workspace"))
local os_clock = os.clock

local ESP = Env.ESP
local BEFORE = "esp_bench_before"
local AFTER = "esp_bench_after"
local cameraPriority = Enum.RenderPriority.Camera.Value

local function stats(samples)
	local n = #samples
	if n == 0 then
		return { n = 0, avg = 0, p99 = 0, worst = 0, spikes = 0 }
	end
	local sorted = table.clone(samples)
	table.sort(sorted)
	local sum, spikes = 0, 0
	for _, s in sorted do
		sum += s
		if s > Config.SpikeMs then
			spikes += 1
		end
	end
	return {
		n = n,
		avg = sum / n,
		p99 = sorted[math.max(1, math.floor(n * 0.99))],
		worst = sorted[n],
		spikes = spikes,
	}
end

local function record(seconds)
	local frames, bracket = {}, {}
	local started
	RunService:BindToRenderStep(BEFORE, cameraPriority, function()
		started = os_clock()
	end)
	RunService:BindToRenderStep(AFTER, cameraPriority + 2, function()
		if started then
			bracket[#bracket + 1] = (os_clock() - started) * 1000
		end
	end)
	local connection = RunService.Heartbeat:Connect(function(dt)
		frames[#frames + 1] = dt * 1000
	end)
	task.wait(seconds)
	connection:Disconnect()
	RunService:UnbindFromRenderStep(BEFORE)
	RunService:UnbindFromRenderStep(AFTER)
	return stats(frames), stats(bracket)
end

local function spawnDummies(count)
	local dummies = {}
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if count <= 0 or not root or not (ESP and ESP.AddModel) then
		return dummies
	end
	local archivable = character.Archivable
	character.Archivable = true
	local template = character:Clone()
	character.Archivable = archivable
	for _, d in template:GetDescendants() do
		if d:IsA("BaseScript") or d:IsA("ModuleScript") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
		end
	end
	for i = 1, count do
		local dummy = template:Clone()
		local angle = (i / count) * math.pi * 2
		dummy.Name = "esp_dummy_" .. i
		dummy:PivotTo(root.CFrame * CFrame.new(math.cos(angle) * Config.Radius, 0, math.sin(angle) * Config.Radius))
		dummy.Parent = Workspace
		ESP.AddModel(dummy, "dummy " .. i)
		dummies[i] = dummy
	end
	template:Destroy()
	return dummies
end

local function line(label, s)
	return string.format(
		"%-14s avg %6.2f ms   p99 %6.2f ms   worst %6.2f ms   spikes>%dms %d / %d",
		label, s.avg, s.p99, s.worst, Config.SpikeMs, s.spikes, s.n
	)
end

local dummies = spawnDummies(Config.Dummies)
task.wait(1) -- let the ESP pick the dummies up on its slow tick

local report = { "", "esp-bench", string.rep("-", 72) }
local canToggle = ESP and type(ESP.Settings) == "table" and ESP.Settings.Enabled ~= nil

if canToggle then
	local was = ESP.Settings.Enabled
	ESP.Settings.Enabled = false
	task.wait(0.5)
	local offFrames = record(Config.Duration)
	ESP.Settings.Enabled = true
	task.wait(0.5)
	local onFrames, onBracket = record(Config.Duration)
	ESP.Settings.Enabled = was
	table.insert(report, line("frame, off", offFrames))
	table.insert(report, line("frame, on", onFrames))
	table.insert(report, line("esp bracket", onBracket))
	table.insert(report, string.format("cost on frame avg: %+.2f ms", onFrames.avg - offFrames.avg))
else
	local frames, bracket = record(Config.Duration)
	table.insert(report, line("frame", frames))
	table.insert(report, line("esp bracket", bracket))
	table.insert(report, "no getgenv().ESP.Settings.Enabled: run once with the ESP unloaded to compare")
end

table.insert(report, string.format("targets: %d players, %d dummies", #Players:GetPlayers() - 1, #dummies))
table.insert(report, string.rep("-", 72))

for _, dummy in dummies do
	if ESP and ESP.Remove then
		ESP.Remove(dummy)
	end
	dummy:Destroy()
end

Env.ESPBenchReport = table.concat(report, "\n") -- readable by tools that cannot see the console
print(Env.ESPBenchReport)
