--!optimize 2
--[[
	pixel-test: reference shapes on the pixel grid, from roblox-esp-skills.
	Run it, screenshot, zoom to 400 % or more, and check the list in roblox-esp-pixel.
	Works with the executor's Drawing, or with drawing-gui.lua loaded first.
	Run it again to remove the shapes.
]]

local Env = (getgenv and getgenv()) or _G
if type(Env.PixelTestRemove) == "function" then
	Env.PixelTestRemove()
	return
end
if not (Drawing and Drawing.new) then
	warn("[pixel-test] no Drawing API: load drawing-gui.lua first")
	return
end

local made = {}
local function new(class, props)
	local o = Drawing.new(class)
	for k, v in props do
		o[k] = v
	end
	pcall(function()
		o.ZIndex = props.Z or 1
	end)
	o.Visible = true
	made[#made + 1] = o
	return o
end

local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
local GREEN, RED = Color3.fromRGB(120, 230, 90), Color3.fromRGB(255, 80, 80)
local V = Vector2.new
local ox, oy = 40, 80 -- whole pixels

-- inline + outline box, same rect, thickness 3 under 1
new("Square", { Position = V(ox, oy), Size = V(40, 80), Thickness = 3, Color = BLACK, Filled = false, Z = 1 })
new("Square", { Position = V(ox, oy), Size = V(40, 80), Thickness = 1, Color = WHITE, Filled = false, Z = 2 })

-- health bars at 100, 50, 0 %, flush with a box of height 80
for i, hp in { 1, 0.5, 0 } do
	local bx = ox + 60 + (i - 1) * 12
	local h = 80
	local fillH = math.floor(h * hp + 0.5)
	new("Square", { Position = V(bx - 1, oy - 1), Size = V(4, h + 2), Filled = true, Color = BLACK, Z = 1 })
	if fillH > 0 then
		new("Square", { Position = V(bx, oy + h - fillH), Size = V(2, fillH), Filled = true, Color = GREEN, Z = 2 })
	end
end

-- corner box, arms 10 px, outline lines extended 1 px past both ends.
-- A Square of size 40 covers x .. x + 39: the corner box's right and bottom edges are at + size - 1
local cx0, cy0, arm = ox + 120, oy, 10
local cw, ch = 40 - 1, 80 - 1
local segments = {
	{ cx0, cy0, cx0 + arm, cy0 }, { cx0, cy0, cx0, cy0 + arm },
	{ cx0 + cw, cy0, cx0 + cw - arm, cy0 }, { cx0 + cw, cy0, cx0 + cw, cy0 + arm },
	{ cx0, cy0 + ch, cx0 + arm, cy0 + ch }, { cx0, cy0 + ch, cx0, cy0 + ch - arm },
	{ cx0 + cw, cy0 + ch, cx0 + cw - arm, cy0 + ch }, { cx0 + cw, cy0 + ch, cx0 + cw, cy0 + ch - arm },
}
for _, s in segments do
	local dx, dy = math.sign(s[3] - s[1]), math.sign(s[4] - s[2])
	new("Line", { From = V(s[1] - dx, s[2] - dy), To = V(s[3] + dx, s[4] + dy), Thickness = 3, Color = BLACK, Z = 1 })
	new("Line", { From = V(s[1], s[2]), To = V(s[3], s[4]), Thickness = 1, Color = WHITE, Z = 2 })
end

-- centered text over a 1 px center marker
local tx = ox + 220
new("Line", { From = V(tx, oy + 20), To = V(tx, oy + 40), Thickness = 1, Color = RED, Z = 1 })
new("Text", { Text = "player name", Position = V(tx, oy), Size = 13, Center = true, Outline = true, Color = WHITE, Font = 2, Z = 3 })
new("Text", { Text = "odd", Position = V(tx, oy + 44), Size = 13, Center = true, Outline = true, Color = WHITE, Font = 2, Z = 3 })

-- 1 px lines: integer endpoints (top row) and +0.5 offset (bottom row)
local lx, ly = ox, oy + 120
new("Line", { From = V(lx, ly), To = V(lx + 60, ly), Thickness = 1, Color = WHITE })
new("Line", { From = V(lx + 80, ly), To = V(lx + 80, ly + 40), Thickness = 1, Color = WHITE })
new("Line", { From = V(lx + 100, ly), To = V(lx + 140, ly + 40), Thickness = 1, Color = WHITE })
new("Line", { From = V(lx, ly + 60.5), To = V(lx + 60, ly + 60.5), Thickness = 1, Color = WHITE })
new("Line", { From = V(lx + 80.5, ly + 60), To = V(lx + 80.5, ly + 100), Thickness = 1, Color = WHITE })
new("Text", { Text = "integer", Position = V(lx + 160, ly + 10), Size = 13, Outline = true, Color = WHITE, Font = 2 })
new("Text", { Text = "+0.5", Position = V(lx + 160, ly + 70), Size = 13, Outline = true, Color = WHITE, Font = 2 })

Env.PixelTestRemove = function()
	for _, o in made do
		pcall(function()
			o:Remove()
		end)
	end
	Env.PixelTestRemove = nil
end

print("[pixel-test] drawn at (" .. ox .. ", " .. oy .. "). Run again to remove.")
