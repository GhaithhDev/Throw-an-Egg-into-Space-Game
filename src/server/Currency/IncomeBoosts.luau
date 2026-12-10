--[[
	IncomeBoosts

	The boosts on base income that depend on the moment rather than on the
	player's progress: MoneyBoostService's timed x2, the friends in the server
	(FriendBoostService) and a running Golden Hour (GoldenHourEvent).

	AnimalsService.GetAnimalMoneyPerSecond multiplies by it, so Tick's payout
	and the animals' "+$" popups include it. CurrencyService divides it back
	out for the "Cash/s" column and for the base rate that sizes rewards and
	packs, so a player can't time their claims around a boost.
]]

--//Services
local ServerScriptService = game:GetService("ServerScriptService")

--//Services
local FriendBoostService = require(ServerScriptService.Server.Currency.FriendBoostService)
local GoldenHourEvent = require(ServerScriptService.Server.Events.GoldenHourEvent)
local MoneyBoostService = require(ServerScriptService.Server.Currency.MoneyBoostService)

local IncomeBoosts = {}

function IncomeBoosts.GetMultiplier(player: Player): number
	return MoneyBoostService.GetMultiplierForPlayer(player)
		* FriendBoostService.GetMultiplierForPlayer(player)
		* GoldenHourEvent.GetMoneyMultiplier()
end

return IncomeBoosts
