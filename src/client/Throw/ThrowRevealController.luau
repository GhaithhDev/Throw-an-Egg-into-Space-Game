--!strict
--[[
	ThrowRevealController

	Reveal (port of Throw Food's ThrowRevealController). On the hatch's flash
	black silhouettes of the area's animals flick past where the egg was and
	land on the one won, still black (ThrowRevealSpin). Then the camera pulls
	slowly out from the spin's view to frame it (ThrowCamera.RevealPull), a drum roll building under it. Higher rarities
	take longer (ThrowRevealHype).

	The card (ThrowGui.Reveal) comes up on the cut with only the name on it, as
	dashes, spelling itself out over the pull-out (ThrowRevealName), and "Tap
	to skip" under it: a press jumps straight to the end. When the last letter
	lands the moment is sold all at once: the name's rarity gradient and
	sparks, the black draining off the animal (ThrowRevealSilhouette), a
	rarity-coloured burst on it and a glow under it, a
	camera kick and shake, a vibration, the rarity's sting and hype - and the
	animal hops for joy. The rest of the card follows (ThrowRevealDetails), and
	once Continue is up a press ends the throw.

	Reads from StarterGui.ThrowGui:
	  Reveal     Frame; see ThrowRevealName and ThrowRevealDetails
	  Flash      Frame; see ThrowRevealHype
	  SpinOdds   TextLabel; see ThrowRevealOdds
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)

--//Packages
local HapticUtils = require(ReplicatedStorage.Shared.Packages.HapticUtils)
local RarityGradient = require(ReplicatedStorage.Shared.Packages.RarityGradient)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Controllers
local CameraShakeController = require(script.Parent.Parent.Camera.CameraShakeController)

--//Modules
local ThrowCamera = require(script.Parent.ThrowCamera)
local ThrowLandingController = require(script.Parent.ThrowLandingController)
local ThrowInput = require(script.Parent.ThrowInput)
local ThrowRevealAnimal = require(script.Parent.ThrowRevealAnimal)
local ThrowRevealDetails = require(script.Parent.ThrowRevealDetails)
local ThrowRevealHype = require(script.Parent.ThrowRevealHype)
local ThrowRevealName = require(script.Parent.ThrowRevealName)
local ThrowRevealOdds = require(script.Parent.ThrowRevealOdds)
local ThrowRevealSilhouette = require(script.Parent.ThrowRevealSilhouette)
local ThrowRevealSpin = require(script.Parent.ThrowRevealSpin)
local ThrowSounds = require(script.Parent.ThrowSounds)
local ThrowState = require(script.Parent.ThrowState)

local ThrowRevealController = {}

local revealFrame: GuiObject

-- The card on the cut: just the name, all dashes.
local function OpenCard(result: ThrowConfig.Result)
	ThrowRevealDetails.Hide()
	ThrowRevealHype.Clear()
	ThrowRevealName.Reset(MutationsConfig.DisplayName(result.AnimalName, result.Mutation))
	revealFrame.Visible = true
end

-- A drum roll looping under the zoom, climbing in pitch over `duration`.
-- Tracked, so a cleanup mid-zoom silences it.
local function StartDrumroll(duration: number): Sound?
	local sound = ThrowSounds.PlayLoop(ThrowConfig.REVEAL_DRUMROLL_SOUND)
	if sound then
		ThrowState.Track(sound)
		local pitch = ThrowConfig.REVEAL_DRUMROLL_PITCH
		local base = sound.PlaybackSpeed
		sound.PlaybackSpeed = base * pitch.Min
		TweenUtils.Play(sound, duration, Enum.EasingStyle.Quad, Enum.EasingDirection.In, { PlaybackSpeed = base * pitch.Max })
	end
	return sound
end

-- Waits for a press in the background that skips the zoom. Returns whether
-- it came; ThrowInput.Stop ends the wait.
local function ListenForSkip(skipCamera: () -> ()): () -> boolean
	local skipped = false
	task.spawn(function()
		if ThrowInput.WaitForPress() then
			skipped = true
			skipCamera()
			ThrowSounds.Play(ThrowConfig.REVEAL_SKIP_SOUND)
		end
	end)
	return function()
		return skipped
	end
end

-- The camera, drum roll and name, from the cut until the last letter (or a
-- skip). Returns false if the reveal ended first.
local function PlayZoom(result: ThrowConfig.Result, facing: Vector3, animal: Model?, zoomTime: number): boolean
	ThrowRevealOdds.FadeSpin()
	if animal then
		local skipCamera = ThrowCamera.RevealPull(animal, facing, zoomTime)
		OpenCard(result)
		local drumroll = StartDrumroll(zoomTime)
		ThrowRevealDetails.ShowSkip()
		local spelled = ThrowRevealName.Spell(MutationsConfig.DisplayName(result.AnimalName, result.Mutation), zoomTime, ListenForSkip(skipCamera))
		ThrowInput.Stop()
		if drumroll then
			ThrowSounds.FadeOut(drumroll, ThrowConfig.REVEAL_DRUMROLL_FADE)
		end
		ThrowRevealDetails.HideSkip()
		return spelled
	end
	-- No model to pull out to: the name spells over the egg's spot.
	OpenCard(result)
	return ThrowRevealName.Spell(MutationsConfig.DisplayName(result.AnimalName, result.Mutation), zoomTime, function()
		return false
	end)
end

-- The last letter landing.
local function Celebrate(rarity: string?, animal: Model?)
	local color = RarityGradient.Color(rarity)
	ThrowRevealName.Complete(rarity)
	ThrowRevealHype.Play(rarity, color)
	if animal then
		ThrowRevealSilhouette.Flood(animal)
		ThrowRevealAnimal.Burst(animal, color)
		ThrowRevealAnimal.Glow(animal, color)
		task.spawn(ThrowRevealAnimal.Hop, animal)
	end
	ThrowCamera.Punch(ThrowConfig.REVEAL_FOV_PUNCH)
	CameraShakeController.Shake(ThrowConfig.REVEAL_SHAKE)
	HapticUtils.Play(ThrowConfig.REVEAL_HAPTIC)
end

function ThrowRevealController.Bind(gui: ScreenGui)
	revealFrame = gui:WaitForChild("Reveal") :: GuiObject
	ThrowRevealName.Bind(revealFrame)
	ThrowRevealDetails.Bind(revealFrame)
	ThrowRevealHype.Bind(gui, revealFrame)
	ThrowRevealOdds.Bind(gui, revealFrame)
	revealFrame.Visible = false
end

-- Plays the reveal for `result` where the egg hatched (on `landing`'s
-- ground, seen from its facing) and waits for the press. Returns whether it
-- was pressed - false if the sequence ended first.
function ThrowRevealController.Play(result: ThrowConfig.Result, landing: ThrowLandingController.Landing): boolean
	if not ThrowState.Is("Playing") then
		return false
	end
	ThrowState.Phase = "Reveal"
	local rarity = AnimalsConfig.GetRarity(result.AnimalName)
	local animal = ThrowRevealAnimal.Spawn(result, landing.Ground, landing.Facing)
	if animal and not ThrowRevealSpin.Play(result, animal, landing.Ground, landing.Facing) then
		return false
	end
	if not PlayZoom(result, landing.Facing, animal, ThrowRevealHype.ZoomTime(rarity)) then
		return false
	end
	Celebrate(rarity, animal)
	if not ThrowRevealDetails.Show(result) then
		return false
	end
	return ThrowInput.WaitForPress()
end

function ThrowRevealController.Hide()
	ThrowRevealDetails.Hide()
	ThrowRevealOdds.Hide()
	ThrowRevealHype.Clear()
	if revealFrame then
		revealFrame.Visible = false
	end
end

return ThrowRevealController
