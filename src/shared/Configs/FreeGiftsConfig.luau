--[[
	FreeGiftsConfig

	The three free gift spins (Main.Frames.FreeGifts). Each tier can be spun
	once every IntervalMinutes of session time, counted from the join and then
	from its last spin, and every session starts fresh; a spin that isn't used
	just waits, it never stacks. Pool entries use DailyRewardsConfig's reward shape so
	RewardsService pays them, and Weight is relative - the panel shows each
	entry's share of its pool's total as the chance.

	AreaEgg / AreaPet entries are rolled up front by FreeGiftsService (the same
	RewardsService.RollReward the playtime tiers use), so the panel and the spin
	strip show the exact egg or pet a spin would pay.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DailyRewardsConfig = require(ReplicatedStorage.Shared.Configs.DailyRewardsConfig)
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)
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
local SPEED_BOOST_IMAGE = RewardImages.SPEED_BOOST
local FREEZE_GUARDS_IMAGE = "rbxassetid://74849469872550"

local FreeGiftsConfig = {}

-- How long the spin strip scrolls. FreeGiftsService pays the prize this long
-- after the spin, as the strip lands, so the inventory doesn't spoil it.
FreeGiftsConfig.SpinSeconds = 5

FreeGiftsConfig.Tiers = {
	{
		IntervalMinutes = 5,
		Pool = {
			{ Weight = 32, Reward = { Type = "MoneyBoost", Multiplier = 2, DurationMinutes = 5, Image = CASH_BOOST_IMAGE } },
			{ Weight = 32, Reward = { Type = "SpeedBoost", Multiplier = 2, DurationMinutes = 5, Image = SPEED_BOOST_IMAGE } },
			{ Weight = 30, Reward = { Type = "AreaEgg" } },
			{ Weight = 5.5, Reward = { Type = "AreaPet" } },
			{ Weight = 0.5, Reward = { Type = "FreezeGuards", Amount = 1, Image = FREEZE_GUARDS_IMAGE } },
		},
	},
	{
		IntervalMinutes = 15,
		Pool = {
			{ Weight = 22, Reward = { Type = "MoneyBoost", Multiplier = 2, DurationMinutes = 10, Image = CASH_BOOST_IMAGE } },
			{ Weight = 22, Reward = { Type = "SpeedBoost", Multiplier = 2, DurationMinutes = 10, Image = SPEED_BOOST_IMAGE } },
			{ Weight = 10, Reward = { Type = "MoneyBoost", Multiplier = 3, DurationMinutes = 5, Image = CASH_BOOST_IMAGE } },
			{ Weight = 10, Reward = { Type = "SpeedBoost", Multiplier = 3, DurationMinutes = 5, Image = SPEED_BOOST_IMAGE } },
			{ Weight = 28, Reward = { Type = "AreaEgg", RareOdds = 3 } },
			{ Weight = 6, Reward = { Type = "AreaPet", RareOdds = 3 } },
			{ Weight = 2, Reward = { Type = "FreezeGuards", Amount = 1, Image = FREEZE_GUARDS_IMAGE } },
		},
	},
	{
		IntervalMinutes = 60,
		Pool = {
			{ Weight = 15, Reward = { Type = "MoneyBoost", Multiplier = 2, DurationMinutes = 30, Image = CASH_BOOST_IMAGE } },
			{ Weight = 15, Reward = { Type = "SpeedBoost", Multiplier = 2, DurationMinutes = 30, Image = SPEED_BOOST_IMAGE } },
			{ Weight = 13, Reward = { Type = "MoneyBoost", Multiplier = 3, DurationMinutes = 10, Image = CASH_BOOST_IMAGE } },
			{ Weight = 13, Reward = { Type = "SpeedBoost", Multiplier = 3, DurationMinutes = 10, Image = SPEED_BOOST_IMAGE } },
			{ Weight = 24, Reward = { Type = "AreaEgg", RareOdds = 5 } },
			{ Weight = 15, Reward = { Type = "AreaPet", RareOdds = 5 } },
			{ Weight = 5, Reward = { Type = "FreezeGuards", Amount = 1, Image = FREEZE_GUARDS_IMAGE } },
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
local SPEED_COLOR = Color3.fromRGB(255, 214, 40)
local FREEZE_COLOR = Color3.fromRGB(130, 220, 255)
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

local function stripSuffix(name: string, suffix: string): string
	if name:sub(-#suffix) == suffix then
		return name:sub(1, -#suffix - 1)
	end
	return name
end

-- How one reward reads on a panel slot and on the spin strip. Pass the rolled
-- Egg / Pet for area entries; an unrolled one still gets a generic slot.
function FreeGiftsConfig.GetSlotDisplay(reward: DailyRewardsConfig.DailyReward): SlotDisplay
	local image = DailyRewardsConfig.GetDisplay(reward)
	if reward.Type == "MoneyBoost" or reward.Type == "SpeedBoost" then
		local isCash = reward.Type == "MoneyBoost"
		local multiplier = `x{reward.Multiplier or 2}`
		local minutes = reward.DurationMinutes or 0
		return {
			Image = image,
			Amount = multiplier,
			Duration = `{minutes}m`,
			Name = multiplier,
			Sub = `{if isCash then "CASH" else "SPEED"} {minutes}min`,
			Color = if isCash then CASH_COLOR else SPEED_COLOR,
		}
	elseif reward.Type == "FreezeGuards" then
		local amount = reward.Amount or 1
		return {
			Image = image,
			Amount = if amount > 1 then `x{amount}` else "",
			Duration = "",
			Name = "FREEZE",
			Sub = "GUARDS",
			Color = FREEZE_COLOR,
		}
	elseif reward.Type == "Egg" or reward.Type == "Pet" then
		local isEgg = reward.Type == "Egg"
		local name = reward.Name or ""
		local rarity = if isEgg then EggsConfig.Eggs[name] and EggsConfig.Eggs[name].Rarity else AnimalsConfig.GetRarity(name)
		return {
			Image = image,
			Amount = "",
			Duration = "",
			Name = if isEgg then stripSuffix(name, " Egg") else name,
			Sub = if isEgg then "EGG" else "PET",
			Color = rarity and FreeGiftsConfig.RARITY_COLORS[rarity] or FALLBACK_COLOR,
		}
	end
	local _, label = DailyRewardsConfig.GetDisplay(reward)
	return { Image = image, Amount = "", Duration = "", Name = label, Sub = "", Color = FALLBACK_COLOR }
end

return FreeGiftsConfig
