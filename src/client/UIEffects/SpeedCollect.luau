--!strict
--[[
	SpeedCollect

	The "+X [speed]" collect effect: a Shared.Packages.CollectEffect aimed at
	HUD.Stats.Speed. When PlayerData.Speed goes up while the player is being
	abducted by a UFO (UFOEventController.IsAbducting) or running on the treadmill
	(PlayerData.OnTreadmill), the gain bursts out of its source - the character for
	the UFO, the top of the treadmill model for the treadmill - and flies into the
	counter. The gain is split evenly across the source's frames and each frame
	shows its share. Any other Speed gain plays nothing.

	The counter ticks up per landing: SpeedDisplayController shows Speed minus
	InFlightValue(), and listens to Changed, which fires only after the in-flight
	value is updated - so the display never sees the raw jump.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

--//Configs
local SpeedCollectConfig = require(ReplicatedStorage.Shared.Configs.UIEffects.SpeedCollect)
local TreadmillConfig = require(ReplicatedStorage.Shared.Configs.TreadmillConfig)

--//Packages
local CollectEffect = require(ReplicatedStorage.Shared.Packages.CollectEffect)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local TreadmillController = require(script.Parent.Parent.Plot.TreadmillController)
local UFOEventController = require(script.Parent.Parent.Events.UFOEventController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local GUI_NAME = "SpeedCollect"
local GUI_DISPLAY_ORDER = 150 -- above Main (0), below confetti (199)

local SpeedCollect = {}

-- Created at load, not in Start, so SpeedDisplayController can connect to it whatever
-- order the bootstrap's task.spawn'd Starts happen to run in.
local changed = Instance.new("BindableEvent")
changed.Name = "SpeedCollectChanged"
SpeedCollect.Changed = changed.Event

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

-- Where a Speed gain came from and where its frames should burst out of, or nil
-- for a gain this effect doesn't cover. The UFO wins: the treadmill can't be
-- running while the character is lifted into a ship.
local function SourceOf(onTreadmill: BoolValue): ({ Frames: number, BurstSound: boolean? }?, Vector3?)
	if UFOEventController.IsAbducting() then
		local character = localPlayer.Character
		return SpeedCollectConfig.UFO, if character then ModelUtils.GetModelTop(character) else nil
	end
	if onTreadmill.Value then
		local treadmill = TreadmillController.GetTreadmillModel()
		return SpeedCollectConfig.Treadmill, if treadmill then ModelUtils.GetModelTop(treadmill) else nil
	end
	return nil, nil
end

-- The Speed still flying toward the counter.
function SpeedCollect.InFlightValue(): number
	return if effect then effect:InFlightValue() else 0
end

-- Stops new bursts while a full-screen panel (the Flappy Bird mini game) is up;
-- frames already flying just finish.
function SpeedCollect.SetHidden(value: boolean)
	hidden = value
end

function SpeedCollect.Start()
	local speedFrame = UIRef.Await({ "HUD", "Stats", "Speed" }) :: ImageLabel
	local speedAmount = speedFrame:WaitForChild("Amount") :: TextLabel

	local config = table.clone(SpeedCollectConfig.Effect) :: any
	config.Name = GUI_NAME
	config.DisplayOrder = GUI_DISPLAY_ORDER
	config.LandSoundMinInterval = SpeedCollectConfig.Sounds.LandMinInterval

	-- Stats.Speed is the speed icon itself, so it's both where the frames fly and
	-- the image they copy. Only the amount shakes, so nothing fights the Stats
	-- column's layout or HUDSlideController's slide.
	effect = CollectEffect.new({
		Target = speedFrame,
		Icon = speedFrame,
		AmountLabel = speedAmount,
		ShakeTargets = { speedAmount },
		Config = config,
		BurstSound = SfxSound(SpeedCollectConfig.Sounds.Burst),
		LandSound = SfxSound(SpeedCollectConfig.Sounds.Land),
		-- through SoundController so the Settings SFX slider still scales them
		PlaySound = function(sound: Sound)
			SoundController.PlayLocalSound(sound)
		end,
	})
	effect.Changed:Connect(function()
		changed:Fire()
	end)

	local speedValue = PlayerDataClient.Await("Speed") :: NumberValue
	local onTreadmill = PlayerDataClient.Await(TreadmillConfig.X2Boost.ON_TREADMILL_VALUE) :: BoolValue

	-- Seeded before connecting so the initial data sync's value doesn't read as a gain.
	local lastSpeed = speedValue.Value
	speedValue:GetPropertyChangedSignal("Value"):Connect(function()
		local delta = speedValue.Value - lastSpeed
		lastSpeed = speedValue.Value
		if delta > 0 and not hidden then
			local source, origin = SourceOf(onTreadmill)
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

return SpeedCollect
