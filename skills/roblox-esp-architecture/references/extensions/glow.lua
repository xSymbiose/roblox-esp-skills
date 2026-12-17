--!optimize 2
--[[
	Box glow extension for the reference ESP, from roblox-esp-skills.
	A soft halo around the 2D box, two ways:

	"Layers": Drawing only. Rings of 1 px strokes outside the box outline, opacity falling off
	          with each ring. Every ring on whole pixels, so the halo is exact and symmetric.
	          Works on any executor with Drawing; costs Layers squares per target.
	"Image":  GUI. One 9-slice ImageLabel of a blurred frame behind the box (the technique of
	          GUI ESPs), with an optional two-color UIGradient. The softest look; one ImageLabel
	          per target. The holder is a ScreenGui with IgnoreGuiInset = true, which lines up with
	          Drawing to the pixel (measured in game).

	ESP.Use(loadstring(game:HttpGet(url))())
	ESP.Configure({ Glow = { Enabled = true, Method = "Image" } })
]]

local cloneref = cloneref or function(object)
	return object
end

local Vector2_new = Vector2.new
local UDim2_fromOffset = UDim2.fromOffset
local Color3_fromRGB = Color3.fromRGB
local ColorSequence_new = ColorSequence.new
local math_floor, math_min, math_max = math.floor, math.min, math.max

local MAX_LAYERS = 6

local Glow = {
	Name = "glow",
	SettingsKey = "Glow",
	Settings = {
		Enabled = false,
		Method = "Layers", -- "Layers" (Drawing rings) or "Image" (GUI 9-slice)
		UseTargetColor = true,
		Color = Color3_fromRGB(235, 90, 120),
		Strength = 0.45, -- opacity of the innermost ring or of the image
		Layers = 4, -- rings for "Layers", 1 to 6
		Falloff = 2, -- ring opacity = Strength * (1 - i / (Layers + 1)) ^ Falloff
		Image = "rbxassetid://110204605000367", -- a 100 x 100 blurred frame
		SliceCenter = Rect.new(21, 21, 79, 79), -- the crisp center of that image
		Pad = 21, -- px of blur outside the box: the image's slice margin
		Gradient = { Enabled = false, Second = Color3_fromRGB(120, 140, 255), Rotation = 90 },
	},
}

local holder

local function ensureHolder(kit)
	if holder and holder.Parent then
		return holder
	end
	holder = Instance.new("ScreenGui")
	holder.Name = "esp_glow"
	holder.IgnoreGuiInset = true -- then ScreenInsets is DeviceSafeInsets: same grid as Drawing
	holder.ResetOnSpawn = false
	holder.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	holder.DisplayOrder = -1 -- under other GUI; Drawing always draws over GUI
	holder.Parent = kit.Folder.Parent
	return holder
end

function Glow.Attach(t, kit)
	local layers = {}
	for i = 1, MAX_LAYERS do
		-- offScreen = true: this extension drives their visibility and opacity itself
		layers[i] = kit.NewDrawing(t, "Square", { Filled = false, Thickness = 1 }, 0, true)
	end
	t.GlowLayers = layers

	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.ScaleType = Enum.ScaleType.Slice
	image.Visible = false
	image.Parent = ensureHolder(kit)
	local gradient = Instance.new("UIGradient")
	gradient.Enabled = false
	gradient.Parent = image
	t.GlowImage = kit.Wrap(image, { Visible = false })
	t.GlowGradient = kit.Wrap(gradient, { Enabled = false })
	t.GlowSeen = false
end

-- style: on the slow tick, through the compare cache
function Glow.Refresh(t, kit)
	local s = kit.Settings.Glow
	local set = kit.Set
	set(t.GlowImage, "Image", s.Image)
	set(t.GlowImage, "SliceCenter", s.SliceCenter)
	local g = s.Gradient
	set(t.GlowGradient, "Enabled", g.Enabled)
	if g.Enabled then
		set(t.GlowGradient, "Rotation", g.Rotation)
		local color = if s.UseTargetColor then t.Color else s.Color
		if t.GlowFirst ~= color or t.GlowSecond ~= g.Second then
			-- a ColorSequence is rebuilt only when a color changes (UIGradient docs)
			t.GlowFirst, t.GlowSecond = color, g.Second
			t.GlowGradient.Object.Color = ColorSequence_new(color, g.Second) -- sequences compare by reference: no cache
		end
	end
end

function Glow.Draw(t, frame, kit)
	local s = kit.Settings.Glow
	local set = kit.Set
	local on = s.Enabled
	if not on and t.GlowOff then
		return -- already hidden: a disabled glow costs nothing per frame
	end
	t.GlowOff = not on
	local layers, image = t.GlowLayers, t.GlowImage
	local useLayers = on and s.Method ~= "Image"
	local useImage = on and s.Method == "Image"
	t.GlowSeen = on
	local color = if s.UseTargetColor then frame.Color else s.Color
	local alpha = frame.Alpha

	-- rings start one pixel outside the outline's outer pixel
	local x, y, w, h, edge = frame.X, frame.Y, frame.W, frame.H, frame.Edge
	local count = if useLayers then math_max(math_min(math_floor(s.Layers), MAX_LAYERS), 1) else 0
	for i = 1, MAX_LAYERS do
		local ring = layers[i]
		local show = i <= count
		if show then
			local o = edge + i
			set(ring, "Position", Vector2_new(x - o, y - o))
			set(ring, "Size", Vector2_new(w + o * 2, h + o * 2))
			set(ring, "Color", color)
			local k = 1 - i / (count + 1)
			set(ring, "Transparency", math_floor(s.Strength * k ^ s.Falloff * alpha * 100 + 0.5) / 100)
		end
		set(ring, "Visible", show)
	end

	if useImage then
		local pad = s.Pad
		set(image, "Position", UDim2_fromOffset(x - pad, y - pad))
		set(image, "Size", UDim2_fromOffset(w + pad * 2, h + pad * 2))
		set(image, "ImageColor3", if s.Gradient.Enabled then Color3.new(1, 1, 1) else color)
		set(image, "ImageTransparency", math_floor((1 - s.Strength * alpha) * 100 + 0.5) / 100)
	end
	set(image, "Visible", useImage)
end

-- the core hides its own drawings when a target leaves the screen; these are driven here
local frameOff = false
function Glow.Frame(kit)
	local enabled = kit.Settings.Glow.Enabled
	if not enabled and frameOff then
		return
	end
	frameOff = not enabled
	local set = kit.Set
	for _, t in kit.Targets do
		if t.GlowLayers then
			if not (t.Shown and t.GlowSeen) then
				for _, ring in t.GlowLayers do
					set(ring, "Visible", false)
				end
				set(t.GlowImage, "Visible", false)
			end
			t.GlowSeen = false
		end
	end
end

function Glow.Remove(t)
	if t.GlowImage then
		t.GlowImage.Object:Destroy()
	end
end

function Glow.Unload()
	if holder then
		holder:Destroy()
		holder = nil
	end
end

return Glow
