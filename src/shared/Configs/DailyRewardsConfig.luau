--[[
	DailyRewardsConfig

	One reward per day of a 7-day streak. The next day unlocks
	ClaimCooldownSeconds after the last claim; going longer than
	StreakResetSeconds without claiming drops the player back to Day 1, and
	claiming Day 7 wraps the cycle back to Day 1.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local PlayerProgress = require(ReplicatedStorage.Shared.Modules.PlayerProgress)

-- Cash / Power / Pet are fixed. The rest scale with the player
-- (PlayerProgress), so a reward is worth the same effort at every stage and a
-- fresh server's playtime tiers can't be farmed into a skip:
--   CashMinutes / PowerMinutes - Minutes of their income / barbell Power,
--     never less than Amount (a brand-new player earns nothing yet)
--   AreaPet - rolled from their best area; RareOdds multiplies the weight of
--     its two rarest animals (AreasConfig.RollRewardAnimal)
-- Resolve turns a scaled reward into the fixed one it pays right now.
--
-- AreaPet is rolled once, up front, by RewardsService.RollReward and handed to
-- the client as a plain Pet reward, so a card shows the exact animal the claim
-- will pay. The Cash and Power kinds stay scaled and are resolved client-side
-- every time PlayerProgress moves.
-- MoneyBoost and PowerBoost pay no stat at all, they start a timed multiplier
-- on passive pet income (MoneyBoostService) or barbell Power
-- (PowerBoostService). Resolve leaves both alone since neither is worth an
-- amount that scales with progress.
export type DailyReward = {
	Type: "Cash" | "Power" | "Pet" | "CashMinutes" | "PowerMinutes" | "AreaPet" | "MoneyBoost" | "PowerBoost",
	Amount: number?, -- Cash / Power; the minimum for CashMinutes / PowerMinutes
	Minutes: number?, -- CashMinutes / PowerMinutes
	DurationMinutes: number?, -- MoneyBoost / PowerBoost; how long the multiplier runs
	Multiplier: number?, -- MoneyBoost / PowerBoost; nil = x2
	RareOdds: number?, -- AreaPet; nil = normal odds
	Area: string?, -- AreaPet, filled in by Resolve
	Name: string?, -- Pet: key of AnimalsConfig.Pets
	Scale: number?, -- Pet; nil rolls one via AnimalsConfig.RollScale
	Image: string?, -- every kind but Pet, which uses its config Image
}

local DailyRewardsConfig = {}

DailyRewardsConfig.ClaimCooldownSeconds = 24 * 60 * 60
DailyRewardsConfig.StreakResetSeconds = 48 * 60 * 60

-- Opens the frame once per session shortly after joining if a reward is ready
-- (only after the tutorial is done, so it never sits on top of it).
DailyRewardsConfig.AutoOpenOnJoin = true
DailyRewardsConfig.AutoOpenDelaySeconds = 3

DailyRewardsConfig.Rewards = {
	[1] = { Type = "CashMinutes", Minutes = 5, Amount = 3_000, Image = "rbxassetid://108701568917800" },
	[2] = { Type = "PowerMinutes", Minutes = 10, Amount = 2_000, Image = "rbxassetid://100974275509385" },
	[3] = { Type = "AreaPet", RareOdds = 2 },
	[4] = { Type = "CashMinutes", Minutes = 10, Amount = 10_000, Image = "rbxassetid://79110240248425" },
	[5] = { Type = "PowerMinutes", Minutes = 20, Amount = 5_000, Image = "rbxassetid://100974275509385" },
	[6] = { Type = "AreaPet", RareOdds = 3 },
	[7] = { Type = "AreaPet", RareOdds = 10 },
} :: { DailyReward }

DailyRewardsConfig.DayCount = #DailyRewardsConfig.Rewards

-- What a reward pays this player right now: CashMinutes / PowerMinutes become
-- a plain Cash / Power Amount and AreaPet learns its Area. Fixed rewards come
-- back unchanged. Both the card labels and the claim go through this, so they
-- can't disagree beyond a second-old income figure.
function DailyRewardsConfig.Resolve(reward: DailyReward, progress: PlayerProgress.Progress): DailyReward
	if reward.Type == "CashMinutes" or reward.Type == "PowerMinutes" then
		local isCash = reward.Type == "CashMinutes"
		local perSecond = if isCash then progress.IncomePerSecond else progress.PowerPerSecond
		return {
			Type = if isCash then "Cash" else "Power",
			Amount = math.max(reward.Amount or 0, math.floor(perSecond * 60 * (reward.Minutes or 0))),
			Image = reward.Image,
		}
	elseif reward.Type == "AreaPet" then
		local resolved = table.clone(reward)
		resolved.Area = if AreasConfig.AnimalsPerArea[progress.BestArea] then progress.BestArea else PlayerProgress.DEFAULT_AREA
		return resolved
	end
	return reward
end

-- Image and label for a reward, shared by the client cards and the server's
-- claim notification so both describe the reward the same way. Pass scaled
-- rewards through Resolve first; unresolved ones still get a sensible label.
function DailyRewardsConfig.GetDisplay(reward: DailyReward): (string, string)
	if reward.Type == "Cash" then
		return reward.Image or "", `+{NumberFormat.Format(reward.Amount or 0)} Cash`
	elseif reward.Type == "Power" then
		return reward.Image or "", `+{NumberFormat.Format(reward.Amount or 0)} Power`
	elseif reward.Type == "CashMinutes" then
		return reward.Image or "", `{reward.Minutes} min of Cash`
	elseif reward.Type == "PowerMinutes" then
		return reward.Image or "", `{reward.Minutes} min of Power`
	elseif reward.Type == "MoneyBoost" then
		return reward.Image or "", `x{reward.Multiplier or 2} Money for {reward.DurationMinutes or 0} min`
	elseif reward.Type == "PowerBoost" then
		return reward.Image or "", `x{reward.Multiplier or 2} Power for {reward.DurationMinutes or 0} min`
	elseif reward.Type == "Pet" then
		local pet = reward.Name and AnimalsConfig.Pets[reward.Name]
		return (pet and pet.Image) or reward.Image or "", reward.Name or "Pet"
	elseif reward.Type == "AreaPet" then
		-- Fallback only: this is decided up front by RewardsService.RollReward
		-- and reaches the cards as a plain Pet reward, so this runs only before
		-- a roll has arrived. It names the area's rarest animal rather than the
		-- area itself - an area key ("OceanDepths") is not a label, and a card
		-- must never picture one creature while naming something else.
		local animals = AreasConfig.AnimalsPerArea[reward.Area or PlayerProgress.DEFAULT_AREA] or {}
		local petName = animals[#animals]
		local pet = petName and AnimalsConfig.Pets[petName]
		return (pet and pet.Image) or "", petName or "Pet"
	end
	return "", "?"
end

return DailyRewardsConfig
