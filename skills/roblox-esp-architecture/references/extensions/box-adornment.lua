--!optimize 2
--[[
	Engine 3D box extension for the reference ESP, from roblox-esp-skills.
	A BoxHandleAdornment (filled) and a SelectionBox (edges) per target, drawn by the engine:
	no projection and no per-frame geometry, the box follows the root on its own. Sized from the
	body extents the core caches (t.ExtCorners); written only when they change.
	Opacity follows the core's fades through the compare cache, one table lookup per target per frame.

	Trade-offs (roblox-esp-boxes): engine lines are 3D, so their thickness shrinks with distance
	(SelectionBox.LineThickness is in studs), there is no black outline, and no pixel snapping.
	Tested in game: the fill matches the body extents exactly; the SelectionBox frames the model's
	own bounds (hats and tools included) and is hidden behind walls, so it is off by default.

	ESP.Use(loadstring(game:HttpGet(url))())
]]

local CFrame_new = CFrame.new

local BoxAdornment = {
	Name = "box-adornment",
	SettingsKey = "BoxAdornment",
	Settings = {
		Enabled = false,
		MaxDistance = 500, -- studs
		Fill = true, -- BoxHandleAdornment
		FillTransparency = 0.8,
		Edges = false, -- SelectionBox: frames the whole model (accessories and tools too) and has no AlwaysOnTop
		EdgeThickness = 0.04, -- studs, not pixels
		EdgeTransparency = 0,
		AlwaysOnTop = true,
		UseTargetColor = true,
		Color = Color3.fromRGB(235, 235, 235),
	},
}

function BoxAdornment.Attach(t, kit)
	local fill = Instance.new("BoxHandleAdornment")
	fill.ZIndex = 0
	fill.Visible = false
	pcall(function()
		fill.AdornCullingMode = Enum.AdornCullingMode.Never -- docs: Automatic culls by camera distance
	end)
	fill.Parent = kit.Folder
	local edges = Instance.new("SelectionBox")
	edges.Visible = false
	edges.Parent = kit.Folder
	t.AdornFill = kit.Wrap(fill, { Visible = false })
	t.AdornEdges = kit.Wrap(edges, { Visible = false })
	t.AdornSize = nil
end

-- the adornments are placed on the root, so their size and offset come from the cached extents
function BoxAdornment.Refresh(t, kit)
	local s = kit.Settings.BoxAdornment
	local corners = t.ExtCorners
	local set = kit.Set
	if not corners then
		return
	end
	local low, high = corners[1], corners[8]
	local size = high - low
	local center = (high + low) * 0.5
	set(t.AdornFill, "Adornee", t.Root)
	set(t.AdornFill, "Size", size)
	set(t.AdornFill, "CFrame", CFrame_new(center))
	set(t.AdornFill, "AlwaysOnTop", s.AlwaysOnTop)
	set(t.AdornEdges, "LineThickness", s.EdgeThickness)
	set(t.AdornEdges, "SurfaceTransparency", 1)
	-- a SelectionBox frames its adornee's own bounds: on the character model, the engine keeps
	-- them current (accessories included) with no work here
	set(t.AdornEdges, "Adornee", t.Character)
	t.AdornSize = size
end

local frameOff = false
function BoxAdornment.Frame(kit)
	local s = kit.Settings.BoxAdornment
	if not s.Enabled and frameOff then
		return -- everything already hidden: no loop over the targets
	end
	frameOff = not s.Enabled
	local set = kit.Set
	for _, t in kit.Targets do
		local on = s.Enabled and t.Active and t.Root ~= nil and t.AdornSize ~= nil and t.Distance <= s.MaxDistance
		local alpha = t.AppliedAlpha or 1
		local color = if s.UseTargetColor then t.Color else s.Color
		local fillOn, edgesOn = on and s.Fill, on and s.Edges
		if fillOn then
			set(t.AdornFill, "Color3", color)
			set(t.AdornFill, "Transparency", 1 - (1 - s.FillTransparency) * alpha)
		end
		if edgesOn then
			set(t.AdornEdges, "Color3", color)
			set(t.AdornEdges, "Transparency", 1 - (1 - s.EdgeTransparency) * alpha)
		end
		set(t.AdornFill, "Visible", fillOn)
		set(t.AdornEdges, "Visible", edgesOn)
	end
end

function BoxAdornment.Remove(t)
	t.AdornFill.Object:Destroy()
	t.AdornEdges.Object:Destroy()
end

return BoxAdornment
