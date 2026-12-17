---
name: roblox-esp-config
description: Settings, saved configs, keybinds and profiles for a Roblox / Luau executor ESP. Covers the settings table, saving and loading configs as JSON with Color3 and Enum conversion, configs from older releases that still load, per-game profiles by PlaceId, debounced autosave, toggle and hold keybinds that ignore chat, a panic key that unloads, and wiring all of it to a UI library. Use when an ESP should remember settings, save or load configs, switch profiles per game, bind keys to features, or connect its settings to a hub UI.
---

# Roblox ESP Config

## Initial Response

If the user runs this skill on its own, with no request attached, reply only with:

> Ready. Tell me what the ESP should remember and which keys it needs, and I'll wire the config.

Otherwise, start on the request.

## Hard Rules

1. **One settings table is the source of truth.** The ESP reads it live. The UI, keybinds, themes and configs write into it, through `ESP.Configure` for anything partial.
2. **Configs are data, never code.** Use JSON through `HttpService:JSONEncode` / `JSONDecode`. Never `loadstring` a config file.
3. **Loading never breaks.** Unknown keys are ignored, missing keys keep their defaults, and wrong types are ignored. `ESP.Configure` does all three, so a config from an older release still loads.
4. **Wrap each file call.** `isfile`, `readfile`, `writefile` and `makefolder` may be missing or fail on mobile executors. Use `pcall` and fall back to defaults.
5. **Writes are rare.** Save on change with a debounce (1 to 2 seconds), or on unload. Never per frame and never per slider tick.
6. **Keybinds ignore typing.** Nothing happens while the chat or any TextBox has focus.
7. **The panic key unloads everything.** One key calls the ESP's `Unload` and leaves nothing on screen.

## Serialization

`Color3`, `EnumItem` and `Vector2` are not JSON. Convert them at the boundary, as tables with named keys only. `JSONEncode` turns a table with both array items and named keys into an array and drops the named keys.

```lua
local HttpService = game:GetService("HttpService")

local function encodeValue(v)
	local kind = typeof(v)
	if kind == "Color3" then
		return { __t = "Color3", r = math.floor(v.R * 255 + 0.5), g = math.floor(v.G * 255 + 0.5), b = math.floor(v.B * 255 + 0.5) }
	elseif kind == "EnumItem" then
		return { __t = "Enum", enum = tostring(v.EnumType), name = v.Name }
	elseif kind == "Vector2" then
		return { __t = "Vector2", x = v.X, y = v.Y }
	elseif kind == "table" then
		local out = {}
		for k, inner in v do
			out[k] = encodeValue(inner)
		end
		return out
	elseif kind == "number" or kind == "string" or kind == "boolean" then
		return v
	end
	return nil -- functions, instances: never saved
end

local function decodeValue(v)
	if type(v) ~= "table" then return v end
	if v.__t == "Color3" then return Color3.fromRGB(v.r, v.g, v.b) end
	if v.__t == "Vector2" then return Vector2.new(v.x, v.y) end
	if v.__t == "Enum" then
		local ok, item = pcall(function() return Enum[v.enum][v.name] end)
		return ok and item or nil
	end
	local out = {}
	for k, inner in v do
		out[k] = decodeValue(inner)
	end
	return out
end
```

Function-valued settings (custom flags, adapters) are never saved. They come from code. Never save `NaN` or `inf`, because they encode but the result is not valid JSON.

## Save and Load

```lua
local FOLDER = "esp"
local VERSION = 1

local function path(name) return FOLDER .. "/" .. name .. ".json" end

local function save(name)
	local data = { version = VERSION, settings = encodeValue(ESP.Settings) }
	return pcall(function()
		if not isfolder(FOLDER) then makefolder(FOLDER) end
		writefile(path(name), HttpService:JSONEncode(data))
	end)
end

local function load(name)
	local ok, data = pcall(function()
		return HttpService:JSONDecode(readfile(path(name)))
	end)
	if not ok or type(data) ~= "table" or type(data.settings) ~= "table" then
		return false
	end
	ESP.Configure(decodeValue(data.settings))  -- ignores unknown keys and wrong types
	return true
end

local function list()
	local names = {}
	local ok, files = pcall(listfiles, FOLDER)
	if ok then
		for _, file in files do
			local name = file:gsub("\\", "/"):match("([^/]+)%.json$")
			if name then names[#names + 1] = name end
		end
	end
	table.sort(names)
	return names
end
```

- The player types config names. Strip anything that is not a letter, digit, space, `-` or `_` before using a name in a path.
- The `version` field lets a later release migrate a renamed key (read the old key, write the new one) before `Configure`.

## Autosave

```lua
local dirty, lastChange = false, 0
local function markDirty() dirty, lastChange = true, os.clock() end   -- call from every UI callback

-- on the ESP's slow tick, or a 1 s timer that checks an unloaded flag
if dirty and os.clock() - lastChange > 1.5 then
	dirty = false
	save("autosave")
end
```

Save once more in `Unload`. Load `autosave` at startup, before the first frame, so the ESP never shows the defaults for a moment.

## Per-game Profiles

```lua
local profileName = "place_" .. game.PlaceId
if not load(profileName) then load("default") end
-- and save to profileName instead of autosave
```

A profile can also select the game's Adapter and a theme (roblox-esp-themes). Keep the Adapter selection in code, keyed by `PlaceId` or `GameId`. Only settings go in files.

## Keybinds

```lua
local UserInputService = game:GetService("UserInputService")

local Binds = {
	Toggle = Enum.KeyCode.RightAlt,   -- ESP on / off
	Chams = Enum.KeyCode.F4,          -- one feature
	Panic = Enum.KeyCode.End,         -- unload everything
}

connect(UserInputService.InputBegan, function(input, processed)
	if processed or UserInputService:GetFocusedTextBox() then return end   -- chat, text boxes
	local key = input.KeyCode
	if key == Binds.Toggle then
		ESP.Settings.Enabled = not ESP.Settings.Enabled
	elseif key == Binds.Chams then
		ESP.Settings.Chams.Enabled = not ESP.Settings.Chams.Enabled
	elseif key == Binds.Panic then
		ESP.Unload()
	end
end)
```

- In hold mode (shown only while held), set the value on `InputBegan` and clear it on `InputEnded` for the same key.
- One `InputBegan` connection serves all binds. Track it with the ESP's connections so unload removes it.
- To rebind from the UI, wait for the next `InputBegan` that is not `processed` and store `input.KeyCode`. `Escape` cancels. Save `KeyCode.Name` (a string) in the config and restore it with `Enum.KeyCode[name]` in a `pcall`.
- Mobile has no keyboard, so each bound action also exists as a UI toggle.
- Bind gamepad codes such as `Enum.KeyCode.ButtonL3` the same way, never a button the game uses.

## Wiring a UI

```lua
local s = ESP.Settings
local function bindToggle(section, label, tbl, key)
	section:CreateToggle({ Name = label, Default = tbl[key], Callback = function(v) tbl[key] = v; markDirty() end })
end

bindToggle(Players, "Boxes", s.Box, "Enabled")
bindToggle(Players, "Health bar", s.HealthBar, "Enabled")
bindToggle(Players, "Names", s.Name, "Enabled")
bindToggle(Players, "Distance", s.Distance, "Enabled")
bindToggle(Players, "Weapon", s.Weapon, "Enabled")
bindToggle(Visuals, "Chams", s.Chams, "Enabled")
bindToggle(Visuals, "Tracers", s.Tracer, "Enabled")
bindToggle(Filters, "Team check", s, "TeamCheck")
bindToggle(Filters, "Visible check", s.VisibleCheck, "Enabled")
bindToggle(Filters, "Fade on death", s.Fade, "OnDeath")
bindToggle(Filters, "Fade on leave", s.Fade, "OnLeave")
```

- Labels name the feature in sentence case (roblox-esp-unslop).
- After a `load` or a theme, push the settings back into the controls, or the next control change writes a stale value.
- The hub's unload saves first, then calls `ESP.Unload()`.

## Checklist

- [ ] One settings table, with partial changes through `ESP.Configure`.
- [ ] JSON only, Color3 / Enum / Vector2 encoded, functions never saved.
- [ ] Each file call in a `pcall`, defaults on failure.
- [ ] Debounced autosave, save on unload, load before the first frame.
- [ ] Config names sanitized.
- [ ] Keybinds ignore chat and text boxes, use one connection, and are tracked for unload.
- [ ] Panic key unloads everything.
- [ ] Each keybind also reachable from the UI for mobile.
