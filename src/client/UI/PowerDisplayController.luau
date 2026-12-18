--[[
	PowerDisplayController

	Writes the Power stat into HUD.Stats.Power.Amount. The number shown is
	PlayerData.Power minus what's still flying in (UIEffects/PowerCollect), so a UFO
	or barbell gain ticks up as its frames land instead of jumping. It refreshes
	off PowerCollect.Changed rather than the raw NumberValue because PowerCollect
	fires that only after its in-flight value is up to date.

	With the throw turned down on the power adjuster (Throw/ThrowPowerChoice) it
	reads "<chosen>/<power>", so a short throw never comes as a surprise.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local PowerCollect = require(script.Parent.Parent.UIEffects.PowerCollect)
local ThrowPowerChoice = require(script.Parent.Parent.Throw.ThrowPowerChoice)
local UIRef = require(script.Parent.UIRef)

local PowerDisplayController = {}

local amountLabel: TextLabel

local function Refresh(powerValue: NumberValue)
	local shown = math.max(powerValue.Value - PowerCollect.InFlightValue(), 0)
	if ThrowPowerChoice.IsMax() then
		amountLabel.Text = NumberFormat.Format(shown)
	else
		amountLabel.Text = `{NumberFormat.Format(math.min(ThrowPowerChoice.Get(), shown))}/{NumberFormat.Format(shown)}`
	end
end

function PowerDisplayController.Start()
	amountLabel = UIRef.Await({ "HUD", "Stats", "Power", "Amount" }) :: TextLabel

	local powerValue = PlayerDataClient.Await("Power") :: NumberValue

	PowerCollect.Changed:Connect(function()
		Refresh(powerValue)
	end)
	ThrowPowerChoice.Changed:Connect(function()
		Refresh(powerValue)
	end)
	Refresh(powerValue)
end

return PowerDisplayController
