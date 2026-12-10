--[[
	AdminFly

	The Me tab's Fly toggle: the admin's character flies where the camera
	looks. WASD moves, FLY_ASCEND_KEY / FLY_DESCEND_KEY go up and down, and
	FLY_FAST_KEY speeds it up. The body banks into turns and tips when
	climbing, smoothed so it eases in and out.

	Ported from the FlyingSystem repo's FlyController without its boost
	rings or hold-Space start. A LinearVelocity with no force limit carries
	the character (it outweighs gravity) and an AlignOrientation turns it.
	That works from the client because the place's AuthorityMode is
	Automatic, so a player's client simulates their own character.
	Numbers are in AdminConfig.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

--//Configs
local AdminConfig = require(ReplicatedStorage.Shared.Configs.AdminConfig)

--//Packages
local InputUtils = require(ReplicatedStorage.Shared.Packages.InputUtils)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

local AdminFly = {}

local localPlayer = Players.LocalPlayer

type Flight = {
	trove: any,
	humanoid: Humanoid,
	velocity: LinearVelocity,
	orientation: AlignOrientation,
	current: Vector3,
	bank: number,
	pitch: number,
}

local flight: Flight? = nil

-- Where the keys point, flattened onto the camera's look and right.
local function HorizontalInput(camera: Camera): Vector3
	local input = camera.CFrame.LookVector * InputUtils.KeyAxis(Enum.KeyCode.W, Enum.KeyCode.S)
		+ camera.CFrame.RightVector * InputUtils.KeyAxis(Enum.KeyCode.D, Enum.KeyCode.A)
	return if input.Magnitude > 0 then input.Unit else Vector3.zero
end

local function Step(state: Flight, dt: number)
	local camera = Workspace.CurrentCamera
	state.humanoid:Move(Vector3.zero)

	local horizontal = HorizontalInput(camera)
	local vertical = InputUtils.KeyAxis(AdminConfig.FLY_ASCEND_KEY, AdminConfig.FLY_DESCEND_KEY)
	local speed = if UserInputService:IsKeyDown(AdminConfig.FLY_FAST_KEY) then AdminConfig.FLY_FAST_SPEED else AdminConfig.FLY_SPEED
	local target = horizontal * speed + Vector3.new(0, vertical * AdminConfig.FLY_VERTICAL_SPEED, 0)

	local hasInput = horizontal.Magnitude > 0 or vertical ~= 0
	local rate = if hasInput then AdminConfig.FLY_ACCEL_RATE else AdminConfig.FLY_DECEL_RATE
	state.current = state.current:Lerp(target, math.clamp(rate * dt, 0, 1))
	state.velocity.VectorVelocity = state.current

	-- Banking and tipping follow the actual motion, not the raw keys, then
	-- ease in and out a second time.
	local right = camera.CFrame.RightVector
	local targetBank = -math.clamp(state.current:Dot(right) / speed, -1, 1) * AdminConfig.FLY_BANK_ANGLE
	local targetPitch = -math.clamp(state.current.Y / speed, -1, 1) * AdminConfig.FLY_PITCH_ANGLE
	local tilt = math.clamp(AdminConfig.FLY_TILT_SMOOTHING * dt, 0, 1)
	state.bank += (targetBank - state.bank) * tilt
	state.pitch += (targetPitch - state.pitch) * tilt

	local look = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.001 then look.Unit else Vector3.new(0, 0, -1)
	state.orientation.CFrame = CFrame.lookAt(Vector3.zero, look)
		* CFrame.Angles(math.rad(state.pitch), 0, math.rad(state.bank))
end

function AdminFly.IsOn(): boolean
	return flight ~= nil
end

function AdminFly.Enable(): boolean
	if flight then
		return true
	end
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (root and humanoid and humanoid.Health > 0) then
		return false
	end

	local trove = Trove.new()
	local attachment = trove:Add(Instance.new("Attachment"))
	attachment.Name = "AdminFlyAttachment"
	attachment.Parent = root

	local orientation = trove:Add(Instance.new("AlignOrientation"))
	orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
	orientation.Attachment0 = attachment
	orientation.Responsiveness = AdminConfig.FLY_TURN_RESPONSIVENESS
	orientation.MaxTorque = math.huge
	orientation.Parent = attachment

	local velocity = trove:Add(Instance.new("LinearVelocity"))
	velocity.Attachment0 = attachment
	velocity.ForceLimitsEnabled = false
	velocity.VectorVelocity = Vector3.zero
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.Parent = attachment

	humanoid.AutoRotate = false
	trove:Add(function()
		humanoid.AutoRotate = true
	end)

	local state: Flight = {
		trove = trove,
		humanoid = humanoid,
		velocity = velocity,
		orientation = orientation,
		current = Vector3.zero,
		bank = 0,
		pitch = 0,
	}
	flight = state
	trove:Connect(RunService.Heartbeat, function(dt)
		Step(state, dt)
	end)
	return true
end

function AdminFly.Disable()
	local state = flight
	flight = nil
	if state then
		state.trove:Destroy()
	end
end

return AdminFly
