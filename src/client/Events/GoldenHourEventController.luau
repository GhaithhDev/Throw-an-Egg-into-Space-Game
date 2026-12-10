--[[
	GoldenHourEventController

	What the player sees of a Golden Hour, driven by EventsController
	(StartEvent / UpdateEvent / StopEvent). The moment it starts: a golden
	screen flash with a cash sting (FlashScreen's Gold mode) and a vibration on
	the same frame, and coins start tumbling through the air in front of the
	camera (Camera/CameraIconRain) until it ends, when the last ones finish
	falling. A player who joins while it's already on gets the rain already
	mid-fall, without the start beat. The doubled income, the gold sky and the
	HUD timer come from the server and EventsController.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local GoldenHourEventConfig = require(ReplicatedStorage.Shared.Configs.Events.GoldenHourEventConfig)

--//Packages
local HapticUtils = require(ReplicatedStorage.Shared.Packages.HapticUtils)

--//Controllers
local CameraIconRain = require(script.Parent.Parent.Camera.CameraIconRain)
local FlashScreen = require(script.Parent.Parent.UIEffects.FlashScreen)

-- What EventsController hands every event controller's StartEvent.
type EventData = { Id: string, EndsAt: number, Config: any, AlreadyRunning: boolean }

local GoldenHourEventController = {}

local function PlayStartBeat()
	task.spawn(FlashScreen.Flash, GoldenHourEventConfig.START_FLASH)
	HapticUtils.Play(GoldenHourEventConfig.START_HAPTIC)
end

function GoldenHourEventController.StartEvent(eventData: EventData)
	-- Before the beat, so the rain still starts if anything in the beat fails.
	CameraIconRain.Play(GoldenHourEventConfig.RAIN_PRESET, eventData.AlreadyRunning)
	if not eventData.AlreadyRunning then
		PlayStartBeat()
	end
end

function GoldenHourEventController.UpdateEvent(_secondsLeft: number) end

function GoldenHourEventController.StopEvent()
	CameraIconRain.Stop(GoldenHourEventConfig.RAIN_PRESET)
end

return GoldenHourEventController
