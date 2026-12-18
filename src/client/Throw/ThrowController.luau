--!strict
--[[
	ThrowController

	The client half of a throw - everything the player sees, start to finish,
	played locally. Other players only see the throw animation, which replicates on
	its own because it plays on the thrower's own character.

	Begin (the Throw Egg button, ThrowButtonController) starts the sequence
	wherever in the hub the player stands, runs its phases in order and cleans up
	after it. Each phase is its own controller in this folder:

	  Aim      ThrowAimController      held still with the first area's egg in
	                                   hand, the timing bar sweeping until a press
	  Throw    ThrowReleaseController  the server rolls the result while the throw
	                                   animation plays
	  Flight   ThrowFlightController   the egg goes up through the areas, turning
	                                   into each one's egg, peaks and falls back
	  Land     ThrowLandingController  it hits the ground by the player, hops once
	                                   and settles upright
	  Hatch    ThrowHatchController    the size climb ("[1 in N]", BIG, LARGE) and
	                                   the hatch
	  Reveal   ThrowRevealController   black silhouettes of the area's animals
	                                   flick past and land on the one won
	                                   (ThrowRevealSpin); the camera
	                                   pulls out while its name spells out, then
	                                   the card fills in; a press sends
	                                   Throw.Finish behind a circle transition and
	                                   the server puts the animal in their hand

	What they share: ThrowState (the phase, instances to clean up), ThrowWorld (the
	ground, the spot thrown from and landed on), ThrowPlayer (holding the character
	still), ThrowCamera (every camera move), ThrowProps (egg, trail and animal
	models), ThrowInput (the next press) and ThrowSounds. Flight also has ThrowEgg
	(the egg and its transforms), ThrowHeightCounter, ThrowAreaBanner,
	ThrowFlightWind, ThrowSpeedLines and ThrowSky.

	The GUI is StarterGui.ThrowGui (ResetOnSpawn off, so the one copy lasts the
	session); each module reads its own part of it. No panel opens during a throw
	(PopupController.SetBlocked): offline earnings and daily rewards wait. From the
	press until the egg leaves the hand the screen is letterboxed (BlackBars).

	The sequence runs guarded: an error in any phase is logged and cleans up like a
	death does (Finish sent if the animal was already won), so a bug or a broken
	GUI never leaves the player frozen in place.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local InventoryConfig = require(ReplicatedStorage.Shared.Configs.InventoryConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

--//Controllers
local MountController = require(script.Parent.Parent.Mount.MountController)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local TrainingController = require(script.Parent.Parent.Plot.TrainingController)
local HideHUDController = require(script.Parent.Parent.UI.HideHUDController)
local NotificationController = require(script.Parent.Parent.UI.NotificationController)
local PopupController = require(script.Parent.Parent.UI.PopupController)
local UIRef = require(script.Parent.Parent.UI.UIRef)
local BlackBars = require(script.Parent.Parent.UIEffects.BlackBars)
local CircleTransition = require(script.Parent.Parent.UIEffects.CircleTransition)
local ThrowAimController = require(script.Parent.ThrowAimController)
local ThrowFlightController = require(script.Parent.ThrowFlightController)
local ThrowHatchController = require(script.Parent.ThrowHatchController)
local ThrowLandingController = require(script.Parent.ThrowLandingController)
local ThrowReleaseController = require(script.Parent.ThrowReleaseController)
local ThrowRevealController = require(script.Parent.ThrowRevealController)

--//Modules
local ThrowZone = require(ReplicatedStorage.Shared.Modules.ThrowZone)
local ThrowAreaBanner = require(script.Parent.ThrowAreaBanner)
local ThrowCamera = require(script.Parent.ThrowCamera)
local ThrowEgg = require(script.Parent.ThrowEgg)
local ThrowFlightWind = require(script.Parent.ThrowFlightWind)
local ThrowHeightCounter = require(script.Parent.ThrowHeightCounter)
local ThrowInput = require(script.Parent.ThrowInput)
local ThrowPlayer = require(script.Parent.ThrowPlayer)
local ThrowPowerChoice = require(script.Parent.ThrowPowerChoice)
local ThrowProps = require(script.Parent.ThrowProps)
local ThrowRevealSpin = require(script.Parent.ThrowRevealSpin)
local ThrowSky = require(script.Parent.ThrowSky)
local ThrowSpeedLines = require(script.Parent.ThrowSpeedLines)
local ThrowState = require(script.Parent.ThrowState)
local ThrowWorld = require(script.Parent.ThrowWorld)

local localPlayer = Players.LocalPlayer

local HUD_HOLD = "Throw"

local ThrowController = {}

-- () as a throw starts and as it ends, for anything on the HUD that follows it.
ThrowController.Changed = Signal.new()

-- StarterGui.ThrowGui's parts are all bound; no throw starts before.
local ready = false

local function SendFinish()
	Net:RemoteEvent(RemoteConfig.Throw.Finish.Name):FireServer()
end

-- The HUD, and the hotbar with its number keys: it isn't part of the HUD, and
-- would sit over the reveal and let a tool be pulled out mid-throw. Satchel is
-- required here rather than above because its module waits for PlayerGui.
local function SetHUDAway(away: boolean)
	HideHUDController.SetHold(HUD_HOLD, away)
	require(ReplicatedStorage.Shared.Packages.Satchel.SatchelInit):SetBackpackEnabled(not away)
end

local function Cleanup()
	ThrowInput.Stop()
	ThrowAimController.Stop()
	ThrowFlightWind.Stop()
	ThrowEgg.Hide()
	ThrowHatchController.Hide()
	ThrowRevealController.Hide()
	ThrowAreaBanner.Hide()
	ThrowHeightCounter.Hide()
	ThrowSpeedLines.Hide()
	ThrowSky.Restore()
	BlackBars.Hide()
	ThrowState.DestroyTracked()

	local _, humanoid, root = ThrowPlayer.GetRig()
	ThrowCamera.Restore(humanoid)
	ThrowPlayer.Show()
	ThrowPlayer.Unlock(root)
	SetHUDAway(false)
	PopupController.SetBlocked(HUD_HOLD, false)
	ThrowState.Phase = "Idle"
	ThrowController.Changed:Fire()
end

-- The reveal dismissed: the cut back to the player hides behind the circle, and
-- the animal is in their hand as it opens.
local function Finish()
	SendFinish()
	CircleTransition.Play(ThrowConfig.END_TRANSITION.Time, ThrowConfig.END_TRANSITION.Hold)
	-- A death while it closed has cleaned up already.
	if ThrowState.Is("Reveal") then
		Cleanup()
	end
end

-- The flight to the reveal. Returns whether it all played out: false if the
-- character died (already cleaned up) or a model is missing.
local function PlayOut(result: ThrowConfig.Result, heldEgg: Model?, root: BasePart, feet: Vector3, forward: Vector3): boolean
	local spot = ThrowWorld.FindLanding(feet, forward)
	local touchdown = ThrowFlightController.Play(result, heldEgg, root, forward, spot)
	local landing = touchdown and ThrowLandingController.Play(touchdown)
	if not landing then
		return false
	end
	ThrowHeightCounter.Dismiss()
	local hatched = ThrowHatchController.Play(result, landing)
	return hatched ~= nil and ThrowRevealController.Play(result, landing)
end

-- The phases in order.
local function RunSequence(character: Model, humanoid: Humanoid, root: BasePart)
	local feet, forward = ThrowPlayer.Lock(character, humanoid, root)
	local section, heldEgg = ThrowAimController.Play(character, root)
	if not section then
		return
	end
	BlackBars.Show()

	ThrowState.Phase = "Throwing"
	-- nil = full Power, read on the server: a client copy of Power can lag behind
	-- (a slow join, a gain mid-aim) and must never shorten a throw by accident.
	local result = ThrowReleaseController.Play(character, section, if ThrowPowerChoice.IsMax() then nil else ThrowPowerChoice.Get())
	if not ThrowState.Is("Throwing") then
		return
	elseif not result then
		Cleanup()
		return
	end

	ThrowState.Phase = "Playing"
	ThrowProps.PrefetchAnimal(result.AnimalName, result.Mutation)
	ThrowRevealSpin.Prefetch(result)
	ThrowAimController.Stop()
	BlackBars.Hide()
	if PlayOut(result, heldEgg, root, feet, forward) then
		Finish()
	elseif not ThrowState.Is("Idle") then
		-- Nothing to show, but the animal is already won.
		SendFinish()
		Cleanup()
	end
end

-- The whole sequence, with any error in it cleaned up the way a death is.
local function RunGuarded(character: Model, humanoid: Humanoid, root: BasePart)
	local ok, err = xpcall(RunSequence, debug.traceback, character, humanoid, root)
	if ok then
		return
	end
	warn(`[ThrowController] the throw broke, cleaning up: {err}`)
	if ThrowState.Is("Idle") then
		return
	end
	-- The server may have accepted the throw already; a Finish with none pending
	-- does nothing.
	if not ThrowState.Is("Aiming") then
		SendFinish()
	end
	Cleanup()
end

-- A death mid-throw: once thrown, the animal is already won (the server saved it
-- on Request), and the server hands its Tool over on CharacterRemoving too.
local function OnCharacterRemoving()
	if ThrowState.Is("Idle") then
		return
	end
	if ThrowState.Is("Playing") or ThrowState.Is("Reveal") then
		SendFinish()
	end
	Cleanup()
end

-- Whether a throw is on screen, from pressing the button to dismissing the reveal
-- - for anything that shouldn't interrupt it.
function ThrowController.IsThrowing(): boolean
	return not ThrowState.Is("Idle")
end

-- Whether a throw could start now: in the hub, on foot, not training and not
-- already throwing, with no other sequence (a fuse reveal, a UFO) on screen, and
-- clear of the barbell's ring, which would start a curl mid-aim.
function ThrowController.CanThrow(): boolean
	if not ready or ThrowController.IsThrowing() or PopupController.IsBlocked() then
		return false
	end
	local _, humanoid, root = ThrowPlayer.GetRig()
	if not (humanoid and root) or humanoid.Sit or MountController.IsMounted() then
		return false
	end
	if PlayerDataClient.Get(TrainingConfig.X2Boost.ON_TRAINING_VALUE) then
		return false
	end
	return ThrowZone.Contains(root.Position) and not TrainingController.IsInTrainingRing(root.Position)
end

-- How many animals the player carries. Each is a Tool with an AnimalId.
local function CountAnimals(): number
	local count = 0
	local function CountIn(container: Instance?)
		for _, child in if container then container:GetChildren() else {} do
			if child:IsA("Tool") and child:GetAttribute("AnimalId") then
				count += 1
			end
		end
	end
	CountIn(localPlayer:FindFirstChildOfClass("Backpack"))
	CountIn(localPlayer.Character)
	return count
end

-- Starts a throw where the player stands.
function ThrowController.Begin()
	local character, humanoid, root = ThrowPlayer.GetRig()
	if not (character and humanoid and root) or not ThrowController.CanThrow() then
		return
	end
	-- Said before the aim rather than after it; the server checks again.
	if CountAnimals() >= InventoryConfig.MAX_ANIMALS then
		NotificationController.Show("error", ThrowConfig.INVENTORY_FULL_TEXT)
		return
	end
	ThrowState.Phase = "Aiming"
	ThrowController.Changed:Fire()
	PopupController.CloseCurrent()
	PopupController.SetBlocked(HUD_HOLD, true)
	SetHUDAway(true)
	task.spawn(RunGuarded, character, humanoid, root)
end

function ThrowController.Start()
	localPlayer.CharacterRemoving:Connect(OnCharacterRemoving)
	local gui = UIRef.Await({ "ThrowGui" }) :: ScreenGui
	ThrowAimController.Bind(gui)
	ThrowEgg.Bind(gui)
	ThrowHatchController.Bind(gui)
	ThrowRevealController.Bind(gui)
	ThrowAreaBanner.Bind(gui)
	ThrowHeightCounter.Bind(gui)
	ThrowSpeedLines.Bind(gui)
	ThrowProps.LoadEggs()
	ready = true
end

return ThrowController
