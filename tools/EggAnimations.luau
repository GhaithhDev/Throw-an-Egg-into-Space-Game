--[[
	EggAnimations (Edit mode tool, not synced by Rojo)

	Builds the player's moves as KeyframeSequences in
	ReplicatedStorage.Shared.Assets.KeyframeSequences.EggAnimations, where the
	"kfs:EggAnimations/<Name>" values in AnimationsConfig play them in Studio
	playtests (AnimationIds):
	  PlayerHoldEgg  looped while the timing bar sweeps: the egg held low in both
	                 hands, knees bent, the arms pumping it up to the chest and
	                 back down between the knees, the body bobbing with them.
	  PlayerThrowUp  from that hold, one deep swing down between the knees, then
	                 a spring onto the toes and off the floor heaving it straight
	                 up with both hands. The egg leaves the hands at the
	                 "Release" marker (RELEASE_TIME, the same as ThrowConfig's).
	  BarbellCurl    exactly one curl of one second, looped, the bar at the top
	                 on the "Top" marker (TrainingConfig.CURL_TOP_MARKER). The
	                 arms only swing forward and back, together, so the barbell
	                 welded to the right hand stays in the left one too.

	The egg sits between the palms (ThrowProps.HoldEgg follows the midpoint of
	the hands), so while it's held both arms move together: the same shoulder
	swing and elbow bend, each turned HOLD_IN degrees in toward the other. The
	report gives the gap between the hands over every held frame; keep it near
	ThrowConfig.HELD_EGG_SIZE.

	Run it in Studio's command bar or through the MCP (Edit datamodel), publish
	the sequences through Open Cloud and put their ids in AnimationsConfig.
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
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FOLDER = "EggAnimations"
local FPS = 30
local RELEASE_TIME = 0.5
-- One pump of the hold loop, seconds.
local HOLD_CYCLE = 0.9
-- Degrees each arm turns in toward the other while the egg is between them.
local HOLD_IN = 17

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

-- Both arms holding the egg between them.
local function Hold(shoulder: number, elbow: number, wrist: number)
	return Arms(shoulder, elbow, wrist, -HOLD_IN)
end

-- The two ends of a pump, shared by the hold loop and the throw's first key so
-- the one blends into the other.
local PUMP_LOW = { Lean = -10, Hop = 0, Waist = { -16, 0, 0 }, Neck = { 14, 0, 0 },
	Arms = Hold(-4, 18, 0), Legs = Legs(46, -64, 18) }
local PUMP_HIGH = { Lean = -4, Waist = { -4, 0, 0 }, Neck = { 8, 0, 0 },
	Arms = Hold(58, 34, -6), Legs = Legs(24, -34, 10) }

-- `pose` as a key at `time`.
local function Key(time: number, pose)
	local key = table.clone(pose)
	key.Time = time
	return key
end

-- Ease is the curve into that key: "InOut" (default), "In", "Out". A key only
-- lists what changes; everything else carries over. Marker puts a
-- KeyframeMarker on it.
local ANIMATIONS = {
	PlayerHoldEgg = {
		Loop = true,
		Held = HOLD_CYCLE,
		Keys = {
			Key(0, PUMP_LOW), -- egg low between the knees
			Key(HOLD_CYCLE / 2, PUMP_HIGH), -- pumped up to the chest, knees easing
			Key(HOLD_CYCLE, PUMP_LOW),
		},
	},
	PlayerThrowUp = {
		Loop = false,
		Held = RELEASE_TIME,
		Keys = {
			Key(0, PUMP_LOW),
			{ Time = 0.26, Ease = "Out", Lean = -14, Waist = { -26, 0, 0 }, Neck = { 30, 0, 0 }, -- deep swing down, eyes up
				Arms = Hold(-14, 12, 0), Legs = Legs(72, -98, 26) },
			{ Time = 0.34, Arms = Hold(-10, 12, 0) }, -- loaded for a beat
			{ Time = RELEASE_TIME, Ease = "In", Marker = "Release", Hop = 0.6, -- sprung straight, both arms overhead
				Lean = 4, Waist = { 10, 0, 0 }, Neck = { 32, 0, 0 },
				Arms = Hold(168, 6, 16), Legs = Legs(-6, -4, -38) },
			{ Time = 0.64, Ease = "Out", Hop = 1.1, Waist = { 14, 0, 0 }, Neck = { 36, 0, 0 }, -- hands open, carried up after it
				Arms = Arms(176, 8, 10, 16), Legs = Legs(-10, -18, -34) },
			{ Time = 0.84, Ease = "In", Hop = 0, Lean = -4, Waist = { 2, 0, 0 }, -- back on the floor
				Arms = Arms(110, 24, 0, 26), Legs = Legs(10, -14, 4) },
			{ Time = 0.94, Ease = "Out", Lean = -9, Waist = { -6, 0, 0 }, Neck = { 30, 0, 0 }, -- knees take the landing
				Arms = Arms(50, 24, 0, 20), Legs = Legs(40, -54, 15) },
			{ Time = 1.2, Lean = 0, Waist = { 0, 0, 0 }, Neck = { 24, 0, 0 }, -- watching it go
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

-- The arm chains, for measuring the gap between the hands.
local ARM_CHAIN = { "Shoulder", "Elbow", "Wrist" }
local ARM_PARTS = { "UpperArm", "LowerArm", "Hand" }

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

local function At(rig: Model, part: string, joint: string): CFrame
	return (rig:FindFirstChild(part) :: any)[joint .. "RigAttachment"].CFrame
end

-- The LowerTorso relative to the HumanoidRootPart.
local function Hips(rig: Model, values): CFrame
	return At(rig, "HumanoidRootPart", "Root") * CFrame.Angles(math.rad(values.Lean), 0, 0) * At(rig, "LowerTorso", "Root"):Inverse()
end

-- Studs between the centres of the two hands.
local function HandGap(rig: Model, values): number
	local chest = Hips(rig, values) * At(rig, "LowerTorso", "Waist") * JointTransform(values.Waist) * At(rig, "UpperTorso", "Waist"):Inverse()
	local hands = {}
	for _, side in { "Left", "Right" } do
		local cframe, parent = chest, "UpperTorso"
		for index, joint in ARM_CHAIN do
			local part = side .. ARM_PARTS[index]
			cframe = cframe * At(rig, parent, side .. joint) * JointTransform(values[side .. joint]) * At(rig, part, side .. joint):Inverse()
			parent = part
		end
		table.insert(hands, cframe.Position)
	end
	return (hands[1] - hands[2]).Magnitude
end

-- How far below the HumanoidRootPart the lowest corner of either foot is.
local function LowestFootY(rig: Model, values): number
	local hips = Hips(rig, values)
	local lowest = math.huge
	for _, side in { "Left", "Right" } do
		local thigh = hips * At(rig, "LowerTorso", side .. "Hip") * JointTransform(values[side .. "Hip"]) * At(rig, side .. "UpperLeg", side .. "Hip"):Inverse()
		local shin = thigh * At(rig, side .. "UpperLeg", side .. "Knee") * JointTransform(values[side .. "Knee"]) * At(rig, side .. "LowerLeg", side .. "Knee"):Inverse()
		local foot = shin * At(rig, side .. "LowerLeg", side .. "Ankle") * JointTransform(values[side .. "Ankle"]) * At(rig, side .. "Foot", side .. "Ankle"):Inverse()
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
local sequences = ReplicatedStorage.Shared.Assets.KeyframeSequences
local old = sequences:FindFirstChild(FOLDER)
if old then
	old:Destroy()
end
local folder = Instance.new("Folder")
folder.Name = FOLDER
-- A default R15 rig, only measured, never parented.
local rig = Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
local report = {}
-- The narrowest and widest gap between the hands over the frames the egg is
-- held (the first `held` seconds).
local function GapRange(spec): (number, number)
	local keys = ResolveKeys(spec.Keys)
	local narrowest, widest = math.huge, 0
	for frame = 0, math.round(spec.Held * FPS) do
		local gap = HandGap(rig, ValuesAt(keys, math.min(frame / FPS, spec.Held)))
		narrowest, widest = math.min(narrowest, gap), math.max(widest, gap)
	end
	return narrowest, widest
end

for name, spec in ANIMATIONS do
	local sequence = Build(rig, name, spec)
	sequence.Parent = folder
	local line = `{name}: {#sequence:GetChildren()} keyframes`
	if spec.Held then
		local narrowest, widest = GapRange(spec)
		line ..= string.format(", hands %.2f-%.2f studs apart while holding", narrowest, widest)
	end
	table.insert(report, line)
end
rig:Destroy()
folder.Parent = sequences
if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
return table.concat(report, "\n")
