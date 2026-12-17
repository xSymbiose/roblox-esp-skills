--!optimize 2
--[[
	3D box extension for the reference ESP, from roblox-esp-skills.
	12 edges over the body extents the core caches on bind (t.ExtCorners, in the root's space),
	so the box turns with the body. Per frame: 8 corner depths, at most 8 projections, plus one
	per edge that crosses the camera's near plane. A crossing edge is clipped in world space at
	the near plane instead of hidden or mirrored, so the box stays whole when the camera is close.

	ESP.Use(loadstring(game:HttpGet(url))())
]]

local math_floor = math.floor

local NEAR = 0.1 -- studs in front of the camera
-- corner order (core): (-,-,-) (+,-,-) (-,+,-) (+,+,-) (-,-,+) (+,-,+) (-,+,+) (+,+,+)
local EDGES = {
	{ 1, 2 }, { 2, 4 }, { 4, 3 }, { 3, 1 }, -- back face
	{ 5, 6 }, { 6, 8 }, { 8, 7 }, { 7, 5 }, -- front face
	{ 1, 5 }, { 2, 6 }, { 3, 7 }, { 4, 8 }, -- sides
}

local Box3D = {
	Name = "box3d",
	SettingsKey = "Box3D",
	Settings = {
		Enabled = false,
		MaxDistance = 500, -- studs
		Thickness = 1,
		Outline = true, -- black outline under every edge
		UseTargetColor = true,
		Color = Color3.fromRGB(235, 235, 235),
		HideFlatBox = true, -- hide the core's 2D box while the 3D box shows
	},
}

function Box3D.Attach(t, kit)
	local lines, outlines = {}, {}
	for i = 1, 12 do
		outlines[i] = kit.NewDrawing(t, "Line", { Thickness = 3, Color = kit.Black }, 1)
		lines[i] = kit.NewDrawing(t, "Line", { Thickness = 1 }, 2)
	end
	t.Box3DLines, t.Box3DOutlines = lines, outlines
	t.Box3DWorld, t.Box3DDepth, t.Box3DScreen = {}, {}, {}
end

function Box3D.Refresh(t, kit)
	local s = kit.Settings.Box3D
	t.FlatBoxHidden = s.Enabled and s.HideFlatBox and t.ExtCorners ~= nil and t.Distance <= s.MaxDistance
	for i = 1, 12 do
		kit.Set(t.Box3DLines[i], "Thickness", s.Thickness)
		kit.Set(t.Box3DOutlines[i], "Thickness", s.Thickness + 2)
	end
end

local function hideAll(t, kit)
	for i = 1, 12 do
		kit.Set(t.Box3DLines[i], "Visible", false)
		kit.Set(t.Box3DOutlines[i], "Visible", false)
	end
end

function Box3D.Draw(t, frame, kit)
	local s = kit.Settings.Box3D
	local corners = t.ExtCorners
	if not (s.Enabled and corners and t.Distance <= s.MaxDistance) then
		if t.Box3DOff then
			return -- already hidden: a disabled 3D box costs nothing per frame
		end
		t.Box3DOff = true
		return hideAll(t, kit)
	end
	t.Box3DOff = false
	local set = kit.Set

	local camCF = kit.Camera().CFrame
	local camPos, look = camCF.Position, camCF.LookVector
	local rootCF = t.Root.CFrame
	local world, depth, screen = t.Box3DWorld, t.Box3DDepth, t.Box3DScreen
	for i = 1, 8 do
		local p = rootCF * corners[i]
		world[i] = p
		local d = (p - camPos):Dot(look)
		depth[i] = d
		screen[i] = if d > NEAR then kit.Project(p) else false
	end

	local color = if s.UseTargetColor then frame.Color else s.Color
	local lines, outlines = t.Box3DLines, t.Box3DOutlines
	for i = 1, 12 do
		local a, b = EDGES[i][1], EDGES[i][2]
		local da, db = depth[a], depth[b]
		if da <= NEAR and db <= NEAR then
			set(lines[i], "Visible", false)
			set(outlines[i], "Visible", false)
		else
			local sa, sb = screen[a], screen[b]
			if not sa then -- a is behind the near plane: move it along the edge onto the plane
				sa = kit.Project(world[a]:Lerp(world[b], (NEAR - da) / (db - da)))
			elseif not sb then
				sb = kit.Project(world[b]:Lerp(world[a], (NEAR - db) / (da - db)))
			end
			kit.SetLine(
				lines[i], outlines[i],
				math_floor(sa.X + 0.5), math_floor(sa.Y + 0.5),
				math_floor(sb.X + 0.5), math_floor(sb.Y + 0.5),
				color, s.Outline
			)
		end
	end
end

return Box3D
