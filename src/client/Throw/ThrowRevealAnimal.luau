--!strict
--[[
	ThrowRevealAnimal

	The animal that hatched, put in the world for the reveal: an inert copy of
	its model (ThrowProps.BuildAnimal) at its rolled size, standing where the egg
	was and facing the camera. When its name lands it lights up in its
	rarity's colour - the REVEAL_VFX burst, and the REVEAL_GLOW glow and light
	on the ground under it - and hops for joy: a crouch, a stretched spring
	up, and a squashed landing that springs back (ModelSquash).
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Packages
local ModelSquash = require(ReplicatedStorage.Shared.Packages.ModelSquash)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)
local VFXUtils = require(ReplicatedStorage.Shared.Packages.VFXUtils)

--//Controllers
local CameraShakeController = require(script.Parent.Parent.Camera.CameraShakeController)

--//Modules
local ThrowProps = require(script.Parent.ThrowProps)
local ThrowSounds = require(script.Parent.ThrowSounds)
local ThrowState = require(script.Parent.ThrowState)

local ThrowRevealAnimal = {}

-- Spawns `result`'s animal standing on `ground`, facing along `facing` (flat,
-- toward the camera). Nil if its model is missing, or the throw ended while it
-- was being fetched.
function ThrowRevealAnimal.Spawn(result: ThrowConfig.Result, ground: Vector3, facing: Vector3): Model?
	local animal = ThrowProps.BuildAnimal(result.AnimalName, result.Scale, result.Mutation)
	if not animal then
		warn(`[ThrowRevealAnimal] no model for "{result.AnimalName}"`)
		return nil
	end
	if ThrowState.Is("Idle") then
		animal:Destroy()
		return nil
	end
	animal:PivotTo(CFrame.lookAt(ground, ground + facing))
	ModelUtils.AlignModelBottom(animal, ground)
	animal.Parent = Workspace
	return ThrowState.Track(animal)
end

-- REVEAL_VFX bursting out of the animal's middle in `color`, sized to it.
function ThrowRevealAnimal.Burst(animal: Model, color: Color3)
	local template = ThrowProps.GetVFX(ThrowConfig.REVEAL_VFX)
	if not (template and template:IsA("Attachment")) then
		return
	end
	local boundingBox, size = animal:GetBoundingBox()
	local scale = math.max(size.X, size.Y, size.Z) / ThrowConfig.REVEAL_VFX_SIZE
	VFXUtils.Burst(template, CFrame.new(boundingBox.Position), { Tint = color, Size = math.clamp(scale, 0.6, 3) })
end

-- Lights `light` up to REVEAL_GLOW_LIGHT_BRIGHTNESS in `color`, reaching
-- REVEAL_GLOW_LIGHT_RANGE times the animal's largest side `reach`.
local function LightUp(light: PointLight, color: Color3, reach: number)
	light.Color = color
	light.Range = math.min(reach * ThrowConfig.REVEAL_GLOW_LIGHT_RANGE, 60)
	light.Brightness = 0
	TweenUtils.Play(light, ThrowConfig.REVEAL_GLOW_IN_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, {
		Brightness = ThrowConfig.REVEAL_GLOW_LIGHT_BRIGHTNESS,
	})
end

-- REVEAL_GLOW on the ground under the animal in `color`: its flat glow
-- REVEAL_GLOW_SIZE times the animal's footprint across, and its light.
-- Stays until the throw's cleanup.
function ThrowRevealAnimal.Glow(animal: Model, color: Color3)
	local template = ThrowProps.GetVFX(ThrowConfig.REVEAL_GLOW)
	if not (template and template:IsA("BasePart")) then
		return
	end
	local boundingBox, size = animal:GetBoundingBox()
	local center = boundingBox.Position
	local glow = ThrowState.Track(template:Clone())
	glow.CFrame = CFrame.new(center.X, ModelUtils.GetModelBottom(animal), center.Z)
	glow.Parent = Workspace
	VFXUtils.Emit(glow, { Tint = color, Size = math.max(size.X, size.Z) * ThrowConfig.REVEAL_GLOW_SIZE })
	local light = glow:FindFirstChildOfClass("PointLight")
	if light then
		LightUp(light, color, math.max(size.X, size.Y, size.Z))
	end
end

-- Places a model captured as `shape` `lift` studs above its `rest` pivot
-- (`restHeight` above its bottom), squashed by `amount` along the vertical
-- with its bottom kept where it would be unsquashed. Shared with the spin's
-- landing (ThrowRevealSpin).
function ThrowRevealAnimal.Pose(shape: ModelSquash.Rest, rest: CFrame, restHeight: number, lift: number, amount: number)
	local pivot = rest + Vector3.yAxis * (lift - restHeight * amount)
	ModelSquash.Apply(shape, pivot, Vector3.yAxis, amount)
end
local Pose = ThrowRevealAnimal.Pose

-- Crouch, spring up stretched, land squashed and spring back. Yields until
-- it's settled, or stops where it is if the reveal ends.
function ThrowRevealAnimal.Hop(animal: Model)
	local shape = ModelSquash.Capture(animal)
	local rest = animal:GetPivot()
	local restHeight = rest.Position.Y - ModelUtils.GetModelBottom(animal)
	local _, size = animal:GetBoundingBox()
	local height = math.max(size.Y * ThrowConfig.REVEAL_HOP_HEIGHT, ThrowConfig.REVEAL_HOP_MIN_HEIGHT)

	local crouched = ThrowState.Animate("Reveal", ThrowConfig.REVEAL_HOP_CROUCH_TIME, function(alpha)
		local eased = TweenUtils.Ease(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		Pose(shape, rest, restHeight, 0, ThrowConfig.REVEAL_HOP_CROUCH * eased)
	end)
	if not crouched then
		return
	end

	ThrowSounds.Play(ThrowConfig.REVEAL_HOP_SOUND)
	local landed = ThrowState.Animate("Reveal", ThrowConfig.REVEAL_HOP_TIME, function(alpha)
		-- Stretched leaving the ground and coming down, its own shape at the top.
		local stretch = -ThrowConfig.REVEAL_HOP_STRETCH * math.abs(math.cos(math.pi * alpha))
		Pose(shape, rest, restHeight, 4 * height * alpha * (1 - alpha), stretch)
	end)
	if not landed then
		return
	end

	ThrowSounds.Play(ThrowConfig.REVEAL_HOP_LAND_SOUND, nil, ThrowConfig.REVEAL_HOP_LAND_VOLUME)
	CameraShakeController.Shake(ThrowConfig.REVEAL_HOP_SHAKE)
	ThrowState.Animate("Reveal", ThrowConfig.REVEAL_HOP_SETTLE_TIME, function(_, elapsed)
		local squash = ModelSquash.Spring(ThrowConfig.REVEAL_HOP_LAND_SQUASH, elapsed, ThrowConfig.SQUASH_SPRING, ThrowConfig.SQUASH_DAMPING)
		Pose(shape, rest, restHeight, 0, squash)
	end)
	if ThrowState.Is("Reveal") then
		Pose(shape, rest, restHeight, 0, 0)
	end
end

return ThrowRevealAnimal
