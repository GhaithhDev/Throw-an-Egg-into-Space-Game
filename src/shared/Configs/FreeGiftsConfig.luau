--[[
	FreeGiftsConfig

	The three free gift spins (Main.Frames.FreeGifts). Each tier can be spun
	once every IntervalMinutes of session time, counted from the join and then
	from its last spin, and every session starts fresh; a spin that isn't used
	just waits, it never stacks. Pool entries use DailyRewardsConfig's reward shape so
	RewardsService pays them, and Weight is relative - the panel shows each
	entry's share of its pool's total as the chance.

	AreaPet entries are rolled up front by FreeGiftsService (the same
	RewardsService.RollReward the playtime tiers use), so the panel and the spin
	strip show the exact pet a spin would pay.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DailyRewardsConfig = require(ReplicatedStorage.Shared.Configs.DailyRewardsConfig)
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local RewardImages = require(ReplicatedStorage.Shared.Configs.RewardImages)

export type PoolEntry = { Weight: number, Reward: DailyRewardsConfig.DailyReward }
export type Tier = { IntervalMinutes: number, Pool: { PoolEntry } }
export type SlotDisplay = {
	Image: string,
	Amount: string, -- top-right badge ("x2"), "" for none
	Duration: string, -- bottom-right badge ("5m"), "" for none
	Name: string, -- big coloured word on the spin strip
	Sub: string, -- white line under it
	Color: Color3,
}

local CASH_BOOST_IMAGE = RewardImages.MONEY_BOOST
local POWER_BOOST_IMAGE = RewardImages.POWER_BOOST

local FreeGiftsConfig = {}

-- How long the spin strip scrolls. FreeGiftsService pays the prize this long
-- after the spin, as the strip lands, so the inventory doesn't spoil it.
FreeGiftsConfig.SpinSeconds = 5

FreeGiftsConfig.Tiers = {
	{
		IntervalMinutes = 5,
		Pool = {
			{ Weight = 32, Reward = { Type = "MoneyBoost", Multiplier = 2, DurationMinutes = 5, Image = CASH_BOOST_IMAGE } },
			{ Weight = 32, Reward = { Type = "PowerBoost", Multiplier = 2, DurationMinutes = 5, Image = POWER_BOOST_IMAGE } },
			{ Weight = 36, Reward = { Type = "AreaPet" } },
		},
	},
	{
		IntervalMinutes = 15,
		Pool = {
			{ Weight = 22, Reward = { Type = "MoneyBoost", Multiplier = 2, DurationMinutes = 10, Image = CASH_BOOST_IMAGE } },
			{ Weight = 22, Reward = { Type = "PowerBoost", Multiplier = 2, DurationMinutes = 10, Image = POWER_BOOST_IMAGE } },
			{ Weight = 10, Reward = { Type = "MoneyBoost", Multiplier = 3, DurationMinutes = 5, Image = CASH_BOOST_IMAGE } },
			{ Weight = 10, Reward = { Type = "PowerBoost", Multiplier = 3, DurationMinutes = 5, Image = POWER_BOOST_IMAGE } },
			{ Weight = 36, Reward = { Type = "AreaPet", RareOdds = 3 } },
		},
	},
	{
		IntervalMinutes = 60,
		Pool = {
			{ Weight = 15, Reward = { Type = "MoneyBoost", Multiplier = 2, DurationMinutes = 30, Image = CASH_BOOST_IMAGE } },
			{ Weight = 15, Reward = { Type = "PowerBoost", Multiplier = 2, DurationMinutes = 30, Image = POWER_BOOST_IMAGE } },
			{ Weight = 13, Reward = { Type = "MoneyBoost", Multiplier = 3, DurationMinutes = 10, Image = CASH_BOOST_IMAGE } },
			{ Weight = 13, Reward = { Type = "PowerBoost", Multiplier = 3, DurationMinutes = 10, Image = POWER_BOOST_IMAGE } },
			{ Weight = 44, Reward = { Type = "AreaPet", RareOdds = 5 } },
		},
	},
} :: { Tier }

FreeGiftsConfig.RARITY_COLORS = {
	Common = Color3.fromRGB(200, 200, 200),
	UnCommon = Color3.fromRGB(90, 220, 90),
	Rare = Color3.fromRGB(40, 160, 255),
	Epic = Color3.fromRGB(170, 70, 255),
	Legendary = Color3.fromRGB(255, 170, 30),
	Mythic = Color3.fromRGB(255, 60, 60),
	Secret = Color3.fromRGB(245, 245, 245),
	Cosmic = Color3.fromRGB(120, 90, 255),
	Eternal = Color3.fromRGB(255, 105, 180),
}

local CASH_COLOR = Color3.fromRGB(60, 220, 60)
local POWER_COLOR = Color3.fromRGB(255, 214, 40)
local FALLBACK_COLOR = Color3.new(1, 1, 1)

function FreeGiftsConfig.GetChance(tier: Tier, entryIndex: number): number
	local total = 0
	for _, entry in tier.Pool do
		total += entry.Weight
	end
	return if total > 0 then tier.Pool[entryIndex].Weight / total else 0
end

-- "38.6%", "2%", "0.5%" - rounded to one decimal, which Luau drops when it's 0.
function FreeGiftsConfig.FormatChance(chance: number): string
	return `{math.floor(chance * 1000 + 0.5) / 10}%`
end

-- How one reward reads on a panel slot and on the spin strip. Pass the rolled
-- Pet for area entries; an unrolled one still gets a generic slot.
function FreeGiftsConfig.GetSlotDisplay(reward: DailyRewardsConfig.DailyReward): SlotDisplay
	local image = DailyRewardsConfig.GetDisplay(reward)
	if reward.Type == "MoneyBoost" or reward.Type == "PowerBoost" then
		local isCash = reward.Type == "MoneyBoost"
		local multiplier = `x{reward.Multiplier or 2}`
		local minutes = reward.DurationMinutes or 0
		return {
			Image = image,
			Amount = multiplier,
			Duration = `{minutes}m`,
			Name = multiplier,
			Sub = `{if isCash then "CASH" else "POWER"} {minutes}min`,
			Color = if isCash then CASH_COLOR else POWER_COLOR,
		}
	elseif reward.Type == "Pet" then
		local name = reward.Name or ""
		local rarity = AnimalsConfig.GetRarity(name)
		return {
			Image = image,
			Amount = "",
			Duration = "",
			Name = name,
			Sub = "PET",
			Color = rarity and FreeGiftsConfig.RARITY_COLORS[rarity] or FALLBACK_COLOR,
		}
	end
	local _, label = DailyRewardsConfig.GetDisplay(reward)
	return { Image = image, Amount = "", Duration = "", Name = label, Sub = "", Color = FALLBACK_COLOR }
end

return FreeGiftsConfig
