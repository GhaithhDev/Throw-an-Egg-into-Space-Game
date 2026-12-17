--[[
	PowerDisplayController

	Writes the Power stat into HUD.Stats.Power.Amount. The number shown is
	PlayerData.Power minus what's still flying in (UIEffects/PowerCollect), so a UFO
	or barbell gain ticks up as its frames land instead of jumping. It refreshes
	off PowerCollect.Changed rather than the raw NumberValue because PowerCollect
	fires that only after its in-flight value is up to date.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local PowerCollect = require(script.Parent.Parent.UIEffects.PowerCollect)
local UIRef = require(script.Parent.UIRef)

local PowerDisplayController = {}

local amountLabel: TextLabel

local function Refresh(powerValue: NumberValue)
	local shown = math.max(powerValue.Value - PowerCollect.InFlightValue(), 0)
	amountLabel.Text = NumberFormat.Format(shown)
end

function PowerDisplayController.Start()
	amountLabel = UIRef.Await({ "HUD", "Stats", "Power", "Amount" }) :: TextLabel

	local powerValue = PlayerDataClient.Await("Power") :: NumberValue

	PowerCollect.Changed:Connect(function()
		Refresh(powerValue)
	end)
	Refresh(powerValue)
end

return PowerDisplayController
