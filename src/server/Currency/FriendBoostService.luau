--[[
	FriendBoostService

	Every friend of a player's who is in the same server adds
	FriendBoostConfig.PercentPerFriend% to the passive income their placed animals
	pay, through IncomeBoosts.

	Counts are redone for everyone whenever someone joins or leaves. IsFriendsWith
	is a web call, so each pair's answer is cached for as long as both are in the
	server. The percentage is synced to the client as PlayerData.FriendBoostPercent
	(session-only, never saved) for HUD.FriendBoost.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local FriendBoostConfig = require(ReplicatedStorage.Shared.Configs.FriendBoostConfig)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)

local AnimalsService -- injected in Start, the same way MoneyBoostService takes it

local FriendBoostService = {}

--//Cache
local friendCounts: { [Player]: number } = {}
local friendshipCache: { [string]: boolean } = {} -- "lowUserId:highUserId" -> are friends
-- [player] = how many recounts have started for them; a recount that finishes
-- after a newer one started is thrown away, so a slow web call can't undo a
-- later join or leave.
local recountRuns: { [Player]: number } = {}

local function PairKey(a: Player, b: Player): string
	local low, high = math.min(a.UserId, b.UserId), math.max(a.UserId, b.UserId)
	return `{low}:{high}`
end

-- Yields on the first check of a pair. A failed web call counts as "not friends"
-- and isn't cached, so the next recount tries again.
local function AreFriends(a: Player, b: Player): boolean
	local key = PairKey(a, b)
	local cached = friendshipCache[key]
	if cached ~= nil then
		return cached
	end
	local ok, result = pcall(a.IsFriendsWith, a, b.UserId)
	if not ok then
		return false
	end
	-- Only while both are still here: one leaving mid-call already cleared
	-- their pairs, and caching now would leave this one behind.
	if a.Parent == Players and b.Parent == Players then
		friendshipCache[key] = result
	end
	return result
end

function FriendBoostService.GetFriendCount(player: Player): number
	return friendCounts[player] or 0
end

function FriendBoostService.GetMultiplierForPlayer(player: Player): number
	local counted = math.min(FriendBoostService.GetFriendCount(player), FriendBoostConfig.MaxFriends)
	return 1 + counted * FriendBoostConfig.PercentPerFriend / 100
end

-- `leaving` is skipped: during PlayerRemoving they're still in GetPlayers().
local function Recount(player: Player, leaving: Player?)
	-- Not loaded yet: their own OnPlayerAdded recounts them once it is.
	if not player.Parent or not DataManager.GetData(player) then
		return
	end
	local run = (recountRuns[player] or 0) + 1
	recountRuns[player] = run
	local count = 0
	for _, other in Players:GetPlayers() do
		if other ~= player and other ~= leaving and AreFriends(player, other) and other.Parent == Players then
			count += 1
		end
	end
	if not player.Parent or recountRuns[player] ~= run then
		return -- left, or a newer recount started, while the friend checks were yielding
	end

	local previous = friendCounts[player]
	friendCounts[player] = count
	local percent = math.min(count, FriendBoostConfig.MaxFriends) * FriendBoostConfig.PercentPerFriend
	DataManager.SyncToClient(player, FriendBoostConfig.PercentValueName, percent)

	-- The animals advertise their rate in a MoneyPerSecond attribute baked at
	-- spawn; the boost just changed what Tick pays, so bring the popups in line.
	if previous ~= count and AnimalsService then
		AnimalsService.RefreshMoneyPerSecond(player)
	end
end

local function RecountEveryone(leaving: Player?)
	for _, player in Players:GetPlayers() do
		if player ~= leaving then
			task.spawn(Recount, player, leaving)
		end
	end
end

local function OnPlayerAdded(player: Player)
	-- The PlayerData folder SyncToClient writes into is the one the profile load
	-- builds, so wait for it rather than racing it.
	DataManager.YieldUntilLoadedOrReleased(player)
	if not player.Parent then
		return
	end
	RecountEveryone()
end

local function OnPlayerRemoving(player: Player)
	friendCounts[player] = nil
	recountRuns[player] = nil
	for key in friendshipCache do
		local low, high = string.match(key, "^(-?%d+):(-?%d+)$")
		if tonumber(low) == player.UserId or tonumber(high) == player.UserId then
			friendshipCache[key] = nil
		end
	end
	RecountEveryone(player)
end

function FriendBoostService.Start(Services)
	AnimalsService = Services.AnimalsService

	for _, player in Players:GetPlayers() do
		task.spawn(OnPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(OnPlayerAdded)
	Players.PlayerRemoving:Connect(OnPlayerRemoving)
end

return FriendBoostService
