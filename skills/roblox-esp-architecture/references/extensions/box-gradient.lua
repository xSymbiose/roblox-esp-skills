--!optimize 2
--[[
	Gradient box extension for the reference ESP, from roblox-esp-skills.
	The 2D box in GUI with one gradient across the whole box: fill, inline and corner arms
	share it, so the color runs around the box without a jump at the edges. Drawing has no
	gradients, so this box replaces the core's flat box (and its fill) while it is enabled;
	the bars and text stay Drawing, on the same pixel grid.

	How the gradient stays continuous: each stroke piece (an edge or a corner arm) is a
	clipping Frame that shows a window onto one square sheet centered on the box, and every
	sheet carries the same UIGradient. The square side is w * |cos a| + h * |sin a|, so at any
	angle the gradient starts on one side of the box and ends on the other.

	Styles: "Fade" (color to Second), "Mirror" (color, Second, color), "FadeOut" (color to
	transparent), "Solid". Animation: "None", "Spin" (turns), "Sway" (swings back and forth).
	Animated boxes rewrite their pieces every frame; a still box costs a write only when it moves.

	ESP.Use(loadstring(game:HttpGet(url))())
	ESP.Configure({ BoxGradient = { Enabled = true, Style = "Fade", Animation = "Sway" } })
]]

local UDim2_fromOffset = UDim2.fromOffset
local Color3_new = Color3.new
local ColorSequence_new = ColorSequence.new
local ColorSequenceKeypoint_new = ColorSequenceKeypoint.new
local NumberSequence_new = NumberSequence.new
local math_floor, math_max, math_abs, math_rad = math.floor, math.max, math.abs, math.rad
local os_clock = os.clock

local WHITE = Color3_new(1, 1, 1)
local MAX_PIECES = 8 -- corner style: 8 arms; full style uses the first 4

local BoxGradient = {
	Name = "box-gradient",
	SettingsKey = "BoxGradient",
	Settings = {
		Enabled = false,
		Style = "Fade", -- "Fade", "Mirror", "FadeOut" or "Solid"
		Second = Color3.fromRGB(0, 0, 0), -- the other end of Fade and the middle of Mirror
		Angle = 90, -- degrees: 90 runs top to bottom
		Animation = "None", -- "None", "Spin" or "Sway"
		Speed = 1, -- Spin: quarter turns per second. Sway: swings per second
		Fill = { Enabled = true, Transparency = 0.75 },
		StrokeTransparency = 0,
	},
}

local holder

local function ensureHolder(kit)
	if holder and holder.Parent then
		return holder
	end
	holder = Instance.new("ScreenGui")
	holder.Name = "esp_box_gradient"
	holder.IgnoreGuiInset = true -- the same pixel grid as Drawing
	holder.ResetOnSpawn = false
	holder.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	holder.DisplayOrder = -1 -- Drawing draws over GUI: bars and text stay on top
	holder.Parent = kit.Folder.Parent
	return holder
end

local function frameIn(parent, zIndex, clips)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundTransparency = 1
	f.ClipsDescendants = clips
	f.ZIndex = zIndex
	f.Parent = parent
	return f
end

-- a clipping window onto the box's gradient sheet
local function newPiece(kit, parent, zIndex)
	local clip = frameIn(parent, zIndex, true)
	local sheet = frameIn(clip, zIndex, false)
	sheet.BackgroundColor3 = WHITE
	sheet.BackgroundTransparency = 0
	local gradient = Instance.new("UIGradient")
	gradient.Parent = sheet
	return {
		Clip = kit.Wrap(clip, { Visible = true }),
		Sheet = kit.Wrap(sheet, {}),
		Gradient = kit.Wrap(gradient, {}),
		GradientObject = gradient,
	}
end

function BoxGradient.Attach(t, kit)
	local bounds = frameIn(ensureHolder(kit), 1, false)
	bounds.Visible = false
	local g = {
		Bounds = kit.Wrap(bounds, { Visible = false }),
		Root = bounds,
		Fill = newPiece(kit, bounds, 1),
		Keys = {},
		Strokes = {},
		Rects = {}, -- reused every frame: x, y, width, height of each stroke piece
		Seen = false,
	}
	for i = 1, MAX_PIECES do
		local key = frameIn(bounds, 2, false)
		key.BackgroundColor3 = Color3_new(0, 0, 0)
		g.Keys[i] = kit.Wrap(key, {})
		g.Strokes[i] = newPiece(kit, bounds, 3)
		g.Rects[i] = { 0, 0, 0, 0 }
	end
	t.BoxGradient = g
end

-- the gradient's color and transparency sequences, rebuilt only when a color or the style changes
local function sequences(s, color)
	local style = s.Style
	if style == "Mirror" then
		return ColorSequence_new({
			ColorSequenceKeypoint_new(0, color),
			ColorSequenceKeypoint_new(0.5, s.Second),
			ColorSequenceKeypoint_new(1, color),
		}), NumberSequence_new(0)
	elseif style == "FadeOut" then
		return ColorSequence_new(color), NumberSequence_new(0, 1)
	end
	return ColorSequence_new(color, s.Second), NumberSequence_new(0)
end

local function paint(piece, colors, transparency, solid)
	local gradient = piece.GradientObject
	gradient.Enabled = not solid
	gradient.Color = colors
	gradient.Transparency = transparency
end

local function setRect(set, w, x, y, width, height)
	set(w, "Position", UDim2_fromOffset(x, y))
	set(w, "Size", UDim2_fromOffset(width, height))
end

-- a piece at (px, py, pw, ph) inside the box, its sheet centered on the box center
local function placePiece(set, piece, px, py, pw, ph, side, cx, cy, rotation, transparency, color)
	setRect(set, piece.Clip, px, py, pw, ph)
	setRect(set, piece.Sheet, cx - side * 0.5 - px, cy - side * 0.5 - py, side, side)
	set(piece.Sheet, "BackgroundTransparency", transparency)
	set(piece.Sheet, "BackgroundColor3", color)
	set(piece.Gradient, "Rotation", rotation)
	set(piece.Clip, "Visible", true)
end

local function rect(rects, i, x, y, width, height)
	local r = rects[i]
	r[1], r[2], r[3], r[4] = x, y, width, height
end

local function currentAngle(s)
	local animation = s.Animation
	if animation == "Spin" then
		return (s.Angle + os_clock() * s.Speed * 90) % 360
	elseif animation == "Sway" then
		return s.Angle + 90 * math.sin(os_clock() * s.Speed * math.pi)
	end
	return s.Angle
end

function BoxGradient.Draw(t, frame, kit)
	local s = kit.Settings.BoxGradient
	local g = t.BoxGradient
	local set = kit.Set
	local box = kit.Settings.Box
	if not (s.Enabled and box.Enabled) then
		if t.BoxDrawnBy == BoxGradient.Name then
			t.BoxDrawnBy = nil
			set(g.Bounds, "Visible", false)
		end
		return
	end
	t.BoxDrawnBy = BoxGradient.Name -- the core skips its flat box and fill
	g.Seen = true

	local color = frame.Color
	local solid = s.Style == "Solid"
	local key = s.Style .. tostring(color) .. tostring(s.Second)
	if g.Key ~= key then
		g.Key = key
		local colors, transparency = sequences(s, color)
		paint(g.Fill, colors, transparency, solid)
		for i = 1, MAX_PIECES do
			paint(g.Strokes[i], colors, transparency, solid)
		end
	end
	local sheetColor = if solid then color else WHITE

	local x, y, w, h = frame.X, frame.Y, frame.W, frame.H
	set(g.Bounds, "Position", UDim2_fromOffset(x, y))
	set(g.Bounds, "Size", UDim2_fromOffset(w, h))
	set(g.Bounds, "Visible", true)

	-- one rotation for every piece, rounded to whole degrees so a still box writes nothing
	local angle = math_floor(currentAngle(s) + 0.5)
	local a = math_rad(angle)
	local side = math_max(math_floor(w * math_abs(math.cos(a)) + h * math_abs(math.sin(a)) + 0.5), 1)
	local cx, cy = w * 0.5, h * 0.5
	local alpha = frame.Alpha
	local strokeT = 1 - (1 - s.StrokeTransparency) * alpha

	local fill = s.Fill
	if fill.Enabled then
		placePiece(set, g.Fill, 0, 0, w, h, side, cx, cy, angle, 1 - (1 - fill.Transparency) * alpha, sheetColor)
	else
		set(g.Fill.Clip, "Visible", false)
	end

	-- the stroke pieces: the inline is Thickness px on the rect's border pixels, and the black
	-- keyline extends it by the outline width on both sides, like the core's Drawing box
	local inline, _, _, keySide = kit.StrokeWidths()
	local k = if box.Outline then keySide else 0
	local count
	local rects = g.Rects
	if box.Style == "Corner" then
		local ax = math_max(math_floor(w * box.CornerRatio + 0.5), 2)
		local ay = math_max(math_floor(h * box.CornerRatio + 0.5), 2)
		rect(rects, 1, 0, 0, ax, inline)
		rect(rects, 2, 0, 0, inline, ay)
		rect(rects, 3, w - ax, 0, ax, inline)
		rect(rects, 4, w - inline, 0, inline, ay)
		rect(rects, 5, 0, h - inline, ax, inline)
		rect(rects, 6, 0, h - ay, inline, ay)
		rect(rects, 7, w - ax, h - inline, ax, inline)
		rect(rects, 8, w - inline, h - ay, inline, ay)
		count = 8
	else
		rect(rects, 1, 0, 0, w, inline)
		rect(rects, 2, 0, h - inline, w, inline)
		rect(rects, 3, 0, 0, inline, h)
		rect(rects, 4, w - inline, 0, inline, h)
		count = 4
	end
	for i = 1, MAX_PIECES do
		local keyline, stroke = g.Keys[i], g.Strokes[i]
		if i <= count then
			local r = rects[i]
			placePiece(set, stroke, r[1], r[2], r[3], r[4], side, cx, cy, angle, strokeT, sheetColor)
			local show = k > 0
			if show then
				setRect(set, keyline, r[1] - k, r[2] - k, r[3] + k * 2, r[4] + k * 2)
				set(keyline, "BackgroundTransparency", 1 - alpha)
			end
			set(keyline, "Visible", show)
		else
			set(keyline, "Visible", false)
			set(stroke.Clip, "Visible", false)
		end
	end
end

-- the core hides its own drawings when a target leaves the screen; this box is hidden here
local frameOff = false
function BoxGradient.Frame(kit)
	local enabled = kit.Settings.BoxGradient.Enabled
	if not enabled and frameOff then
		return
	end
	frameOff = not enabled
	local set = kit.Set
	for _, t in kit.Targets do
		local g = t.BoxGradient
		if g then
			if not (t.Shown and g.Seen) then
				set(g.Bounds, "Visible", false)
			end
			g.Seen = false
		end
	end
end

function BoxGradient.Remove(t)
	if t.BoxGradient then
		t.BoxGradient.Root:Destroy()
		t.BoxGradient = nil
	end
end

function BoxGradient.Unload()
	if holder then
		holder:Destroy()
		holder = nil
	end
end

return BoxGradient
