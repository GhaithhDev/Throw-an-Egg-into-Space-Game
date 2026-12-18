--!strict
--[[
	ThrowRevealSpin

	Right after the egg bursts, the prize isn't shown straight away: black
	silhouettes of other animals from the same area flick through on the egg's
	spot. Each one swings in, pops, flashes white and goes black, kicking up a
	puff of dust with a tick that climbs in pitch and a tiny camera kick. The
	flicking slows down (REVEAL_SPIN_INTERVAL); for a rare prize there are more
	flicks and the last decoy lingers as if the spin might stop on it
	(REVEAL_SPIN_RARITY). Then the spot goes empty for a beat and the animal
	actually won slams down, still black: a squash that springs back, dust, a
	camera kick, a shake, a thud and a buzz. Over it all, each decoy's "1 in X"
	odds flick past with it and the winner's slam in as "1 in ???"
	(ThrowRevealOdds). It holds there before the camera
	pulls out and its name spells (ThrowRevealController).

	The camera frames the whole spin from far enough back for the biggest
	animal in it, creeping slowly closer as it slows.

	Prefetch picks the decoys and starts fetching their models when the throw's
	result comes in, so they're here long before the hatch. A decoy whose model
	still hasn't arrived is left out rather than waited on.

	Reads Shared.Assets.VFX.<REVEAL_SILHOUETTE> (through ThrowRevealSilhouette),
	Shared.Assets.VFX.<LAND_VFX> (through ThrowDust), the SoundService.SFX
	sounds REVEAL_SPIN_SOUND / REVEAL_SPIN_LAND_SOUND and the
	CameraShakePresets REVEAL_SPIN_LAND_SHAKE.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Packages
local HapticUtils = require(ReplicatedStorage.Shared.Packages.HapticUtils)
local ModelSquash = require(ReplicatedStorage.Shared.Packages.ModelSquash)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Controllers
local CameraShakeController = require(script.Parent.Parent.Camera.CameraShakeController)

--//Modules
local ThrowCamera = require(script.Parent.ThrowCamera)
local ThrowDust = require(script.Parent.ThrowDust)
local ThrowProps = require(script.Parent.ThrowProps)
local ThrowRevealAnimal = require(script.Parent.ThrowRevealAnimal)
local ThrowRevealOdds = require(script.Parent.ThrowRevealOdds)
local ThrowRevealSilhouette = require(script.Parent.ThrowRevealSilhouette)
local ThrowSounds = require(script.Parent.ThrowSounds)
local ThrowState = require(script.Parent.ThrowState)

type RarityTuning = { ExtraCount: number, Tease: number }

local random = Random.new()

local ThrowRevealSpin = {}

-- The decoys picked for the current throw, in the order they show.
local decoys: { string } = {}

local function Tuning(animalName: string): RarityTuning?
	local rarity = AnimalsConfig.GetRarity(animalName)
	return rarity and (ThrowConfig.REVEAL_SPIN_RARITY :: any)[rarity] or nil
end

-- `count` other animals of `area`, shuffled, never the same one twice in a
-- row. Empty if the area has no other animal.
local function PickDecoys(area: string, won: string, count: number): { string }
	local pool = {}
	for _, name in AreasConfig.AnimalsPerArea[area] or {} do
		if name ~= won then
			table.insert(pool, name)
		end
	end
	local picked = {}
	if #pool == 0 then
		return picked
	end
	local last: string? = nil
	for _ = 1, count do
		local name = pool[random:NextInteger(1, #pool)]
		if name == last and #pool > 1 then
			name = pool[(table.find(pool, name) :: number) % #pool + 1]
		end
		table.insert(picked, name)
		last = name
	end
	return picked
end

-- Picks this throw's decoys and starts fetching their models.
function ThrowRevealSpin.Prefetch(result: ThrowConfig.Result)
	local tuning = Tuning(result.AnimalName)
	local count = ThrowConfig.REVEAL_SPIN_COUNT + (if tuning then tuning.ExtraCount else 0)
	decoys = PickDecoys(result.Area, result.AnimalName, count)
	for _, name in decoys do
		ThrowProps.PrefetchAnimal(name)
	end
end

-- Every decoy whose model is here, blacked out at the size the won animal's
-- roll gives it (so they stand about as big as the prize), tracked, not yet
-- in the world - and each one's animal name, same order.
local function BuildDecoys(roll: number): ({ Model }, { string })
	local models, names = {}, {}
	for _, name in decoys do
		local model = ThrowProps.PeekAnimal(name, AnimalsConfig.GetScaleForRoll(name, roll))
		if model then
			ThrowRevealSilhouette.Apply(model)
			table.insert(models, ThrowState.Track(model))
			table.insert(names, name)
		end
	end
	return models, names
end

-- How far back the camera stands for `model` to fill REVEAL_SPIN_CAMERA_FILL
-- of the screen, standing on the spot facing `facing`.
local function FitDistance(model: Model, facing: Vector3): number
	local box, size = model:GetBoundingBox()
	return ThrowCamera.FitDistance(box, size, facing, ThrowConfig.REVEAL_SPIN_CAMERA_FILL)
end

-- How long the `index`th flick of `count` shows: slowing from
-- REVEAL_SPIN_INTERVAL.Min to Max, the last one held `tease` times longer.
local function IntervalAt(index: number, count: number, tease: number): number
	local alpha = if count > 1 then (index - 1) / (count - 1) else 1
	local eased = TweenUtils.Ease(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	local range = ThrowConfig.REVEAL_SPIN_INTERVAL
	local interval = range.Min + (range.Max - range.Min) * eased
	return if index == count then interval * tease else interval
end

-- Frames the spin on `ground` from `facing`, `away` studs back and looking
-- `lookHeight` up, creeping REVEAL_SPIN_CAMERA_PUSH closer over `duration`.
local function FrameSpin(ground: Vector3, facing: Vector3, away: number, lookHeight: number, duration: number)
	local target = ground + Vector3.yAxis * lookHeight
	local started = os.clock()
	ThrowCamera.FrameOn(function()
		local progress = math.min((os.clock() - started) / math.max(duration, 1e-3), 1)
		local push = 1 - ThrowConfig.REVEAL_SPIN_CAMERA_PUSH * TweenUtils.Ease(progress, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		return ThrowCamera.Framing(target, away * push, facing, 1, ThrowConfig.REVEAL_SPIN_CAMERA_HEIGHT)
	end, function()
		return target
	end, ThrowConfig.REVEAL_SPIN_CAMERA_TIME)
end

-- Half the tallest model's height, where the camera looks.
local function LookHeight(models: { Model }): number
	local tallest = 0
	for _, model in models do
		local _, size = model:GetBoundingBox()
		tallest = math.max(tallest, size.Y)
	end
	return tallest / 2
end

-- The silhouette flashes REVEAL_SPIN_FLASH_COLOR and fades back to its own black.
local function Flash(model: Model)
	local silhouette = model:FindFirstChild(ThrowConfig.REVEAL_SILHOUETTE)
	if not (silhouette and silhouette:IsA("Highlight")) then
		return
	end
	local black = silhouette.FillColor
	silhouette.FillColor = ThrowConfig.REVEAL_SPIN_FLASH_COLOR
	TweenUtils.Play(silhouette, ThrowConfig.REVEAL_SPIN_FLASH_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, {
		FillColor = black,
	})
end

-- Stands `model` on `ground` facing `facing`: it swings in from `turn`
-- degrees round and pops from REVEAL_SPIN_POP times its size, settling over
-- REVEAL_SPIN_POP_TIME, and stays `duration` seconds. False if the reveal
-- ended first.
local function Flick(model: Model, ground: Vector3, facing: Vector3, turn: number, duration: number): boolean
	local scale = model:GetScale()
	local rest = CFrame.lookAt(ground, ground + facing)
	local popTime = math.min(ThrowConfig.REVEAL_SPIN_POP_TIME, duration)
	local function Pose(elapsed: number)
		local settle = TweenUtils.Ease(math.min(elapsed / popTime, 1), Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		model:PivotTo(rest * CFrame.Angles(0, math.rad(turn * (1 - settle)), 0))
		model:ScaleTo(scale * (ThrowConfig.REVEAL_SPIN_POP + (1 - ThrowConfig.REVEAL_SPIN_POP) * settle))
		ModelUtils.AlignModelBottom(model, ground)
	end
	-- Placed before it's parented, or it shows a frame wherever it was built.
	Pose(0)
	model.Parent = Workspace
	Flash(model)
	return ThrowState.Animate("Reveal", duration, function(_, elapsed)
		Pose(elapsed)
	end)
end

-- The decoys (`names` their animals, from `area`), one after another, then
-- the empty beat before the landing. False if the reveal ended first.
local function PlayDecoys(models: { Model }, names: { string }, area: string, ground: Vector3, facing: Vector3, tease: number): boolean
	local count = #models
	for index, model in models do
		ThrowSounds.Play(ThrowConfig.REVEAL_SPIN_SOUND, ThrowSounds.PitchAt(ThrowConfig.REVEAL_SPIN_PITCH, index / count))
		HapticUtils.Play(ThrowConfig.REVEAL_SPIN_HAPTIC)
		ThrowCamera.Punch(ThrowConfig.REVEAL_SPIN_FOV_PUNCH)
		ThrowDust.Burst(ground, ThrowConfig.REVEAL_SPIN_PUFF)
		local side = if index % 2 == 0 then 1 else -1
		ThrowRevealOdds.ShowDecoy(area, names[index], side)
		local shown = Flick(model, ground, facing, ThrowConfig.REVEAL_SPIN_TURN * side, IntervalAt(index, count, tease))
		model:Destroy()
		if not shown then
			return false
		end
	end
	if count == 0 then
		return true
	end
	task.wait(ThrowConfig.REVEAL_SPIN_LAND_GAP)
	return ThrowState.Is("Reveal")
end

-- The hit: dust, a kick, a shake, a thud and a buzz.
local function Impact(ground: Vector3)
	ThrowDust.Burst(ground, ThrowConfig.REVEAL_SPIN_LAND_DUST)
	ThrowCamera.Punch(ThrowConfig.REVEAL_SPIN_LAND_FOV_PUNCH)
	CameraShakeController.Shake(ThrowConfig.REVEAL_SPIN_LAND_SHAKE)
	ThrowSounds.Play(ThrowConfig.REVEAL_SPIN_LAND_SOUND)
	HapticUtils.Play(ThrowConfig.REVEAL_SPIN_LAND_HAPTIC)
end

-- `animal` (standing at its rest pivot) drops onto `ground` from above, hits
-- squashed and springs back, then holds. False if the reveal ended first.
local function Land(animal: Model, ground: Vector3): boolean
	local rest = animal:GetPivot()
	local restHeight = rest.Position.Y - ModelUtils.GetModelBottom(animal)
	local _, size = animal:GetBoundingBox()
	local drop = size.Y * ThrowConfig.REVEAL_SPIN_LAND_DROP
	animal:PivotTo(rest + Vector3.yAxis * drop)
	animal.Parent = Workspace
	Flash(animal)
	local dropped = ThrowState.Animate("Reveal", ThrowConfig.REVEAL_SPIN_LAND_DROP_TIME, function(alpha)
		local fall = TweenUtils.Ease(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		animal:PivotTo(rest + Vector3.yAxis * drop * (1 - fall))
	end)
	if not dropped then
		return false
	end
	animal:PivotTo(rest)

	Impact(ground)
	ThrowRevealOdds.ShowHidden()
	local shape = ModelSquash.Capture(animal)
	local settled = ThrowState.Animate("Reveal", ThrowConfig.REVEAL_SPIN_LAND_HOLD, function(_, elapsed)
		local squash = ModelSquash.Spring(ThrowConfig.REVEAL_SPIN_LAND_SQUASH, elapsed, ThrowConfig.SQUASH_SPRING, ThrowConfig.SQUASH_DAMPING)
		ThrowRevealAnimal.Pose(shape, rest, restHeight, 0, squash)
	end)
	if ThrowState.Is("Reveal") then
		ThrowRevealAnimal.Pose(shape, rest, restHeight, 0, 0)
	end
	return settled
end

-- The whole spin's length, for the camera's creep.
local function SpinTime(count: number, tease: number): number
	local total = ThrowConfig.REVEAL_SPIN_LAND_DROP_TIME + ThrowConfig.REVEAL_SPIN_LAND_HOLD
	if count > 0 then
		total += ThrowConfig.REVEAL_SPIN_LAND_GAP
	end
	for index = 1, count do
		total += IntervalAt(index, count, tease)
	end
	return total
end

-- Flicks through the decoys on `ground`, facing `facing`, then lands
-- `animal` (the one won, already standing there), blacked out. Yields until
-- the landing hold is over; false if the reveal ended first.
function ThrowRevealSpin.Play(result: ThrowConfig.Result, animal: Model, ground: Vector3, facing: Vector3): boolean
	local rest = animal:GetPivot()
	ThrowRevealSilhouette.Apply(animal)
	animal.Parent = nil
	local tuning = Tuning(result.AnimalName)
	local tease = if tuning then tuning.Tease else 1
	local models, names = BuildDecoys(result.Roll)

	-- Measured standing on the spot, as each will when it shows.
	local everyone = table.clone(models)
	table.insert(everyone, animal)
	local away = ThrowConfig.REVEAL_SPIN_CAMERA_MIN_DISTANCE
	for _, model in everyone do
		model:PivotTo(CFrame.lookAt(ground, ground + facing))
		away = math.max(away, FitDistance(model, facing))
	end
	animal:PivotTo(rest)
	FrameSpin(ground, facing, away, LookHeight(everyone), SpinTime(#models, tease))

	return PlayDecoys(models, names, result.Area, ground, facing, tease) and Land(animal, ground)
end

return ThrowRevealSpin
