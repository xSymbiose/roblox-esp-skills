--!optimize 2
--[[
	Viewport chams extension for the reference ESP, from roblox-esp-skills.
	Designed chams in pure Luau, on every executor: the targets' bodies are cloned into a
	full-screen ViewportFrame whose camera copies the game camera every frame. A ViewportFrame is
	GUI, so the clones draw over the world (through walls), styled with materials (Neon, a
	ForceField rim shell, flat), two colors split by height, animated patterns generated in Luau
	(lava, waves, lightning, nebula, stars, ice cells) that flow across the body, and opacity fades.
	chams-themes.lua has ready looks.

	Two modes:
	- "Shared" (default): one ViewportFrame for every target, clones in a WorldModel moved with one
	  BulkMoveTo per frame, off-screen targets out of it. ~0.1 ms per target on screen (9 targets:
	  2.9 ms against 2.1 ms without chams). Colors are per body part: the two-tone split falls
	  between parts, the gradient steps part by part.
	- "PerTarget": a ViewportFrame per target with a UIGradient fitted to its box, so the split
	  and the gradient cut through the body at any height, pixel exact. Each frame is a separate
	  full-screen render: keep PerTargetMax at 1 or 2.

	Alignment: a full-screen ViewportFrame (ScreenGui IgnoreGuiInset = true) whose camera
	copies Camera.CFrame and FieldOfView puts the clones on the same pixels as the real body,
	within the 1 px anti-aliased rim a Highlight adds.

	No depth against the world: a viewport cannot be cut by walls. Visible / hidden colors come
	from the core's visible check (whole target), or use split-chams.lua (per part, Highlight).

	ESP.Use(loadstring(game:HttpGet(url))())
	ESP.Configure(Themes.Lava)   -- chams-themes.lua
]]

local WorldToViewportPoint = Instance.new("Camera").WorldToViewportPoint -- the same method on every Camera
local Color3_fromRGB = Color3.fromRGB
local ColorSequence_new, ColorSequenceKeypoint_new = ColorSequence.new, ColorSequenceKeypoint.new
local Vector2_new = Vector2.new
local math_min, math_clamp = math.min, math.clamp
local table_sort, table_clear = table.sort, table.clear
local os_clock = os.clock

local ViewportChams = {
	Name = "viewport-chams",
	SettingsKey = "ViewportChams",
	Settings = {
		Enabled = false,
		Mode = "Shared", -- "Shared": one viewport, fixed cost. "PerTarget": exact split, one viewport each
		MaxTargets = 40, -- Shared: nearest first. The render cost is fixed; each target adds one CFrame
		-- write per part per frame while on screen. 10 left the 11th and 12th player of a server bare
		PerTargetMax = 2, -- PerTarget: nearest first; each is a full-screen render (~1.35 ms)
		MaxDistance = math.huge, -- studs: every player by default. Set it (for example 20) to limit chams to near ones
		Material = "Neon", -- "Neon", "ForceField" (bright rim shell), "SmoothPlastic", "Glass"
		Lighting = "Flat", -- "Flat": pure colors. "Shaded": the viewport's light gives volume
		Style = "TwoTone", -- "Solid", "TwoTone" (hard split), "Gradient" (top to bottom), "Flow" (animated)
		Color = Color3_fromRGB(255, 150, 40), -- top, or the only color
		Second = Color3_fromRGB(40, 140, 255), -- bottom
		Split = 0.45, -- TwoTone: fraction of the height, from the top, where the colors meet
		FlowSpeed = 0.35, -- Flow: color cycles per second
		UseVisibility = false, -- swap to the colors below while the core's visible check says hidden
		HiddenColor = Color3_fromRGB(235, 70, 70),
		HiddenSecond = Color3_fromRGB(120, 30, 30),
		Opacity = 0.9,
		-- Level of detail by box height on screen. EditableImages have no mipmaps: a fine pattern on
		-- a small target shimmers. Below PatternMinHeight the pattern stays with tiles 1.5x to 3x
		-- larger (less detail, less shimmer); below FlatBelow (off by default), flat colors
		PatternMinHeight = 90, -- px
		FlatBelow = 0, -- px: 0 keeps the pattern at every distance (the default: a flat far target reads
		-- as having no chams). Set 16 to 24 for flat colors on tiny targets, if they shimmer
		Accessories = true, -- hats, hair, worn items
		Tools = true, -- held tools
		Pattern = "Marble", -- generated in Luau: "Marble", "Waves", "Veins", "Clouds", "Stars", "Cells",
		-- "Rings", "Stripes", "Plasma", "Flames", "Circuit", "Scales", "Caustics", or "" (none)
		Texture = "", -- or a tileable rbxassetid of your own, used instead of Pattern
		TextureStuds = 3, -- tile size in studs
		TextureSpeed = Vector2_new(0.4, 1.2), -- studs per second the pattern flows (U, V)
		Layers = 2, -- 1 or 2: a second, larger copy of the pattern flows the other way, so it churns
		SecondLayerOpacity = 0.5,
		SmallPartsMinHeight = 40, -- px: on targets shorter than this, parts under 0.8 stud (hands, feet,
		-- small accessories) are not rendered: each part costs ~0.2 ms of render, and at that size
		-- they are a pixel or two. 0 = always render every part
		PoseFullHeight = 80, -- px: targets this tall or more update their pose every frame; smaller ones
		-- every 2nd frame (half this height: every 3rd). 0 = every target every frame
		-- a thin line around the silhouette: a Highlight on the real character, filled flat and drawn
		-- under the viewport, so only its rim outside the body shows (about 1 px)
		-- one connected skin: the pattern and the gradient run across the whole body as one surface,
		-- instead of starting over on each part (see "One connected skin" below)
		Skin = true,
		-- hides the real character's covered parts while its chams show (LocalTransparencyModifier,
		-- this client only): far away the engine draws a lower detail level of each mesh, whose edge
		-- no clone matches, so a rim of the avatar's own colors showed (pink hair around a gold
		-- head). Not while Outline is on: a Highlight draws nothing around hidden parts
		HideReal = true,
		Outline = { Enabled = false, Color = Color3_fromRGB(0, 0, 0), Transparency = 0 },
		TimeScale = 1, -- animation speed of every look: 0.25 is slow motion (recordings), 0 freezes it
		AnimationRate = 60, -- pattern and flow updates per second (30 halves the writes)
	},
}

--------------------------------------------------------------------------------
-- Patterns: grayscale, tileable, generated once into an EditableImage in the background.
-- Tinted by the part colors (Shared) or the UIGradient (PerTarget): one pattern serves every theme.
--------------------------------------------------------------------------------

local AssetService = (cloneref or function(o)
	return o
end)(game:GetService("AssetService"))

local PATTERN_SIZE = 256 -- finer steps when a MeshPart's copy scrolls by whole texture pixels
local PERIOD = 8 -- noise cells across the tile: integer, so the tile wraps without a seam
local patterns = {} -- name -> EditableImage, or false while generating
local patternFailed = {} -- name -> true where the image could not be created

-- px, py: the noise period in cells on each axis. A generator that samples the noise at a scale k
-- covers k * PERIOD cells across the tile, so it passes px = k * PERIOD: the tile then wraps exactly
-- (sampled at 0.5 or 1.5 with the default period, the tile ended mid-period: a line at every edge)
local function hash(x, y, px, py)
	x, y = x % (px or PERIOD), y % (py or px or PERIOD)
	local h = math.sin(x * 127.1 + y * 311.7) * 43758.5453
	return h - math.floor(h)
end

local function noise(x, y, px, py)
	local ix, iy = math.floor(x), math.floor(y)
	local fx, fy = x - ix, y - iy
	fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
	local a, b = hash(ix, iy, px, py), hash(ix + 1, iy, px, py)
	local c, d = hash(ix, iy + 1, px, py), hash(ix + 1, iy + 1, px, py)
	local top = a + (b - a) * fx
	return top + (c + (d - c) * fx - top) * fy
end

local function fbm(x, y, octaves, px, py)
	px = px or PERIOD
	py = py or px
	local sum, amplitude = 0, 0.5
	for _ = 1, octaves do
		sum += amplitude * noise(x, y, px, py)
		x, y = x * 2 % (px * 64), y * 2 % (py * 64)
		amplitude *= 0.5
	end
	return sum
end

-- each returns a brightness 0..1 for tile coordinates u, v in 0..PERIOD
local Generators = {
	Marble = function(u, v) -- warped bands: lava, gold, marble
		local w = fbm(u + fbm(u, v, 4) * 2, v + fbm(v, u, 4) * 2, 4)
		return math.abs(math.sin(w * 9)) ^ 4
	end,
	Waves = function(u, v) -- flowing water lines
		local w = fbm(u * 0.5, v * 0.5, 3, PERIOD * 0.5)
		return 0.5 + 0.5 * math.sin((v + w * 3) * math.pi * 2 / PERIOD * 6)
	end,
	Veins = function(u, v) -- lightning: thin bright ridges on dark
		local n = fbm(u, v, 5)
		return math.clamp(1 - math.abs(n - 0.5) * 18, 0, 1) ^ 2
	end,
	Clouds = function(u, v) -- soft nebula
		return fbm(u + fbm(u * 1.5, v * 1.5, 3, PERIOD * 1.5) * 1.6, v, 5)
	end,
	Stars = function(u, v) -- a contrasted nebula and scattered stars of varied size
		local cloud = fbm(u + fbm(u * 1.5, v * 1.5, 3, PERIOD * 1.5) * 1.6, v, 4)
		local base = 0.18 + math.clamp((cloud - 0.25) * 1.7, 0, 1) ^ 1.1 * 0.72
		-- stars on a 32 x 32 grid of the tile, with their own hash that wraps at 32 (the noise hash
		-- wraps at 8 and would line the stars up in a regular lattice)
		local cells = PERIOD * 4
		local cx, cy = math.floor(u * 4), math.floor(v * 4)
		local function starHash(x, y, k)
			local h = math.sin((x % cells) * 12.9898 + (y % cells) * 78.233 + k * 37.719) * 43758.5453
			return h - math.floor(h)
		end
		local star = 0
		if starHash(cx, cy, 0) > 0.78 then
			local px, py = starHash(cx, cy, 1) * 0.6 + 0.2, starHash(cx, cy, 2) * 0.6 + 0.2
			local fx, fy = u * 4 - cx - px, v * 4 - cy - py
			local radius = 0.09 + starHash(cx, cy, 3) * 0.16
			star = math.clamp(1 - math.sqrt(fx * fx + fy * fy) / radius, 0, 1) ^ 1.5
		end
		return math.min(base + star, 1)
	end,
	Caustics = function(u, v) -- bright veins over a colored body (not black between them): arcane, energy
		local n = fbm(u + fbm(v, u, 3) * 0.8, v, 5)
		local ridge = math.clamp(1 - math.abs(n - 0.5) * 9, 0, 1) ^ 3
		return 0.32 + 0.68 * ridge
	end,
	Cells = function(u, v) -- ice, crystal, scales
		local best = 9
		local ix, iy = math.floor(u), math.floor(v)
		for oy = -1, 1 do
			for ox = -1, 1 do
				local cx, cy = ix + ox, iy + oy
				local px, py = cx + hash(cx, cy), cy + hash(cy + 11, cx + 5)
				local dx, dy = u - px, v - py
				best = math.min(best, dx * dx + dy * dy)
			end
		end
		return math.clamp(math.sqrt(best) * 1.4, 0, 1)
	end,
	Rings = function(u, v) -- ripples around the tile's center, warped: sonar, hypnosis, shockwaves
		local w = fbm(u, v, 3)
		-- distance on the wrapped tile, so the rings continue across the seam
		local dx, dy = math.abs(u - PERIOD / 2), math.abs(v - PERIOD / 2)
		dx, dy = math.min(dx, PERIOD - dx), math.min(dy, PERIOD - dy)
		return 0.5 + 0.5 * math.sin((math.sqrt(dx * dx + dy * dy) + w * 1.5) * 3)
	end,
	Stripes = function(u, v) -- diagonal bands with a soft edge: hazard, candy, scanner
		local t = (u + v) / PERIOD * 4 -- 4 bands across the tile, so it still wraps
		local f = t - math.floor(t)
		return math.clamp((math.abs(f - 0.5) - 0.18) * 5, 0, 1)
	end,
	Plasma = function(u, v) -- interfering sine waves: retro plasma, rainbow oil
		local a = math.pi * 2 / PERIOD
		-- every term repeats over the tile: no seam
		local value = math.sin(u * a * 2) + math.sin(v * a * 3) + math.sin((u + v) * a * 2) + math.sin((u - v) * a)
		return 0.5 + 0.5 * math.sin(value * math.pi * 1.5) -- bands from the sum: full contrast
	end,
	Flames = function(u, v) -- noise stretched vertically, bright at the bottom of each tile: fire tongues
		local n = fbm(u * 1.5, v * 0.5, 4, PERIOD * 1.5, PERIOD * 0.5)
		local rise = 0.5 + 0.5 * math.cos(v / PERIOD * math.pi * 2) -- periodic: no seam where the tile wraps
		return math.clamp(n * 1.6 * (0.35 + rise) - 0.25, 0, 1)
	end,
	Circuit = function(u, v) -- a grid of thin traces with nodes: tech, cyber
		local fu, fv = u - math.floor(u), v - math.floor(v)
		local trace = if hash(math.floor(u), math.floor(v)) > 0.5 then math.abs(fu - 0.5) else math.abs(fv - 0.5)
		local node = math.sqrt((fu - 0.5) ^ 2 + (fv - 0.5) ^ 2)
		return math.max(math.clamp(1 - trace * 14, 0, 1), math.clamp(1 - node * 6, 0, 1)) * 0.9 + 0.05
	end,
	Scales = function(u, v) -- overlapping round scales: dragon, snake, armor
		local row = math.floor(v * 2)
		local x = u * 2 + (row % 2) * 0.5
		local fx, fy = x - math.floor(x) - 0.5, v * 2 - row
		local d = math.sqrt(fx * fx + fy * fy)
		return math.clamp(1 - d * 1.2, 0, 1) ^ 0.7
	end,
}

local function pattern(name)
	local image = patterns[name]
	if image ~= nil then
		return image or nil
	end
	local generator = Generators[name]
	if not generator then
		return nil
	end
	patterns[name] = false
	task.spawn(function()
		local n = PATTERN_SIZE
		local data = buffer.create(n * n * 4)
		for y = 0, n - 1 do
			for x = 0, n - 1 do
				local value = math.floor(math.clamp(generator(x / n * PERIOD, y / n * PERIOD), 0, 1) * 255 + 0.5)
				local o = (y * n + x) * 4
				buffer.writeu8(data, o, value)
				buffer.writeu8(data, o + 1, value)
				buffer.writeu8(data, o + 2, value)
				buffer.writeu8(data, o + 3, 255)
			end
			if y % 16 == 15 then
				task.wait() -- spread the generation over frames: no hitch
			end
		end
		local ok, created = pcall(AssetService.CreateEditableImage, AssetService, { Size = Vector2_new(n, n) })
		if ok and created then
			created:WritePixelsBuffer(Vector2.zero, Vector2_new(n, n), data)
			patterns[name] = created
		else
			patternFailed[name] = true
		end
	end)
	return nil
end

local Materials = {
	Neon = Enum.Material.Neon,
	ForceField = Enum.Material.ForceField,
	SmoothPlastic = Enum.Material.SmoothPlastic,
	Glass = Enum.Material.Glass,
}
local FACES = Enum.NormalId:GetEnumItems()

local scroll = {} -- pattern name -> { X, Y, LastX, LastY }: one motion shared by all its copies
local tinted = {} -- "name|r,g,b" -> { Image, Base, Out, Name }: colored copies for MeshParts

-- A MeshPart shows an image through TextureContent (its UVs), and does not tint it (-- Color has no effect on the texture), and Texture children do not render on it. So MeshParts
-- get a colored copy of the pattern. Colors are rounded to 1/8 per channel to share copies.
local function tintedPattern(name, color)
	local gray = patterns[name]
	if not gray then
		return nil
	end
	local r8, g8, b8 = math.floor(color.R * 8 + 0.5), math.floor(color.G * 8 + 0.5), math.floor(color.B * 8 + 0.5)
	local key = name .. "|" .. r8 .. "," .. g8 .. "," .. b8
	local entry = tinted[key]
	if entry then
		return entry.Image
	end
	local n = PATTERN_SIZE
	local source = gray:ReadPixelsBuffer(Vector2.zero, Vector2_new(n, n))
	local base = buffer.create(n * n * 4)
	local rf, gf, bf = r8 / 8, g8 / 8, b8 / 8
	for i = 0, n * n - 1 do
		local o = i * 4
		local v = buffer.readu8(source, o)
		buffer.writeu8(base, o, math.floor(v * rf + 0.5))
		buffer.writeu8(base, o + 1, math.floor(v * gf + 0.5))
		buffer.writeu8(base, o + 2, math.floor(v * bf + 0.5))
		buffer.writeu8(base, o + 3, 255)
	end
	local ok, image = pcall(AssetService.CreateEditableImage, AssetService, { Size = Vector2_new(n, n) })
	if not ok or not image then
		return nil
	end
	image:WritePixelsBuffer(Vector2.zero, Vector2_new(n, n), base)
	tinted[key] = { Image = image, Base = base, Out = buffer.create(n * n * 4), Name = name, Key = key }
	return image
end

local function shiftInto(image, base, out, sx, sy)
	local n = PATTERN_SIZE
	local row = n * 4
	for y = 0, n - 1 do
		local from = ((y + sy) % n) * row
		local to = y * row
		buffer.copy(out, to, base, from + sx * 4, (n - sx) * 4)
		if sx > 0 then
			buffer.copy(out, to + (n - sx) * 4, base, from, sx * 4)
		end
	end
	image:WritePixelsBuffer(Vector2.zero, Vector2_new(n, n), out)
end

-- The pattern images themselves scroll: every surface that shows them moves, meshes included.
-- One row copy pass and one WritePixelsBuffer per image per frame, whatever the number of parts.
local function scrollPattern(name, dx, dy)
	local image = patterns[name]
	if not image then
		return
	end
	local n = PATTERN_SIZE
	local state = scroll[name]
	if not state then
		state = { X = 0, Y = 0 }
		scroll[name] = state
	end
	state.X = (state.X + dx) % n
	state.Y = (state.Y + dy) % n
	local sx, sy = math.floor(state.X), math.floor(state.Y)
	if sx == state.LastX and sy == state.LastY then
		return -- under a pixel of movement: nothing to write
	end
	state.LastX, state.LastY = sx, sy
	-- the gray image stays still: Part faces move it smoothly with Texture offsets (whole-pixel
	-- steps on a slow axis read as a vibration). Only the colored copies for MeshParts, which
	-- cannot offset a texture, scroll their pixels
	for _, entry in tinted do
		if entry.Name == name then
			shiftInto(entry.Image, entry.Base, entry.Out, sx, sy)
		end
	end
end

--------------------------------------------------------------------------------
-- The classic R6 head. Its SpecialMesh (MeshType Head) takes no Texture and "scales in a non
-- standard manner" (DataModelMesh docs), and an avatar's own mesh cannot be loaded into an
-- EditableMesh (only assets owned by or shared with the game or the player). So the shape is
-- rebuilt: a surface of revolution with elliptical rounded edges, fitted against the real
-- head's silhouette (lossless capture, front view): within 1 px all around.
--------------------------------------------------------------------------------

local CLASSIC_HEAD_SIZE = Vector3.new(1.213, 1.225, 1.213) -- at Scale 1.25 on a 2 x 1 x 1 Head part
local CORNER_X, CORNER_Y = 0.30, 0.26 -- edge rounding, fraction of the unit mesh (radius 0.5, height 1)
local headTemplate = nil -- MeshPart, nil while building, false if this client cannot build meshes
local headGeometry = nil -- the same mesh's vertices and faces, for the skin

local function buildClassicHead()
	headTemplate = nil
	task.spawn(function()
		local ok, result = pcall(function()
			local mesh = AssetService:CreateEditableMesh()
			local segments, steps = 48, 10
			local profile = { { 0, 0.5 } }
			for i = 0, steps do
				local a = math.pi / 2 * (1 - i / steps)
				profile[#profile + 1] = { 0.5 - CORNER_X + CORNER_X * math.cos(a), 0.5 - CORNER_Y + CORNER_Y * math.sin(a) }
			end
			for i = 0, steps do
				local a = -math.pi / 2 * (i / steps)
				profile[#profile + 1] = { 0.5 - CORNER_X + CORNER_X * math.cos(a), -0.5 + CORNER_Y + CORNER_Y * math.sin(a) }
			end
			profile[#profile + 1] = { 0, -0.5 }
			-- UVs by real surface length, one tile per 3 studs like the body's Textures, so the
			-- pattern has the same density on the head (UVs past 1 repeat the image)
			local tile = 3
			local around = math.pi * CLASSIC_HEAD_SIZE.X / tile
			local along, lengths = 0, { 0 }
			for j = 2, #profile do
				local dx, dy = profile[j][1] - profile[j - 1][1], profile[j][2] - profile[j - 1][2]
				along += math.sqrt(dx * dx + dy * dy) * CLASSIC_HEAD_SIZE.Y
				lengths[j] = along
			end
			local vertices, uvs = {}, {}
			for j, point in profile do
				vertices[j], uvs[j] = {}, {}
				for i = 0, segments do -- segments + 1 columns: the UV seam gets its own column
					local a = i / segments * math.pi * 2
					vertices[j][i] = if i == segments then vertices[j][0]
						else mesh:AddVertex(Vector3.new(point[1] * math.cos(a), point[2], point[1] * math.sin(a)))
					uvs[j][i] = mesh:AddUV(Vector2.new(i / segments * around, lengths[j] / tile))
				end
			end
			for j = 1, #profile - 1 do
				for i = 0, segments - 1 do
					local a, b = vertices[j][i], vertices[j][i + 1]
					local c, d = vertices[j + 1][i], vertices[j + 1][i + 1]
					local ua, ub, uc, ud = uvs[j][i], uvs[j][i + 1], uvs[j + 1][i], uvs[j + 1][i + 1]
					if a ~= b then -- the poles collapse a column: skip the degenerate triangle
						for _, face in { { a, b, c, ua, ub, uc }, { a, c, b, ua, uc, ub } } do
							local id = mesh:AddTriangle(face[1], face[2], face[3])
							mesh:SetFaceUVs(id, { face[4], face[5], face[6] })
						end
					end
					if c ~= d then
						for _, face in { { b, d, c, ub, ud, uc }, { b, c, d, ub, uc, ud } } do
							local id = mesh:AddTriangle(face[1], face[2], face[3])
							mesh:SetFaceUVs(id, { face[4], face[5], face[6] })
						end
					end
				end
			end
			local part = AssetService:CreateMeshPartAsync(Content.fromObject(mesh))
			headGeometry = mesh
			return part
		end)
		headTemplate = if ok and result then result else false
	end)
end

--------------------------------------------------------------------------------
-- File meshes (hats, hair, R6 packages): a SpecialMesh takes no pattern, but
-- AssetService:CreateMeshPartAsync accepts the same MeshId (an avatar's hat loaded in
-- 0.33 s on the client) and gives a MeshPart with the exact shape and its UVs, which takes the
-- pattern through TextureContent. Loaded once per MeshId, in the background.
--
-- Placement: a SpecialMesh draws its mesh around the mesh's own origin, a MeshPart around the
-- center of its bounding box (the hat sat inside the head, its brim left uncovered).
-- The origin-to-center offset comes from the mesh's vertices (CreateEditableMeshAsync); the clone
-- goes at part.CFrame * (center * Scale + Offset). Where the vertices cannot be read (asset
-- permissions), the clone keeps the SpecialMesh: exact shape and place, flat color.
--------------------------------------------------------------------------------

local meshParts = {} -- MeshId -> MeshPart template, false while loading, true when it failed

local function fileMesh(meshId)
	local cached = meshParts[meshId]
	if cached ~= nil then
		return cached
	end
	meshParts[meshId] = false
	task.spawn(function()
		local content = Content.fromUri(meshId)
		local okMesh, editable = pcall(AssetService.CreateEditableMeshAsync, AssetService, content)
		if not okMesh or not editable then
			meshParts[meshId] = true
			return
		end
		local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
		for _, vertex in editable:GetVertices() do
			local p = editable:GetPosition(vertex)
			low, high = low:Min(p), high:Max(p)
		end
		editable:Destroy()
		local ok, part = pcall(AssetService.CreateMeshPartAsync, AssetService, content)
		if ok and part then
			part:SetAttribute("EspCenter", (low + high) * 0.5) -- mesh-space center of the bounds
			meshParts[meshId] = part
		else
			meshParts[meshId] = true
		end
	end)
	return false
end

--------------------------------------------------------------------------------
-- One connected skin. Each part maps the pattern through its own UVs, so the pattern starts over
-- at every limb and the body reads as separate pieces moving on their own. A skin rebuilds each
-- clone as a mesh whose UVs are one projection in the character's rest pose (faces toward the
-- front or back from X and Y, sides from Z and Y, tops from X and Z), and whose vertex colors
-- carry the gradient by height across the whole body. Vertex colors multiply the texture, so
-- every target shares the one white copy of the pattern: no colored copies per part.
-- Built once per character in the background; the plain clones show until it is ready.
--------------------------------------------------------------------------------

local SKIN_BANDS = 12 -- vertex color steps from head to feet: Flow rewrites these, not the vertices
local WHITE = Color3.new(1, 1, 1)
local hiddenReal = setmetatable({}, { __mode = "k" }) -- real parts this extension hid

local function hideReal(t, hide)
	if t.VPClones then
		for _, entry in t.VPClones do
			local part = entry.Part
			if hide and not entry.Mesh then -- a kept SpecialMesh is not an exact copy: leave it
				hiddenReal[part] = true
				part.LocalTransparencyModifier = 1
			elseif hiddenReal[part] then
				hiddenReal[part] = nil
				part.LocalTransparencyModifier = 0
			end
		end
	end
	t.VPRealHidden = hide or nil
end
local geometry = {} -- MeshId -> { Positions, Faces, Center, Size }, false while loading, true if unreadable

local function readGeometry(editable)
	local positions, faces = {}, {}
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, vertex in editable:GetVertices() do
		local p = editable:GetPosition(vertex)
		positions[vertex] = p
		low, high = low:Min(p), high:Max(p)
	end
	for _, face in editable:GetFaces() do
		local v = editable:GetFaceVertices(face)
		local normals = nil
		local ok, ids = pcall(editable.GetFaceNormals, editable, face)
		if ok and ids and #ids == 3 then
			normals = { editable:GetNormal(ids[1]), editable:GetNormal(ids[2]), editable:GetNormal(ids[3]) }
		end
		faces[#faces + 1] = { v[1], v[2], v[3], normals }
	end
	return { Positions = positions, Faces = faces, Center = (low + high) * 0.5, Size = high - low }
end

-- yields: called from the skin builder only
local function meshGeometry(key, content)
	while geometry[key] == false do
		task.wait()
	end
	if geometry[key] ~= nil then
		return geometry[key]
	end
	geometry[key] = false
	local ok, editable = pcall(AssetService.CreateEditableMeshAsync, AssetService, content)
	if ok and editable then
		local okRead, geo = pcall(readGeometry, editable)
		editable:Destroy()
		geometry[key] = if okRead then geo else true
	else
		geometry[key] = true
	end
	return geometry[key]
end

local function boxGeometry(size)
	local half = size * 0.5
	local positions, faces = {}, {}
	for _, n in { Vector3.xAxis, -Vector3.xAxis, Vector3.yAxis, -Vector3.yAxis, Vector3.zAxis, -Vector3.zAxis } do
		local a = if math.abs(n.X) > 0.5 then Vector3.yAxis else Vector3.xAxis
		local b = n:Cross(a)
		local c, A, B = n * half, a * half, b * half
		local i = #positions
		positions[i + 1], positions[i + 2] = c - A - B, c + A - B
		positions[i + 3], positions[i + 4] = c + A + B, c - A + B
		local normals = { n, n, n }
		faces[#faces + 1] = { i + 1, i + 2, i + 3, normals }
		faces[#faces + 1] = { i + 1, i + 3, i + 4, normals }
	end
	return { Positions = positions, Faces = faces, Center = Vector3.zero, Size = size }
end

-- each part's place in the rest pose, in the root's space: the joints without their animation,
-- so the projection is the same whatever pose the character is in when it is built
local function restPose(character, root)
	local links = {}
	for _, joint in character:GetDescendants() do
		if joint:IsA("JointInstance") and joint.Part0 and joint.Part1 then
			local a, b = joint.Part0, joint.Part1
			links[a] = links[a] or {}
			links[b] = links[b] or {}
			local cf = joint.C0 * joint.C1:Inverse()
			table.insert(links[a], { b, cf })
			table.insert(links[b], { a, cf:Inverse() })
		end
	end
	local rest, queue, head = { [root] = CFrame.identity }, { root }, 1
	while queue[head] do
		local part = queue[head]
		head += 1
		for _, link in links[part] or {} do
			if not rest[link[1]] then
				rest[link[1]] = rest[part] * link[2]
				queue[#queue + 1] = link[1]
			end
		end
	end
	return function(part)
		return rest[part] or root.CFrame:ToObjectSpace(part.CFrame)
	end
end

-- yields. One skinned MeshPart for one clone, or nil where its mesh cannot be read
local function skinFor(source, restCF, studs, topY, bottomY)
	local geo, origin, scale, shift = nil, Vector3.zero, Vector3.one, Vector3.zero
	if source.Kind == "Box" then
		geo = boxGeometry(source.Size)
	elseif source.Kind == "Head" then
		geo = if headGeometry then readGeometry(headGeometry) else nil
		if geo then
			origin, scale = geo.Center, source.Size / geo.Size
		end
	else
		geo = meshGeometry(source.Key, source.Content)
		if type(geo) ~= "table" then
			return nil
		end
		if source.Kind == "Mesh" then -- a MeshPart: its mesh is centered on its bounds and fills Size
			origin, scale = geo.Center, source.Size / geo.Size
		else -- a FileMesh: around the mesh's own origin, times Scale, plus Offset
			scale, shift = source.Scale, source.Offset
		end
	end
	if not geo then
		return nil
	end
	local mesh = AssetService:CreateEditableMesh()
	local ids, chars = {}, {}
	for vertex, p in geo.Positions do
		local lp = (p - origin) * scale + shift
		ids[vertex] = mesh:AddVertex(lp)
		chars[vertex] = restCF * lp
	end
	local colorIds, bands, bandOf = {}, {}, {}
	for i = 1, SKIN_BANDS do
		colorIds[i] = mesh:AddColor(WHITE, 1)
		bands[i] = { Height = (i - 1) / (SKIN_BANDS - 1) }
	end
	local span = math.max(topY - bottomY, 0.1)
	-- the part unwrapped around its center: the front (facing -Z, the character's front) keeps the
	-- body's X and Y, so the pattern runs across the torso, arms and legs, and each side, the top
	-- and the bottom continue from the front's edge, so they meet it with no jump. A box wraps
	-- around its edges. A round part (heads, hats, hair) meets the front where its normals turn
	-- 45 degrees, which only a mirrored fold matches; on a box that fold reads as an ink blot. The
	-- one seam left is at the back, where the two sides meet
	local cLow, cHigh = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, p in chars do
		cLow, cHigh = cLow:Min(p), cHigh:Max(p)
	end
	local cc, half = (cLow + cHigh) * 0.5, (cHigh - cLow) * 0.5
	local frontZ = cc.Z - half.Z
	local fold = if source.Round then -1 else 1
	local uvs = { {}, {}, {}, {}, {}, {} } -- front, right, back, left, top, bottom
	local function uvFor(vertex, side)
		local id = uvs[side][vertex]
		if not id then
			local p = chars[vertex]
			local depth = p.Z - frontZ -- distance behind the front plane
			local uv
			if side == 1 then
				uv = Vector2_new(p.X, -p.Y)
			elseif side == 2 then
				uv = Vector2_new(cc.X + half.X + fold * depth, -p.Y)
			elseif side == 3 then
				uv = Vector2_new(if source.Round then p.X - half.Z * 2 else (cc.X + half.X) * 2 + half.Z * 2 - p.X, -p.Y)
			elseif side == 4 then
				uv = Vector2_new(cc.X - half.X - fold * depth, -p.Y)
			elseif side == 5 then
				uv = Vector2_new(p.X, -(cc.Y + half.Y) - fold * depth)
			else
				uv = Vector2_new(p.X, -(cc.Y - half.Y) + fold * depth)
			end
			id = mesh:AddUV(uv / studs)
			uvs[side][vertex] = id
		end
		return id
	end
	local function colorFor(vertex)
		local id = bandOf[vertex]
		if not id then
			local k = math_clamp((topY - chars[vertex].Y) / span, 0, 1)
			id = colorIds[math.floor(k * (SKIN_BANDS - 1) + 0.5) + 1]
			bandOf[vertex] = id
		end
		return id
	end
	for _, face in geo.Faces do
		local a, b, c = face[1], face[2], face[3]
		local pa = chars[a]
		local n = (chars[b] - pa):Cross(chars[c] - pa)
		local ax, ay, az = math.abs(n.X), math.abs(n.Y), math.abs(n.Z)
		-- a side, top or bottom only when it nearly faces that way: a bevel along a mesh's edge
		-- (R15 torsos and arms) follows the front it leans from, which it meets; as a bottom or a side
		-- it showed a band or a line of mismatched pattern. Round parts keep the 45 degree turn their
		-- mirrored fold is made for
		local lean = if source.Round then 1 else 2
		local side = if ay > lean * math.max(ax, az) then (if n.Y > 0 then 5 else 6)
			elseif ax <= lean * az then (if n.Z < 0 then 1 else 3)
			else (if n.X > 0 then 2 else 4)
		local id = mesh:AddTriangle(ids[a], ids[b], ids[c])
		mesh:SetFaceUVs(id, { uvFor(a, side), uvFor(b, side), uvFor(c, side) })
		mesh:SetFaceColors(id, { colorFor(a), colorFor(b), colorFor(c) })
		local normals = face[4]
		if normals then
			local list = {}
			for i = 1, 3 do
				local v = normals[i] / scale -- the inverse transpose of the scale keeps normals right
				list[i] = mesh:AddNormal(if v.Magnitude > 1e-6 then v.Unit else Vector3.yAxis)
			end
			mesh:SetFaceNormals(id, list)
		end
	end
	local ok, part = pcall(AssetService.CreateMeshPartAsync, AssetService, Content.fromObject(mesh),
		{ CollisionFidelity = Enum.CollisionFidelity.Box })
	if not ok or not part then
		mesh:Destroy()
		return nil
	end
	part.Size = part.MeshSize
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
	part.Color = WHITE
	-- a MeshPart made from an EditableMesh keeps the mesh's own origin (it is not centered on its
	-- bounds): the vertices are already in the part's space, so the clone goes at the part's CFrame
	return { Part = part, Mesh = mesh, ColorIds = colorIds, Bands = bands, Colors = {}, Rotate = nil }
end

local holder, shared, sharedCamera
local pixelsPerStudAtOne = 500 -- screen pixels per stud at 1 stud of depth: ViewportSize.Y / (2 tan(FOV / 2))
local ranked = {}

local function ensureHolder(kit)
	if holder and holder.Parent then
		return holder
	end
	holder = Instance.new("ScreenGui")
	holder.Name = "esp_viewports"
	holder.IgnoreGuiInset = true -- the viewport covers the same pixels as Drawing and the 3D view
	holder.ResetOnSpawn = false
	holder.DisplayOrder = -2
	holder.Parent = kit.Folder.Parent
	return holder
end

local function newViewport(kit)
	local frame = Instance.new("ViewportFrame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Ambient = Color3.new(1, 1, 1)
	local camera = Instance.new("Camera")
	camera.Parent = frame
	frame.CurrentCamera = camera -- esp-lint-ignore ESP-CODE-03 the viewport's own camera, not Workspace.CurrentCamera
	frame.Parent = ensureHolder(kit)
	return frame, camera
end

-- Clones live in a WorldModel inside the viewport and move with one WorldModel:BulkMoveTo per
-- frame. With 9 targets on screen (173 parts): 9.3 ms per frame with a CFrame write per part,
-- 2.9 ms with BulkMoveTo. The cost of a moved part is engine side, not Lua, and BulkMoveTo is the
-- engine's path for moving many parts at once.
local function newWorld(frame)
	local world = Instance.new("WorldModel")
	world.Parent = frame
	return world
end

local sharedWorld
local function ensureShared(kit)
	if not shared then
		shared, sharedCamera = newViewport(kit)
		sharedWorld = newWorld(shared)
	end
	return sharedWorld
end

local bulkParts, bulkCFrames = {}, {} -- reused every frame: no table per frame

local function loadingAny()
	for _, state in meshParts do
		if state == false then
			return true
		end
	end
	return false
end

local function byDistance(a, b)
	return a.Distance < b.Distance
end

local function twoTone(top, bottom, split)
	local a = math_clamp(split, 0.01, 0.98)
	return ColorSequence_new({
		ColorSequenceKeypoint_new(0, top),
		ColorSequenceKeypoint_new(a, top),
		ColorSequenceKeypoint_new(a + 0.01, bottom),
		ColorSequenceKeypoint_new(1, bottom),
	})
end

local function destroySkins(t)
	if t.VPClones then
		for _, entry in t.VPClones do
			if entry.Skin then
				entry.Skin.Mesh:Destroy()
				entry.Skin = nil
			end
		end
	end
end

local function destroyView(t)
	hideReal(t, false)
	destroySkins(t)
	t.VPSkinFor = nil
	if t.VPOutline then
		t.VPOutline:Destroy()
		t.VPOutline = nil
	end
	if t.VPHolder then
		t.VPHolder:Destroy() -- the target's Model in the shared viewport, or its own ViewportFrame
	end
	t.VPHolder, t.VPOwn, t.VPCamera, t.VPGradient, t.VPClones, t.VPFor, t.VPMode = nil, nil, nil, nil, nil, nil, nil
	t.VPReady, t.VPSkinDone = nil, nil
	t.VPWorld, t.VPBulkParts, t.VPBulkCFrames = nil, nil, nil
	t.VPStyleKey, t.VPGradientKey, t.VPShownState = nil, nil, nil
end

-- Shared: a Model inside the shared viewport. PerTarget: the target's own viewport and gradient.
local function makeView(t, kit, s)
	if s.Mode == "PerTarget" then
		local frame, camera = newViewport(kit)
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = 90 -- top to bottom
		gradient.Parent = frame
		t.VPHolder, t.VPOwn, t.VPCamera, t.VPGradient = frame, frame, camera, gradient
		t.VPWorld = newWorld(frame)
		t.VPBulkParts, t.VPBulkCFrames = {}, {}
	else
		local model = Instance.new("Model")
		model.Parent = ensureShared(kit)
		t.VPHolder = model
	end
	t.VPMode = s.Mode
end

-- clones of the body for one character: made on bind, never per frame
local function buildClones(t, s)
	hideReal(t, false)
	destroySkins(t)
	if t.VPClones then
		for _, entry in t.VPClones do
			entry.Clone:Destroy()
		end
	end
	local clones = {}
	local character, root = t.Character, t.Root
	local corners = t.ExtCorners
	local topY = if corners then corners[8].Y else 2.5
	local bottomY = if corners then corners[1].Y else -3
	if character then
		for _, part in character:GetDescendants() do
			local worn = part:IsA("BasePart") and part.Parent ~= character
			local keep = not worn
			if worn then
				if part:FindFirstAncestorWhichIsA("Accessory") then
					keep = s.Accessories
				elseif part:FindFirstAncestorWhichIsA("Tool") then
					keep = s.Tools
				end
			end
			if part:IsA("BasePart") and part ~= root and part.Transparency < 1 and keep then
				local clone = part:Clone()
				clone:ClearAllChildren()
				for _, child in part:GetChildren() do
					if child:IsA("DataModelMesh") then
						local mesh = child:Clone()
						if mesh:IsA("SpecialMesh") then
							mesh.TextureId = "" -- the chams look, not the avatar's texture
						end
						mesh.Parent = clone
					end
				end
				if clone:IsA("MeshPart") then
					clone.TextureID = ""
				end
				clone.Anchored = true
				clone.CanCollide = false
				-- height fraction of the part's center, 0 at the head's top, 1 at the feet
				local y = root.CFrame:PointToObjectSpace(part.Position).Y
				local height = math_clamp((topY - y) / math.max(topY - bottomY, 0.1), 0, 1)
				-- per kind of part (see the skill's "Heads and Meshes" table): MeshParts clone as they are,
				-- the classic head becomes the fitted mesh, simple SpecialMesh shapes become Part shapes,
				-- file meshes keep their exact shape and take color only
				local mesh = clone:FindFirstChildOfClass("SpecialMesh")
				local rotate = nil
				local source = nil -- what the skin rebuilds this clone from
				local round = worn or part.Name == "Head" -- hats, hair and heads unwrap with a mirrored fold
				if part:IsA("MeshPart") and part.MeshId ~= "" then
					source = { Kind = "Mesh", Key = part.MeshId, Content = part.MeshContent, Size = part.Size, Round = round }
				elseif not mesh and part:IsA("Part") and part.Shape == Enum.PartType.Block then
					source = { Kind = "Box", Size = part.Size }
				end
				if mesh and mesh.MeshType == Enum.MeshType.Head then
					local scale = mesh.Scale / 1.25 -- the fit was made at the default Scale 1.25
					if headTemplate then
						clone:Destroy()
						clone = headTemplate:Clone() -- the fitted classic head, UV mapped
						clone.Size = CLASSIC_HEAD_SIZE * scale
						clone.Anchored = true
						clone.CanCollide = false
						mesh = nil
						source = { Kind = "Head", Size = clone.Size, Round = true }
					else
						-- fallback while the template builds, or where meshes cannot be built:
						-- an upright cylinder of the same size (flat top: not exact)
						mesh:Destroy()
						mesh = nil
						clone.Shape = Enum.PartType.Cylinder -- a Part cylinder's axis is X: turn it upright
						local size = CLASSIC_HEAD_SIZE * scale
						clone.Size = Vector3.new(size.Y, size.X, size.Z)
						rotate = CFrame.Angles(0, 0, math.pi / 2)
						if headTemplate == nil then
							t.VPHeadPending = true -- rebuild the clones once the template is ready
						end
					end
				elseif mesh and mesh.MeshType == Enum.MeshType.FileMesh and mesh.MeshId ~= "" then
					local fileId = mesh.MeshId
					local template = fileMesh(fileId)
					if typeof(template) == "Instance" then
						local scale, offset = mesh.Scale, mesh.Offset
						local center = template:GetAttribute("EspCenter") or Vector3.zero
						clone:Destroy()
						clone = template:Clone() -- the exact mesh, UV mapped
						clone.Size = template.MeshSize * scale -- a FileMesh scales from the mesh's own size
						clone.Anchored = true
						clone.CanCollide = false
						mesh = nil
						source = { Kind = "File", Key = fileId, Content = Content.fromUri(fileId), Scale = scale, Offset = offset, Round = true }
						-- the MeshPart is centered on its bounds: move it back to where the SpecialMesh draws
						local shift = center * scale + offset
						if shift.Magnitude > 1e-4 then
							rotate = CFrame.new(shift)
						end
					elseif template == false then
						t.VPHeadPending = true -- still loading: rebuild the clones when it is ready
					end
				elseif mesh and (mesh.MeshType == Enum.MeshType.Sphere or mesh.MeshType == Enum.MeshType.Brick
					or mesh.MeshType == Enum.MeshType.Cylinder) then
					-- simple shapes: the matching Part shape takes Textures (docs: these scale with Size)
					local kind = mesh.MeshType
					local size = part.Size * mesh.Scale
					mesh:Destroy()
					mesh = nil
					if kind == Enum.MeshType.Sphere then
						clone.Shape = Enum.PartType.Ball
					elseif kind == Enum.MeshType.Cylinder then
						clone.Shape = Enum.PartType.Cylinder
					end
					clone.Size = size
					if kind == Enum.MeshType.Brick then
						source = { Kind = "Box", Size = size }
					end
				end
				clone.Parent = t.VPWorld or t.VPHolder
				clones[#clones + 1] = {
					Clone = clone,
					Part = part,
					Textures = {},
					Height = height,
					Mesh = mesh ~= nil, -- other meshes (hats, file meshes): steady color, no texture
					MeshPart = clone:IsA("MeshPart"), -- textured through TextureContent (UVs), tinted copies
					Rotate = rotate,
					Source = source,
					Small = part.Size.Magnitude < 0.8, -- hands, feet, small accessories
				}
			end
		end
	end
	t.VPClones = clones
	t.VPFor = character
	t.VPStyleKey = nil
	t.VPDetail = nil -- new clones are all parented: re-apply the small-parts level of detail
end

-- the part's color in Shared mode, from its height and the style
local function partColor(s, entry, top, bottom, now)
	local style = s.Style
	if style == "Solid" then
		return top
	elseif style == "TwoTone" then
		return if entry.Height < s.Split then top else bottom
	elseif style == "Flow" then
		local k = 0.5 + 0.5 * math.sin((entry.Height - now * s.FlowSpeed) * math.pi * 2)
		return top:Lerp(bottom, k)
	end
	return top:Lerp(bottom, entry.Height)
end

-- per part color and opacity: on the slow tick, and per frame while a pattern or a flow animates.
-- Writes only what changed.
local function colorPass(t, s, now)
	local hidden = s.UseVisibility and not t.IsVisible
	local top = if hidden then s.HiddenColor else s.Color
	local bottom = if hidden then s.HiddenSecond else s.Second
	local perTarget = t.VPMode == "PerTarget"
	local alpha = t.AppliedAlpha or 1
	-- color: per part in Shared (textures tinted the same), the gradient in PerTarget.
	-- the target's height on screen, from its distance and the camera's FOV, so the level of detail
	-- works where no box is drawn
	local height = if t.Distance > 0 then 5.5 * pixelsPerStudAtOne / t.Distance else math.huge
	local lod = height < s.FlatBelow
	-- coarse tiers for far targets: 1, 1.5, 2 or 3 times the tile size
	local coarse = if height >= s.PatternMinHeight then 1
		elseif height >= s.PatternMinHeight * 0.66 then 1.5
		elseif height >= s.PatternMinHeight * 0.4 then 2
		else 3
	if t.VPLod ~= lod then
		t.VPLod = lod
		for _, entry in t.VPClones do
			entry.Color, entry.Alpha = nil, nil -- rewrite every part for the new level of detail
		end
	end
	if t.VPCoarse ~= coarse then
		t.VPCoarse = coarse
		for _, entry in t.VPClones do
			for _, item in entry.Textures do
				local studs = s.TextureStuds * coarse * (if item.Layer == 1 then 1 else 1.7)
				item.Texture.StudsPerTileU, item.Texture.StudsPerTileV = studs, studs
			end
		end
	end
	local patterned = (s.Texture ~= "" or s.Pattern ~= "") and not lod
	for _, entry in t.VPClones do
		local skin = entry.Skin
		if skin then -- one white pattern for every part, the gradient in the vertex colors
			local image = if patterned and s.Texture == "" then tintedPattern(s.Pattern, WHITE) else nil
			if skin.Image ~= image then
				skin.Image = image
				entry.Clone.TextureContent = if image then Content.fromObject(image) else Content.none
			end
			local colors = skin.Colors
			for i, band in skin.Bands do
				local c = if perTarget then WHITE else partColor(s, band, top, bottom, now)
				if colors[i] ~= c then
					colors[i] = c
					skin.Mesh:SetColor(skin.ColorIds[i], c)
				end
			end
		end
		local color = if perTarget then Color3.new(1, 1, 1) else partColor(s, entry, top, bottom, now)
		if entry.Mesh and patterned then
			-- file meshes (hats) take no pattern: a steady, slightly darker shade keeps them apart from
			-- the head without blinking (a brightness pulse there reads as flicker)
			color = Color3.new(color.R * 0.8, color.G * 0.8, color.B * 0.8)
		end
		local clone = entry.Clone
		if not skin and entry.Color ~= color then
			entry.Color = color
			clone.Color = color
			for _, item in entry.Textures do
				item.Texture.Color3 = color
			end
			if entry.MeshPart then
				if patterned and s.Texture == "" then
					local image = tintedPattern(s.Pattern, if perTarget then Color3.new(1, 1, 1) else color)
					if image then
						clone.TextureContent = Content.fromObject(image)
					else
						entry.Color = nil -- the pattern is still generating: try again
					end
				else
					clone.TextureContent = Content.none
				end
			end
		end
		-- clones stay opaque: semi-transparent parts go through the engine's transparency sort,
		-- which drops some faces' Textures depending on the view angle (a leg face
		-- flickered between textured and plain as the camera moved). Opacity is the viewport's
		-- ImageTransparency; per-part transparency is used only while a target fades out
		if not perTarget and entry.Alpha ~= alpha then
			entry.Alpha = alpha
			local fading = alpha < 0.999
			clone.Transparency = if fading then 1 - alpha else 0
			for _, item in entry.Textures do
				item.Texture.Transparency = if lod then 1
					elseif item.Layer == 1 then (if fading then 1 - alpha else 0)
					else 1 - s.SecondLayerOpacity * alpha
			end
		end
	end
end

local function applyLook(t, s, now)
	local hidden = s.UseVisibility and not t.IsVisible
	local top = if hidden then s.HiddenColor else s.Color
	local bottom = if hidden then s.HiddenSecond else s.Second
	local material = Materials[s.Material] or Enum.Material.Neon
	local image = if s.Texture == "" and s.Pattern ~= "" then pattern(s.Pattern) else nil
	local waiting = s.Texture == "" and s.Pattern ~= "" and image == nil
	local perTarget = t.VPMode == "PerTarget"
	local alpha = t.AppliedAlpha or 1

	-- structure: material and textures, rebuilt only when they change
	local key = tostring(material) .. s.Texture .. s.Pattern .. tostring(image ~= nil) .. s.TextureStuds .. s.Layers
	if t.VPStyleKey ~= key then
		if not waiting then
			t.VPStyleKey = key -- while a pattern generates, try again on the next tick
		end
		t.VPCoarse = nil -- new Textures start at the base tile size: re-apply the far tiers
		for _, entry in t.VPClones do
			entry.Clone.Material = material
			entry.Color, entry.Alpha = nil, nil -- new textures: tint and opacity are written again below
			for _, item in entry.Textures do
				item.Texture:Destroy()
			end
			table_clear(entry.Textures)
			entry.Back, entry.Front = nil, nil
			-- a SpecialMesh (the classic R6 head, file meshes) maps a Texture badly: its
			-- rounded sides came out as black bands. Those parts take a steady color instead
			if (s.Texture ~= "" or image) and not entry.Mesh and not entry.MeshPart then
				for layer = 1, math_clamp(s.Layers, 1, 2) do
					-- layer 2: 1.7x larger, half transparent, flowing the other way
					do
						local studs = if layer == 1 then s.TextureStuds else s.TextureStuds * 1.7
						for _, face in FACES do
							local texture = Instance.new("Texture")
							if image then
								texture.ColorMapContent = Content.fromObject(image)
							else
								texture.Texture = s.Texture
							end
							texture.Face = face
							texture.StudsPerTileU, texture.StudsPerTileV = studs, studs
							texture.Parent = entry.Clone
							entry.Textures[#entry.Textures + 1] = { Texture = texture, Layer = layer }
							if layer == 1 then
								entry.Front = entry.Front or {}
								entry.Front[#entry.Front + 1] = texture
							end
							if layer == 2 then
								entry.Back = entry.Back or {}
								entry.Back[#entry.Back + 1] = texture
							end
						end
					end
				end
			end
		end
	end

	colorPass(t, s, now)
	if perTarget then
		local frame = t.VPOwn
		frame.LightColor = if s.Lighting == "Flat" then Color3.new(0, 0, 0) else Color3.fromRGB(140, 140, 140)
		frame.ImageTransparency = 1 - s.Opacity * alpha
		local gradientKey = s.Style .. tostring(top) .. tostring(bottom) .. s.Split
		if t.VPGradientKey ~= gradientKey then
			t.VPGradientKey = gradientKey
			local gradient = t.VPGradient
			if s.Style == "Solid" then
				gradient.Color = ColorSequence_new(top)
			elseif s.Style == "TwoTone" then
				gradient.Color = twoTone(top, bottom, s.Split)
			else
				gradient.Color = ColorSequence_new(top, bottom)
			end
		end
	end
end

-- esp-lint: slow (Frame runs it at the core's slow rate)
-- Per-target looks: ViewportChams.SetLook(playerOrModel, preset) gives one target its own look
-- (a preset from chams-themes.lua, or any table of ViewportChams fields); the rest use the settings.
-- Mode, Lighting and Opacity stay global (one shared viewport).
local looks = setmetatable({}, { __mode = "k" }) -- Player or Model -> fields
local activePatterns = {} -- pattern name -> the look that animates it this tick

function ViewportChams.SetLook(key, preset)
	looks[key] = if type(preset) == "table" then (preset.ViewportChams or preset) else nil
end

function ViewportChams.ClearLooks()
	table_clear(looks)
end

-- the settings this target uses: the global ones, or a copy with its own look laid over them
local function lookFor(t, s)
	local fields = looks[t.Player or t.Model]
	if not fields then
		t.VPLook = nil
		return s
	end
	local merged = t.VPLook or {}
	for key, value in s do
		merged[key] = value
	end
	for key, value in fields do
		merged[key] = value
	end
	t.VPLook = merged
	return merged
end

-- yields in its own thread: skins every clone of the target, then swaps them in at once
local function buildSkin(t, s)
	local clones, character, root = t.VPClones, t.Character, t.Root
	local corners = t.ExtCorners
	local topY = if corners then corners[8].Y else 2.5
	local bottomY = if corners then corners[1].Y else -3
	local studs, material = s.TextureStuds, Materials[s.Material] or Enum.Material.Neon
	task.spawn(function()
		local rest = restPose(character, root)
		local built = {}
		for i, entry in clones do
			if entry.Source then
				local ok, result = pcall(skinFor, entry.Source, rest(entry.Part), studs, topY, bottomY)
				if ok and result then
					built[i] = result
				end
			end
			if t.VPClones ~= clones then -- rebuilt or removed meanwhile
				for _, b in built do
					b.Part:Destroy()
					b.Mesh:Destroy()
				end
				return
			end
		end
		for i, b in built do
			local entry = clones[i]
			local old = entry.Clone
			b.Part.Material = material
			b.Part.Parent = old.Parent
			old:Destroy()
			if entry.Skin then
				entry.Skin.Mesh:Destroy()
			end
			for _, item in entry.Textures do
				item.Texture:Destroy()
			end
			table_clear(entry.Textures)
			entry.Clone, entry.Rotate, entry.Skin = b.Part, b.Rotate, b
			entry.Front, entry.Back, entry.Mesh, entry.MeshPart = nil, nil, false, true
			entry.LastCF, entry.Color, entry.Alpha = nil, nil, nil
		end
		t.VPSkinDone = clones
	end)
end

local function rank(kit, now)
	local s = kit.Settings.ViewportChams
	table_clear(ranked)
	table_clear(activePatterns)
	for _, t in kit.Targets do
		if t.Active and t.Root and t.Character and t.Distance <= s.MaxDistance then
			ranked[#ranked + 1] = t
		end
	end
	table_sort(ranked, byDistance)
	local cap = if s.Mode == "PerTarget" then s.PerTargetMax else s.MaxTargets
	local keep = {}
	for i = 1, math_min(#ranked, cap) do
		local t = ranked[i]
		keep[t] = true
		if t.VPHolder and t.VPMode ~= s.Mode then
			destroyView(t) -- the mode changed: rebuild in the other kind of viewport
		end
		if not t.VPHolder then
			makeView(t, kit, s)
		end
		if t.VPHeadPending and headTemplate ~= nil and not loadingAny() then
			t.VPHeadPending = false
			t.VPFor = nil -- the classic head template is ready (or failed): rebuild with it
		end
		local ls = lookFor(t, s)
		if t.VPFor ~= t.Character then
			buildClones(t, ls)
		end
		applyLook(t, ls, now)
		if ls.Skin and ls.Pattern ~= "" and ls.Texture == "" and t.VPClones then
			local key = ls.Pattern .. ls.TextureStuds .. ls.Material
			if t.VPSkinFor ~= t.VPClones or t.VPSkinKey ~= key then
				t.VPSkinFor, t.VPSkinKey = t.VPClones, key
				buildSkin(t, ls)
			end
		end
		if ls.Pattern ~= "" and ls.Texture == "" then
			activePatterns[ls.Pattern] = ls
		end
		-- shown only once its look is complete: the pattern generated and the skin built, so a
		-- target never flashes in plain colors first
		local patterned = ls.Pattern ~= "" and ls.Texture == ""
		local image = patterns[ls.Pattern]
		local generated = (image ~= nil and image ~= false) or patternFailed[ls.Pattern] or not Generators[ls.Pattern]
		t.VPReady = not patterned or (generated and (not ls.Skin or t.VPSkinDone == t.VPClones))
		local outline = ls.Outline
		if outline and outline.Enabled then
			local h = t.VPOutline
			if not h then
				h = Instance.new("Highlight") -- esp-lint-ignore ESP-CODE-05 one per ranked target, capped by MaxTargets
				-- a solid fill under the viewport: the real body stays drawn for the outline, and its
				-- face and part edges would show through the chams' opacity as lines across the look
				h.FillTransparency = 0
				h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				h.Parent = kit.Folder
				t.VPOutline = h
				t.VPShownState = nil -- re-apply the visibility below on the next frame
			end
			h.OutlineColor = outline.Color
			h.OutlineTransparency = outline.Transparency
			h.FillColor = ls.Second
		elseif t.VPOutline then
			t.VPOutline:Destroy()
			t.VPOutline = nil
		end
	end
	for _, t in kit.Targets do
		if t.VPHolder and not keep[t] then
			destroyView(t)
		end
	end
	if shared then
		shared.LightColor = if s.Lighting == "Flat" then Color3.new(0, 0, 0) else Color3.fromRGB(140, 140, 140)
		shared.ImageTransparency = 1 - s.Opacity -- the whole viewport, so every clone stays opaque
	end
end

local slowClock, animClock, animRealClock = 0, 0, 0
local animTime, lastReal = 0, os_clock()
local frameCounter = 0
local headStarted = false
function ViewportChams.Frame(kit)
	local s = kit.Settings.ViewportChams
	if not s.Enabled then
		if slowClock ~= 0 then
			slowClock = 0
			for _, t in kit.Targets do
				destroyView(t)
			end
		end
		return
	end
	if not headStarted then
		headStarted = true
		buildClassicHead()
	end
	-- animation time: real time times TimeScale (slow motion for previews and recordings)
	local real = os_clock()
	animTime += math_min(real - lastReal, 0.1) * s.TimeScale
	lastReal = real
	local now = animTime
	if real - slowClock >= 1 / kit.Settings.SlowRate then
		slowClock = real
		rank(kit, now)
	end

	local camera = kit.Camera()
	local camCF, fov = camera.CFrame, camera.FieldOfView
	pixelsPerStudAtOne = camera.ViewportSize.Y / (2 * math.tan(math.rad(fov) * 0.5))
	if sharedCamera then
		sharedCamera.CFrame = camCF
		sharedCamera.FieldOfView = fov
	end

	-- animation at AnimationRate: the pattern image scrolls, layer 2 offsets and flow colors move
	local animate = real - animRealClock >= 1 / s.AnimationRate -- the update rate stays in real time
	local animDt = now - animClock
	if animate then
		animClock, animRealClock = now, real
		for name, look in activePatterns do -- every pattern in use, at its look's speed
			local pixelsPerStud = PATTERN_SIZE / look.TextureStuds
			scrollPattern(name, look.TextureSpeed.X * pixelsPerStud * animDt, look.TextureSpeed.Y * pixelsPerStud * animDt)
		end
	end

	local viewportX, viewportY = camera.ViewportSize.X, camera.ViewportSize.Y
	frameCounter += 1
	for _, t in kit.Targets do
		local holderObject = t.VPHolder
		if holderObject then
			-- independent of the box: chams show on every ranked target that is alive or fading,
			-- whatever the ESP's own MaxDistance or box state.
			-- Frustum culling: a ViewportFrame renders everything parented to it, on screen or not.
			-- 12 targets, 7 off screen: 18.5 ms per frame with them, 6.65 ms without.
			-- A target leaves the viewport when its body is outside the screen plus its own size
			local root = t.Root
			local on = t.Active and t.VPReady and root ~= nil and root.Parent ~= nil
			local every = 1
			if on then
				local p = WorldToViewportPoint(camera, root.Position)
				if p.Z <= 0 then
					on = p.Z > -4 -- the root just behind the camera: the body can still be in view
				else
					local bodyHeight = 5.5 * pixelsPerStudAtOne / p.Z -- the body's height on screen, px
					t.VPBodyHeight = bodyHeight
					on = p.X > -bodyHeight and p.X < viewportX + bodyHeight
						and p.Y > -bodyHeight and p.Y < viewportY + bodyHeight
					-- Pose level of detail: the render cost is the parts that move (6.1 ms
					-- with poses updating, 2.2 ms with the same poses). A small target's pose updates
					-- every 2nd or 3rd frame, phased per target; the lag is under a pixel at that size
					every = if bodyHeight >= s.PoseFullHeight then 1 elseif bodyHeight >= s.PoseFullHeight * 0.5 then 2 else 3
				end
			end
			local detail = true
			if on and t.VPBodyHeight then
				detail = t.VPBodyHeight >= s.SmallPartsMinHeight
			end
			if t.VPDetail ~= detail then
				t.VPDetail = detail
				for _, entry in t.VPClones do
					if entry.Small then
						entry.Clone.Parent = if detail then (t.VPWorld or holderObject) else nil
					end
				end
			end
			t.VPPhase = t.VPPhase or math.random(0, 5)
			local poseNow = (frameCounter + t.VPPhase) % every == 0
			if on then
				if t.VPCamera then
					t.VPCamera.CFrame = camCF
					t.VPCamera.FieldOfView = fov
				end
				for _, entry in t.VPClones do
					local rotate = entry.Rotate
					local partCF = entry.Part.CFrame
					-- moved parts only: an idle player's parts cost nothing (the render cost is per moved part)
					if poseNow and (detail or not entry.Small) and partCF ~= entry.LastCF then
						entry.LastCF = partCF
						local cf = if rotate then partCF * rotate else partCF
						if t.VPWorld then
							local list = t.VPBulkParts
							list[#list + 1] = entry.Clone
							t.VPBulkCFrames[#list] = cf
						else
							bulkParts[#bulkParts + 1] = entry.Clone
							bulkCFrames[#bulkParts] = cf
						end
					end
					local back, front = entry.Back, entry.Front
					if animate and (back or front) then
						local speed = (t.VPLook or s).TextureSpeed
						if front then -- the first layer flows with sub-pixel offsets: smooth at any speed
							local u, v = now * speed.X, now * speed.Y
							for i = 1, #front do
								front[i].OffsetStudsU, front[i].OffsetStudsV = u, v
							end
						end
						if back then -- the second layer flows the other way, slower
							local backU, backV = -now * speed.Y * 0.6, -now * speed.X * 0.6
							for i = 1, #back do
								back[i].OffsetStudsU, back[i].OffsetStudsV = backU, backV
							end
						end
					end
				end
				-- colors move only in the Flow style; every other look is recolored on the slow tick
				local ls = t.VPLook or s
				if animate and ls.Style == "Flow" and t.VPMode == "Shared" then
					colorPass(t, ls, now)
				end
				-- PerTarget: the gradient spans the box rows
				local rect, gradient = t.VPRect, t.VPGradient
				if rect and gradient then
					gradient.Scale = rect[2] / viewportY
					local center = rect[1] / viewportY - 0.5
					local flow = if s.Style == "Flow" then (now * s.FlowSpeed) % 1 * rect[2] / viewportY else 0
					gradient.Offset = Vector2_new(0, center + flow)
				end
			end
			local look = t.VPLook or s
			local hide = on and look.HideReal and not (look.Outline and look.Outline.Enabled) or false
			if (t.VPRealHidden or false) ~= hide then
				hideReal(t, hide)
			end
			if t.VPShownState ~= on then
				t.VPShownState = on
				local h = t.VPOutline
				if h then -- one Highlight per adornee: release the character while hidden
					h.Adornee = if on then t.Character else nil
					h.Enabled = on
				end
				if t.VPOwn then
					t.VPOwn.Visible = on
				else
					holderObject.Parent = if on then sharedWorld else nil
				end
			end
			local own = t.VPBulkParts
			if own and #own > 0 then -- PerTarget: one move for this target's world
				t.VPWorld:BulkMoveTo(own, t.VPBulkCFrames, Enum.BulkMoveMode.FireCFrameChanged)
				table_clear(own)
				table_clear(t.VPBulkCFrames)
			end
		end
	end
	if #bulkParts > 0 then -- Shared: one move for every target's clones
		sharedWorld:BulkMoveTo(bulkParts, bulkCFrames, Enum.BulkMoveMode.FireCFrameChanged)
		table_clear(bulkParts)
		table_clear(bulkCFrames)
	end
end

-- per target on screen: the box rows the PerTarget gradient spans
function ViewportChams.Draw(t, frame, kit)
	local s = kit.Settings.ViewportChams
	if not s.Enabled or s.Mode ~= "PerTarget" then
		return -- only the PerTarget gradient needs the box rows
	end
	local rect = t.VPRect or {}
	rect[1], rect[2] = frame.Y + frame.H * 0.5, frame.H
	t.VPRect = rect
end

function ViewportChams.Bind(t)
	if t.VPOutline and t.VPShownState then
		t.VPOutline.Adornee = t.Character -- the outline follows the new character
	end
	t.VPFor = nil -- clones are rebuilt for the new character on the next slow tick
end

function ViewportChams.Remove(t)
	destroyView(t)
end

function ViewportChams.Unload()
	for name, image in patterns do
		if image then
			image:Destroy()
		end
		patterns[name] = nil
	end
	for _, entry in tinted do
		entry.Image:Destroy()
	end
	table_clear(tinted)
	table_clear(scroll)
	table_clear(geometry)
	headGeometry = nil
	for part in hiddenReal do
		part.LocalTransparencyModifier = 0
	end
	table_clear(hiddenReal)
	if holder then
		holder:Destroy()
		holder = nil
	end
	shared, sharedCamera, sharedWorld = nil, nil, nil
	table_clear(bulkParts)
	table_clear(bulkCFrames)
	if headTemplate then
		headTemplate:Destroy()
	end
	headTemplate, headStarted = nil, false
	for id, part in meshParts do
		if typeof(part) == "Instance" then
			part:Destroy()
		end
		meshParts[id] = nil
	end
end

return ViewportChams
