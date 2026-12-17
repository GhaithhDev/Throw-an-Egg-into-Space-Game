--!strict
--[[
	PowerCollect

	The "+X [Power]" collect effect: a Shared.Packages.CollectEffect aimed at
	HUD.Stats.Power. When PlayerData.Power goes up while the player is being
	abducted by a UFO (UFOEventController.IsAbducting) or doing training on the bar
	(PlayerData.OnTraining), the gain bursts out of its source - the character for
	the UFO, the top of the barbell model for the barbell - and flies into the
	counter. The gain is split evenly across the source's frames and each frame
	shows its share. Any other Power gain plays nothing.

	The counter ticks up per landing: PowerDisplayController shows Power minus
	InFlightValue(), and listens to Changed, which fires only after the in-flight
	value is updated - so the display never sees the raw jump.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

--//Configs
local PowerCollectConfig = require(ReplicatedStorage.Shared.Configs.UIEffects.PowerCollect)
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Packages
local CollectEffect = require(ReplicatedStorage.Shared.Packages.CollectEffect)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local TrainingController = require(script.Parent.Parent.Plot.TrainingController)
local UFOEventController = require(script.Parent.Parent.Events.UFOEventController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local GUI_NAME = "PowerCollect"
local GUI_DISPLAY_ORDER = 150 -- above Main (0), below confetti (199)

local PowerCollect = {}

-- Created at load, not in Start, so PowerDisplayController can connect to it whatever
-- order the bootstrap's task.spawn'd Starts happen to run in.
local changed = Instance.new("BindableEvent")
changed.Name = "PowerCollectChanged"
PowerCollect.Changed = changed.Event

--//Cache
local effect: any = nil
local hidden = false -- SetHidden: gains made meanwhile land in the counter without a burst
local localPlayer = Players.LocalPlayer

local function SfxSound(name: string?): Sound?
	if typeof(name) ~= "string" or name == "" then
		return nil
	end
	local sfx = SoundService:FindFirstChild("SFX")
	local sound = sfx and sfx:FindFirstChild(name)
	return if sound and sound:IsA("Sound") then sound else nil
end

-- Where a Power gain came from and where its frames should burst out of, or nil
-- for a gain this effect doesn't cover. The UFO wins: the barbell can't be
-- running while the character is lifted into a ship.
local function SourceOf(onTraining: BoolValue): ({ Frames: number, BurstSound: boolean? }?, Vector3?)
	if UFOEventController.IsAbducting() then
		local character = localPlayer.Character
		return PowerCollectConfig.UFO, if character then ModelUtils.GetModelTop(character) else nil
	end
	if onTraining.Value then
		local training = TrainingController.GetTrainingModel()
		return PowerCollectConfig.Training, if training then ModelUtils.GetModelTop(training) else nil
	end
	return nil, nil
end

-- The Power still flying toward the counter.
function PowerCollect.InFlightValue(): number
	return if effect then effect:InFlightValue() else 0
end

-- Stops new bursts while a full-screen panel (the Flappy Bird mini game) is up;
-- frames already flying just finish.
function PowerCollect.SetHidden(value: boolean)
	hidden = value
end

function PowerCollect.Start()
	local powerFrame = UIRef.Await({ "HUD", "Stats", "Power" }) :: ImageLabel
	local powerAmount = powerFrame:WaitForChild("Amount") :: TextLabel

	local config = table.clone(PowerCollectConfig.Effect) :: any
	config.Name = GUI_NAME
	config.DisplayOrder = GUI_DISPLAY_ORDER
	config.LandSoundMinInterval = PowerCollectConfig.Sounds.LandMinInterval

	-- Stats.Power is the Power icon itself, so it's both where the frames fly and
	-- the image they copy. Only the amount shakes, so nothing fights the Stats
	-- column's layout or HUDSlideController's slide.
	effect = CollectEffect.new({
		Target = powerFrame,
		Icon = powerFrame,
		AmountLabel = powerAmount,
		ShakeTargets = { powerAmount },
		Config = config,
		BurstSound = SfxSound(PowerCollectConfig.Sounds.Burst),
		LandSound = SfxSound(PowerCollectConfig.Sounds.Land),
		-- through SoundController so the Settings SFX slider still scales them
		PlaySound = function(sound: Sound)
			SoundController.PlayLocalSound(sound)
		end,
	})
	effect.Changed:Connect(function()
		changed:Fire()
	end)

	local powerValue = PlayerDataClient.Await("Power") :: NumberValue
	local onTraining = PlayerDataClient.Await(TrainingConfig.X2Boost.ON_TRAINING_VALUE) :: BoolValue

	-- Seeded before connecting so the initial data sync's value doesn't read as a gain.
	local lastPower = powerValue.Value
	powerValue:GetPropertyChangedSignal("Value"):Connect(function()
		local delta = powerValue.Value - lastPower
		lastPower = powerValue.Value
		if delta > 0 and not hidden then
			local source, origin = SourceOf(onTraining)
			if source then
				local frames = math.max(source.Frames, 1)
				effect:Play(frames, origin, {
					Value = delta,
					Text = `+{NumberFormat.Format(delta / frames)}`,
					BurstSound = source.BurstSound,
				})
			end
		end
		-- always, so a spend (or a gain from another source) still refreshes the display
		changed:Fire()
	end)
end

return PowerCollect
