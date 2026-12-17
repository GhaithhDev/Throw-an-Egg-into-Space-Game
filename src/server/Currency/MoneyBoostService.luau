--[[
	MoneyBoostService

	A temporary multiplier on passive pet income, granted by the "MoneyBoost"
	reward type (see DailyRewardsConfig / RewardsService.Grant). The Power twin
	of this is PowerBoostService, and this follows it deliberately: wall-clock
	expiry stamps in DataManager rather than a session timer, so the boost
	survives a disconnect and grants stack additively on top of whatever time is
	already left instead of discarding it.

	Every multiplier keeps its own stamp - x2 in "MoneyBoostExpiresAt", higher
	ones in the "MoneyBoostTierExpiresAt" table - and only the highest one still
	running applies. A free gift's x3 therefore runs on top of a x2 without
	eating its time, and the x2 carries on once the x3 is over.

	Scope matches the Money2x gamepass exactly - passive pet income only, not
	selling (see AnimalsService.GetAnimalMoneyPerSecond, where both are applied).

	The replicated MoneyBoostRemainingSeconds / MoneyBoostMultiplier drive the
	ActiveBoosts HUD widget client-side.
]]

local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)

local SYNC_INTERVAL = 1 -- seconds between remaining-time syncs to clients
local DEFAULT_MULTIPLIER = 2

local EXPIRES_AT_KEY = "MoneyBoostExpiresAt"
local TIER_EXPIRES_AT_KEY = "MoneyBoostTierExpiresAt"
local REMAINING_KEY = "MoneyBoostRemainingSeconds"
local MULTIPLIER_KEY = "MoneyBoostMultiplier"

local MoneyBoostService = {}

local lastSyncedRemaining: { [Player]: number } = {}
local lastSyncedMultiplier: { [Player]: number } = {}

local AnimalsService -- injected in Start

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

function MoneyBoostService.HasActiveBoost(player: Player): boolean
	return (getActive(player)) > 1
end

function MoneyBoostService.GetMultiplierForPlayer(player: Player): number
	return (getActive(player))
end

-- Every placed animal caches its rate in a MoneyPerSecond attribute, baked at
-- spawn, and that attribute is what the client's floating "+$" popups read. The
-- boost changes what CurrencyService.Tick actually pays the moment it starts and
-- again the moment it ends, so without this the popups would keep showing the
-- old rate and the player would watch the wrong number float past.
local function refreshAnimalRates(player: Player)
	if AnimalsService then
		AnimalsService.RefreshMoneyPerSecond(player)
	end
end

-- Adds to whatever time that multiplier has left rather than replacing it, so
-- a second grant while one is running never costs the player the remainder of
-- the first.
--
-- Deliberately silent: every caller reaches this through RewardsService.Grant,
-- and each of those flows already sends its own summary toast naming the whole
-- reward. A toast here would stack a second one on top of it. A future purchase
-- path that grants a boost on its own should notify at its own call site, the
-- way PowerBoostService does.
function MoneyBoostService.Grant(player: Player, durationMinutes: number, multiplier: number?)
	multiplier = multiplier or DEFAULT_MULTIPLIER
	if type(durationMinutes) ~= "number" or durationMinutes <= 0 or type(multiplier) ~= "number" or multiplier <= 1 then
		warn(`MoneyBoostService: refusing a {tostring(durationMinutes)}-minute x{tostring(multiplier)} grant for {player.Name}`)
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

	refreshAnimalRates(player)
end

function MoneyBoostService.Start(Services)
	AnimalsService = Services.AnimalsService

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

				-- A boost ending, or a x3 handing back to a x2: the rates the
				-- animals are advertising no longer match what they'll be paid.
				local previousMultiplier = lastSyncedMultiplier[player]
				if previousMultiplier ~= multiplier then
					lastSyncedMultiplier[player] = multiplier
					DataManager.SyncToClient(player, MULTIPLIER_KEY, multiplier)
					if previousMultiplier then
						refreshAnimalRates(player)
					end
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastSyncedRemaining[player] = nil
		lastSyncedMultiplier[player] = nil
	end)
end

return MoneyBoostService
