--!optimize 2
--[[
	Radar extension for the reference ESP, from roblox-esp-skills.
	Square or round, rotating with the camera or fixed north, every part themable. Targets are
	colored and filtered by category (Enemy, Team, Friend, NPC: Adapter.GetCategory) or by the
	ESP's own color. Custom markers (objectives, items, zones) go on it with AddMarker.
	Everything is pooled, nothing is created after the first frame. It redraws every frame by
	default: a radar that rotates with the camera looks choppy below the frame rate.

	local Radar = loadstring(game:HttpGet(url))()
	ESP.Use(Radar)
	ESP.Configure({ Radar = { Enabled = true, Shape = "Circle" } })
	Radar.AddMarker("flag", { Target = workspace.Flag, Color = Color3.new(1, 1, 0), Label = "Flag" })
	Radar.OnMoved = function(position) end -- called once per drag, to save the new position

	Dragging: press on the radar and move (mouse or touch). Position is an offset from Anchor,
	so a radar dragged to the bottom-right stays there on another resolution.
]]

local cloneref = cloneref or function(object)
	return object
end
local UserInputService = cloneref(game:GetService("UserInputService"))
local GuiService = cloneref(game:GetService("GuiService"))

local Vector2_new = Vector2.new
local Vector3_new = Vector3.new
local CFrame_new, CFrame_lookAt = CFrame.new, CFrame.lookAt
local Color3_fromRGB = Color3.fromRGB
local math_floor, math_abs, math_sqrt, math_max, math_min = math.floor, math.abs, math.sqrt, math.max, math.min
local os_clock = os.clock
local table_sort, table_clear = table.sort, table.clear

local MAX_DOTS = 48
local MAX_MARKERS = 32
local MAX_RINGS = 4

local Radar = {
	Name = "radar",
	SettingsKey = "Radar",
	Settings = {
		Enabled = false,
		Shape = "Square", -- "Square" or "Circle"
		Anchor = "TopLeft", -- "TopLeft", "TopRight", "BottomLeft" or "BottomRight"
		Position = Vector2_new(20, 220), -- offset in pixels from the Anchor corner to the nearest radar corner
		Draggable = true, -- press and drag the radar to move it
		Locked = false, -- true: ignore drags (a UI toggle)
		Size = 170, -- side (or diameter) in pixels
		Range = 250, -- studs from the center to the edge
		Rotate = true, -- rotate with the camera, or fixed north
		Rate = 0, -- redraws per second; 0 = every frame (smooth while turning, the compare cache keeps it cheap)
		MaxDots = 24, -- nearest first

		Background = Color3_fromRGB(15, 15, 18),
		BackgroundOpacity = 0.5,
		Border = Color3_fromRGB(70, 70, 78),
		BorderOpacity = 1,
		BorderThickness = 1,

		Grid = { Cross = true, Rings = 2, Color = Color3_fromRGB(255, 255, 255), Opacity = 0.12 },
		North = { Enabled = true, Color = Color3_fromRGB(235, 90, 90), Size = 12 }, -- an "N" on the edge
		Self = { Shape = "Arrow", Color = Color3_fromRGB(255, 255, 255), Size = 5 }, -- "Arrow" or "Dot"

		Dots = {
			Shape = "Dot", -- "Dot", or "Arrow": a triangle pointing where the target faces
			Size = 3, -- radius in pixels
			Outline = true, -- black ring under each dot
			ClampToEdge = true, -- out of range: pinned to the edge, else hidden
			EdgeOpacity = 0.5, -- opacity of pinned dots
			ScaleWithDistance = false, -- nearer targets get bigger dots
		},
		Height = { Mode = "Hollow", Threshold = 10 }, -- "Hollow", "Fade" or "None": targets above or below
		Names = { Enabled = false, Size = 11, Color = Color3_fromRGB(230, 230, 230), Opacity = 0.85 },

		ColorMode = "Category", -- "Category": colors below. "Target": the ESP's own color (team, visibility)
		Categories = {
			Enemy = { Show = true, Color = Color3_fromRGB(235, 80, 80) },
			Team = { Show = true, Color = Color3_fromRGB(90, 170, 255) },
			Friend = { Show = true, Color = Color3_fromRGB(120, 230, 120) },
			NPC = { Show = true, Color = Color3_fromRGB(235, 200, 90) },
		},
		Markers = { Show = true, Size = 4, LabelSize = 11 },
	},
}

local list = {}
local made = false
local background, backgroundRound, border, borderRound, crossH, crossV, north
local selfArrow, selfDot
local rings, dots, dotOutlines, dotArrows, dotNames = {}, {}, {}, {}, {}
local markerShapes, markerLabels = {}, {}
local markers, markerOrder = {}, {}
local candidates = {}
local lastUpdate = 0
local yawCF = CFrame_new()
local connections = {}
local dragging, dragInput, dragFrom, dragOrigin = false, nil, nil, nil
local placedX, placedY, placedSize = 0, 0, 0 -- last drawn rect, for hit tests

local function viewportSize(kit)
	return kit.Camera().ViewportSize
end

-- Anchor + offset -> top-left pixel, clamped inside the viewport
local function topLeft(s, viewport)
	local size = s.Size
	local ox, oy = s.Position.X, s.Position.Y
	local right = s.Anchor == "TopRight" or s.Anchor == "BottomRight"
	local bottom = s.Anchor == "BottomLeft" or s.Anchor == "BottomRight"
	local x = if right then viewport.X - size - ox else ox
	local y = if bottom then viewport.Y - size - oy else oy
	x = math_floor(math.clamp(x, 0, math_max(viewport.X - size, 0)) + 0.5)
	y = math_floor(math.clamp(y, 0, math_max(viewport.Y - size, 0)) + 0.5)
	return x, y
end

-- top-left pixel -> offset from the Anchor corner (the inverse of topLeft)
local function toOffset(s, viewport, x, y)
	local size = s.Size
	local right = s.Anchor == "TopRight" or s.Anchor == "BottomRight"
	local bottom = s.Anchor == "BottomLeft" or s.Anchor == "BottomRight"
	return Vector2_new(
		if right then viewport.X - size - x else x,
		if bottom then viewport.Y - size - y else y
	)
end

-- InputObject.Position leaves out the top bar inset; Drawing and GetMouseLocation include it
local function pointer(input)
	local inset = GuiService:GetGuiInset()
	return Vector2_new(input.Position.X + inset.X, input.Position.Y + inset.Y)
end

local function isPress(input)
	local kind = input.UserInputType
	return kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch
end

local function connectDrag(kit)
	if #connections > 0 then
		return
	end
	connections[1] = UserInputService.InputBegan:Connect(function(input)
		local s = kit.Settings.Radar
		if dragging or not (s.Enabled and s.Draggable and not s.Locked) or not isPress(input) then
			return
		end
		local p = pointer(input)
		if p.X >= placedX and p.X <= placedX + placedSize and p.Y >= placedY and p.Y <= placedY + placedSize then
			dragging, dragInput, dragFrom = true, input, p
			dragOrigin = Vector2_new(placedX, placedY)
		end
	end)
	connections[2] = UserInputService.InputChanged:Connect(function(input)
		if not dragging then
			return
		end
		local kind = input.UserInputType
		local follows = (kind == Enum.UserInputType.MouseMovement and dragInput.UserInputType == Enum.UserInputType.MouseButton1)
			or input == dragInput -- a touch reports its moves on its own InputObject
		if follows then
			local s = kit.Settings.Radar
			local p = pointer(input)
			local x, y = dragOrigin.X + p.X - dragFrom.X, dragOrigin.Y + p.Y - dragFrom.Y
			local viewport = viewportSize(kit)
			s.Position = toOffset(s, viewport, x, y)
			lastUpdate = 0 -- redraw on the next frame, so the drag follows the pointer
		end
	end)
	connections[3] = UserInputService.InputEnded:Connect(function(input)
		if dragging and (input == dragInput or input.UserInputType == dragInput.UserInputType) then
			dragging, dragInput = false, nil
			local s = kit.Settings.Radar
			local x, y = topLeft(s, viewportSize(kit))
			s.Position = toOffset(s, viewportSize(kit), x, y) -- store the clamped spot
			if Radar.OnMoved then
				task.spawn(Radar.OnMoved, s.Position)
			end
		end
	end)
end

local function ensure(kit)
	if made then
		return
	end
	made = true
	local function new(class, props, z)
		return kit.NewGlobalDrawing(list, class, props, z)
	end
	background = new("Square", { Filled = true, Thickness = 1 }, 5)
	backgroundRound = new("Circle", { Filled = true, Thickness = 1, NumSides = 64 }, 5)
	border = new("Square", { Filled = false, Thickness = 1 }, 6)
	borderRound = new("Circle", { Filled = false, Thickness = 1, NumSides = 64 }, 6)
	crossH = new("Line", { Thickness = 1 }, 6)
	crossV = new("Line", { Thickness = 1 }, 6)
	for i = 1, MAX_RINGS do
		rings[i] = new("Circle", { Filled = false, Thickness = 1, NumSides = 48 }, 6)
	end
	north = new("Text", { Center = true, Outline = true, Font = 2, Text = "N" }, 9)
	selfArrow = new("Triangle", { Filled = true, Thickness = 1 }, 9)
	selfDot = new("Circle", { Filled = true, Thickness = 1, NumSides = 16 }, 9)
	for i = 1, MAX_DOTS do
		dotOutlines[i] = new("Circle", { Filled = true, Thickness = 1, NumSides = 16, Color = kit.Black }, 7)
		dots[i] = new("Circle", { Filled = true, Thickness = 1, NumSides = 16 }, 8)
		dotArrows[i] = new("Triangle", { Filled = true, Thickness = 1 }, 8)
		dotNames[i] = new("Text", { Center = true, Outline = true, Font = 2, Text = "" }, 9)
	end
	for i = 1, MAX_MARKERS do
		markerShapes[i] = new("Square", { Filled = true, Thickness = 1 }, 8)
		markerLabels[i] = new("Text", { Center = true, Outline = true, Font = 2, Text = "" }, 9)
	end
end

local function hideAll(kit)
	for _, w in list do
		kit.Set(w, "Visible", false)
	end
end

-- Custom markers: Target is a Vector3, a BasePart or a Model (read at Rate Hz, so it can move).
function Radar.AddMarker(key, spec)
	if markers[key] == nil then
		markerOrder[#markerOrder + 1] = key
	end
	markers[key] = {
		Target = spec.Target,
		Color = spec.Color or Color3_fromRGB(255, 255, 255),
		Label = spec.Label,
	}
end

function Radar.RemoveMarker(key)
	if markers[key] == nil then
		return
	end
	markers[key] = nil
	local index = table.find(markerOrder, key)
	if index then
		table.remove(markerOrder, index)
	end
end

function Radar.ClearMarkers()
	table_clear(markers)
	table_clear(markerOrder)
end

local function markerPosition(target)
	local kind = typeof(target)
	if kind == "Vector3" then
		return target
	elseif kind == "Instance" and target.Parent then
		if target:IsA("BasePart") then
			return target.Position
		elseif target:IsA("PVInstance") then
			return target:GetPivot().Position
		end
	end
	return nil
end

local function byDistance(a, b)
	return a.Distance < b.Distance
end

-- maps a world position into the radar: returns pixel x, y, clamped flag, or nil when hidden
local function place(s, world, cx, cy, half, scale)
	local rel = yawCF:PointToObjectSpace(world)
	local ox, oy = rel.X * scale, rel.Z * scale -- forward (-z) is up on screen
	local edge = half - 3
	local clamped = false
	if s.Shape == "Circle" then
		local length = math_sqrt(ox * ox + oy * oy)
		if length > edge then
			clamped = true
			ox, oy = ox / length * edge, oy / length * edge
		end
	else
		local m = math_max(math_abs(ox), math_abs(oy))
		if m > edge then
			clamped = true
			ox, oy = ox / m * edge, oy / m * edge
		end
	end
	if clamped and not s.Dots.ClampToEdge then
		return nil
	end
	return math_floor(cx + ox + 0.5), math_floor(cy + oy + 0.5), clamped, rel.Y
end

local function drawFrame(kit, s, cx, cy, half)
	local set = kit.Set
	local round = s.Shape == "Circle"
	local size = s.Size
	local origin, extent = Vector2_new(cx - half, cy - half), Vector2_new(size, size)
	local center = Vector2_new(cx, cy)

	set(background, "Visible", not round)
	set(backgroundRound, "Visible", round)
	set(border, "Visible", not round and s.BorderThickness > 0)
	set(borderRound, "Visible", round and s.BorderThickness > 0)
	local fill, edge = if round then backgroundRound else background, if round then borderRound else border
	set(fill, "Color", s.Background)
	set(fill, "Transparency", s.BackgroundOpacity)
	set(edge, "Color", s.Border)
	set(edge, "Transparency", s.BorderOpacity)
	set(edge, "Thickness", s.BorderThickness)
	if round then
		set(backgroundRound, "Position", center)
		set(backgroundRound, "Radius", half)
		set(borderRound, "Position", center)
		set(borderRound, "Radius", half)
	else
		set(background, "Position", origin)
		set(background, "Size", extent)
		set(border, "Position", origin)
		set(border, "Size", extent)
	end

	local grid = s.Grid
	set(crossH, "Visible", grid.Cross)
	set(crossV, "Visible", grid.Cross)
	if grid.Cross then
		set(crossH, "From", Vector2_new(cx - half + 1, cy))
		set(crossH, "To", Vector2_new(cx + half - 1, cy))
		set(crossV, "From", Vector2_new(cx, cy - half + 1))
		set(crossV, "To", Vector2_new(cx, cy + half - 1))
		set(crossH, "Color", grid.Color)
		set(crossV, "Color", grid.Color)
		set(crossH, "Transparency", grid.Opacity)
		set(crossV, "Transparency", grid.Opacity)
	end
	local ringCount = math_min(grid.Rings, MAX_RINGS)
	for i = 1, MAX_RINGS do
		local ring = rings[i]
		local on = i <= ringCount
		if on then
			set(ring, "Position", center)
			set(ring, "Radius", math_floor(half * i / (ringCount + 1) + 0.5))
			set(ring, "Color", grid.Color)
			set(ring, "Transparency", grid.Opacity)
		end
		set(ring, "Visible", on)
	end

	-- north marker: where world -Z sits on the radar's edge
	local n = s.North
	local northOn = n.Enabled
	if northOn then
		local dir = yawCF:VectorToObjectSpace(Vector3_new(0, 0, -1))
		local dx, dy = dir.X, dir.Z
		local length = math_sqrt(dx * dx + dy * dy)
		if length > 1e-3 then
			local r = half - n.Size * 0.5 - 2
			if not round then
				r = r / math_max(math_abs(dx / length), math_abs(dy / length))
			end
			set(north, "Position", Vector2_new(
				math_floor(cx + dx / length * r + 0.5),
				math_floor(cy + dy / length * r - n.Size * 0.5 + 0.5)
			))
			set(north, "Size", n.Size)
			set(north, "Color", n.Color)
		else
			northOn = false
		end
	end
	set(north, "Visible", northOn)

	-- self marker: the arrow points where the camera looks (up when rotating)
	local me = s.Self
	local arrow = me.Shape == "Arrow"
	set(selfArrow, "Visible", arrow)
	set(selfDot, "Visible", not arrow)
	if arrow then
		local dir = if s.Rotate then Vector3_new(0, 0, -1) else yawCF:VectorToObjectSpace(kit.Camera().CFrame.LookVector)
		local dx, dy = dir.X, dir.Z
		local length = math_sqrt(dx * dx + dy * dy)
		if length < 1e-3 then
			dx, dy, length = 0, -1, 1
		end
		dx, dy = dx / length, dy / length
		local k = me.Size
		set(selfArrow, "PointA", Vector2_new(math_floor(cx + dx * k * 1.2 + 0.5), math_floor(cy + dy * k * 1.2 + 0.5)))
		set(selfArrow, "PointB", Vector2_new(math_floor(cx - dx * k - dy * k * 0.8 + 0.5), math_floor(cy - dy * k + dx * k * 0.8 + 0.5)))
		set(selfArrow, "PointC", Vector2_new(math_floor(cx - dx * k + dy * k * 0.8 + 0.5), math_floor(cy - dy * k - dx * k * 0.8 + 0.5)))
		set(selfArrow, "Color", me.Color)
	else
		set(selfDot, "Position", center)
		set(selfDot, "Radius", me.Size)
		set(selfDot, "Color", me.Color)
	end
end

function Radar.Frame(kit)
	local s = kit.Settings.Radar
	if not s.Enabled then
		if made then
			hideAll(kit)
		end
		return
	end
	local now = os_clock()
	if s.Rate > 0 and now - lastUpdate < 1 / s.Rate then
		return
	end
	lastUpdate = now
	ensure(kit)
	connectDrag(kit)

	local set = kit.Set
	local camCF = kit.Camera().CFrame
	if s.Rotate then
		local look = camCF.LookVector
		if math_abs(look.X) + math_abs(look.Z) > 1e-3 then
			yawCF = CFrame_lookAt(camCF.Position, camCF.Position + Vector3_new(look.X, 0, look.Z))
		end
	else
		yawCF = CFrame_new(camCF.Position)
	end

	local half = math_floor(s.Size / 2)
	local left, top = topLeft(s, viewportSize(kit))
	placedX, placedY, placedSize = left, top, half * 2
	local cx, cy = left + half, top + half
	local scale = half / s.Range
	drawFrame(kit, s, cx, cy, half)

	-- candidates: alive, bound, category shown; nearest first when over the cap
	table_clear(candidates)
	local categories = s.Categories
	for _, t in kit.Targets do
		local category = categories[t.Category or "Enemy"]
		if t.Root and t.Alive and not t.Leaving and (t.Active or t.Category == "Team" or t.Category == "Friend")
			and category and category.Show and t.Distance <= s.Range * 4 then
			candidates[#candidates + 1] = t
		end
	end
	local limit = math_min(s.MaxDots, MAX_DOTS)
	if #candidates > limit then
		table_sort(candidates, byDistance)
	end

	local d, height, names = s.Dots, s.Height, s.Names
	local used = 0
	for _, t in candidates do
		if used >= limit then
			break
		end
		local x, y, clamped, dy = place(s, t.Root.Position, cx, cy, half, scale)
		if x then
			used += 1
			local category = categories[t.Category or "Enemy"]
			local color = if s.ColorMode == "Target" then t.Color else category.Color
			local opacity = if clamped then d.EdgeOpacity else 1
			local offLevel = height.Mode ~= "None" and math_abs(dy) > height.Threshold
			if offLevel and height.Mode == "Fade" then
				opacity *= 0.45
			end
			local radius = d.Size
			if d.ScaleWithDistance then
				radius = math_max(math_floor(d.Size * (1.6 - math_min(t.Distance / s.Range, 1)) + 0.5), 2)
			end

			local dot, outline, tri, label = dots[used], dotOutlines[used], dotArrows[used], dotNames[used]
			local position = Vector2_new(x, y)
			local asArrow = d.Shape == "Arrow"
			set(dot, "Visible", not asArrow)
			set(tri, "Visible", asArrow)
			if asArrow then
				local look = yawCF:VectorToObjectSpace(t.Root.CFrame.LookVector)
				local lx, ly = look.X, look.Z
				local length = math_sqrt(lx * lx + ly * ly)
				if length < 1e-3 then
					lx, ly, length = 0, -1, 1
				end
				lx, ly = lx / length, ly / length
				local k = radius + 1
				set(tri, "PointA", Vector2_new(math_floor(x + lx * k * 1.4 + 0.5), math_floor(y + ly * k * 1.4 + 0.5)))
				set(tri, "PointB", Vector2_new(math_floor(x - lx * k - ly * k + 0.5), math_floor(y - ly * k + lx * k + 0.5)))
				set(tri, "PointC", Vector2_new(math_floor(x - lx * k + ly * k + 0.5), math_floor(y - ly * k - lx * k + 0.5)))
				set(tri, "Color", color)
				set(tri, "Filled", not (offLevel and height.Mode == "Hollow"))
				set(tri, "Transparency", opacity)
			else
				set(dot, "Position", position)
				set(dot, "Radius", radius)
				set(dot, "Color", color)
				set(dot, "Filled", not (offLevel and height.Mode == "Hollow"))
				set(dot, "Transparency", opacity)
			end
			local ring = d.Outline and not asArrow
			if ring then
				set(outline, "Position", position)
				set(outline, "Radius", radius + 1)
				set(outline, "Transparency", opacity)
			end
			set(outline, "Visible", ring)

			local nameOn = names.Enabled
			if nameOn then
				local player = t.Player
				set(label, "Text", t.Label or (player and player.DisplayName) or (t.Model and t.Model.Name) or "")
				set(label, "Position", Vector2_new(x, y + radius + 2))
				set(label, "Size", names.Size)
				set(label, "Color", names.Color)
				set(label, "Transparency", names.Opacity * opacity)
			end
			set(label, "Visible", nameOn)
		end
	end
	for i = used + 1, MAX_DOTS do
		set(dots[i], "Visible", false)
		set(dotOutlines[i], "Visible", false)
		set(dotArrows[i], "Visible", false)
		set(dotNames[i], "Visible", false)
	end

	-- custom markers
	local m = s.Markers
	local shown = 0
	if m.Show then
		for _, key in markerOrder do
			if shown >= MAX_MARKERS then
				break
			end
			local marker = markers[key]
			local world = markerPosition(marker.Target)
			local x, y = nil, nil
			if world then
				x, y = place(s, world, cx, cy, half, scale)
			end
			if x then
				shown += 1
				local shape, label = markerShapes[shown], markerLabels[shown]
				local k = m.Size
				set(shape, "Position", Vector2_new(x - k, y - k))
				set(shape, "Size", Vector2_new(k * 2, k * 2))
				set(shape, "Color", marker.Color)
				set(shape, "Visible", true)
				local text = marker.Label
				if text then
					set(label, "Text", text)
					set(label, "Position", Vector2_new(x, y + k + 2))
					set(label, "Size", m.LabelSize)
					set(label, "Color", marker.Color)
				end
				set(label, "Visible", text ~= nil)
			end
		end
	end
	for i = shown + 1, MAX_MARKERS do
		set(markerShapes[i], "Visible", false)
		set(markerLabels[i], "Visible", false)
	end
end

function Radar.Unload()
	for _, connection in connections do
		connection:Disconnect()
	end
	table_clear(connections)
	dragging, dragInput = false, nil
	for _, w in list do
		local object = w.Object
		pcall(function()
			object:Remove()
		end)
	end
	table_clear(list)
	made = false
end

return Radar
