--!optimize 2
--[[
	Flags extension for the reference ESP, from roblox-esp-skills.
	Short state words right of the box, computed on the slow tick, written only when they change.
	Replace Settings.Flags.Get with the game's own states (reloading, downed...) read through the Adapter.

	ESP.Use(loadstring(game:HttpGet(url))())
]]

local Vector2_new = Vector2.new
local table_clear, table_concat = table.clear, table.concat

local function defaultFlags(t, out)
	local humanoid = t.Humanoid
	if not humanoid then
		return
	end
	if humanoid.MoveDirection.Magnitude > 0 then
		out[#out + 1] = "moving"
	end
	if humanoid.FloorMaterial == Enum.Material.Air then
		out[#out + 1] = "in air"
	end
	if humanoid.SeatPart then
		out[#out + 1] = "seated"
	end
end

local Flags = {
	Name = "flags",
	SettingsKey = "Flags",
	Settings = {
		Enabled = false,
		Color = Color3.fromRGB(190, 190, 190),
		MaxLines = 3,
		Get = defaultFlags, -- function(target, out): append strings to out
	},
}

function Flags.Attach(t, kit)
	local s = kit.Settings
	t.FlagsText = kit.NewDrawing(t, "Text", {
		Center = false,
		Outline = true,
		Font = s.Text.Font,
		Size = s.Text.Size,
		Text = "",
	}, 3)
	t.FlagsList = {}
	t.FlagsEmpty = true
end

function Flags.Refresh(t, kit)
	local s = kit.Settings.Flags
	local label = t.FlagsText
	if not s.Enabled then
		t.FlagsEmpty = true
		return
	end
	local list = t.FlagsList
	table_clear(list)
	local ok = pcall(s.Get, t, list)
	if not ok then
		table_clear(list)
	end
	for i = #list, s.MaxLines + 1, -1 do
		list[i] = nil
	end
	t.FlagsEmpty = #list == 0
	local text = kit.Settings.Text
	kit.Set(label, "Text", table_concat(list, "\n"))
	kit.Set(label, "Color", s.Color)
	kit.Set(label, "Font", text.Font)
	kit.Set(label, "Size", text.Size)
end

function Flags.Draw(t, frame, kit)
	local label = t.FlagsText
	local on = kit.Settings.Flags.Enabled and not t.FlagsEmpty
	if on then
		kit.Set(label, "Position", Vector2_new(frame.X + frame.W + frame.Edge + 2, frame.Y - frame.Edge)) -- 1 px gutter past the outline and the text's own outline
	end
	kit.Set(label, "Visible", on)
end

return Flags
