--[[
	ThrowPowerChoice

	How much of their Power the player throws with - all of it unless they
	turned it down on the power adjuster (UI/PowerAdjustController). The throw
	sends Get() with its request (ThrowReleaseController), and the server caps
	it to PlayerData.Power, so this can only ever make a throw shorter.

	"Max" is its own state, not a number: a player at max keeps throwing at
	full Power as it grows, while one who picked 458 stays at 458. The choice
	lasts the session only - a rejoin is back at max, so nobody comes back
	days later wondering why their throws fall short.

	Changed fires when the choice or PlayerData.Power changes - everything
	that can move Get() or IsMax().
]]

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)

local ThrowPowerChoice = {}

local changed = Instance.new("BindableEvent")
changed.Name = "ThrowPowerChoiceChanged"
ThrowPowerChoice.Changed = changed.Event

-- nil = max (follow Power as it grows).
local chosen: number? = nil

-- The player's full Power, the most a throw can use.
function ThrowPowerChoice.GetMax(): number
	return PlayerDataClient.Get("Power") or 0
end

function ThrowPowerChoice.IsMax(): boolean
	return chosen == nil or chosen >= ThrowPowerChoice.GetMax()
end

-- The Power the next throw uses.
function ThrowPowerChoice.Get(): number
	local max = ThrowPowerChoice.GetMax()
	return if chosen then math.min(chosen, max) else max
end

-- `power` at or over the full Power (or nil) goes back to max.
function ThrowPowerChoice.Set(power: number?)
	local new = if power and power < ThrowPowerChoice.GetMax() then math.max(math.round(power), 0) else nil
	if new == chosen then
		return
	end
	chosen = new
	changed:Fire()
end

function ThrowPowerChoice.Start()
	PlayerDataClient.Observe("Power", function()
		-- Power fell to or under the choice (a rebirth): that's max now.
		if chosen and chosen >= ThrowPowerChoice.GetMax() then
			chosen = nil
		end
		changed:Fire()
	end)
end

return ThrowPowerChoice
