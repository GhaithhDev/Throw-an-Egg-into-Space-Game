--!strict
--[[
	ThrowLandingController

	Landing, the tail of the flight. The egg hits the ground still tumbling: a
	burst of dust in the ground's colour (Shared.Assets.VFX.<LAND_VFX>), a camera
	knock, a vibration and a thud, and the trail lets go - squashing flat and
	springing back (ModelSquash). It hops once on the spot, turning back upright on
	the way so it comes down square, and settles with a smaller puff, squash and a
	softer sound. Ported from Throw Food.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Packages
local HapticUtils = require(ReplicatedStorage.Shared.Packages.HapticUtils)
local ModelSquash = require(ReplicatedStorage.Shared.Packages.ModelSquash)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Controllers
local CameraShakeController = require(script.Parent.Parent.Camera.CameraShakeController)

--//Modules
local ThrowCamera = require(script.Parent.ThrowCamera)
local ThrowDust = require(script.Parent.ThrowDust)
local ThrowEgg = require(script.Parent.ThrowEgg)
local ThrowFlightController = require(script.Parent.ThrowFlightController)
local ThrowSounds = require(script.Parent.ThrowSounds)
local ThrowState = require(script.Parent.ThrowState)

local ThrowLandingController = {}

type Touchdown = ThrowFlightController.Touchdown

-- The egg at rest, for the size climb and the reveal that stand where it is.
export type Landing = {
	Egg: Model,
	Ground: Vector3,
	Facing: Vector3, -- flat, from the egg toward the camera
}

local function SquashAt(amplitude: number, elapsed: number): number
	return ModelSquash.Spring(amplitude, elapsed, ThrowConfig.SQUASH_SPRING, ThrowConfig.SQUASH_DAMPING)
end

-- Places the egg at `position` turned by `rotation`, squashed by `amount` along
-- the vertical, its bottom kept where it would be unsquashed.
local function Pose(shape: ModelSquash.Rest, position: Vector3, rotation: CFrame, restHeight: number, amount: number)
	local pivot = CFrame.new(position - Vector3.yAxis * restHeight * amount) * rotation
	ModelSquash.Apply(shape, pivot, Vector3.yAxis, amount)
end

local function Follow(touchdown: Touchdown, position: Vector3, deltaTime: number)
	ThrowCamera.Chase(position, touchdown.Spot.Facing, 1, 0, touchdown.Spot.Ground.Y, deltaTime)
end

-- The hit itself; the slow-motion zoom lets go here too.
local function Impact(touchdown: Touchdown)
	ThrowDust.Burst(touchdown.Spot.Ground, 1)
	CameraShakeController.Shake(ThrowConfig.LAND_SHAKE)
	HapticUtils.Play(ThrowConfig.LAND_HAPTIC)
	ThrowSounds.Play(ThrowConfig.IMPACT_SOUND)
	ThrowCamera.SetFovTarget(0)
	ThrowEgg.ReleaseTrail(touchdown.Egg)
end

-- One hop on the spot, the egg turning back upright the short way round, quick
-- off the ground and easing in to land square. It squashes from the hit and
-- springs back on the way.
local function Bounce(touchdown: Touchdown, shape: ModelSquash.Rest): boolean
	local lastElapsed = 0
	return ThrowState.Animate("Playing", ThrowConfig.BOUNCE_TIME, function(alpha, elapsed)
		local turn = TweenUtils.Ease(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local position = touchdown.Position + Vector3.yAxis * (4 * ThrowConfig.BOUNCE_HEIGHT * alpha * (1 - alpha))
		local rotation = touchdown.Rotation:Lerp(CFrame.identity, turn)
		Pose(shape, position, rotation, touchdown.RestHeight, SquashAt(ThrowConfig.SQUASH_AMOUNT, elapsed))
		Follow(touchdown, position, elapsed - lastElapsed)
		lastElapsed = elapsed
	end)
end

-- The second, softer touchdown: a small puff and squash.
local function Settle(touchdown: Touchdown, shape: ModelSquash.Rest): boolean
	ThrowDust.Burst(touchdown.Spot.Ground, ThrowConfig.SETTLE_VFX_SCALE)
	ThrowSounds.Play(ThrowConfig.SETTLE_SOUND, ThrowConfig.SETTLE_PITCH, ThrowConfig.SETTLE_VOLUME)
	local lastElapsed = 0
	return ThrowState.Animate("Playing", ThrowConfig.SETTLE_SQUASH_TIME, function(_, elapsed)
		Pose(shape, touchdown.Position, CFrame.identity, touchdown.RestHeight, SquashAt(ThrowConfig.SETTLE_SQUASH_AMOUNT, elapsed))
		Follow(touchdown, touchdown.Position, elapsed - lastElapsed)
		lastElapsed = elapsed
	end)
end

-- Plays the landing out. Returns where the egg came to rest, nil if the sequence
-- ended first.
function ThrowLandingController.Play(touchdown: Touchdown): Landing?
	local shape = ModelSquash.Capture(touchdown.Egg.Model)
	Impact(touchdown)
	if not (Bounce(touchdown, shape) and Settle(touchdown, shape)) then
		return nil
	end
	Pose(shape, touchdown.Position, CFrame.identity, touchdown.RestHeight, 0)
	ThrowCamera.ResetFov()
	return { Egg = touchdown.Egg.Model, Ground = touchdown.Spot.Ground, Facing = touchdown.Spot.Facing }
end

return ThrowLandingController
