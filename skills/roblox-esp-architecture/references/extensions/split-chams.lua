--!optimize 2
--[[
	Split chams extension for the reference ESP, from roblox-esp-skills.
	"Visible only" chams cut by body part: the parts you can see take the Visible color, the parts
	behind a wall the Hidden color. A player whose legs are behind a crate shows red legs and a
	green torso. Works on every executor (Highlight only), glow and outline included.

	Built on two engine behaviors measured in game:
	- one Highlight per adornee: when two adorn the same model, only the newest renders, even
	  while it is disabled (destroying it frees the model). So the two colors cannot both be
	  Highlights on the character.
	- a Highlight on a body part overrides the model's Highlight on that part, even when its own
	  DepthMode hides it. So a per-part Highlight replaces the model's color on that part.

	So: one Highlight on the character in the Hidden color (AlwaysOnTop: the whole body through
	walls), plus one Highlight per visible part in the Visible color. Part visibility comes from
	raycasts on the slow tick, round robin over every (target, part) pair, RaysPerTick per tick.
	Granularity is the body part, not the pixel: a part half behind a wall takes one color.

	Slots: every Highlight, disabled or not, takes one of the client's 255. A split target costs
	1 + its body parts and accessories (about 7 to 10 on R6, 16 to 20 on R15): MaxTargets keeps the total near 200 at most, and part
	Highlights exist only while their target is ranked. The core's own chams are turned off
	while this runs (two looks on one model would fight over the adornee).

	ESP.Use(loadstring(game:HttpGet(url))())
	ESP.Configure({ SplitChams = { Enabled = true } })
]]

local cloneref = cloneref or function(object)
	return object
end
local Workspace = cloneref(game:GetService("Workspace"))

local Color3_fromRGB = Color3.fromRGB
local math_min = math.min
local table_sort, table_clear = table.sort, table.clear

local AlwaysOnTop = Enum.HighlightDepthMode.AlwaysOnTop

local SplitChams = {
	Name = "split-chams",
	SettingsKey = "SplitChams",
	Settings = {
		Enabled = false,
		Visible = Color3_fromRGB(80, 220, 110), -- parts in line of sight
		Hidden = Color3_fromRGB(235, 70, 70), -- parts behind something
		FillTransparency = 0.45,
		Outline = Color3_fromRGB(255, 255, 255), -- the outline doubles as a glow on dark maps
		OutlineTransparency = 0.1,
		VisibleOutline = true, -- false: visible parts are fill only, the outline stays on the hidden body
		MaxTargets = 10, -- nearest first; each costs 1 + its body parts in Highlight slots
		RaysPerTick = 30, -- part visibility raycasts per slow tick, shared by every target
	},
}

local rayParams = RaycastParams.new()
rayParams.IgnoreWater = true
local rayFilter = {}
local useExclude = pcall(function()
	rayParams.ExcludeInstances = rayFilter
end)
if not useExclude then
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
end

local ranked = {}
local pairsList = {} -- { target, part entry } for the round robin
local rayIndex = 0
local folder

local function byDistance(a, b)
	return a.Distance < b.Distance
end

local function newHighlight(adornee)
	local h = Instance.new("Highlight") -- esp-lint-ignore ESP-CODE-05 capped by MaxTargets, made only while ranked
	h.Enabled = false
	h.DepthMode = AlwaysOnTop
	h.Adornee = adornee
	h.Parent = folder
	return h
end

-- part Highlights for one character, made when the target enters the ranking
local function buildParts(t)
	local parts = {}
	local character = t.Character
	if character then
		for _, child in character:GetChildren() do
			-- body parts, and accessory handles (a hat follows its own line of sight, not the body's)
			local part = if child:IsA("Accessory") then child:FindFirstChildWhichIsA("BasePart") else child
			if part and part:IsA("BasePart") and part ~= t.Root and part.Transparency < 1 then
				parts[#parts + 1] = { Part = part, Highlight = newHighlight(part), Visible = false }
			end
		end
	end
	t.SplitParts = parts
	t.SplitFor = character
end

local function dropParts(t)
	if t.SplitParts then
		for _, entry in t.SplitParts do
			entry.Highlight:Destroy()
		end
	end
	t.SplitParts, t.SplitFor = nil, nil
end

local function dropAll(t)
	dropParts(t)
	if t.SplitBody then
		t.SplitBody:Destroy()
		t.SplitBody = nil
	end
end

local function style(h, color, s, outline)
	h.FillColor = color
	h.FillTransparency = s.FillTransparency
	h.OutlineColor = s.Outline
	h.OutlineTransparency = if outline then s.OutlineTransparency else 1
end

function SplitChams.Attach(_, kit)
	folder = folder or kit.Folder
end

function SplitChams.Bind(t)
	dropParts(t) -- new character: part Highlights are rebuilt if it is still ranked
	if t.SplitBody then
		t.SplitBody.Adornee = t.Character
	end
end

-- esp-lint: slow (Frame throttles it to the core's slow rate)
local function rank(kit)
	local s = kit.Settings.SplitChams
	table_clear(ranked)
	for _, t in kit.Targets do
		if t.Active and t.Root and t.Character then
			ranked[#ranked + 1] = t
		end
	end
	table_sort(ranked, byDistance)
	local keep = {}
	for i = 1, math_min(#ranked, s.MaxTargets) do
		local t = ranked[i]
		keep[t] = true
		if not t.SplitBody then
			t.SplitBody = newHighlight(t.Character)
		end
		if t.SplitFor ~= t.Character then
			dropParts(t)
			buildParts(t)
		end
		local body = t.SplitBody
		style(body, s.Hidden, s, true)
		body.Enabled = true
	end
	for _, t in kit.Targets do
		if not keep[t] and (t.SplitBody or t.SplitParts) then
			dropAll(t) -- unranked: free its slots
		end
	end

	-- visibility, round robin over every ranked (target, part) pair
	table_clear(pairsList)
	for t in keep do
		for _, entry in t.SplitParts do
			pairsList[#pairsList + 1] = { t, entry }
		end
	end
	local count = #pairsList
	if count == 0 then
		return
	end
	local camPos = kit.Camera().CFrame.Position
	local localCharacter = kit.LocalPlayer.Character
	for _ = 1, math_min(s.RaysPerTick, count) do
		rayIndex = rayIndex % count + 1
		local t, entry = pairsList[rayIndex][1], pairsList[rayIndex][2]
		table_clear(rayFilter)
		if localCharacter then
			rayFilter[1] = localCharacter
		end
		rayFilter[#rayFilter + 1] = t.Character -- only the world can hide a part, not its own body
		if useExclude then
			rayParams.ExcludeInstances = rayFilter
		else
			rayParams.FilterDescendantsInstances = rayFilter
		end
		local target = entry.Part.Position
		entry.Visible = Workspace:Raycast(camPos, target - camPos, rayParams) == nil
	end
	for t in keep do
		for _, entry in t.SplitParts do
			local h = entry.Highlight
			if entry.Visible then
				style(h, s.Visible, s, s.VisibleOutline)
			end
			-- a disabled Highlight still owns its adornee and hides the body's color on that part:
			-- release the part instead of only disabling
			h.Adornee = if entry.Visible then entry.Part else nil
			h.Enabled = entry.Visible
		end
	end
end

local clock = 0
function SplitChams.Frame(kit)
	local s = kit.Settings.SplitChams
	if not s.Enabled then
		if clock ~= 0 then
			clock = 0
			for _, t in kit.Targets do
				dropAll(t)
			end
		end
		return
	end
	kit.Settings.Chams.Enabled = false -- one look per model: the core's Highlight would steal the adornee
	local now = os.clock()
	if now - clock < 1 / kit.Settings.SlowRate then
		return
	end
	clock = now
	rank(kit)
end

function SplitChams.Remove(t)
	dropAll(t)
end

return SplitChams
