--!strict
--[[
	GuideTrail

	A line of arrows floating just above the ground from the local player's
	feet to a spot, flowing toward it. The tutorial uses it to lead the player
	to each step's target.

	It replaces a textured Beam. A beam lays its texture along its length, so
	a line running away from the camera squashed every far arrow into a thin,
	blurry sliver. Here each arrow is its own camera-facing BillboardGui sized
	in studs: far arrows just get smaller and keep their shape. Every frame
	each one is turned (ImageLabel.Rotation) to point along the line as the
	line appears on screen.

	Show(target) starts it or moves its end, Hide() takes it away. Arrows are
	pooled under one Attachment in Workspace.Terrain (at the world origin, so
	StudsOffsetWorldSpace is the world position) and destroyed with it.

	Reads from ReplicatedStorage.Shared.Assets.Tutorial.GuideArrow: a
	BillboardGui whose ImageLabel "Arrow" points down at Rotation 0. Its Size
	(studs) and image are styled in Studio; spacing, speed and fades come from
	Configs/UIEffects/GuideTrail. Ported from Throw Food.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local TrailConfig = require(ReplicatedStorage.Shared.Configs.UIEffects.GuideTrail)

--//Packages
local GroundUtils = require(ReplicatedStorage.Shared.Packages.GroundUtils)

local localPlayer = Players.LocalPlayer

local GuideTrail = {}

type Arrow = { gui: BillboardGui, image: ImageLabel }

--//Cache
local anchor: Attachment? = nil
local arrows: { Arrow } = {}
local target: Vector3? = nil
local stepConnection: RBXScriptConnection? = nil
local feetGroundY: number? = nil
local nextGroundCheck = 0
local warnedMissing = false

------------------------------------------------------------------------
-- Pool
------------------------------------------------------------------------

local function GetAnchor(): Attachment
	if anchor and anchor.Parent then
		return anchor
	end
	local created = Instance.new("Attachment")
	created.Name = "GuideTrail"
	created.Parent = Workspace.Terrain
	anchor = created
	table.clear(arrows) -- any old ones went with the old anchor
	return created
end

-- The arrow template, looked up when first needed: it lives only in the place
-- file, so a place saved without it must not break the client's boot.
local function ArrowTemplate(): BillboardGui?
	local assets = ReplicatedStorage.Shared:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Tutorial")
	local template = folder and folder:FindFirstChild("GuideArrow")
	if template and template:IsA("BillboardGui") and template:FindFirstChild("Arrow") then
		return template
	end
	if not warnedMissing then
		warnedMissing = true
		warn("GuideTrail: ReplicatedStorage.Shared.Assets.Tutorial.GuideArrow (a BillboardGui with an ImageLabel Arrow) is missing. No guide line is drawn.")
	end
	return nil
end

local function GetArrow(index: number): Arrow?
	local existing = arrows[index]
	if existing then
		return existing
	end
	local template = ArrowTemplate()
	if not template then
		return nil
	end
	local gui = template:Clone()
	gui.Enabled = false
	gui.Parent = GetAnchor()
	local arrow = { gui = gui, image = gui:FindFirstChild("Arrow") :: ImageLabel }
	arrows[index] = arrow
	return arrow
end

local function HideFrom(index: number)
	for i = index, #arrows do
		arrows[i].gui.Enabled = false
	end
end

------------------------------------------------------------------------
-- Line
------------------------------------------------------------------------

-- The point on the floor under the character's feet. The floor is re-measured
-- every GroundRefresh seconds; between checks the last height is reused.
local function FeetOnGround(now: number): Vector3?
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid then
		return nil
	end
	local feet = root.Position - Vector3.new(0, root.Size.Y / 2 + humanoid.HipHeight, 0)
	if now >= nextGroundCheck or not feetGroundY then
		nextGroundCheck = now + TrailConfig.GroundRefresh
		feetGroundY = GroundUtils.HeightBelow(feet, TrailConfig.GroundProbeAbove, TrailConfig.GroundProbeBelow) or feet.Y
	end
	return Vector3.new(feet.X, feetGroundY :: number, feet.Z)
end

-- 1 inside the line, ramping to 0 over FadeLength at either end.
local function FadeAlpha(distance: number, first: number, last: number): number
	local fade = TrailConfig.FadeLength
	return math.clamp(math.min(distance - first, last - distance) / fade, 0, 1)
end

-- Turns the arrow to point along `direction` as it lands on screen: screen Y
-- points down and Rotation is clockwise, so atan2 in screen space is already
-- the clockwise angle; -90 because the image points down at Rotation 0.
local function AimArrow(camera: Camera, image: ImageLabel, position: Vector3, direction: Vector3)
	local from = camera:WorldToViewportPoint(position)
	local to = camera:WorldToViewportPoint(position + direction)
	if from.Z <= 0 or to.Z <= 0 then
		return -- behind the camera: not drawn anyway
	end
	image.Rotation = math.deg(math.atan2(to.Y - from.Y, to.X - from.X)) - 90
end

local function Step()
	local goal = target
	local camera = Workspace.CurrentCamera
	local now = os.clock()
	local start = FeetOnGround(now)
	if not goal or not start or not camera then
		HideFrom(1)
		return
	end

	local offset = goal - start
	local length = offset.Magnitude
	local first, last = TrailConfig.StartGap, length - TrailConfig.EndGap
	if last <= first then
		HideFrom(1) -- standing on the spot
		return
	end
	local direction = offset / length
	local lift = Vector3.new(0, TrailConfig.Height, 0)

	-- arrows sit every Spacing studs from the player's end, sliding toward the
	-- target; the phase wraps so the one leaving the end is replaced at the start
	local phase = (now * TrailConfig.Speed) % TrailConfig.Spacing
	local count = 0
	local distance = first + phase
	while distance <= last and count < TrailConfig.MaxArrows do
		local arrow = GetArrow(count + 1)
		if not arrow then
			break
		end
		count += 1
		local position = start + direction * distance + lift
		arrow.gui.StudsOffsetWorldSpace = position
		arrow.image.ImageTransparency = 1 - FadeAlpha(distance, first, last)
		AimArrow(camera, arrow.image, position, direction)
		arrow.gui.Enabled = true
		distance += TrailConfig.Spacing
	end
	HideFrom(count + 1)
end

------------------------------------------------------------------------
-- Public
------------------------------------------------------------------------

-- Leads the player to `goal` (a world position, normally on the ground).
-- Calling it again just moves the end of the line.
function GuideTrail.Show(goal: Vector3)
	target = goal
	if not stepConnection then
		stepConnection = RunService.RenderStepped:Connect(Step)
	end
	Step()
end

function GuideTrail.Hide()
	target = nil
	if stepConnection then
		stepConnection:Disconnect()
		stepConnection = nil
	end
	if anchor then
		anchor:Destroy()
		anchor = nil
	end
	table.clear(arrows)
	feetGroundY = nil
end

return GuideTrail
