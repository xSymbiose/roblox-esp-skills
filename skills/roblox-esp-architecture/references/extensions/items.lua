--!optimize 2
--[[
	Items extension for the reference ESP, from roblox-esp-skills.
	Follows the children (or all descendants) of a container as ESP targets: coins, dropped
	weapons, traps, chests. Each watch has its own label, color and filter, and belongs to a group
	that a UI can show or hide in one call. An item gets a box fitted to its own size, its color
	on the box, text and chams, and no health bar.

	New items are added a few per frame (AddPerFrame): a folder of 300 coins never builds 300
	targets in one frame. Limit caps the items of one watch; each item is a full target.

	local Items = loadstring(game:HttpGet(url))()
	ESP.Use(Items)
	local coins = Items.Watch(workspace.Coins, {
		Label = "Coin",                         -- or function(item) return item.Name end
		Color = Color3.fromRGB(255, 215, 80),
		Group = "Loot",
		Filter = function(item) return item.Name == "Coin" end,
	})
	Items.SetGroupVisible("Loot", false)
	coins.Stop()
]]

local Items = {
	Name = "items",
	SettingsKey = "Items",
	Settings = {
		AddPerFrame = 4,
	},
}

local queue, head = {}, 1
local watches = {}
local hiddenGroups = {}
local kitRef = nil

local function accepts(watch, item)
	if not (item:IsA("BasePart") or item:IsA("Model")) then
		return false
	end
	if not watch.Filter then
		return true
	end
	local ok, yes = pcall(watch.Filter, item)
	return ok and yes == true
end

local function enqueue(watch, item)
	if watch.Stopped or watch.Tracked[item] ~= nil or watch.Count >= watch.Limit or not accepts(watch, item) then
		return
	end
	watch.Tracked[item] = false -- queued, not a target yet
	watch.Count += 1
	queue[#queue + 1] = { watch, item }
end

local function forget(watch, item)
	local state = watch.Tracked[item]
	if state == nil then
		return
	end
	watch.Tracked[item] = nil
	watch.Count -= 1
	if state and kitRef then
		kitRef.RemoveTarget(item)
	end
end

local function style(watch, t)
	t.ColorOverride = watch.Color
	t.ChamsFill = watch.Color
	t.ChamsOutline = watch.Color
	t.NoChams = not watch.Chams
	t.BoundsBox = true -- the box fits the item, not a character's head and feet
	t.NoHealthBar = true
	t.Hidden = hiddenGroups[watch.Group] == true
	t.ItemWatch = watch
end

local function add(watch, item)
	local label = watch.Label
	if type(label) == "function" then
		local ok, text = pcall(label, item)
		label = if ok and type(text) == "string" then text else item.Name
	end
	local t = kitRef.AddModel(item, label or item.Name)
	if t then
		style(watch, t)
		watch.Tracked[item] = t
	else
		watch.Tracked[item] = nil -- already a target elsewhere
		watch.Count -= 1
	end
end

function Items.Watch(container, options)
	options = options or {}
	local watch = {
		Container = container,
		Label = options.Label,
		Color = options.Color or Color3.fromRGB(255, 215, 80),
		Group = options.Group or container.Name,
		Filter = options.Filter,
		Chams = options.Chams ~= false,
		Limit = options.Limit or 64,
		Tracked = {}, -- item -> target, or false while queued
		Count = 0,
		Stopped = false,
	}
	local descendants = options.Descendants == true
	local list = if descendants then container:GetDescendants() else container:GetChildren()
	for _, item in list do
		enqueue(watch, item)
	end
	watch.AddedConn = (if descendants then container.DescendantAdded else container.ChildAdded):Connect(function(item)
		enqueue(watch, item)
	end)
	watch.RemovedConn = (if descendants then container.DescendantRemoving else container.ChildRemoved):Connect(function(item)
		forget(watch, item)
	end)
	watches[watch] = true

	local handle = {}
	function handle.Stop()
		if watch.Stopped then
			return
		end
		watch.Stopped = true
		watch.AddedConn:Disconnect()
		watch.RemovedConn:Disconnect()
		for item in watch.Tracked do
			forget(watch, item)
		end
		watches[watch] = nil
	end
	function handle.Count()
		return watch.Count
	end
	function handle.SetColor(color)
		watch.Color = color
		for _, t in watch.Tracked do
			if t then
				style(watch, t)
			end
		end
	end
	return handle
end

-- shows or hides every item of a group; takes effect on the next slow tick
function Items.SetGroupVisible(group, visible)
	hiddenGroups[group] = if visible then nil else true
	for watch in watches do
		if watch.Group == group then
			for _, t in watch.Tracked do
				if t then
					t.Hidden = not visible
				end
			end
		end
	end
end

-- per frame: add the queued items, a few at a time
function Items.Frame(kit)
	kitRef = kit
	local n = #queue
	if head > n then
		return
	end
	local budget = math.max(kit.Settings.Items.AddPerFrame, 1)
	while budget > 0 and head <= n do
		local entry = queue[head]
		queue[head] = nil
		head += 1
		local watch, item = entry[1], entry[2]
		if not watch.Stopped and watch.Tracked[item] == false then
			if item.Parent then
				add(watch, item)
				budget -= 1
			else
				watch.Tracked[item] = nil
				watch.Count -= 1
			end
		end
	end
	if head > n then
		table.clear(queue)
		head = 1
	end
end

-- the core removed a target (destroyed item, unload): forget it in its watch
function Items.Remove(t)
	local watch = t.ItemWatch
	if watch and watch.Tracked[t.Key] then
		watch.Tracked[t.Key] = nil
		watch.Count -= 1
	end
end

function Items.Unload()
	for watch in watches do
		watch.Stopped = true
		watch.AddedConn:Disconnect()
		watch.RemovedConn:Disconnect()
	end
	table.clear(watches)
	table.clear(queue)
	head = 1
end

return Items
