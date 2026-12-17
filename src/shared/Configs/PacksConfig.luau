local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerProgress = require(ReplicatedStorage.Shared.Modules.PlayerProgress)

export type PackEntry = {
	-- Money: minutes of the buyer's pet income. Power: minutes of their
	-- barbell Power/s (PlayerProgress). Either way the pack keeps its value
	-- at every stage instead of going worthless after the mid-game.
	Minutes: number,
	-- Never paid less than this - a brand-new player's income and barbell
	-- rate are tiny. The Money minimums are the packs' old fixed amounts.
	Minimum: number,
}

-- One-shot currency/stat packs sold in the Shop's Money and Power sections.
-- Each list is positionally matched to its MonetizationConfig.DevProducts
-- array (Money[1] <-> DevProducts.MoneyPack[1], etc.), the same convention
-- PowerBoostConfig uses for DevProducts.PowerBoost.
--
-- GetAmount is the single source of truth for both halves of a pack:
-- PacksService grants it server-side, ShopController writes it into the tile
-- label and PainPointOffersService sizes its offer with it, so the price tag
-- and the payout can't drift apart.
local PacksConfig = {
	Money = {
		{ Minutes = 5, Minimum = 50_000 },
		{ Minutes = 10, Minimum = 100_000 },
		{ Minutes = 25, Minimum = 250_000 },
		{ Minutes = 50, Minimum = 500_000 },
		{ Minutes = 100, Minimum = 1_000_000 },
	} :: { PackEntry },

	Power = {
		{ Minutes = 10, Minimum = 2_000 },
		{ Minutes = 30, Minimum = 5_000 },
		{ Minutes = 60, Minimum = 10_000 },
		{ Minutes = 120, Minimum = 20_000 },
		{ Minutes = 240, Minimum = 40_000 },
	} :: { PackEntry },
}

-- What pack `index` of `section` ("Money" or "Power") pays a player with this
-- progress right now, or nil for an unknown pack.
function PacksConfig.GetAmount(section: string, index: number, progress: PlayerProgress.Progress): number?
	local entries = (PacksConfig :: any)[section]
	local entry = entries and entries[index]
	if not entry then
		return nil
	end
	local perSecond = if section == "Money" then progress.IncomePerSecond else progress.PowerPerSecond
	return math.max(entry.Minimum, math.floor(perSecond * 60 * entry.Minutes))
end

return PacksConfig
