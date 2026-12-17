--[[
	ESP themes for the reference ESP (roblox-esp-architecture), from roblox-esp-skills.

	A theme is a partial Settings table. Apply it with ESP.Configure(theme): only the keys it
	names change, everything else stays as the player set it. Themes set looks only
	(colors, fonts, sizes, styles, fades), never behavior (team check, max distance, keybinds).

	Usage:
		local Themes = loadstring(game:HttpGet(url))()
		ESP.Configure(Themes.Clean)
]]

local rgb = Color3.fromRGB

local Themes = {}

-- The default: neutral boxes, one soft accent for chams, readable text.
Themes.Clean = {
	Box = { Style = "Full", Color = rgb(235, 235, 235), Outline = true, Fill = { Enabled = false } },
	HealthBar = { Width = 2, Full = rgb(120, 230, 90), Empty = rgb(230, 70, 70) },
	Name = { Color = rgb(255, 255, 255) },
	Distance = { Color = rgb(190, 190, 190) },
	Weapon = { Color = rgb(190, 190, 190) },
	Tracer = { Color = rgb(235, 235, 235), Thickness = 1 },
	Chams = { Fill = rgb(235, 90, 120), FillTransparency = 0.65, Outline = rgb(255, 255, 255), OutlineTransparency = 0.2 },
	VisibleCheck = { Visible = rgb(120, 230, 90), Hidden = rgb(235, 235, 235) },
	Text = { Font = 2, Size = 13 },
}

-- Least on screen: corners, no fill, small secondary text, quick fades.
Themes.Minimal = {
	Box = { Style = "Corner", CornerRatio = 0.2, Color = rgb(225, 225, 225), Outline = true, Fill = { Enabled = false } },
	HealthBar = { Width = 1, Full = rgb(200, 200, 200), Empty = rgb(110, 110, 110) },
	Name = { Color = rgb(235, 235, 235) },
	Distance = { Color = rgb(160, 160, 160) },
	Weapon = { Color = rgb(160, 160, 160) },
	Chams = { Fill = rgb(255, 255, 255), FillTransparency = 0.85, Outline = rgb(255, 255, 255), OutlineTransparency = 0.4 },
	Text = { Font = 2, Size = 12 },
	Fade = { Duration = 0.25, DistanceStart = 0.6 },
}

-- The look most players expect: white full boxes, dark fill, classic health colors.
Themes.Classic = {
	Box = { Style = "Full", Color = rgb(255, 255, 255), Outline = true, Fill = { Enabled = true, Color = rgb(0, 0, 0), Transparency = 0.8 } },
	HealthBar = { Width = 2, Full = rgb(0, 220, 0), Empty = rgb(220, 0, 0) },
	Name = { Color = rgb(255, 255, 255) },
	Distance = { Color = rgb(255, 255, 255) },
	Weapon = { Color = rgb(255, 255, 255) },
	Chams = { Fill = rgb(255, 0, 0), FillTransparency = 0.6, Outline = rgb(255, 255, 255), OutlineTransparency = 0 },
	Text = { Font = 2, Size = 13 },
}

-- Strongest contrast on any map: thick health bar, bigger text, yellow accent.
Themes.HighContrast = {
	Box = { Style = "Full", Color = rgb(255, 255, 0), Outline = true, Fill = { Enabled = false } },
	HealthBar = { Width = 3, Full = rgb(0, 255, 120), Empty = rgb(255, 40, 40) },
	Name = { Color = rgb(255, 255, 255) },
	Distance = { Color = rgb(255, 255, 255) },
	Weapon = { Color = rgb(255, 255, 255) },
	Chams = { Fill = rgb(255, 255, 0), FillTransparency = 0.5, Outline = rgb(0, 0, 0), OutlineTransparency = 0 },
	Text = { Font = 2, Size = 15 },
	Fade = { MinOpacity = 0.4 },
}

-- Safe for red-green color blindness: blue to orange health, blue visible, orange hidden.
Themes.ColorblindSafe = {
	Box = { Color = rgb(240, 240, 240) },
	HealthBar = { Full = rgb(80, 160, 255), Empty = rgb(255, 150, 40) },
	VisibleCheck = { Visible = rgb(80, 160, 255), Hidden = rgb(255, 150, 40) },
	Chams = { Fill = rgb(80, 160, 255), FillTransparency = 0.6, Outline = rgb(255, 255, 255), OutlineTransparency = 0.2 },
}

-- Soft colors for bright, colorful maps.
Themes.Pastel = {
	Box = { Style = "Full", Color = rgb(245, 225, 235), Outline = true, Fill = { Enabled = false } },
	HealthBar = { Full = rgb(150, 230, 180), Empty = rgb(240, 150, 160) },
	Name = { Color = rgb(255, 250, 252) },
	Distance = { Color = rgb(215, 205, 215) },
	Weapon = { Color = rgb(215, 205, 215) },
	Chams = { Fill = rgb(215, 170, 240), FillTransparency = 0.6, Outline = rgb(255, 255, 255), OutlineTransparency = 0.3 },
}

-- Dark maps and night cycles: dimmer whites so boxes do not glare.
Themes.Night = {
	Box = { Color = rgb(190, 200, 215), Outline = true },
	Name = { Color = rgb(215, 220, 230) },
	Distance = { Color = rgb(150, 160, 175) },
	Weapon = { Color = rgb(150, 160, 175) },
	Tracer = { Color = rgb(150, 160, 175) },
	Chams = { Fill = rgb(90, 140, 255), FillTransparency = 0.7, Outline = rgb(190, 200, 215), OutlineTransparency = 0.4 },
}

-- Snow, sand and bright skies: dark boxes, which white ones disappear against.
Themes.Daylight = {
	Box = { Color = rgb(30, 30, 35), Outline = false },
	HealthBar = { Full = rgb(40, 170, 60), Empty = rgb(200, 40, 40) },
	Name = { Color = rgb(255, 255, 255) },
	Distance = { Color = rgb(240, 240, 240) },
	Weapon = { Color = rgb(240, 240, 240) },
	Chams = { Fill = rgb(40, 40, 60), FillTransparency = 0.5, Outline = rgb(0, 0, 0), OutlineTransparency = 0 },
}

-- Team games: box color from each player's team (UseTeamColor is a look, so a theme may set it).
Themes.Team = {
	UseTeamColor = true,
	Box = { Style = "Full", Outline = true },
	Chams = { FillTransparency = 0.7, Outline = rgb(255, 255, 255), OutlineTransparency = 0.3 },
}

-- Retro: monospace text, corners, thicker bar.
Themes.Retro = {
	Box = { Style = "Corner", CornerRatio = 0.3, Color = rgb(120, 255, 160), Outline = true },
	HealthBar = { Width = 3, Full = rgb(120, 255, 160), Empty = rgb(255, 90, 90) },
	Name = { Color = rgb(200, 255, 215) },
	Distance = { Color = rgb(120, 200, 150) },
	Weapon = { Color = rgb(120, 200, 150) },
	Chams = { Fill = rgb(120, 255, 160), FillTransparency = 0.75, Outline = rgb(120, 255, 160), OutlineTransparency = 0.2 },
	Text = { Font = 3, Size = 12 },
}

-- Names in the order a UI dropdown should show them.
Themes.Order = { "Clean", "Minimal", "Classic", "HighContrast", "ColorblindSafe", "Pastel", "Night", "Daylight", "Team", "Retro" }

return Themes
