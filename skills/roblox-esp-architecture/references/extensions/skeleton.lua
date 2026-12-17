--!optimize 2
--[[
	Skeleton extension for the reference ESP, from roblox-esp-skills.
	Bones join real joint points (part ends), not part centers: an R6 arm hangs from the
	shoulder instead of a flat line through the torso. Points are resolved on bind; per frame,
	each point is projected once and shared by the bones that use it.

	ESP.Use(loadstring(game:HttpGet(url))())
]]

-- a point is { part name, height fraction }: 0.5 is the top of the part, -0.5 the bottom
local R15 = {
	{ { "Head", 0 }, { "UpperTorso", 0.5 } },
	{ { "UpperTorso", 0.5 }, { "LowerTorso", -0.5 } },
	{ { "UpperTorso", 0.5 }, { "LeftUpperArm", 0.5 } }, { { "LeftUpperArm", 0.5 }, { "LeftLowerArm", 0.5 } },
	{ { "LeftLowerArm", 0.5 }, { "LeftHand", -0.5 } },
	{ { "UpperTorso", 0.5 }, { "RightUpperArm", 0.5 } }, { { "RightUpperArm", 0.5 }, { "RightLowerArm", 0.5 } },
	{ { "RightLowerArm", 0.5 }, { "RightHand", -0.5 } },
	{ { "LowerTorso", -0.5 }, { "LeftUpperLeg", 0.5 } }, { { "LeftUpperLeg", 0.5 }, { "LeftLowerLeg", 0.5 } },
	{ { "LeftLowerLeg", 0.5 }, { "LeftFoot", -0.5 } },
	{ { "LowerTorso", -0.5 }, { "RightUpperLeg", 0.5 } }, { { "RightUpperLeg", 0.5 }, { "RightLowerLeg", 0.5 } },
	{ { "RightLowerLeg", 0.5 }, { "RightFoot", -0.5 } },
}
local R6 = {
	{ { "Head", 0 }, { "Torso", 0.5 } },
	{ { "Torso", 0.5 }, { "Torso", -0.5 } },
	{ { "Torso", 0.5 }, { "Left Arm", 0.4 } }, { { "Left Arm", 0.4 }, { "Left Arm", -0.5 } },
	{ { "Torso", 0.5 }, { "Right Arm", 0.4 } }, { { "Right Arm", 0.4 }, { "Right Arm", -0.5 } },
	{ { "Torso", -0.5 }, { "Left Leg", 0.5 } }, { { "Left Leg", 0.5 }, { "Left Leg", -0.5 } },
	{ { "Torso", -0.5 }, { "Right Leg", 0.5 } }, { { "Right Leg", 0.5 }, { "Right Leg", -0.5 } },
}
local MAX_BONES = math.max(#R15, #R6)

local Vector3_new = Vector3.new
local math_floor = math.floor
local table_clear = table.clear

local Skeleton = {
	Name = "skeleton",
	SettingsKey = "Skeleton",
	Settings = {
		Enabled = false,
		MaxDistance = 250, -- studs: skeletons are unreadable and costly far away
		Thickness = 1,
		Outline = false, -- black outline under each bone, for bright maps
		UseTargetColor = true,
		Color = Color3.fromRGB(235, 235, 235),
	},
}

function Skeleton.Attach(t, kit)
	local lines, outlines = {}, {}
	for i = 1, MAX_BONES do
		outlines[i] = kit.NewDrawing(t, "Line", { Thickness = 3, Color = kit.Black }, 1)
		lines[i] = kit.NewDrawing(t, "Line", { Thickness = 1 }, 2)
	end
	t.SkeletonLines, t.SkeletonOutlines = lines, outlines
	t.SkeletonPoints = {} -- { part, local offset }
	t.SkeletonBones = {} -- { point index, point index }
	t.SkeletonScreen = {}
end

function Skeleton.Bind(t)
	local points, bones = t.SkeletonPoints, t.SkeletonBones
	table_clear(points)
	table_clear(bones)
	local character = t.Character
	if not character then
		return
	end
	local layout = if character:FindFirstChild("UpperTorso") then R15 else R6
	local index = {}
	local function point(spec)
		local key = spec[1] .. spec[2]
		if index[key] then
			return index[key]
		end
		local part = character:FindFirstChild(spec[1])
		if not (part and part:IsA("BasePart")) then
			return nil
		end
		points[#points + 1] = { part, Vector3_new(0, part.Size.Y * spec[2], 0) }
		index[key] = #points
		return #points
	end
	for _, bone in layout do
		local a, b = point(bone[1]), point(bone[2])
		if a and b then
			bones[#bones + 1] = { a, b }
		end
	end
end

function Skeleton.Refresh(t, kit)
	local s = kit.Settings.Skeleton
	for i, line in t.SkeletonLines do
		kit.Set(line, "Thickness", s.Thickness)
		kit.Set(t.SkeletonOutlines[i], "Thickness", s.Thickness + 2)
	end
end

function Skeleton.Draw(t, frame, kit)
	local s = kit.Settings.Skeleton
	local lines, outlines, bones = t.SkeletonLines, t.SkeletonOutlines, t.SkeletonBones
	local on = s.Enabled and t.Distance <= s.MaxDistance
	if not on and t.SkeletonOff then
		return -- already hidden: a disabled skeleton costs nothing per frame
	end
	t.SkeletonOff = not on
	local count = if on then #bones else 0

	if count > 0 then
		local screen = t.SkeletonScreen
		for i, p in t.SkeletonPoints do
			screen[i] = kit.Project(p[1].CFrame * p[2]) -- each joint projected once
		end
		local color = if s.UseTargetColor then frame.Color else s.Color
		for i = 1, count do
			local bone = bones[i]
			local pa, pb = screen[bone[1]], screen[bone[2]]
			if pa.Z > 0 and pb.Z > 0 then
				kit.SetLine(
					lines[i], outlines[i],
					math_floor(pa.X + 0.5), math_floor(pa.Y + 0.5),
					math_floor(pb.X + 0.5), math_floor(pb.Y + 0.5),
					color, s.Outline
				)
			else
				kit.Set(lines[i], "Visible", false)
				kit.Set(outlines[i], "Visible", false)
			end
		end
	end
	for i = count + 1, MAX_BONES do
		kit.Set(lines[i], "Visible", false)
		kit.Set(outlines[i], "Visible", false)
	end
end

return Skeleton
