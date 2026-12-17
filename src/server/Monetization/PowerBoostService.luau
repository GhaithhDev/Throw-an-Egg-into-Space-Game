--[[
	PowerBoostService

	Sells a temporary 2x Power boost in tiers defined by
	src/shared/Configs/PowerBoostConfig.luau (Shop's "x2 Power" section), and
	pays the "PowerBoost" reward type (free gifts) at any multiplier.
	Tracked as wall-clock expiry timestamps, not a session timer, so it
	survives disconnects - grants stack additively on top of whatever time is
	already left, never discarding paid time. Each multiplier keeps its own
	stamp (x2 in "PowerBoostExpiresAt", higher ones in the
	"PowerBoostTierExpiresAt" table) and only the highest one still running
	applies, so a free x3 runs on top of a paid x2 without eating into it.
	TrainingService.TickPowerGain reads GetMultiplierForPlayer server-side;
	the replicated PowerBoostRemainingSeconds / PowerBoostMultiplier drive the
	ActiveBoosts widget client-side.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local PowerBoostConfig = require(ReplicatedStorage.Shared.Configs.PowerBoostConfig)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)

local SYNC_INTERVAL = 1 -- seconds between remaining-time syncs to clients
local DEFAULT_MULTIPLIER = 2 -- the Shop sells this as "x2 Power"

local EXPIRES_AT_KEY = "PowerBoostExpiresAt"
local TIER_EXPIRES_AT_KEY = "PowerBoostTierExpiresAt"
local REMAINING_KEY = "PowerBoostRemainingSeconds"
local MULTIPLIER_KEY = "PowerBoostMultiplier"

local PowerBoostService = {}

local lastSyncedRemaining: { [Player]: number } = {}
local lastSyncedMultiplier: { [Player]: number } = {}

-- DevProducts.PowerBoost is a plain array, positionally matched to
-- PowerBoostConfig (index 1 <-> PowerBoostConfig[1], etc.) rather than keyed by
-- duration - so a lookup either direction goes through PowerBoostConfig's order.
local function findConfigIndexForDuration(durationMinutes: number): number?
	for index, item in PowerBoostConfig do
		if item.DurationMinutes == durationMinutes then
			return index
		end
	end
	return nil
end

-- The highest multiplier still running and the seconds it has left.
local function getActive(player: Player): (number, number)
	local now = os.time()
	local best, remaining = 1, 0
	local x2ExpiresAt = DataManager.Get(player, EXPIRES_AT_KEY) or 0
	if x2ExpiresAt > now then
		best, remaining = DEFAULT_MULTIPLIER, x2ExpiresAt - now
	end
	for multiplierKey, expiresAt in DataManager.Get(player, TIER_EXPIRES_AT_KEY) or {} do
		local multiplier = tonumber(multiplierKey) or 1
		if expiresAt > now and multiplier > best then
			best, remaining = multiplier, expiresAt - now
		end
	end
	return best, remaining
end

function PowerBoostService.HasActiveBoost(player: Player): boolean
	return (getActive(player)) > 1
end

function PowerBoostService.GetMultiplierForPlayer(player: Player): number
	return (getActive(player))
end

-- Silent, like MoneyBoostService.Grant: the purchase path below and
-- RewardsService.Grant each send their own toast.
function PowerBoostService.Grant(player: Player, durationMinutes: number, multiplier: number?)
	multiplier = multiplier or DEFAULT_MULTIPLIER
	if type(durationMinutes) ~= "number" or durationMinutes <= 0 or type(multiplier) ~= "number" or multiplier <= 1 then
		warn(`PowerBoostService: refusing a {tostring(durationMinutes)}-minute x{tostring(multiplier)} grant for {player.Name}`)
		return
	end

	local now = os.time()
	if multiplier == DEFAULT_MULTIPLIER then
		local currentExpiresAt = DataManager.Get(player, EXPIRES_AT_KEY) or 0
		DataManager.Set(player, EXPIRES_AT_KEY, math.max(currentExpiresAt, now) + durationMinutes * 60)
	else
		local tiers = table.clone(DataManager.Get(player, TIER_EXPIRES_AT_KEY) or {})
		local key = tostring(multiplier)
		tiers[key] = math.max(tiers[key] or 0, now) + durationMinutes * 60
		DataManager.Set(player, TIER_EXPIRES_AT_KEY, tiers)
	end
end

local function onPowerBoostPurchased(player: Player, durationMinutes: number)
	PowerBoostService.Grant(player, durationMinutes)
	Notify.Send(player, "success", `2x Power boost +{durationMinutes} minutes!`)
end

local function onRequestPowerBoost(player: Player, durationMinutes: number)
	durationMinutes = tonumber(durationMinutes) :: number

	local configIndex = findConfigIndexForDuration(durationMinutes)
	local powerBoostProducts = MonetizationConfig.DevProducts.PowerBoost
	local productId = configIndex and powerBoostProducts and powerBoostProducts[configIndex]
	if not productId or productId == 0 then
		warn(`PowerBoostService: DevProducts.PowerBoost has no valid ProductId for {durationMinutes} minutes (index {tostring(configIndex)}) - replace it in MonetizationConfig before shipping`)
		Notify.Send(player, "error", "That boost isn't available yet!")
		return
	end

	MonetizationService.PromptPurchaseById(player, productId)
end

function PowerBoostService.Start()
	local powerBoostProducts = MonetizationConfig.DevProducts.PowerBoost
	if powerBoostProducts then
		for index, productId in powerBoostProducts do
			local item = PowerBoostConfig[index]
			if item and productId ~= 0 then
				local durationMinutes = item.DurationMinutes
				MonetizationService.RegisterConsumable(productId, function(player: Player)
					onPowerBoostPurchased(player, durationMinutes)
				end)
			end
		end
	end

	Net:Connect("RequestPowerBoost", onRequestPowerBoost)

	task.spawn(function()
		while true do
			task.wait(SYNC_INTERVAL)
			for _, player in Players:GetPlayers() do
				if not DataManager.GetData(player) then
					continue
				end
				local multiplier, remaining = getActive(player)
				remaining = math.floor(remaining)
				if lastSyncedRemaining[player] ~= remaining then
					lastSyncedRemaining[player] = remaining
					DataManager.SyncToClient(player, REMAINING_KEY, remaining)
				end
				if lastSyncedMultiplier[player] ~= multiplier then
					lastSyncedMultiplier[player] = multiplier
					DataManager.SyncToClient(player, MULTIPLIER_KEY, multiplier)
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastSyncedRemaining[player] = nil
		lastSyncedMultiplier[player] = nil
	end)
end

return PowerBoostService
