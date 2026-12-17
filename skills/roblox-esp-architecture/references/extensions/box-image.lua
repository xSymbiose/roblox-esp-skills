--!optimize 2
--[[
	Box image extension for the reference ESP, from roblox-esp-skills.
	An image drawn inside each target's 2D box, with the executor's Drawing "Image" (its Data is
	the raw bytes of a PNG or JPEG; measured on Potassium: PNG transparency kept).

	Source, one of:
	- "Avatar": each player's own headshot, from Roblox's thumbnail service, fetched once per
	  player in the background and cached (models keep the shared image, or none)
	- a file in the executor's workspace folder ("esp/logo.png", read with readfile)
	- an http(s) URL (read with game:HttpGet)
	- base64 of an image (decoded with crypt.base64decode)

	Mode "Fill" stretches the image to the box; "Fit" keeps its proportions, centered in the box
	(PNG sizes are read from the file header; other formats fill). The image sits inside the
	inline stroke, never over it: the box stays pixel exact.

	ESP.Use(loadstring(game:HttpGet(url))())
	ESP.Configure({ BoxImage = { Enabled = true, Source = "Avatar", Mode = "Fit", Opacity = 0.85 } })
]]

local cloneref = cloneref or function(object)
	return object
end
local HttpService = cloneref(game:GetService("HttpService"))

local Vector2_new = Vector2.new
local math_floor, math_max, math_min = math.floor, math.max, math.min

local BoxImage = {
	Name = "box-image",
	SettingsKey = "BoxImage",
	Settings = {
		Enabled = false,
		Source = "Avatar", -- "Avatar", a workspace file path, an http(s) URL, or base64
		Mode = "Fit", -- "Fit": keep the image's proportions inside the box. "Fill": stretch to the box
		Opacity = 0.9,
		Padding = 1, -- px between the inline stroke and the image
		Rounding = 0, -- corner radius in px (Drawing Image.Rounding)
		MinHeight = 24, -- px: no image on boxes shorter than this (it would be a few pixels)
		MaxAvatarLoads = 2, -- avatar downloads running at once
	},
}

--------------------------------------------------------------------------------
-- Image data: loaded once per source, in the background
--------------------------------------------------------------------------------

local sources = {} -- source string -> { Data, Width, Height } or false while loading, true when failed
local avatars = {} -- UserId -> same
local loadingAvatars = 0

-- PNG width and height from the IHDR chunk (bytes 17 to 24, big endian); nil for other formats
local function pngSize(data)
	if #data < 24 or data:sub(2, 4) ~= "PNG" then
		return nil
	end
	local function u32(i)
		local a, b, c, d = data:byte(i, i + 3)
		return ((a * 256 + b) * 256 + c) * 256 + d
	end
	return u32(17), u32(21)
end

local function entryFor(data)
	local w, h = pngSize(data)
	return { Data = data, Width = w, Height = h }
end

local function readSource(source)
	if source:match("^https?://") then
		-- selene: allow(incorrect_standard_library_use) -- HttpGet is an executor method on game
		return game:HttpGet(source)
	end
	if isfile and isfile(source) then
		return readfile(source)
	end
	local decode = (crypt and crypt.base64decode) or base64_decode
	if decode and #source > 64 and source:match("^[%w%+/=%s]+$") then
		return decode(source)
	end
	return nil
end

local function sourceImage(source)
	local cached = sources[source]
	if cached ~= nil then
		return cached
	end
	sources[source] = false
	task.spawn(function()
		local ok, data = pcall(readSource, source)
		sources[source] = if ok and type(data) == "string" and #data > 0 then entryFor(data) else true
	end)
	return false
end

local function avatarImage(userId, limit)
	local cached = avatars[userId]
	if cached ~= nil or loadingAvatars >= limit then
		return cached or false
	end
	avatars[userId] = false
	loadingAvatars += 1
	task.spawn(function()
		local ok, data = pcall(function()
			local url = "https://thumbnails.roblox.com/v1/users/avatar-headshot?userIds=" .. userId
				.. "&size=150x150&format=Png&isCircular=false"
			-- selene: allow(incorrect_standard_library_use) -- HttpGet is an executor method on game
			local reply = HttpService:JSONDecode(game:HttpGet(url))
			local imageUrl = reply and reply.data and reply.data[1] and reply.data[1].imageUrl
			-- selene: allow(incorrect_standard_library_use)
			return imageUrl and game:HttpGet(imageUrl)
		end)
		avatars[userId] = if ok and type(data) == "string" and #data > 0 then entryFor(data) else true
		loadingAvatars -= 1
	end)
	return false
end

--------------------------------------------------------------------------------
-- Hooks
--------------------------------------------------------------------------------

function BoxImage.Attach(t, kit)
	-- ZIndex 0: under the outline (1) and the inline (2), like the box fill
	t.BoxImage = kit.NewDrawing(t, "Image", {}, 0)
	t.BoxImageData = nil
end

-- the image for this target, resolved on the slow tick (loads are started here, never per frame)
function BoxImage.Refresh(t, kit)
	local s = kit.Settings.BoxImage
	if not s.Enabled then
		return
	end
	local entry
	if s.Source == "Avatar" then
		entry = if t.Player then avatarImage(t.Player.UserId, s.MaxAvatarLoads) else nil
	elseif s.Source ~= "" then
		entry = sourceImage(s.Source)
	end
	entry = if type(entry) == "table" then entry else nil
	if t.BoxImageEntry ~= entry then
		t.BoxImageEntry = entry
		if entry then
			kit.Set(t.BoxImage, "Data", entry.Data) -- the same string for every target: no copy
		end
	end
	kit.Set(t.BoxImage, "Rounding", s.Rounding)
end

function BoxImage.Draw(t, frame, kit)
	local s = kit.Settings.BoxImage
	local image = t.BoxImage
	local entry = t.BoxImageEntry
	local on = s.Enabled and entry ~= nil and frame.H >= s.MinHeight
	if not on then
		if not t.BoxImageOff then -- hide once; a disabled image costs nothing per frame after that
			t.BoxImageOff = true
			kit.Set(image, "Visible", false)
		end
		return
	end
	t.BoxImageOff = false

	-- inside the inline stroke: the inline's inner pixel is (inline - 1) / 2 past the rect's edge
	local inline = kit.StrokeWidths()
	local inset = (inline - 1) / 2 + 1 + s.Padding
	local x, y = frame.X + inset, frame.Y + inset
	local w, h = math_max(frame.W - inset * 2, 1), math_max(frame.H - inset * 2, 1)
	if s.Mode == "Fit" and entry.Width and entry.Height and entry.Height > 0 then
		local scale = math_min(w / entry.Width, h / entry.Height)
		local fw, fh = math_floor(entry.Width * scale + 0.5), math_floor(entry.Height * scale + 0.5)
		x += math_floor((w - fw) / 2)
		y += math_floor((h - fh) / 2)
		w, h = fw, fh
	end
	local set = kit.Set
	set(image, "Position", Vector2_new(x, y))
	set(image, "Size", Vector2_new(w, h))
	set(image, "Transparency", s.Opacity * frame.Alpha) -- Drawing Transparency is opacity
	set(image, "Visible", true)
end

function BoxImage.Unload()
	table.clear(sources)
	table.clear(avatars)
	loadingAvatars = 0
end

return BoxImage
