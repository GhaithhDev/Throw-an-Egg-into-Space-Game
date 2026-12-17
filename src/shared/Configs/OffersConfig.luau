--[[
	OffersConfig

	The Robux daily deal, a developer product (MonetizationConfig.DevProducts.
	DailyDeal) whose reward pays through RewardsService.Grant, in the daily
	rewards' vocabulary (DailyRewardsConfig.DailyReward).

	Daily deal (DailyDealService, DailyDealController): one product, a
	different animal every day, sold in the Shop's Daily Deal section. Today's
	deal is picked from DAILY_DEAL.Pool by the UTC date, so it's the same for
	everyone in every server, and the section counts down to midnight UTC.
	One purchase per player per day. The pool is every animal of MIN_RARITY or
	rarer; the product never changes, and its Roblox prompt only shows its
	fixed name, icon and price, so it's named "Daily Deal" with a mystery icon.
	A product left at 0 is free in Studio and hidden in a live game.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)

local OffersConfig = {}

OffersConfig.DAILY_DEAL = {
	TITLE = "Daily Deal",
	-- Shifts which pool entry falls on which day (0 = the epoch's day 0 gets
	-- the first entry).
	DAY_OFFSET = 0,
	-- The deal is one animal of this rarity or rarer (AnimalsConfig.RARITY_ORDER),
	-- at SIZE_ROLL (the size roll a throw gives, AnimalsConfig.SCALE_ROLL_MIN..
	-- MAX; each step up halves the odds, so 5 is a big one about 1 animal in 16
	-- reaches). Every such animal is in the pool, so a new Cosmic, Secret or
	-- Eternal animal joins the deals by itself.
	-- Changing these, or adding, renaming or re-rarity-ing such an animal,
	-- reshuffles which deal falls on which day (DealOn indexes the pool), so
	-- ship it with every server updating at once.
	MIN_RARITY = "Cosmic",
	SIZE_ROLL = 5,
	-- Filled below: { Name = "Kraken", Animal = "Kraken", Rewards = { the Pet
	-- reward } }, one a day in turn.
	Pool = {} :: { { Name: string, Animal: string, Rewards: { any } } },
}

-- The pool, in name order: every animal at MIN_RARITY or rarer. Name order
-- mixes the areas, so the days don't climb from weakest to strongest.
do
	local deal = OffersConfig.DAILY_DEAL
	local minRank = AnimalsConfig.RarityRank(deal.MIN_RARITY)
	assert(minRank > 0, `OffersConfig: DAILY_DEAL.MIN_RARITY "{deal.MIN_RARITY}" isn't a rarity`)
	local names = {}
	for name in AnimalsConfig.Pets do
		if AnimalsConfig.RarityRank(AnimalsConfig.GetRarity(name)) >= minRank then
			table.insert(names, name)
		end
	end
	table.sort(names)
	for _, name in names do
		table.insert(deal.Pool, {
			Name = name,
			Animal = name,
			Rewards = { { Type = "Pet", Name = name, Scale = AnimalsConfig.GetScaleForRoll(name, deal.SIZE_ROLL) } },
		})
	end
	assert(#deal.Pool > 0, "OffersConfig: no animal is rare enough for the daily deal")
end

-- Shared text. {time} is a countdown ("23:59:59").
OffersConfig.TEXT = {
	BUY_FALLBACK = "BUY",
	BOUGHT = "BOUGHT",
	ALREADY_BOUGHT = "You already bought this.",
	-- A second press while the first purchase is still going through.
	PURCHASE_PENDING = "Your purchase is on its way!",
	UNAVAILABLE = "This offer isn't available yet.",
	THANKS = "Thanks! Enjoy your {offer}!",
	-- The Shop's Daily Deal section: the countdown to the next deal, and the
	-- animal's species income line ({income} like the Cash counter; its size
	-- scales what it really pays).
	NEXT_DEAL = "New deal in {time}",
	DEAL_INCOME = "${income}/s base",
}

-- Today's deal number (UTC day count since the epoch) for a server time.
function OffersConfig.DayOf(serverTime: number): number
	return math.floor(serverTime / 86400)
end

-- The deal sold on day `day`.
function OffersConfig.DealOn(day: number)
	local pool = OffersConfig.DAILY_DEAL.Pool
	return pool[(day + OffersConfig.DAILY_DEAL.DAY_OFFSET) % #pool + 1]
end

-- Seconds from `serverTime` to the next UTC midnight (the next deal).
function OffersConfig.SecondsToNextDeal(serverTime: number): number
	return (OffersConfig.DayOf(serverTime) + 1) * 86400 - serverTime
end

return OffersConfig
