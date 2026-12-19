--!optimize 2
--[[
	Reference ESP for executor clients, from roblox-esp-skills.

	What it shows, and why it is fast:
	- one render callback for every target, bound right after the camera, so boxes never trail a frame
	- every drawing created once per target, then reused for its whole life (respawns included)
	- every property write goes through a compare cache: an unchanged value costs one table lookup
	- per frame: 2 part reads and 2 projections per target, nothing else
	- text, health, team, weapon, visibility and chams ranking on a slow tick (10 Hz by default)
	- no GetChildren / GetDescendants / WaitForChild / FindFirstChild per frame, no thread per frame
	- one unload that removes everything, called first by a re-execute
	- fade out on death, on leave and near the max distance instead of popping
	- game-specific code lives in Adapter, so the core never changes per game

	Renderer: the executor Drawing API. Chams: Highlight, capped and ranked nearest first (the engine shows 255 at most, disabled ones included).
	Public API: getgenv().ESP.Settings, .Adapter, .Configure(patch), .Use(extension), .AddModel(model, label),
	.Remove(key), .Unload()
	Extensions (skeleton, flags, off-screen arrows, radar) plug in with ESP.Use: see references/extensions.
]]

local Env = (getgenv and getgenv()) or _G
if type(Env.ESP) == "table" and type(Env.ESP.Unload) == "function" then
	pcall(Env.ESP.Unload)
end

if not Drawing or not Drawing.new then
	warn("[esp] this executor has no Drawing API")
	return
end

local cloneref = cloneref or function(object)
	return object
end

local function getService(name)
	return cloneref(game:GetService(name))
end

local Players = getService("Players")
local RunService = getService("RunService")
local UserInputService = getService("UserInputService")
local Workspace = getService("Workspace")

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

local Drawing_new = Drawing.new
local Vector2_new = Vector2.new
local Vector3_new = Vector3.new
local Color3_fromRGB = Color3.fromRGB
local math_floor, math_max, math_min, math_clamp, math_sqrt, math_abs = math.floor, math.max, math.min, math.clamp, math.sqrt, math.abs
local string_format = string.format
local os_clock = os.clock
local table_sort, table_clear = table.sort, table.clear
local WorldToViewportPoint = Camera.WorldToViewportPoint -- same function for every Camera

local BLACK = Color3_fromRGB(0, 0, 0)
local RENDER_NAME = "esp_render_" .. tostring(math.random(1e6, 9e6))
local STUD_TO_METER = 0.28
local HIGHLIGHT_LIMIT = 255 -- Roblox docs: 255 simultaneous Highlights per client, disabled ones still use a slot

--------------------------------------------------------------------------------
-- Settings: read every frame or every slow tick, so a UI can change them live.
--------------------------------------------------------------------------------

local Settings = {
	Enabled = true,
	TeamCheck = true,
	UseTeamColor = false,
	ShowDead = false,
	MaxDistance = 1500, -- studs
	SlowRate = 10, -- slow tick per second: text, health, team, weapon, visibility, chams

	Box = {
		Enabled = true,
		Style = "Full", -- "Full" or "Corner"
		Mode = "Rig", -- "Rig": head to feet, steady width. "Bounds": body extents, hugs arms and turns
		Color = Color3_fromRGB(235, 235, 235),
		Outline = true,
		Thickness = 1, -- inline stroke in px; odd only (1, 3): an even stroke straddles two pixels and goes soft
		OutlineWidth = 1, -- black keyline in px on each side of the inline (1 or 2)
		WidthRatio = 0.6, -- box width / box height
		CornerRatio = 0.25, -- corner arm / box side
		Fill = { Enabled = false, Color = Color3_fromRGB(0, 0, 0), Transparency = 0.75 },
	},

	HealthBar = {
		Enabled = true,
		Width = 2,
		Full = Color3_fromRGB(120, 230, 90),
		Empty = Color3_fromRGB(230, 70, 70),
	},

	Name = { Enabled = true, UseDisplayName = true, Color = Color3_fromRGB(255, 255, 255) },
	Distance = {
		Enabled = true,
		Unit = "studs", -- "studs" or "m"
		From = "Character", -- "Character": from your own root (what players expect). "Camera": from the camera,
		-- which reads ~10 studs too far in third person
		Color = Color3_fromRGB(190, 190, 190),
	},
	Weapon = { Enabled = true, Color = Color3_fromRGB(190, 190, 190) },

	Tracer = {
		Enabled = false,
		Origin = "Bottom", -- "Bottom", "Center" or "Mouse"
		Color = Color3_fromRGB(235, 235, 235),
		Thickness = 1,
		OffScreen = true, -- off screen or behind you: the line runs to the screen edge, toward the target
	},

	Chams = {
		Enabled = true,
		Fill = Color3_fromRGB(235, 90, 120),
		FillTransparency = 0.65,
		Outline = Color3_fromRGB(255, 255, 255),
		OutlineTransparency = 0.2,
		AlwaysOnTop = true,
		Animation = "None", -- "Breathe": a slow sine on both transparencies. "Pulse": a short beat
		AnimationSpeed = 1, -- cycles per second
		AnimationDepth = 0.6, -- how far the fill and outline fade at the low point (0 to 1)
		MaxCount = 31, -- design cap, nearest first; the engine's own limit is 255 Highlights, disabled ones included
	},

	VisibleCheck = {
		Enabled = false,
		Visible = Color3_fromRGB(120, 230, 90),
		Hidden = Color3_fromRGB(235, 235, 235),
		RaysPerTick = 8, -- raycasts per slow tick, round robin over the targets
	},

	Fade = {
		OnDeath = true, -- fade out when the target dies, instead of vanishing
		OnLeave = true, -- fade out when the player leaves or the model is removed
		OnDistance = true, -- fade toward MaxDistance instead of popping at the edge
		Duration = 0.35, -- seconds, death and leave fades
		DistanceStart = 0.75, -- distance fade starts at this fraction of MaxDistance
		MinOpacity = 0.15, -- opacity at MaxDistance
	},

	Text = { Font = 2, Size = 13 }, -- Drawing.Fonts: 0 UI, 1 System, 2 Plex, 3 Monospace
}

--------------------------------------------------------------------------------
-- Adapter: the only place that knows how a game builds its characters.
-- Override these for games with custom characters, health or weapons.
--------------------------------------------------------------------------------

local Adapter = {}

function Adapter.GetCharacter(player)
	return player.Character
end

-- Called when a character is bound, never per frame. Returns root, head, humanoid.
function Adapter.GetParts(character)
	if character:IsA("BasePart") then -- an item: the part is its own root (ESP.AddModel(part))
		return character, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
		or (humanoid and humanoid.RootPart)
		or character.PrimaryPart
		or character:FindFirstChildWhichIsA("BasePart")
	local head = character:FindFirstChild("Head")
	return root, head, humanoid
end

function Adapter.GetHealth(target)
	local humanoid = target.Humanoid
	if not humanoid then
		return 1, 1
	end
	return humanoid.Health, humanoid.MaxHealth
end

function Adapter.GetWeapon(target)
	local tool = target.Character and target.Character:FindFirstChildOfClass("Tool")
	return tool and tool.Name or nil
end

-- "Enemy", "Team", "Friend" or "NPC": radar and arrow colors and filters read it.
function Adapter.GetCategory(target)
	local player = target.Player
	if not player then
		return "NPC"
	end
	if target.IsFriend then
		return "Friend"
	end
	local mine, theirs = LocalPlayer.Team, player.Team
	if mine ~= nil and mine == theirs then
		return "Team"
	end
	return "Enemy"
end

function Adapter.IsEnemy(target)
	local player = target.Player
	if not player or not Settings.TeamCheck then
		return true
	end
	local mine, theirs = LocalPlayer.Team, player.Team
	if mine == nil or theirs == nil then
		return true
	end
	return mine ~= theirs
end

--------------------------------------------------------------------------------
-- Compare cache: write a property only when its value changes.
--------------------------------------------------------------------------------

local function wrap(object, props)
	local shadow = {}
	for key, value in props do
		object[key] = value
		shadow[key] = value
	end
	return { Object = object, Shadow = shadow }
end

local function set(w, key, value)
	local shadow = w.Shadow
	if shadow[key] ~= value then
		shadow[key] = value
		w.Object[key] = value
	end
end

local function newDrawing(list, class, props, zIndex)
	props.Visible = false
	local w = wrap(Drawing_new(class), props)
	if zIndex then
		pcall(function()
			w.Object.ZIndex = zIndex -- not every executor has ZIndex
		end)
	end
	list[#list + 1] = w
	return w
end

--------------------------------------------------------------------------------
-- Targets
--------------------------------------------------------------------------------

local targets = {} -- array, iterated every frame
local byKey = {} -- Player or Model -> target
local connections = {}

-- Extensions add elements without touching the core. Each one is a table of optional hooks:
--   Attach(t, kit)        create its drawings with kit.NewDrawing(t, ...), once per target
--   Bind(t, kit)          the target got a character: cache parts (on bind, never per frame)
--   Refresh(t, kit)       slow tick, active targets only
--   Draw(t, frame, kit)   per frame, target on screen: geometry only, through kit.Set
--   OffScreen(t, on, kit) per frame: on = active, in range, but not on screen
--   Frame(kit)            once per frame, after every target
--   Remove(t, kit)        the target is going away: destroy instances the extension made for it
--   Unload(kit)           remove what it made outside targets
local extensions = {}
local Kit = {}
local frame = {} -- reused for every target, every frame

local hiddenParent = (gethui and gethui()) or getService("CoreGui")
local chamsFolder = Instance.new("Folder")
chamsFolder.Name = "esp"
chamsFolder.Parent = hiddenParent

local function createVisuals()
	local all, texts = {}, {}
	local v = { All = all, Texts = texts, Corners = {}, CornerOutlines = {} }

	v.BoxFill = newDrawing(all, "Square", { Filled = true, Thickness = 1 }, 0)
	v.BoxOutline = newDrawing(all, "Square", { Filled = false, Thickness = 3, Color = BLACK }, 1)
	v.Box = newDrawing(all, "Square", { Filled = false, Thickness = 1 }, 2)

	for i = 1, 8 do
		v.CornerOutlines[i] = newDrawing(all, "Line", { Thickness = 3, Color = BLACK }, 1)
		v.Corners[i] = newDrawing(all, "Line", { Thickness = 1 }, 2)
	end

	v.HealthOutline = newDrawing(all, "Square", { Filled = true, Thickness = 1, Color = BLACK }, 1)
	v.Health = newDrawing(all, "Square", { Filled = true, Thickness = 1 }, 2)

	local function text()
		local w = newDrawing(all, "Text", {
			Center = true,
			Outline = true,
			Font = Settings.Text.Font,
			Size = Settings.Text.Size,
			Text = "",
		}, 3)
		texts[#texts + 1] = w
		return w
	end
	v.Name = text()
	v.Distance = text()
	v.Weapon = text()

	v.Tracer = newDrawing(all, "Line", { Thickness = 1 }, 1)
	return v
end

-- One list per hook name, built when an extension is added: the per-frame hooks (Draw, OffScreen,
-- Frame) run only the functions that exist, with no lookup per extension per target per frame
local hookLists = {}

local function runHook(name, ...)
	local list = hookLists[name]
	if list then
		for i = 1, #list do
			list[i](...)
		end
	end
end

-- Roblox docs (Humanoid.HipHeight): R15 height = 0.5 * RootPart.Size.Y + HipHeight,
-- R6 height = LeftLeg.Size.Y + 0.5 * RootPart.Size.Y + HipHeight
local function feetOffset(root, humanoid, character)
	if not humanoid then
		return root.Size.Y * 0.5
	end
	local offset = root.Size.Y * 0.5 + humanoid.HipHeight
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		local leg = character and character:FindFirstChild("Left Leg")
		offset += if leg then leg.Size.Y else 2
	end
	return offset
end

-- Body extents in the root's space: 8 corners over the character's own parts (accessories,
-- tools and the invisible root excluded). Computed on bind and when a part is added, never per frame.
local UNIT_CORNERS = {
	Vector3_new(-1, -1, -1), Vector3_new(1, -1, -1), Vector3_new(-1, 1, -1), Vector3_new(1, 1, -1),
	Vector3_new(-1, -1, 1), Vector3_new(1, -1, 1), Vector3_new(-1, 1, 1), Vector3_new(1, 1, 1),
}

local function bodyExtents(t)
	local character, root = t.Character, t.Root
	if not (character and root) then
		t.ExtCorners = nil
		return
	end
	local inverse = root.CFrame:Inverse()
	local minX, minY, minZ = math.huge, math.huge, math.huge
	local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			local cf = inverse * part.CFrame
			local half = part.Size * 0.5
			for i = 1, 8 do
				local p = cf * (UNIT_CORNERS[i] * half)
				minX, maxX = math_min(minX, p.X), math_max(maxX, p.X)
				minY, maxY = math_min(minY, p.Y), math_max(maxY, p.Y)
				minZ, maxZ = math_min(minZ, p.Z), math_max(maxZ, p.Z)
			end
		end
	end
	if minX == math.huge then
		local half = root.Size * 0.5
		minX, minY, minZ, maxX, maxY, maxZ = -half.X, -half.Y, -half.Z, half.X, half.Y, half.Z
	end
	local corners = t.ExtCorners or {}
	for i = 1, 8 do
		local c = UNIT_CORNERS[i]
		corners[i] = Vector3_new(
			if c.X < 0 then minX else maxX,
			if c.Y < 0 then minY else maxY,
			if c.Z < 0 then minZ else maxZ
		)
	end
	t.ExtCorners = corners
end

local function bind(t, character)
	t.PartsDirty = false
	if t.ChildConn then
		t.ChildConn:Disconnect()
		t.ChildRemovedConn:Disconnect()
		t.ChildConn, t.ChildRemovedConn = nil, nil
	end
	t.Character = character
	t.Root, t.Head, t.Humanoid = nil, nil, nil
	if character then
		t.Root, t.Head, t.Humanoid = Adapter.GetParts(character)
	end
	local root = t.Root
	if root then
		t.HeadHalf = t.Head and t.Head.Size.Y * 0.5 or 0
		t.TopOffset = root.Size.Y * 0.5
		t.FeetOffset = feetOffset(root, t.Humanoid, character)
		bodyExtents(t)
	end
	if character then
		-- characters load in pieces: the root often arrives before the head and the humanoid.
		-- Binding once on the root alone leaves a root-sized box (2 studs) for that life.
		-- worn and held items too (accessories, tools): extensions that draw the whole body rebuild
		local function changed(child)
			if child:IsA("BasePart") or child:IsA("Humanoid") or child:IsA("Accessory") or child:IsA("Tool") then
				t.PartsDirty = true -- rebind on the next slow tick
			end
		end
		t.ChildConn = character.ChildAdded:Connect(changed)
		t.ChildRemovedConn = character.ChildRemoved:Connect(changed)
	end
	if t.Highlight.Shadow.Enabled then
		set(t.Highlight, "Adornee", character) -- a disabled one releases its model (chamsPass)
	end
	if root then
		runHook("Bind", t, Kit)
	end
end

local function newTarget(key, player, model, label)
	local t = {
		Key = key,
		Player = player,
		Model = model,
		Label = label,
		Visuals = createVisuals(),
		Highlight = wrap(Instance.new("Highlight"), { Enabled = false }), -- esp-lint-ignore ESP-CODE-05 capped and ranked in chamsPass
		Active = false,
		Shown = true, -- forces the first hide() to run
		Distance = math.huge,
		Health = 1,
		HealthColor = Settings.HealthBar.Full,
		Color = Settings.Box.Color,
		IsVisible = true,
		HasWeapon = false,
		DistanceAlpha = 1, -- from the slow tick
		FadeAlpha = 1, -- death / leave fade, per frame while fading
		AppliedAlpha = 1, -- last opacity written to the drawings
		FadeStart = nil, -- os.clock() when a death or leave fade started
		Dying = false,
		Leaving = false,
		WasAlive = false,
	}
	t.Highlight.Object.Parent = chamsFolder
	if player then
		task.spawn(function()
			local ok, friend = pcall(LocalPlayer.IsFriendsWithAsync, LocalPlayer, player.UserId)
			t.IsFriend = ok and friend == true
		end)
	end
	byKey[key] = t
	targets[#targets + 1] = t
	runHook("Attach", t, Kit)
	return t
end

local function removeTarget(t)
	if byKey[t.Key] ~= t then
		return
	end
	byKey[t.Key] = nil
	runHook("Remove", t, Kit)
	if t.ChildConn then
		t.ChildConn:Disconnect()
		t.ChildRemovedConn:Disconnect()
		t.ChildConn, t.ChildRemovedConn = nil, nil
	end
	for i = 1, #targets do
		if targets[i] == t then
			targets[i] = targets[#targets]
			targets[#targets] = nil
			break
		end
	end
	for _, w in t.Visuals.All do
		local object = w.Object
		pcall(function()
			object:Remove()
		end)
	end
	t.Highlight.Object:Destroy()
end

local function addPlayer(player)
	if player == LocalPlayer or byKey[player] then
		return
	end
	newTarget(player, player, nil, nil)
end

local function addModel(model, label)
	if typeof(model) ~= "Instance" or byKey[model] then
		return
	end
	local t = newTarget(model, nil, model, label)
	bind(t, model)
	return t
end

--------------------------------------------------------------------------------
-- Per frame: geometry only.
--------------------------------------------------------------------------------

local function hide(t)
	if not t.Shown then
		return
	end
	t.Shown = false
	for _, w in t.Visuals.All do
		if not w.OffScreen then -- off-screen elements are driven by their extension
			set(w, "Visible", false)
		end
	end
end

-- the chams animation: 1 at rest, down to 1 - AnimationDepth at the low point of the wave.
-- Computed once per frame, in steps of 1/40 so most frames write nothing
local chamsWave = 1
local function chamsTransparency(base, alpha)
	return 1 - (1 - base) * alpha * chamsWave
end

-- Writes one opacity to every drawing of a target (and its chams). Called only when the
-- opacity changed, so a target that is not fading costs one comparison per frame.
local function applyAlpha(t, alpha)
	t.AppliedAlpha = alpha
	local v = t.Visuals
	for _, w in v.All do
		if w ~= v.BoxFill and not w.OffScreen then
			set(w, "Transparency", alpha) -- Drawing Transparency is opacity
		end
	end
	local chams = Settings.Chams
	set(t.Highlight, "FillTransparency", chamsTransparency(chams.FillTransparency, alpha))
	set(t.Highlight, "OutlineTransparency", chamsTransparency(chams.OutlineTransparency, alpha))
end

-- Stroke widths from the settings. Drawing centers a stroke on its edge, so only odd widths land on
-- whole pixels: Thickness 2 and 4 come out soft, 1, 3 and 5 crisp.
-- Returns the inline thickness, the outline thickness (inline + 2 * side), the edge (px from the
-- rect's edge to the outline's outer pixel) and the side (outline px on each side).
local function strokeWidths()
	local box = Settings.Box
	local inline = math_max(math_floor(box.Thickness), 1)
	if inline % 2 == 0 then
		inline += 1
	end
	local side = if box.Outline then math_max(math_floor(box.OutlineWidth), 0) else 0
	return inline, inline + side * 2, (inline - 1) / 2 + side, side
end
local strokeEdge, strokeSide = 1, 1 -- refreshed once per frame in step

-- extend: px the outline runs past both ends (the outline's side width), so the ends are outlined too
local function setLine(line, outline, fromX, fromY, toX, toY, color, outlined, extend)
	set(line, "From", Vector2_new(fromX, fromY))
	set(line, "To", Vector2_new(toX, toY))
	set(line, "Color", color)
	set(line, "Visible", true)
	if outlined then
		local dx, dy = toX - fromX, toY - fromY
		local length = math_sqrt(dx * dx + dy * dy)
		local ux, uy = 0, 0
		if length > 0 then
			local e = extend or 1
			ux, uy = dx / length * e, dy / length * e
		end
		set(outline, "From", Vector2_new(fromX - ux, fromY - uy))
		set(outline, "To", Vector2_new(toX + ux, toY + uy))
	end
	set(outline, "Visible", outlined)
end

local function draw(t, camPos, viewport, tracerOrigin)
	local root = t.Root
	local rootPos = root.Position
	t.OffScreen = false
	if t.Distance > Settings.MaxDistance then -- same distance as the label, from the slow tick
		return hide(t)
	end

	local x, y, w, h, cx
	local corners = t.ExtCorners
	if corners and (Settings.Box.Mode == "Bounds" or t.BoundsBox or t.FlatBoxHidden) then
		-- 8 projections of the cached body extents: the box hugs the arms and turns with the body.
		-- Also used under a 3D box (t.FlatBoxHidden), so bars and text frame the 3D box
		local rootCF = root.CFrame
		local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
		for i = 1, 8 do
			local p = WorldToViewportPoint(Camera, rootCF * corners[i])
			if p.Z <= 0 then
				t.OffScreen = true
				return hide(t)
			end
			minX, maxX = math_min(minX, p.X), math_max(maxX, p.X)
			minY, maxY = math_min(minY, p.Y), math_max(maxY, p.Y)
		end
		-- snap the edges, then derive the size: both sides land on whole pixels
		x, y = math_floor(minX + 0.5), math_floor(minY + 0.5)
		w = math_max(math_floor(maxX + 0.5) - x, 2)
		h = math_max(math_floor(maxY + 0.5) - y, 4)
		cx = x + math_floor(w * 0.5)
	else
		local head = t.Head
		local topWorld = if head
			then head.Position + Vector3_new(0, t.HeadHalf, 0)
			else rootPos + Vector3_new(0, t.TopOffset, 0)
		local top = WorldToViewportPoint(Camera, topWorld)
		local bottom = WorldToViewportPoint(Camera, rootPos - Vector3_new(0, t.FeetOffset, 0))
		if top.Z <= 0 or bottom.Z <= 0 then
			t.OffScreen = true
			return hide(t) -- behind the camera: projected points are mirrored, never draw them
		end

		-- pixel snapping: round the edges, derive the size from them, keep the box symmetric
		-- around a whole-pixel center so the inline, outline, bars and text share one grid
		y = math_floor(top.Y + 0.5)
		local rawH = bottom.Y - top.Y
		h = t.SnapH
		if not h or math_abs(rawH - t.LastRawH) >= 0.75 then -- size hysteresis: no 1px breathing
			h = math_max(math_floor(rawH + 0.5), 4)
			t.SnapH, t.LastRawH = h, rawH
		end
		cx = math_floor((top.X + bottom.X) * 0.5 + 0.5)
		local halfW = math_max(math_floor(h * Settings.Box.WidthRatio * 0.5 + 0.5), 2)
		x, w = cx - halfW, halfW * 2
	end
	if x > viewport.X or y > viewport.Y or x + w < 0 or y + h < 0 then
		t.OffScreen = true
		return hide(t)
	end

	t.Shown = true
	t.OffScreen = false
	local alpha = t.DistanceAlpha * t.FadeAlpha
	if alpha ~= t.AppliedAlpha then
		applyAlpha(t, alpha)
	end
	local v = t.Visuals
	local color = t.Color
	local box = Settings.Box
	local position, size = Vector2_new(x, y), Vector2_new(w, h)

	-- full box (an extension that draws its own box, like box3d, sets t.FlatBoxHidden)
	local flat = box.Enabled and not t.FlatBoxHidden and not t.BoxDrawnBy
	local full = flat and box.Style ~= "Corner"
	if full then
		set(v.Box, "Position", position)
		set(v.Box, "Size", size)
		set(v.Box, "Color", color)
		if box.Outline then
			set(v.BoxOutline, "Position", position)
			set(v.BoxOutline, "Size", size)
		end
	end
	set(v.Box, "Visible", full)
	set(v.BoxOutline, "Visible", full and box.Outline)

	-- fill
	local fill = box.Fill
	local filled = flat and fill.Enabled
	if filled then
		set(v.BoxFill, "Position", position)
		set(v.BoxFill, "Size", size)
		set(v.BoxFill, "Color", fill.Color)
		set(v.BoxFill, "Transparency", (1 - fill.Transparency) * alpha) -- Drawing Transparency is opacity
	end
	set(v.BoxFill, "Visible", filled)

	-- corner box
	local corners, outlines = v.Corners, v.CornerOutlines
	if flat and box.Style == "Corner" then
		local ax = math_max(math_floor(w * box.CornerRatio + 0.5), 2)
		local ay = math_max(math_floor(h * box.CornerRatio + 0.5), 2)
		-- A Square of size w covers x .. x + w - 1, and a Line covers [min, max) along its
		-- axis (the pixel at the larger end is not drawn). So the right column is r = x + w - 1, the
		-- bottom row b = y + h - 1, and arms that end on r or b run to r + 1 or b + 1: every arm is
		-- exactly ax or ay pixels long, corner pixel included, on all four corners.
		local r, b = x + w - 1, y + h - 1
		local o, e = box.Outline and strokeSide > 0, strokeSide
		setLine(corners[1], outlines[1], x, y, x + ax, y, color, o, e)
		setLine(corners[2], outlines[2], x, y, x, y + ay, color, o, e)
		setLine(corners[3], outlines[3], r + 1, y, r + 1 - ax, y, color, o, e)
		setLine(corners[4], outlines[4], r, y, r, y + ay, color, o, e)
		setLine(corners[5], outlines[5], x, b, x + ax, b, color, o, e)
		setLine(corners[6], outlines[6], x, b + 1, x, b + 1 - ay, color, o, e)
		setLine(corners[7], outlines[7], r + 1, b, r + 1 - ax, b, color, o, e)
		setLine(corners[8], outlines[8], r, b + 1, r, b + 1 - ay, color, o, e)
		t.CornersOff = false
	elseif not t.CornersOff then -- hide the 16 corner lines once, not every frame
		t.CornersOff = true
		for i = 1, 8 do
			set(corners[i], "Visible", false)
			set(outlines[i], "Visible", false)
		end
	end

	-- health bar, left of the box: its black background is exactly as tall as the box outline,
	-- 1 px of gutter from it, and moves out when the strokes get thicker
	local bar = Settings.HealthBar
	local edge = strokeEdge
	local barOn = bar.Enabled and not t.NoHealthBar
	if barOn then
		local barW = bar.Width
		local backX, backY, backH = x - edge - 1 - (barW + 2), y - edge, h + edge * 2
		local fillMax = backH - 2
		local fillH = math_floor(fillMax * t.Health + 0.5)
		set(v.HealthOutline, "Position", Vector2_new(backX, backY))
		set(v.HealthOutline, "Size", Vector2_new(barW + 2, backH))
		set(v.Health, "Position", Vector2_new(backX + 1, backY + 1 + fillMax - fillH))
		set(v.Health, "Size", Vector2_new(barW, fillH))
		set(v.Health, "Color", t.HealthColor)
	end
	set(v.HealthOutline, "Visible", barOn)
	set(v.Health, "Visible", barOn)

	-- texts: content comes from the slow tick, only the position moves here
	local textSize = Settings.Text.Size
	local nameOn = Settings.Name.Enabled
	if nameOn then
		set(v.Name, "Position", Vector2_new(cx, y - edge - 1 - textSize)) -- 1 px gutter above the outline
	end
	set(v.Name, "Visible", nameOn)

	local below = y + h + edge + 1 -- 1 px gutter below the outline (the rect's last row is y + h - 1)
	local distanceOn = Settings.Distance.Enabled
	if distanceOn then
		set(v.Distance, "Position", Vector2_new(cx, below))
		below += textSize
	end
	set(v.Distance, "Visible", distanceOn)

	local weaponOn = Settings.Weapon.Enabled and t.HasWeapon
	if weaponOn then
		set(v.Weapon, "Position", Vector2_new(cx, below))
		below += textSize
	end
	set(v.Weapon, "Visible", weaponOn)

	-- tracer
	local tracerOn = Settings.Tracer.Enabled
	if tracerOn then
		set(v.Tracer, "From", tracerOrigin)
		set(v.Tracer, "To", Vector2_new(cx, y + h))
		set(v.Tracer, "Color", color)
	end
	set(v.Tracer, "Visible", tracerOn)
	t.EdgeTracer = false

	if hookLists.Draw then
		frame.X, frame.Y, frame.W, frame.H, frame.CX = x, y, w, h, cx
		frame.Color, frame.Alpha, frame.Below = color, alpha, below
		frame.Edge = edge -- px from the rect to the outline's outer pixel: place elements past it
		frame.CamPos, frame.Viewport = camPos, viewport
		runHook("Draw", t, frame, Kit)
	end
end

--------------------------------------------------------------------------------
-- Death and leave fades
--------------------------------------------------------------------------------

local function startFade(t)
	t.FadeStart = os_clock()
	t.FadeAlpha = 1
end

-- The player left or the model was removed: fade out at the last known position, then remove.
local function leave(t)
	if t.Leaving then
		return
	end
	if Settings.Fade.OnLeave and t.Shown and t.Active and t.Root then
		t.Leaving = true
		t.Dying = false
		startFade(t)
	else
		removeTarget(t)
	end
end

local function endFade(t)
	t.FadeStart = nil
	t.FadeAlpha = 1
	t.Dying = false
	t.Active = false
	hide(t)
	applyAlpha(t, 1) -- the next time it shows, it shows at full opacity
end

--------------------------------------------------------------------------------
-- Slow tick: everything a player cannot see change 60 times a second.
--------------------------------------------------------------------------------

local function refresh(t, origin)
	if t.Leaving then
		return -- frozen at its last state while it fades out
	end

	local character
	if t.Player then
		character = Adapter.GetCharacter(t.Player)
	else
		character = t.Model
		if not character or not character.Parent then
			return leave(t)
		end
	end

	local root = t.Root
	local head = t.Head
	if character ~= t.Character or not root or root.Parent ~= character or t.PartsDirty
		or (head and head.Parent ~= character) then -- a new part, or a part replaced (avatar change)
		bind(t, character)
		root = t.Root
	end
	if not root then
		t.Active = false
		return
	end

	local health, maxHealth = Adapter.GetHealth(t)
	local alive = health > 0

	if t.Dying then
		if not alive then
			return -- keep drawing the body while the death fade runs
		end
		t.Dying, t.FadeStart, t.FadeAlpha = false, nil, 1 -- respawned or revived mid-fade
	elseif not alive and t.WasAlive and t.Active and t.Shown and Settings.Fade.OnDeath and not Settings.ShowDead then
		t.WasAlive = false
		t.Dying = true
		startFade(t)
		return
	end
	t.WasAlive = alive
	t.Alive = alive
	t.Distance = (root.Position - origin).Magnitude
	t.Category = Adapter.GetCategory(t)

	t.Active = Settings.Enabled and not t.Hidden and (alive or Settings.ShowDead) and Adapter.IsEnemy(t)
	if not t.Active then
		return
	end

	local hp = math_clamp(health / math_max(maxHealth, 1e-3), 0, 1)
	local bar = Settings.HealthBar
	t.Health = hp
	t.HealthColor = bar.Empty:Lerp(bar.Full, hp)
	t.FeetOffset = feetOffset(root, t.Humanoid, t.Character) -- HipHeight changes with scaling
	if t.Head then
		t.HeadHalf = t.Head.Size.Y * 0.5 -- so does the head
	end

	local fade = Settings.Fade
	local distanceAlpha = 1
	if fade.OnDistance then
		local start = Settings.MaxDistance * fade.DistanceStart
		if t.Distance > start then
			local k = (t.Distance - start) / math_max(Settings.MaxDistance - start, 1)
			distanceAlpha = math_clamp(1 - k, fade.MinOpacity, 1)
			distanceAlpha = math_floor(distanceAlpha * 20 + 0.5) / 20 -- steps of 0.05: fewer writes
		end
	end
	t.DistanceAlpha = distanceAlpha

	local check = Settings.VisibleCheck
	if t.FlashUntil and os_clock() < t.FlashUntil then
		t.Color = t.FlashColor
	elseif t.ColorOverride then -- items and groups (items.lua), or any per-target color
		t.Color = t.ColorOverride
	elseif check.Enabled then
		t.Color = if t.IsVisible then check.Visible else check.Hidden
	elseif Settings.UseTeamColor and t.Player and t.Player.Team then
		t.Color = t.Player.TeamColor.Color
	else
		t.Color = Settings.Box.Color
	end

	local v = t.Visuals
	local textSettings = Settings.Text
	for _, label in v.Texts do
		set(label, "Size", textSettings.Size)
		set(label, "Font", textSettings.Font)
	end

	local player = t.Player
	local name = t.Label
		or (player and (if Settings.Name.UseDisplayName then player.DisplayName else player.Name))
		or (t.Model and t.Model.Name)
		or ""
	set(v.Name, "Text", name)
	set(v.Name, "Color", Settings.Name.Color)

	local distanceText = if Settings.Distance.Unit == "m"
		then string_format("%dm", math_floor(t.Distance * STUD_TO_METER))
		else string_format("%d studs", math_floor(t.Distance))
	set(v.Distance, "Text", distanceText)
	set(v.Distance, "Color", Settings.Distance.Color)

	local weapon = Settings.Weapon.Enabled and Adapter.GetWeapon(t) or nil
	t.HasWeapon = weapon ~= nil
	if weapon then
		set(v.Weapon, "Text", weapon)
		set(v.Weapon, "Color", Settings.Weapon.Color)
	end

	set(v.Tracer, "Thickness", Settings.Tracer.Thickness)
	local inline, outline = strokeWidths()
	set(v.Box, "Thickness", inline)
	set(v.BoxOutline, "Thickness", outline)
	for i = 1, 8 do
		set(v.Corners[i], "Thickness", inline)
		set(v.CornerOutlines[i], "Thickness", outline)
	end
	runHook("Refresh", t, Kit)
end

local rayParams = RaycastParams.new()
rayParams.IgnoreWater = true
local rayFilter = {}
-- ExcludeInstances supersedes FilterType + FilterDescendantsInstances (Roblox docs); fall back on older clients
local useExclude = pcall(function()
	rayParams.ExcludeInstances = rayFilter
end)
if not useExclude then
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
end
local rayIndex = 0

local function visibilityPass(camPos)
	local check = Settings.VisibleCheck
	local count = #targets
	if not check.Enabled or count == 0 then
		return
	end
	local localCharacter = LocalPlayer.Character
	for _ = 1, math_min(check.RaysPerTick, count) do
		rayIndex = rayIndex % count + 1
		local t = targets[rayIndex]
		if t.Active and t.Root then
			table_clear(rayFilter)
			if localCharacter then
				rayFilter[1] = localCharacter
			end
			rayFilter[#rayFilter + 1] = t.Character
			if useExclude then
				rayParams.ExcludeInstances = rayFilter
			else
				rayParams.FilterDescendantsInstances = rayFilter
			end
			local aim = if t.Head then t.Head.Position else t.Root.Position
			t.IsVisible = Workspace:Raycast(camPos, aim - camPos, rayParams) == nil
		end
	end
end

local ranked = {}
local function byDistance(a, b)
	return a.Distance < b.Distance
end

local function chamsColors(t, chams)
	if t.FlashUntil and os_clock() < t.FlashUntil then
		return t.FlashColor, t.FlashColor
	end
	return t.ChamsFill or chams.Fill, t.ChamsOutline or chams.Outline
end

local chamsOn = {} -- the ranked targets whose Highlight is enabled, for the per-frame animation

local function chamsPass()
	local chams = Settings.Chams
	table_clear(ranked)
	for _, t in targets do
		if chams.Enabled and not t.NoChams and t.Active and t.Root and t.Distance <= Settings.MaxDistance then
			ranked[#ranked + 1] = t
		else
			set(t.Highlight, "Enabled", false)
			set(t.Highlight, "Adornee", nil)
		end
	end
	table_sort(ranked, byDistance)

	local depth = if chams.AlwaysOnTop then Enum.HighlightDepthMode.AlwaysOnTop else Enum.HighlightDepthMode.Occluded
	local cap = math_min(chams.MaxCount, HIGHLIGHT_LIMIT)
	table_clear(chamsOn)
	for i, t in ranked do
		local highlight = t.Highlight
		local on = i <= cap
		if on then
			local fill, outline = chamsColors(t, chams)
			set(highlight, "FillColor", fill)
			set(highlight, "FillTransparency", chamsTransparency(chams.FillTransparency, t.AppliedAlpha))
			set(highlight, "OutlineColor", outline)
			set(highlight, "OutlineTransparency", chamsTransparency(chams.OutlineTransparency, t.AppliedAlpha))
			set(highlight, "DepthMode", depth)
			chamsOn[#chamsOn + 1] = t
		end
		-- One Highlight per adornee: the newest wins even while disabled. A disabled
		-- Highlight that keeps its Adornee hides the game's own highlight (or another script's):
		-- release the model whenever ours is off
		set(highlight, "Adornee", if on then t.Character else nil)
		set(highlight, "Enabled", on)
	end
end

-- esp-lint: slow (runs SlowRate times a second, not every frame)
local function slowTick()
	local camPos = Camera.CFrame.Position
	-- distances from your own character (the camera sits ~10 studs behind it in third person)
	local origin = camPos
	if Settings.Distance.From == "Character" then
		local character = LocalPlayer.Character
		local localRoot = character and character:FindFirstChild("HumanoidRootPart")
		-- only while the camera follows the character: spectating, a free camera or a flung
		-- character would make every distance meaningless
		if localRoot and (localRoot.Position - camPos).Magnitude < 60 then
			origin = localRoot.Position
		end
	end
	for i = #targets, 1, -1 do -- backwards: refresh may remove a target
		refresh(targets[i], origin)
	end
	visibilityPass(camPos)
	chamsPass()
end

--------------------------------------------------------------------------------
-- The loop
--------------------------------------------------------------------------------

-- an off-screen target's tracer: from the origin to where the screen edge meets the direction of
-- the target (camera space X and Y, so it also points the right way when the target is behind)
local function edgeTracer(t, camera, viewport, origin)
	local p = camera.CFrame:PointToObjectSpace(t.Root.Position)
	local dx, dy = p.X, -p.Y
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 1e-3 then
		dx, dy, len = 0, 1, 1
	end
	dx, dy = dx / len, dy / len
	local hw, hh = viewport.X * 0.5 - 2, viewport.Y * 0.5 - 2 -- 2 px inside the edge
	local k = math_min(if dx ~= 0 then hw / math_abs(dx) else math.huge, if dy ~= 0 then hh / math_abs(dy) else math.huge)
	local tracer = t.Visuals.Tracer
	set(tracer, "From", origin)
	set(tracer, "To", Vector2_new(math_floor(viewport.X * 0.5 + dx * k + 0.5), math_floor(viewport.Y * 0.5 + dy * k + 0.5)))
	set(tracer, "Color", t.Color)
	set(tracer, "Visible", true)
	t.EdgeTracer = true
end

local slowClock = math.huge -- run the slow tick on the first frame
local function step(dt)
	local camera = Camera
	if not camera then
		return
	end

	slowClock += dt
	if slowClock >= 1 / Settings.SlowRate then
		slowClock = 0
		slowTick()
	end

	local camPos = camera.CFrame.Position
	local viewport = camera.ViewportSize
	local _, _, edge, side = strokeWidths()
	strokeEdge, strokeSide = edge, side
	local origin = Settings.Tracer.Origin
	local tracerOrigin = if origin == "Mouse"
		then UserInputService:GetMouseLocation()
		elseif origin == "Center" then Vector2_new(viewport.X * 0.5, viewport.Y * 0.5)
		else Vector2_new(viewport.X * 0.5, viewport.Y)

	local now = os_clock()
	local chams = Settings.Chams
	local animation = chams.Animation
	local wave = 1
	if chams.Enabled and animation ~= "None" then
		local s = 0.5 + 0.5 * math.sin(now * chams.AnimationSpeed * math.pi * 2)
		if animation == "Pulse" then
			s = s ^ 6 -- a short beat, long rests
		end
		wave = math_floor((1 - chams.AnimationDepth * s) * 40 + 0.5) / 40
	end
	if wave ~= chamsWave then -- one write per enabled Highlight, only when the step changes
		chamsWave = wave
		for _, t in chamsOn do
			set(t.Highlight, "FillTransparency", chamsTransparency(chams.FillTransparency, t.AppliedAlpha))
			set(t.Highlight, "OutlineTransparency", chamsTransparency(chams.OutlineTransparency, t.AppliedAlpha))
		end
	end
	local tracerEdge = Settings.Tracer.Enabled and Settings.Tracer.OffScreen
	local duration = math_max(Settings.Fade.Duration, 1e-3)
	local offScreenHooks = hookLists.OffScreen
	for i = #targets, 1, -1 do -- backwards: a finished leave fade removes its target
		local t = targets[i]
		local fadeStart = t.FadeStart
		if fadeStart then
			local alpha = 1 - (now - fadeStart) / duration
			if alpha > 0 then
				t.FadeAlpha = math_floor(alpha * 20 + 0.5) / 20
			elseif t.Leaving then
				removeTarget(t)
				continue
			else
				endFade(t)
			end
		end
		if t.Active and t.Root then
			draw(t, camPos, viewport, tracerOrigin)
		else
			t.OffScreen = false
			hide(t)
		end
		if tracerEdge and t.OffScreen and t.Active then
			edgeTracer(t, camera, viewport, tracerOrigin)
		elseif t.EdgeTracer then
			t.EdgeTracer = false
			set(t.Visuals.Tracer, "Visible", false)
		end
		if offScreenHooks then
			local on = t.Active and not t.Shown and t.OffScreen == true
			for h = 1, #offScreenHooks do
				offScreenHooks[h](t, on, Kit)
			end
		end
	end
	if hookLists.Frame then
		frame.CamPos, frame.Viewport = camPos, viewport
		runHook("Frame", Kit)
	end
end

local lastError
RunService:BindToRenderStep(RENDER_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt)
	local ok, err = pcall(step, dt)
	if not ok and err ~= lastError then
		lastError = err
		warn("[esp] " .. tostring(err))
	end
end)

local function connect(signal, callback)
	local connection = signal:Connect(callback)
	connections[#connections + 1] = connection
	return connection
end

connect(Players.PlayerAdded, addPlayer)
connect(Players.PlayerRemoving, function(player)
	local t = byKey[player]
	if t then
		leave(t)
	end
end)
connect(Workspace:GetPropertyChangedSignal("CurrentCamera"), function()
	Camera = Workspace.CurrentCamera
end)

for _, player in Players:GetPlayers() do
	addPlayer(player)
end

--------------------------------------------------------------------------------
-- Unload: everything this script made, in one place.
--------------------------------------------------------------------------------

local function use(extension)
	if type(extension) ~= "table" or table.find(extensions, extension) then
		return
	end
	local key, defaults = extension.SettingsKey, extension.Settings
	if key and type(defaults) == "table" and Settings[key] == nil then
		Settings[key] = defaults
	end
	extensions[#extensions + 1] = extension
	for name, hook in extension do
		if type(hook) == "function" then
			local list = hookLists[name]
			if not list then
				list = {}
				hookLists[name] = list
			end
			list[#list + 1] = hook
		end
	end
	for _, t in targets do
		if extension.Attach then
			extension.Attach(t, Kit)
		end
		if t.Root and extension.Bind then
			extension.Bind(t, Kit)
		end
	end
end

Kit.Settings = Settings
Kit.Targets = targets
Kit.AddModel = addModel -- (model or part, label): a target that is not a player (items.lua)
Kit.RemoveTarget = function(key)
	local t = byKey[key]
	if t then
		removeTarget(t)
	end
end
Kit.Frame = frame
Kit.Set = set
Kit.Wrap = wrap
Kit.Black = BLACK
Kit.SetLine = setLine -- (line, outline, fromX, fromY, toX, toY, color, outlined, extend): outline extend px past both ends (default 1)
Kit.StrokeWidths = strokeWidths -- inline, outline, edge, side: match the box strokes in an extension
Kit.Folder = chamsFolder -- hidden parent for instances an extension makes (adornments, highlights)
Kit.LocalPlayer = LocalPlayer
Kit.NewDrawing = function(t, class, props, zIndex, offScreen)
	local w = newDrawing(t.Visuals.All, class, props, zIndex)
	w.OffScreen = offScreen or nil
	return w
end
Kit.NewGlobalDrawing = function(list, class, props, zIndex)
	return newDrawing(list, class, props, zIndex)
end
Kit.Project = function(position)
	return WorldToViewportPoint(Camera, position)
end
Kit.Camera = function()
	return Camera
end

local function unload()
	RunService:UnbindFromRenderStep(RENDER_NAME)
	runHook("Unload", Kit)
	for _, connection in connections do
		connection:Disconnect()
	end
	table_clear(connections)
	for i = #targets, 1, -1 do
		removeTarget(targets[i])
	end
	chamsFolder:Destroy()
	if Env.ESP and Env.ESP.Unload == unload then
		Env.ESP = nil
	end
end

-- Deep-merges a partial settings table: themes, saved configs, per-game profiles.
-- Unknown keys are ignored, so an old config never breaks a newer ESP.
local function configure(patch, into)
	into = into or Settings
	for key, value in patch do
		local current = into[key]
		if type(value) == "table" and type(current) == "table" then
			configure(value, current)
		elseif current ~= nil and typeof(value) == typeof(current) then
			into[key] = value
		end
	end
end

Env.ESP = {
	Settings = Settings,
	Adapter = Adapter,
	Configure = configure,
	Use = use,
	AddModel = addModel,
	Remove = function(key)
		local t = byKey[key]
		if t then
			removeTarget(t)
		end
	end,
	-- shows one target in a color for a few seconds (box, text and chams), then back to its own
	Flash = function(key, color, seconds)
		local t = byKey[key]
		if not t then
			return false
		end
		t.FlashColor = color or Color3_fromRGB(255, 80, 80)
		t.FlashUntil = os_clock() + (seconds or 1.5)
		t.Color = t.FlashColor
		return true
	end,
	Unload = unload,
}

return Env.ESP
