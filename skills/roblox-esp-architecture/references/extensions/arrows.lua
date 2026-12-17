--!optimize 2
--[[
	Off-screen arrows (OOF arrows) extension for the reference ESP, from roblox-esp-skills.
	For active targets in range that are behind the camera or past a screen edge, an arrow
	points toward them, on a ring around the screen center or pinned to the screen edge.
	Nearest MaxCount only; size, opacity and pulse can follow distance; colors by category
	(Enemy, Team, Friend, NPC: Adapter.GetCategory) or the ESP's own color.
	Camera-space math, no projection. Pooled per target, nothing created per frame.

	ESP.Use(loadstring(game:HttpGet(url))())
	ESP.Configure({ Arrows = { Enabled = true, Mode = "Edge", Shape = "Chevron" } })
]]

local Vector2_new = Vector2.new
local Color3_fromRGB = Color3.fromRGB
local math_floor, math_min, math_max, math_abs, math_sqrt, math_sin = math.floor, math.min, math.max, math.abs, math.sqrt, math.sin
local math_clamp = math.clamp
local string_format = string.format
local os_clock = os.clock
local table_sort, table_clear = table.sort, table.clear

local STUD_TO_METER = 0.28

local Arrows = {
	Name = "arrows",
	SettingsKey = "Arrows",
	Settings = {
		Enabled = false,
		MaxDistance = 400, -- studs: only nearby threats get an arrow
		MaxCount = 10, -- nearest first

		Mode = "Ring", -- "Ring": on a circle around the center. "Edge": pinned to the screen edge
		Ring = 0.35, -- ring radius, fraction of the smaller viewport side
		EdgeMargin = 36, -- pixels from the screen edge in Edge mode

		Shape = "Triangle", -- "Triangle" (filled or not) or "Chevron" (two strokes)
		Size = 14, -- length in pixels
		Width = 0.6, -- half width / length
		Filled = true,
		Outline = true, -- black outline under the arrow
		Thickness = 1, -- stroke width for Chevron and unfilled Triangle

		ScaleWithDistance = { Enabled = true, Near = 25, Far = 400, MinScale = 0.65 }, -- nearer: bigger
		OpacityWithDistance = { Enabled = true, Near = 25, Far = 400, MinOpacity = 0.35 }, -- nearer: more opaque
		Pulse = { Enabled = false, Under = 40, Speed = 6, Depth = 0.4 }, -- breathe when closer than Under studs

		Label = {
			Distance = true,
			Name = false,
			Unit = "studs", -- "studs" or "m"
			Size = 12,
			Color = Color3_fromRGB(235, 235, 235), -- light text, black outline: readable on any map
			Gap = 6, -- pixels between the arrow base and the label
		},

		ColorMode = "Category", -- "Category": colors below. "Target": the ESP's own color (team, visibility)
		Categories = {
			Enemy = { Show = true, Color = Color3_fromRGB(235, 80, 80) },
			Team = { Show = false, Color = Color3_fromRGB(90, 170, 255) },
			Friend = { Show = false, Color = Color3_fromRGB(120, 230, 120) },
			NPC = { Show = true, Color = Color3_fromRGB(235, 200, 90) },
		},
	},
}

local candidates = {}

local function hideArrow(t, set)
	set(t.Arrow, "Visible", false)
	set(t.ArrowOutline, "Visible", false)
	set(t.ArrowLeft, "Visible", false)
	set(t.ArrowRight, "Visible", false)
	set(t.ArrowLeftOutline, "Visible", false)
	set(t.ArrowRightOutline, "Visible", false)
	set(t.ArrowLabel, "Visible", false)
end

function Arrows.Attach(t, kit)
	local black = kit.Black
	-- created with offScreen = true: the core's hide() leaves them to this extension
	t.ArrowOutline = kit.NewDrawing(t, "Triangle", { Filled = true, Thickness = 3, Color = black }, 4, true)
	t.Arrow = kit.NewDrawing(t, "Triangle", { Filled = true, Thickness = 1 }, 5, true)
	t.ArrowLeftOutline = kit.NewDrawing(t, "Line", { Thickness = 3, Color = black }, 4, true)
	t.ArrowRightOutline = kit.NewDrawing(t, "Line", { Thickness = 3, Color = black }, 4, true)
	t.ArrowLeft = kit.NewDrawing(t, "Line", { Thickness = 1 }, 5, true)
	t.ArrowRight = kit.NewDrawing(t, "Line", { Thickness = 1 }, 5, true)
	t.ArrowLabel = kit.NewDrawing(t, "Text", { Center = true, Outline = true, Size = 12, Font = 2, Text = "" }, 5, true)
end

function Arrows.Refresh(t, kit)
	local s = kit.Settings.Arrows
	local label = s.Label
	local text = ""
	if label.Name then
		local player = t.Player
		text = t.Label or (player and player.DisplayName) or (t.Model and t.Model.Name) or ""
	end
	if label.Distance then
		local distance = if label.Unit == "m"
			then string_format("%dm", math_floor(t.Distance * STUD_TO_METER))
			else string_format("%d", math_floor(t.Distance))
		text = if text == "" then distance else text .. " " .. distance
	end
	local set = kit.Set
	set(t.ArrowLabel, "Text", text)
	set(t.ArrowLabel, "Size", label.Size)
	set(t.ArrowLabel, "Color", label.Color)
end

-- per frame, per target: collect the ones that want an arrow, draw them in Frame
function Arrows.OffScreen(t, on, kit)
	local s = kit.Settings.Arrows
	local category = on and s.Enabled and t.Distance <= s.MaxDistance and s.Categories[t.Category or "Enemy"]
	if category and category.Show then -- the category lookup only for a target that wants an arrow
		candidates[#candidates + 1] = t
	elseif t.ArrowShown then
		t.ArrowShown = false
		hideArrow(t, kit.Set)
	end
end

local function byDistance(a, b)
	return a.Distance < b.Distance
end

local function ramp(settings, distance)
	return math_clamp((distance - settings.Near) / math_max(settings.Far - settings.Near, 1), 0, 1)
end

local function v2(x, y)
	return Vector2_new(math_floor(x + 0.5), math_floor(y + 0.5))
end

local function drawArrow(t, s, kit, cx, cy, halfW, halfH, now)
	local set = kit.Set
	local camera = kit.Camera()
	local rel = camera.CFrame:PointToObjectSpace(t.Root.Position) -- x right, -z forward
	local dx, dy = rel.X, rel.Z -- top-down: forward maps to screen up, behind to screen down
	local length = math_sqrt(dx * dx + dy * dy)
	if length < 1e-3 then
		return false
	end
	dx, dy = dx / length, dy / length

	local tipX, tipY
	if s.Mode == "Edge" then
		local reachX = if math_abs(dx) > 1e-6 then (halfW - s.EdgeMargin) / math_abs(dx) else math.huge
		local reachY = if math_abs(dy) > 1e-6 then (halfH - s.EdgeMargin) / math_abs(dy) else math.huge
		local reach = math_min(reachX, reachY)
		tipX, tipY = cx + dx * reach, cy + dy * reach
	else
		local ring = math_min(halfW, halfH) * 2 * s.Ring
		tipX, tipY = cx + dx * ring, cy + dy * ring
	end

	local size = s.Size
	local scale = s.ScaleWithDistance
	if scale.Enabled then
		size *= 1 - (1 - scale.MinScale) * ramp(scale, t.Distance)
	end
	local opacity = t.DistanceAlpha * t.FadeAlpha
	local fade = s.OpacityWithDistance
	if fade.Enabled then
		opacity *= 1 - (1 - fade.MinOpacity) * ramp(fade, t.Distance)
	end
	local pulse = s.Pulse
	if pulse.Enabled and t.Distance < pulse.Under then
		opacity *= 1 - pulse.Depth * (0.5 + 0.5 * math_sin(now * pulse.Speed))
	end

	local color = if s.ColorMode == "Target" then t.Color else s.Categories[t.Category or "Enemy"].Color
	local sx, sy = -dy * size * s.Width, dx * size * s.Width
	local baseX, baseY = tipX - dx * size, tipY - dy * size
	local a, b, c = v2(tipX, tipY), v2(baseX + sx, baseY + sy), v2(baseX - sx, baseY - sy)

	local chevron = s.Shape == "Chevron"
	local triangle = not chevron
	set(t.Arrow, "Visible", triangle)
	set(t.ArrowOutline, "Visible", triangle and s.Outline)
	if triangle then
		set(t.Arrow, "PointA", a)
		set(t.Arrow, "PointB", b)
		set(t.Arrow, "PointC", c)
		set(t.Arrow, "Color", color)
		set(t.Arrow, "Filled", s.Filled)
		set(t.Arrow, "Thickness", s.Thickness)
		set(t.Arrow, "Transparency", opacity)
		if s.Outline then
			-- the same triangle grown around its centroid, about 1.5 px past every edge
			local gx, gy = (tipX + baseX * 2) / 3, (tipY + baseY * 2) / 3
			local k = (size + 4) / size
			set(t.ArrowOutline, "PointA", v2(gx + (tipX - gx) * k, gy + (tipY - gy) * k))
			set(t.ArrowOutline, "PointB", v2(gx + (baseX + sx - gx) * k, gy + (baseY + sy - gy) * k))
			set(t.ArrowOutline, "PointC", v2(gx + (baseX - sx - gx) * k, gy + (baseY - sy - gy) * k))
			set(t.ArrowOutline, "Filled", s.Filled)
			set(t.ArrowOutline, "Thickness", s.Thickness + 2)
			set(t.ArrowOutline, "Transparency", opacity)
		end
	end

	set(t.ArrowLeft, "Visible", chevron)
	set(t.ArrowRight, "Visible", chevron)
	if chevron then
		kit.SetLine(t.ArrowLeft, t.ArrowLeftOutline, b.X, b.Y, a.X, a.Y, color, s.Outline)
		kit.SetLine(t.ArrowRight, t.ArrowRightOutline, c.X, c.Y, a.X, a.Y, color, s.Outline)
		set(t.ArrowLeft, "Thickness", s.Thickness)
		set(t.ArrowRight, "Thickness", s.Thickness)
		set(t.ArrowLeft, "Transparency", opacity)
		set(t.ArrowRight, "Transparency", opacity)
		set(t.ArrowLeftOutline, "Transparency", opacity)
		set(t.ArrowRightOutline, "Transparency", opacity)
		set(t.ArrowLeftOutline, "Thickness", s.Thickness + 2)
		set(t.ArrowRightOutline, "Thickness", s.Thickness + 2)
	else
		set(t.ArrowLeftOutline, "Visible", false)
		set(t.ArrowRightOutline, "Visible", false)
	end

	local label = s.Label
	local labelOn = (label.Distance or label.Name) and t.ArrowLabel.Shadow.Text ~= ""
	if labelOn then
		local gap = label.Gap + label.Size * 0.5
		set(t.ArrowLabel, "Position", v2(baseX - dx * gap, baseY - dy * gap - label.Size * 0.5))
		set(t.ArrowLabel, "Transparency", opacity)
	end
	set(t.ArrowLabel, "Visible", labelOn)
	return true
end

function Arrows.Frame(kit)
	local s = kit.Settings.Arrows
	if #candidates == 0 then
		return
	end
	if #candidates > s.MaxCount then
		table_sort(candidates, byDistance)
	end
	local viewport = kit.Camera().ViewportSize
	local halfW, halfH = viewport.X * 0.5, viewport.Y * 0.5
	local now = os_clock()
	for i, t in candidates do
		local shown = i <= s.MaxCount and drawArrow(t, s, kit, halfW, halfH, halfW, halfH, now)
		if shown then
			t.ArrowShown = true
		elseif t.ArrowShown then
			t.ArrowShown = false
			hideArrow(t, kit.Set)
		end
	end
	table_clear(candidates)
end

function Arrows.Unload()
	table_clear(candidates)

end

return Arrows
