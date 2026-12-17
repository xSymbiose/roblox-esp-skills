--!optimize 2
--[[
	Chams presets for viewport-chams.lua, from roblox-esp-skills.
	Each preset is an ESP.Configure patch for ViewportChams. Apply one as is, or copy it and change
	any field: every key is a ViewportChams setting (see viewport-chams.lua).

	local Presets = loadstring(game:HttpGet(url))()
	ESP.Configure(Presets.Lava)
	ESP.Configure(Presets.With(Presets.Lava, { Second = Color3.fromRGB(255, 40, 40) }))   -- a variant

	Fields a preset sets:
	  Pattern       Marble, Waves, Veins, Clouds, Stars, Cells, Rings, Stripes, Plasma, Flames,
	                Circuit, Scales, Caustics, or "" for flat color
	  Style         Solid, TwoTone (hard split at Split), Gradient (top to bottom), Flow (colors cycle)
	  Color, Second top and bottom colors
	  Material      SmoothPlastic (exact colors under Flat lighting: the patterned presets use it),
	                Neon (bright, for flat colors), ForceField (rim shell), Glass
	  TextureStuds  pattern tile size; TextureSpeed (U, V) studs per second the pattern flows
	  Layers        2 = a second copy flows the other way, the pattern churns
]]

local rgb = Color3.fromRGB
local V2 = Vector2.new

-- every look field, so switching presets never keeps a value from the previous one
local DEFAULTS = {
	Pattern = "", Style = "Solid", Split = 0.45, FlowSpeed = 0.35, Material = "SmoothPlastic", Lighting = "Flat",
	Opacity = 0.9, TextureStuds = 3, TextureSpeed = V2(0.4, 1.2), Layers = 2, SecondLayerOpacity = 0.5,
	Outline = { Enabled = false, Color = rgb(0, 0, 0), Transparency = 0 },
}

local function preset(fields)
	for key, value in DEFAULTS do
		if fields[key] == nil then
			fields[key] = value
		end
	end
	fields.Second = fields.Second or fields.Color
	fields.Enabled = true
	return { ViewportChams = fields }
end

local Presets = {
	-- fire and heat
	Lava = preset({ Pattern = "Marble", Style = "Gradient", Color = rgb(255, 170, 40), Second = rgb(170, 20, 10), Material = "SmoothPlastic", TextureStuds = 3, TextureSpeed = V2(0.2, 1.4) }),
	Inferno = preset({ Pattern = "Clouds", Style = "Flow", Color = rgb(255, 220, 80), Second = rgb(220, 40, 0), Material = "SmoothPlastic", TextureStuds = 2.5, TextureSpeed = V2(0, 2.2), FlowSpeed = 0.6 }),
	Ember = preset({ Pattern = "Stars", Style = "Gradient", Color = rgb(255, 120, 40), Second = rgb(60, 10, 5), Material = "SmoothPlastic", TextureStuds = 3, TextureSpeed = V2(0.3, 0.9) }),
	-- water and ice
	Ocean = preset({ Pattern = "Waves", Style = "Gradient", Color = rgb(90, 220, 255), Second = rgb(10, 50, 170), Material = "SmoothPlastic", TextureStuds = 4, TextureSpeed = V2(1.2, 0.3) }),
	Abyss = preset({ Pattern = "Waves", Style = "TwoTone", Split = 0.35, Color = rgb(60, 200, 255), Second = rgb(10, 20, 80), Material = "SmoothPlastic", TextureStuds = 5, TextureSpeed = V2(0.6, 0.2) }),
	Frost = preset({ Pattern = "Cells", Style = "Gradient", Color = rgb(235, 250, 255), Second = rgb(80, 190, 255), Material = "SmoothPlastic", TextureStuds = 2, TextureSpeed = V2(0.2, -0.3) }),
	Glacier = preset({ Pattern = "Marble", Style = "Gradient", Color = rgb(220, 245, 255), Second = rgb(120, 170, 230), Material = "Glass", TextureStuds = 4, TextureSpeed = V2(0.1, 0.2) }),
	-- energy
	Storm = preset({ Pattern = "Veins", Style = "TwoTone", Split = 0.3, Color = rgb(255, 240, 80), Second = rgb(150, 90, 255), Material = "SmoothPlastic", TextureStuds = 2.5, TextureSpeed = V2(1.6, -0.8) }),
	Arc = preset({ Pattern = "Veins", Style = "Flow", Color = rgb(255, 80, 220), Second = rgb(80, 120, 255), Material = "SmoothPlastic", TextureStuds = 2, TextureSpeed = V2(-1.2, 1.4), FlowSpeed = 0.5 }),
	Venom = preset({ Pattern = "Veins", Style = "TwoTone", Split = 0.5, Color = rgb(90, 255, 120), Second = rgb(190, 70, 255), Material = "SmoothPlastic", TextureStuds = 3, TextureSpeed = V2(-1, 1.2) }),
	Toxic = preset({ Pattern = "Cells", Style = "Flow", Color = rgb(170, 255, 60), Second = rgb(20, 120, 40), Material = "SmoothPlastic", TextureStuds = 2.5, TextureSpeed = V2(0, 1.5), FlowSpeed = 0.4 }),
	Matrix = preset({ Pattern = "Veins", Style = "Solid", Color = rgb(60, 255, 110), Material = "SmoothPlastic", TextureStuds = 1.5, TextureSpeed = V2(0, -3) }),
	-- space
	Galaxy = preset({ Pattern = "Stars", Style = "Gradient", Color = rgb(190, 90, 255), Second = rgb(40, 180, 255), Material = "SmoothPlastic", TextureStuds = 4, TextureSpeed = V2(0.3, 0.5) }),
	Nebula = preset({ Pattern = "Clouds", Style = "Flow", Color = rgb(255, 110, 200), Second = rgb(90, 60, 255), Material = "SmoothPlastic", TextureStuds = 4, TextureSpeed = V2(0.4, 0.4), FlowSpeed = 0.2 }),
	Void = preset({ Pattern = "Stars", Style = "Solid", Color = rgb(150, 120, 255), Material = "SmoothPlastic", TextureStuds = 3, TextureSpeed = V2(0.2, 0.3), Opacity = 0.95 }),
	-- two-tone looks
	Sunset = preset({ Pattern = "Marble", Style = "TwoTone", Split = 0.42, Color = rgb(255, 150, 40), Second = rgb(40, 130, 255), Material = "SmoothPlastic", TextureStuds = 3, TextureSpeed = V2(0.5, 1) }),
	Duo = preset({ Pattern = "", Style = "TwoTone", Split = 0.45, Color = rgb(80, 255, 140), Second = rgb(255, 70, 90), Material = "Neon" }),
	Royal = preset({ Pattern = "Marble", Style = "TwoTone", Split = 0.4, Color = rgb(255, 215, 90), Second = rgb(110, 40, 200), Material = "SmoothPlastic", TextureStuds = 3, TextureSpeed = V2(0.4, 0.6) }),
	-- precious
	Gold = preset({ Pattern = "Marble", Style = "Gradient", Color = rgb(255, 230, 120), Second = rgb(170, 110, 20), Material = "SmoothPlastic", TextureStuds = 2.5, TextureSpeed = V2(0.6, 0.6) }),
	Chrome = preset({ Pattern = "Waves", Style = "Gradient", Color = rgb(245, 245, 255), Second = rgb(110, 120, 140), Material = "Glass", TextureStuds = 3, TextureSpeed = V2(0.8, 0), Lighting = "Shaded" }),
	Rose = preset({ Pattern = "Clouds", Style = "Gradient", Color = rgb(255, 120, 170), Second = rgb(200, 40, 110), Material = "SmoothPlastic", TextureStuds = 3.5, TextureSpeed = V2(0.4, 0.8) }),
	-- quiet
	Ghost = preset({ Pattern = "", Style = "Gradient", Color = rgb(200, 230, 255), Second = rgb(120, 150, 255), Material = "ForceField", Lighting = "Shaded" }),
	Hologram = preset({ Pattern = "Waves", Style = "Solid", Color = rgb(90, 230, 255), Material = "ForceField", TextureStuds = 1.2, TextureSpeed = V2(0, 1.5), Lighting = "Shaded" }),
	-- new patterns: rings, stripes, plasma, flames, circuit, scales
	Sonar = preset({ Pattern = "Rings", Style = "Gradient", Color = rgb(120, 255, 230), Second = rgb(10, 80, 90), Material = "SmoothPlastic", TextureStuds = 3, TextureSpeed = V2(0.8, 0.8), Layers = 1 }),
	Hypno = preset({ Pattern = "Rings", Style = "Flow", Color = rgb(255, 80, 200), Second = rgb(80, 40, 255), Material = "SmoothPlastic", TextureStuds = 2.5, TextureSpeed = V2(0, 1.6), FlowSpeed = 0.5 }),
	Shockwave = preset({ Pattern = "Rings", Style = "TwoTone", Split = 0.4, Color = rgb(255, 255, 255), Second = rgb(60, 140, 255), Material = "SmoothPlastic", TextureStuds = 4, TextureSpeed = V2(1.5, 0), Layers = 1 }),
	Hazard = preset({ Pattern = "Stripes", Style = "Solid", Color = rgb(255, 210, 30), Material = "SmoothPlastic", TextureStuds = 2, TextureSpeed = V2(1.2, 0), Layers = 1 }),
	Candy = preset({ Pattern = "Stripes", Style = "TwoTone", Split = 0.45, Color = rgb(255, 120, 180), Second = rgb(130, 230, 255), Material = "SmoothPlastic", TextureStuds = 1.8, TextureSpeed = V2(0.8, 0.8), Layers = 1 }),
	Scanner = preset({ Pattern = "Stripes", Style = "Gradient", Color = rgb(80, 255, 160), Second = rgb(10, 60, 40), Material = "SmoothPlastic", TextureStuds = 3, TextureSpeed = V2(0, -2.4), Layers = 1 }),
	Retro = preset({ Pattern = "Plasma", Style = "Gradient", Color = rgb(255, 90, 220), Second = rgb(60, 220, 255), Material = "SmoothPlastic", TextureStuds = 4, TextureSpeed = V2(0.6, 0.9) }),
	Oil = preset({ Pattern = "Plasma", Style = "Flow", Color = rgb(120, 255, 200), Second = rgb(200, 80, 255), Material = "SmoothPlastic", TextureStuds = 5, TextureSpeed = V2(0.3, 0.4), FlowSpeed = 0.25 }),
	Aurora = preset({ Pattern = "Plasma", Style = "Gradient", Color = rgb(90, 255, 170), Second = rgb(120, 60, 255), Material = "SmoothPlastic", TextureStuds = 6, TextureSpeed = V2(0.9, 0.2) }),
	Blaze = preset({ Pattern = "Flames", Style = "Gradient", Color = rgb(255, 230, 90), Second = rgb(230, 50, 10), Material = "SmoothPlastic", TextureStuds = 2.5, TextureSpeed = V2(0, 2.6) }),
	Hellfire = preset({ Pattern = "Flames", Style = "TwoTone", Split = 0.5, Color = rgb(255, 120, 20), Second = rgb(120, 0, 0), Material = "SmoothPlastic", TextureStuds = 2, TextureSpeed = V2(0.2, 3) }),
	SoulFire = preset({ Pattern = "Flames", Style = "Gradient", Color = rgb(140, 255, 255), Second = rgb(20, 80, 255), Material = "SmoothPlastic", TextureStuds = 2.5, TextureSpeed = V2(0, 2.2) }),
	Cyber = preset({ Pattern = "Circuit", Style = "Gradient", Color = rgb(60, 240, 255), Second = rgb(20, 40, 120), Material = "SmoothPlastic", TextureStuds = 2, TextureSpeed = V2(0.5, 0.5), Layers = 1 }),
	Mainframe = preset({ Pattern = "Circuit", Style = "Solid", Color = rgb(90, 255, 120), Material = "SmoothPlastic", TextureStuds = 1.5, TextureSpeed = V2(0, -1.2), Layers = 1 }),
	Overclock = preset({ Pattern = "Circuit", Style = "Flow", Color = rgb(255, 80, 60), Second = rgb(255, 200, 60), Material = "SmoothPlastic", TextureStuds = 2, TextureSpeed = V2(1, 0), FlowSpeed = 0.6, Layers = 1 }),
	Dragon = preset({ Pattern = "Scales", Style = "Gradient", Color = rgb(120, 255, 90), Second = rgb(20, 90, 30), Material = "SmoothPlastic", TextureStuds = 1.6, TextureSpeed = V2(0, 0.4), Layers = 1 }),
	Serpent = preset({ Pattern = "Scales", Style = "Flow", Color = rgb(230, 200, 60), Second = rgb(60, 30, 10), Material = "SmoothPlastic", TextureStuds = 1.4, TextureSpeed = V2(0, 0.8), FlowSpeed = 0.3, Layers = 1 }),
	Mermaid = preset({ Pattern = "Scales", Style = "Gradient", Color = rgb(120, 255, 240), Second = rgb(180, 80, 255), Material = "SmoothPlastic", TextureStuds = 1.5, TextureSpeed = V2(0.3, 0.3), Layers = 1 }),
	-- more takes on the first patterns
	Magma = preset({ Pattern = "Cells", Style = "Gradient", Color = rgb(255, 140, 30), Second = rgb(90, 10, 0), Material = "SmoothPlastic", TextureStuds = 2.5, TextureSpeed = V2(0.1, 0.6) }),
	Thunder = preset({ Pattern = "Veins", Style = "Solid", Color = rgb(200, 230, 255), Material = "SmoothPlastic", TextureStuds = 2, TextureSpeed = V2(2.2, -1.4) }),
	Poison = preset({ Pattern = "Clouds", Style = "TwoTone", Split = 0.4, Color = rgb(190, 255, 60), Second = rgb(110, 30, 160), Material = "SmoothPlastic", TextureStuds = 3, TextureSpeed = V2(0.6, 1) }),
	Bloodmoon = preset({ Pattern = "Marble", Style = "Gradient", Color = rgb(255, 60, 60), Second = rgb(40, 0, 10), Material = "SmoothPlastic", TextureStuds = 3, TextureSpeed = V2(0.3, 0.8) }),
	DeepSea = preset({ Pattern = "Waves", Style = "Flow", Color = rgb(60, 200, 255), Second = rgb(0, 30, 90), Material = "SmoothPlastic", TextureStuds = 5, TextureSpeed = V2(0.5, 0.4), FlowSpeed = 0.2 }),
	Starlight = preset({ Pattern = "Stars", Style = "Solid", Color = rgb(255, 245, 200), Material = "SmoothPlastic", TextureStuds = 3, TextureSpeed = V2(0.15, 0.3) }),
	Cosmic = preset({ Pattern = "Stars", Style = "Flow", Color = rgb(255, 120, 255), Second = rgb(60, 200, 255), Material = "SmoothPlastic", TextureStuds = 4, TextureSpeed = V2(0.2, 0.4), FlowSpeed = 0.3 }),
	Emerald = preset({ Pattern = "Cells", Style = "Gradient", Color = rgb(140, 255, 180), Second = rgb(10, 100, 60), Material = "Glass", Lighting = "Shaded", TextureStuds = 2, TextureSpeed = V2(0.2, 0.2) }),
	-- with a silhouette outline
	Lilac = preset({ Pattern = "Marble", Style = "Gradient", Color = rgb(230, 195, 255), Second = rgb(120, 85, 150), Material = "SmoothPlastic", TextureStuds = 2, TextureSpeed = V2(0.6, 0.9), Outline = { Enabled = true, Color = rgb(220, 180, 255), Transparency = 0 } }),
	Amethyst = preset({ Pattern = "Clouds", Style = "Gradient", Color = rgb(205, 95, 195), Second = rgb(95, 35, 95), Material = "SmoothPlastic", TextureStuds = 4, TextureSpeed = V2(0.3, 0.4), Outline = { Enabled = true, Color = rgb(0, 0, 0), Transparency = 0 } }),
	Arcane = preset({ Pattern = "Caustics", Style = "Gradient", Color = rgb(250, 150, 255), Second = rgb(150, 60, 170), Material = "SmoothPlastic", TextureStuds = 2.5, TextureSpeed = V2(0.7, 0.5), Outline = { Enabled = true, Color = rgb(0, 0, 0), Transparency = 0 } }),
	Flat = preset({ Pattern = "", Style = "Solid", Color = rgb(235, 90, 120), Material = "SmoothPlastic", Lighting = "Flat", Opacity = 0.75 }),
}

Presets.Order = {
	"Lava", "Inferno", "Ember",
	"Ocean", "Abyss", "Frost", "Glacier",
	"Storm", "Arc", "Venom", "Toxic", "Matrix",
	"Galaxy", "Nebula", "Void",
	"Sunset", "Duo", "Royal",
	"Gold", "Chrome", "Rose",
	"Ghost", "Hologram",
	"Sonar", "Hypno", "Shockwave",
	"Hazard", "Candy", "Scanner",
	"Retro", "Oil", "Aurora",
	"Blaze", "Hellfire", "SoulFire",
	"Cyber", "Mainframe", "Overclock",
	"Dragon", "Serpent", "Mermaid",
	"Magma", "Thunder", "Poison", "Bloodmoon", "DeepSea", "Starlight", "Cosmic", "Emerald",
	"Lilac", "Amethyst", "Arcane",
	"Flat",
}

-- a copy of a preset with some fields changed: Presets.With(Presets.Lava, { Style = "Flow" })
function Presets.With(base, changes)
	local fields = table.clone(base.ViewportChams)
	for key, value in changes do
		fields[key] = value
	end
	return { ViewportChams = fields }
end

return Presets
