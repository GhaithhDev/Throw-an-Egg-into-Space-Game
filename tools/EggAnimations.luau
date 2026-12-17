--[[
	EggAnimations (Edit mode tool, not synced by Rojo)

	Builds the player's two moves as KeyframeSequences in
	ServerStorage.EggAnimations:
	  PlayerThrowUp  a dip with the egg swung back, then a spring onto the toes
	                 and off the floor, hurling it straight up. The egg leaves
	                 the hand at the "Release" marker (RELEASE_TIME, the same as
	                 ThrowConfig's).
	  BarbellCurl    exactly one curl of one second, looped, the bar at the top
	                 on the "Top" marker (TrainingConfig.CURL_TOP_MARKER). The
	                 arms only swing forward and back, together, so the barbell
	                 welded to the right hand stays in the left one too.

	Run it in Studio's command bar or through the MCP (Edit datamodel), publish
	the two sequences through Open Cloud and put their ids in AnimationsConfig.
	Rerunning replaces them.

	How it's built (as Throw Food's GenerateThrowAnimation): KEYS are hand-set
	poses, eased between and baked at FPS. Angles are degrees, { X, Y, Z }, in
	the joint's parent space with the character facing -Z:
	  Shoulder/Hip  +X swings the limb forward/up, Z out to the side
	  Elbow         +X bends it      Knee  -X bends it
	  Waist/Neck    -X leans forward, +Y twists left
	  Lean          degrees the whole body tips (negative is forward)
	  Hop           studs the feet are off the floor
	Crouches aren't keyed as a height: the body sits wherever keeps the lowest
	foot Hop studs over the floor, measured on a default R15 rig.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

local FOLDER = "EggAnimations"
local FPS = 30
local RELEASE_TIME = 0.5

-- Both legs the same.
local function Legs(hip: number, knee: number, ankle: number)
	return {
		RightHip = { hip, 0, 2 }, RightKnee = { knee, 0, 0 }, RightAnkle = { ankle, 0, 0 },
		LeftHip = { hip, 0, -2 }, LeftKnee = { knee, 0, 0 }, LeftAnkle = { ankle, 0, 0 },
	}
end

-- Both arms the same, held `out` degrees from the body.
local function Arms(shoulder: number, elbow: number, wrist: number, out: number)
	return {
		RightShoulder = { shoulder, 0, out }, RightElbow = { elbow, 0, 0 }, RightWrist = { wrist, 0, 0 },
		LeftShoulder = { shoulder, 0, -out }, LeftElbow = { elbow, 0, 0 }, LeftWrist = { wrist, 0, 0 },
	}
end

-- Ease is the curve into that key: "InOut" (default), "In", "Out". A key only
-- lists what changes; everything else carries over. Marker puts a
-- KeyframeMarker on it.
local ANIMATIONS = {
	PlayerThrowUp = {
		Loop = false,
		Keys = {
			{ Time = 0, Lean = 0, Hop = 0, Waist = { 0, 0, 0 }, Neck = { 0, 0, 0 }, -- the egg in the right hand
				Arms = Arms(0, 10, 0, 6), Legs = Legs(0, 0, 0) },
			{ Time = 0.28, Ease = "Out", Lean = -14, Waist = { -16, -22, 0 }, Neck = { 30, 12, 0 }, -- dip, egg swung back, eyes up
				RightShoulder = { -62, 0, 14 }, RightElbow = { 18, 0, 0 }, RightWrist = { -15, 0, 0 },
				LeftShoulder = { 70, 0, -14 }, LeftElbow = { 25, 0, 0 },
				Legs = Legs(62, -84, 22) },
			{ Time = 0.36, Waist = { -18, -26, 0 }, RightShoulder = { -70, 0, 14 } }, -- held for a beat
			{ Time = RELEASE_TIME, Ease = "In", Marker = "Release", Hop = 0.5, -- sprung straight, arm overhead
				Lean = 4, Waist = { 12, 12, 0 }, Neck = { 28, -6, 0 },
				RightShoulder = { 172, 0, 6 }, RightElbow = { 4, 0, 0 }, RightWrist = { 18, 0, 0 },
				LeftShoulder = { -25, 0, -24 }, LeftElbow = { 30, 0, 0 },
				Legs = Legs(-6, -4, -38) },
			{ Time = 0.64, Ease = "Out", Hop = 1.1, Waist = { 16, 18, 0 }, Neck = { 34, -8, 0 }, -- carried up after it
				RightShoulder = { 188, 0, 4 }, Legs = Legs(-10, -18, -34) },
			{ Time = 0.84, Ease = "In", Hop = 0, Lean = -4, Waist = { 2, 6, 0 }, -- back on the floor
				RightShoulder = { 120, 0, 26 }, RightElbow = { 22, 0, 0 }, RightWrist = { 0, 0, 0 },
				LeftShoulder = { 12, 0, -26 }, Legs = Legs(10, -14, 4) },
			{ Time = 0.94, Ease = "Out", Lean = -9, Waist = { -6, 0, 0 }, Neck = { 30, 0, 0 }, -- knees take the landing
				RightShoulder = { 60, 0, 24 }, Legs = Legs(40, -54, 15) },
			{ Time = 1.2, Lean = 0, Waist = { 0, 0, 0 }, Neck = { 22, 0, 0 }, -- watching it go
				Arms = Arms(0, 10, 0, 6), Legs = Legs(0, 0, 0) },
		},
	},
	BarbellCurl = {
		Loop = true,
		Keys = {
			{ Time = 0, Lean = -2, Hop = 0, Waist = { -2, 0, 0 }, Neck = { -4, 0, 0 }, -- hanging, arms nearly straight
				Arms = Arms(12, 14, 0, 0), Legs = Legs(6, -10, 4) },
			{ Time = 0.42, Marker = "Top", Lean = 4, Waist = { 5, 0, 0 }, Neck = { 2, 0, 0 }, -- squeezed at the top
				Arms = Arms(30, 122, 12, 0), Legs = Legs(0, -3, 1) },
			{ Time = 0.52, Ease = "Out", Arms = Arms(31, 125, 14, 0) },
			{ Time = 1, Lean = -2, Waist = { -2, 0, 0 }, Neck = { -4, 0, 0 },
				Arms = Arms(12, 14, 0, 0), Legs = Legs(6, -10, 4) },
		},
	},
}

-- Joint -> the part it moves (= the Pose's name) and that part's parent Pose.
local JOINTS = {
	{ Joint = "Root", Part = "LowerTorso", Parent = "HumanoidRootPart" },
	{ Joint = "Waist", Part = "UpperTorso", Parent = "LowerTorso" },
	{ Joint = "Neck", Part = "Head", Parent = "UpperTorso" },
	{ Joint = "RightShoulder", Part = "RightUpperArm", Parent = "UpperTorso" },
	{ Joint = "RightElbow", Part = "RightLowerArm", Parent = "RightUpperArm" },
	{ Joint = "RightWrist", Part = "RightHand", Parent = "RightLowerArm" },
	{ Joint = "LeftShoulder", Part = "LeftUpperArm", Parent = "UpperTorso" },
	{ Joint = "LeftElbow", Part = "LeftLowerArm", Parent = "LeftUpperArm" },
	{ Joint = "LeftWrist", Part = "LeftHand", Parent = "LeftLowerArm" },
	{ Joint = "RightHip", Part = "RightUpperLeg", Parent = "LowerTorso" },
	{ Joint = "RightKnee", Part = "RightLowerLeg", Parent = "RightUpperLeg" },
	{ Joint = "RightAnkle", Part = "RightFoot", Parent = "RightLowerLeg" },
	{ Joint = "LeftHip", Part = "LeftUpperLeg", Parent = "LowerTorso" },
	{ Joint = "LeftKnee", Part = "LeftLowerLeg", Parent = "LeftUpperLeg" },
	{ Joint = "LeftAnkle", Part = "LeftFoot", Parent = "LeftLowerLeg" },
}

-- Standing straight, to measure the floor from.
local STANDING = {
	Lean = 0,
	RightHip = { 0, 0, 0 }, RightKnee = { 0, 0, 0 }, RightAnkle = { 0, 0, 0 },
	LeftHip = { 0, 0, 0 }, LeftKnee = { 0, 0, 0 }, LeftAnkle = { 0, 0, 0 },
}

local NOT_POSED = { Time = true, Ease = true, Marker = true }

local EASES = {
	In = function(a) return a * a end,
	Out = function(a) return 1 - (1 - a) * (1 - a) end,
	InOut = function(a) return a * a * (3 - 2 * a) end,
}

------------------------------------------------------------------------
-- Posing
------------------------------------------------------------------------

-- Every key with all its values filled in from the keys before it.
local function ResolveKeys(keys)
	local resolved, current = {}, {}
	for _, key in keys do
		for name, value in key do
			if name == "Legs" or name == "Arms" then
				for joint, angles in value do
					current[joint] = angles
				end
			elseif not NOT_POSED[name] then
				current[name] = value
			end
		end
		table.insert(resolved, { Time = key.Time, Ease = key.Ease or "InOut", Marker = key.Marker, Values = table.clone(current) })
	end
	return resolved
end

local function Lerp(a: any, b: any, alpha: number): any
	if type(a) == "number" then
		return a + (b - a) * alpha
	end
	return { a[1] + (b[1] - a[1]) * alpha, a[2] + (b[2] - a[2]) * alpha, a[3] + (b[3] - a[3]) * alpha }
end

local function ValuesAt(keys, t: number)
	for index = 2, #keys do
		local from, to = keys[index - 1], keys[index]
		if t <= to.Time then
			local alpha = EASES[to.Ease](math.clamp((t - from.Time) / (to.Time - from.Time), 0, 1))
			local values = {}
			for name, value in to.Values do
				values[name] = Lerp(from.Values[name], value, alpha)
			end
			return values
		end
	end
	return keys[#keys].Values
end

local function JointTransform(angles: { number }): CFrame
	return CFrame.Angles(math.rad(angles[1]), math.rad(angles[2]), math.rad(angles[3]))
end

-- How far below the HumanoidRootPart the lowest corner of either foot is.
local function LowestFootY(rig: Model, values): number
	local function At(part: string, joint: string): CFrame
		return (rig:FindFirstChild(part) :: any)[joint .. "RigAttachment"].CFrame
	end
	local hips = At("HumanoidRootPart", "Root") * CFrame.Angles(math.rad(values.Lean), 0, 0) * At("LowerTorso", "Root"):Inverse()
	local lowest = math.huge
	for _, side in { "Left", "Right" } do
		local thigh = hips * At("LowerTorso", side .. "Hip") * JointTransform(values[side .. "Hip"]) * At(side .. "UpperLeg", side .. "Hip"):Inverse()
		local shin = thigh * At(side .. "UpperLeg", side .. "Knee") * JointTransform(values[side .. "Knee"]) * At(side .. "LowerLeg", side .. "Knee"):Inverse()
		local foot = shin * At(side .. "LowerLeg", side .. "Ankle") * JointTransform(values[side .. "Ankle"]) * At(side .. "Foot", side .. "Ankle"):Inverse()
		local half = (rig:FindFirstChild(side .. "Foot") :: BasePart).Size / 2
		for _, x in { -1, 1 } do
			for _, y in { -1, 1 } do
				for _, z in { -1, 1 } do
					lowest = math.min(lowest, (foot * Vector3.new(half.X * x, half.Y * y, half.Z * z)).Y)
				end
			end
		end
	end
	return lowest
end

------------------------------------------------------------------------
-- Baking
------------------------------------------------------------------------

local function MakeKeyframe(rig: Model, standing: number, values, t: number): Keyframe
	local keyframe = Instance.new("Keyframe")
	keyframe.Time = t
	local rootPose = Instance.new("Pose")
	rootPose.Name = "HumanoidRootPart"
	rootPose.Weight = 0
	rootPose.Parent = keyframe
	local poses = { HumanoidRootPart = rootPose }
	local lift = standing - LowestFootY(rig, values) + values.Hop
	for _, joint in JOINTS do
		local pose = Instance.new("Pose")
		pose.Name = joint.Part
		pose.EasingStyle = Enum.PoseEasingStyle.Linear
		pose.CFrame = if joint.Joint == "Root"
			then CFrame.new(0, lift, 0) * CFrame.Angles(math.rad(values.Lean), 0, 0)
			else JointTransform(values[joint.Joint])
		pose.Parent = poses[joint.Parent]
		poses[joint.Part] = pose
	end
	return keyframe
end

-- Every frame's time, plus each marked key's own.
local function SampleTimes(keys): { number }
	local times, taken = {}, {}
	local function Add(t: number)
		local id = math.round(t * 1000)
		if not taken[id] then
			taken[id] = true
			table.insert(times, t)
		end
	end
	for _, key in keys do
		if key.Marker then
			Add(key.Time)
		end
	end
	for frame = 0, math.round(keys[#keys].Time * FPS) do
		Add(math.min(frame / FPS, keys[#keys].Time))
	end
	table.sort(times)
	return times
end

local function Build(rig: Model, name: string, spec): KeyframeSequence
	local keys = ResolveKeys(spec.Keys)
	local sequence = Instance.new("KeyframeSequence")
	sequence.Name = name
	sequence.Loop = spec.Loop
	sequence.Priority = Enum.AnimationPriority.Action
	local standing = LowestFootY(rig, STANDING)
	for _, t in SampleTimes(keys) do
		local keyframe = MakeKeyframe(rig, standing, ValuesAt(keys, t), t)
		for _, key in keys do
			if key.Marker and math.abs(key.Time - t) < 1e-3 then
				local marker = Instance.new("KeyframeMarker")
				marker.Name = key.Marker
				keyframe:AddMarker(marker)
			end
		end
		keyframe.Parent = sequence
	end
	return sequence
end

local recording = ChangeHistoryService:TryBeginRecording("EggAnimations", "Build the egg animations")
local old = ServerStorage:FindFirstChild(FOLDER)
if old then
	old:Destroy()
end
local folder = Instance.new("Folder")
folder.Name = FOLDER
-- A default R15 rig, only measured, never parented.
local rig = Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
local report = {}
for name, spec in ANIMATIONS do
	local sequence = Build(rig, name, spec)
	sequence.Parent = folder
	table.insert(report, `{name}: {#sequence:GetChildren()} keyframes`)
end
rig:Destroy()
folder.Parent = ServerStorage
if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
return table.concat(report, "\n")
