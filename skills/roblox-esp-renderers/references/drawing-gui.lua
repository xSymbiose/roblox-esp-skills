--!optimize 2
--[[
	Drawing on GUI: a fallback Drawing API built on ScreenGui frames, from roblox-esp-skills.
	Run it before an ESP written for Drawing, on executors that have no Drawing (or a slow one).
	It installs itself only when Drawing is missing, unless getgenv().ESP_FORCE_GUI_DRAWING = true.

	Supported: Square, Line, Text, Circle, Triangle (outline only), with Visible, Color,
	Transparency (opacity, like Drawing), ZIndex, Thickness, Filled and each class's geometry.
	Remove() destroys the frames. getgenv().DrawingGuiUnload() removes everything it made.
]]

local Env = (getgenv and getgenv()) or _G
if Drawing and Drawing.new and not Env.ESP_FORCE_GUI_DRAWING then
	return Drawing
end
if type(Env.DrawingGuiUnload) == "function" then
	pcall(Env.DrawingGuiUnload)
end

local cloneref = cloneref or function(object)
	return object
end
local CoreGui = cloneref(game:GetService("CoreGui"))
local RunService = cloneref(game:GetService("RunService"))

local Instance_new = Instance.new
local UDim2_fromOffset = UDim2.fromOffset
local Vector2_new = Vector2.new
local math_atan2, math_deg, math_sqrt = math.atan2, math.deg, math.sqrt

local FONTS = {
	[0] = Enum.Font.SourceSans,
	[1] = Enum.Font.Arial,
	[2] = Enum.Font.GothamMedium,
	[3] = Enum.Font.Code,
}

local holder = Instance_new("ScreenGui")
holder.Name = "drawing"
holder.IgnoreGuiInset = true -- viewport space, like Drawing
holder.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
holder.ResetOnSpawn = false
holder.ZIndexBehavior = Enum.ZIndexBehavior.Global
holder.DisplayOrder = 10000
holder.Parent = (gethui and gethui()) or CoreGui

local function frame(z)
	local f = Instance_new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = Color3.new(1, 1, 1)
	f.Visible = false
	f.ZIndex = z
	f.Parent = holder
	return f
end

local function placeLine(f, from, to, thickness)
	local dx, dy = to.X - from.X, to.Y - from.Y
	local length = math_sqrt(dx * dx + dy * dy)
	f.AnchorPoint = Vector2_new(0.5, 0.5)
	f.Position = UDim2_fromOffset((from.X + to.X) * 0.5, (from.Y + to.Y) * 0.5)
	f.Size = UDim2_fromOffset(length, thickness)
	f.Rotation = math_deg(math_atan2(dy, dx))
end

local Classes = {}

Classes.Square = {
	defaults = { Position = Vector2_new(), Size = Vector2_new(), Filled = false },
	build = function(o)
		local f = frame(o.ZIndex + 1)
		local stroke = Instance_new("UIStroke")
		stroke.LineJoinMode = Enum.LineJoinMode.Miter
		stroke.Parent = f
		o.f, o.stroke = f, stroke
	end,
	apply = function(o)
		local f, stroke = o.f, o.stroke
		f.Position = UDim2_fromOffset(o.Position.X, o.Position.Y)
		f.Size = UDim2_fromOffset(o.Size.X, o.Size.Y)
		f.BackgroundColor3 = o.Color
		f.BackgroundTransparency = if o.Filled then 1 - o.Transparency else 1
		stroke.Enabled = not o.Filled
		stroke.Color = o.Color
		stroke.Thickness = o.Thickness
		stroke.Transparency = 1 - o.Transparency
		f.ZIndex = o.ZIndex + 1
		f.Visible = o.Visible
	end,
	remove = function(o)
		o.f:Destroy()
	end,
}

Classes.Line = {
	defaults = { From = Vector2_new(), To = Vector2_new() },
	build = function(o)
		o.f = frame(o.ZIndex + 1)
	end,
	apply = function(o)
		local f = o.f
		placeLine(f, o.From, o.To, o.Thickness)
		f.BackgroundColor3 = o.Color
		f.BackgroundTransparency = 1 - o.Transparency
		f.ZIndex = o.ZIndex + 1
		f.Visible = o.Visible
	end,
	remove = function(o)
		o.f:Destroy()
	end,
}

Classes.Text = {
	defaults = { Text = "", Position = Vector2_new(), Size = 13, Center = false, Outline = false, OutlineColor = Color3.new(0, 0, 0), Font = 2 },
	build = function(o)
		local label = Instance_new("TextLabel")
		label.BackgroundTransparency = 1
		label.TextYAlignment = Enum.TextYAlignment.Top
		label.Visible = false
		label.Parent = holder
		o.f = label
	end,
	apply = function(o)
		local label = o.f
		label.AnchorPoint = Vector2_new(if o.Center then 0.5 else 0, 0)
		label.TextXAlignment = if o.Center then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left
		label.Position = UDim2_fromOffset(o.Position.X, o.Position.Y)
		label.Size = UDim2_fromOffset(400, o.Size * 8)
		if label.Text ~= o.Text then -- esp-lint-ignore ESP-HOT-10 written only when the text changed
			label.Text = o.Text -- esp-lint-ignore ESP-HOT-10 written only when the text changed
		end
		label.TextSize = o.Size
		label.Font = FONTS[o.Font] or FONTS[2]
		label.TextColor3 = o.Color
		label.TextTransparency = 1 - o.Transparency
		label.TextStrokeColor3 = o.OutlineColor
		label.TextStrokeTransparency = if o.Outline then 1 - o.Transparency else 1
		label.ZIndex = o.ZIndex + 1
		label.Visible = o.Visible
	end,
	remove = function(o)
		o.f:Destroy()
	end,
}

Classes.Circle = {
	defaults = { Position = Vector2_new(), Radius = 4, Filled = false, NumSides = 12 },
	build = function(o)
		local f = frame(o.ZIndex + 1)
		local corner = Instance_new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = f
		local stroke = Instance_new("UIStroke")
		stroke.Parent = f
		f.AnchorPoint = Vector2_new(0.5, 0.5)
		o.f, o.stroke = f, stroke
	end,
	apply = function(o)
		local f, stroke = o.f, o.stroke
		local d = o.Radius * 2
		f.Position = UDim2_fromOffset(o.Position.X, o.Position.Y)
		f.Size = UDim2_fromOffset(d, d)
		f.BackgroundColor3 = o.Color
		f.BackgroundTransparency = if o.Filled then 1 - o.Transparency else 1
		stroke.Enabled = not o.Filled
		stroke.Color = o.Color
		stroke.Thickness = o.Thickness
		stroke.Transparency = 1 - o.Transparency
		f.ZIndex = o.ZIndex + 1
		f.Visible = o.Visible
	end,
	remove = function(o)
		o.f:Destroy()
	end,
}

Classes.Triangle = { -- drawn as its three edges: GUI has no filled triangles
	defaults = { PointA = Vector2_new(), PointB = Vector2_new(), PointC = Vector2_new(), Filled = false },
	build = function(o)
		o.edges = { frame(o.ZIndex + 1), frame(o.ZIndex + 1), frame(o.ZIndex + 1) }
	end,
	apply = function(o)
		local points = { o.PointA, o.PointB, o.PointC }
		for i, f in o.edges do
			placeLine(f, points[i], points[i % 3 + 1], math.max(o.Thickness, if o.Filled then 2 else 1))
			f.BackgroundColor3 = o.Color
			f.BackgroundTransparency = 1 - o.Transparency
			f.ZIndex = o.ZIndex + 1
			f.Visible = o.Visible
		end
	end,
	remove = function(o)
		for _, f in o.edges do
			f:Destroy()
		end
	end,
}

local live = {}
local dirtyList = {}

-- One flush per frame, right after an ESP bound at Camera + 1: every changed object is applied
-- once, however many of its keys changed. No thread per object.
local FLUSH_NAME = "drawing_gui_flush_" .. tostring(math.random(1e6, 9e6))
RunService:BindToRenderStep(FLUSH_NAME, Enum.RenderPriority.Camera.Value + 2, function()
	for i = 1, #dirtyList do
		local entry = dirtyList[i]
		dirtyList[i] = nil
		entry.dirty = false
		if not entry.removed then
			entry.class.apply(entry.o)
		end
	end
end)

local function new(className)
	local class = Classes[className]
	if not class then
		error("Drawing class not supported on GUI: " .. tostring(className), 2)
	end
	local o = { Visible = false, Color = Color3.new(1, 1, 1), Transparency = 1, ZIndex = 0, Thickness = 1 }
	for key, value in class.defaults do
		o[key] = value
	end
	class.build(o)
	local entry = { o = o, class = class, dirty = false, removed = false }
	local proxy = {}
	local function remove()
		if entry.removed then
			return
		end
		entry.removed = true
		live[proxy] = nil
		class.remove(o)
	end
	setmetatable(proxy, {
		__index = function(_, key)
			if key == "Remove" or key == "Destroy" then
				return remove
			end
			return o[key]
		end,
		__newindex = function(_, key, value)
			if entry.removed or o[key] == value then
				return
			end
			o[key] = value
			if not entry.dirty then
				entry.dirty = true
				dirtyList[#dirtyList + 1] = entry
			end
		end,
	})
	live[proxy] = true
	class.apply(o)
	return proxy
end

Env.DrawingGuiUnload = function()
	RunService:UnbindFromRenderStep(FLUSH_NAME)
	for proxy in live do
		proxy:Remove()
	end
	holder:Destroy()
	Env.DrawingGuiUnload = nil
end

local Shim = { new = new, Fonts = { UI = 0, System = 1, Plex = 2, Monospace = 3 } }
Env.Drawing = Shim
return Shim
