--[[
	GoldenHourEvent

	Gameplay half of the Golden Hour event, driven by EventsService (StartEvent /
	UpdateEvent / StopEvent). While it runs every player's base income is
	multiplied by GoldenHourEventConfig.MONEY_MULTIPLIER, through IncomeBoosts.

	The sky, the HUD timer, the toasts and the end are EventsService's; the coin
	rain and the start flash are the client's (GoldenHourEventController). This
	module only flips the multiplier and refreshes the rate every placed or held
	animal caches in its MoneyPerSecond attribute, so the "+$" popups show what
	is actually paid from the first second to the last.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local GoldenHourEventConfig = require(ReplicatedStorage.Shared.Configs.Events.GoldenHourEventConfig)

-- Injected in Start() from Services: AnimalsService requires this module
-- (through IncomeBoosts), so requiring it back would cycle.
local AnimalsService

local GoldenHourEvent = {}

local active = false

local function RefreshEveryRate()
	for _, player in Players:GetPlayers() do
		AnimalsService.RefreshMoneyPerSecond(player)
	end
end

function GoldenHourEvent.GetMoneyMultiplier(): number
	return if active then GoldenHourEventConfig.MONEY_MULTIPLIER else 1
end

function GoldenHourEvent.StartEvent(_eventData: { [string]: any })
	active = true
	RefreshEveryRate()
end

function GoldenHourEvent.UpdateEvent(_secondsLeft: number) end

function GoldenHourEvent.StopEvent()
	active = false
	RefreshEveryRate()
end

function GoldenHourEvent.Start(Services: { [string]: any })
	AnimalsService = Services.AnimalsService
end

return GoldenHourEvent
