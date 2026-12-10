--[[
	AffordabilityService

	One place that answers "did this player just become able to afford
	something better from feature X?" so the features themselves (treadmill/
	base upgrades, trails, auras) don't each reimplement the edge-triggering.

	A feature registers a key and a getCandidates(player) that lists what it
	could sell that player right now, each with its Cash cost: every unowned
	trail / aura, or just the next level of an upgrade (empty = nothing left:
	max level, everything owned). The target is the most expensive candidate
	the player's Cash covers - the best trail they can afford, not the
	cheapest one they don't own. This service keeps, per player and key, which
	target is current and publishes its id as the
	AffordabilityConfig.AttributeName(key) Player attribute (nil when nothing
	is affordable) - AffordNoticeController turns that into the "!" billboards.

	The new-item popup (Affordability.NewAffordable, client
	NewItemPopupController) fires only when a *cash change* moves the target to
	something pricier than anything announced for that key this session - so
	spending Cash and earning it back never announces the same item twice - and
	only once the
	tutorial is done: its shop steps hand the player exactly the item's cost
	(TutorialService), so the popup would just repeat what the banner already
	says. The other two evaluation paths are deliberately silent:
	  * join - the marks show, but five popups queueing on spawn is noise;
	  * Refresh - a feature just changed its own state (level went up, an item
	    was granted), so the attribute moves on to the next target and the "!"
	    re-pops on the client, but the player already got a "Purchased!" toast
	    for the action that caused it.

	Cash changes are observed through the CashMantissa/CashExponent attributes
	CurrencyService.SyncCash writes on every mutation - the same channel the
	client reads, so nothing in CurrencyService has to know about this. Both
	attributes are listened to because a x10 jump can move only the exponent;
	a change to both just evaluates twice, and the second pass is a no-op.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local AffordabilityConfig = require(ReplicatedStorage.Shared.Configs.AffordabilityConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)

local AffordabilityService = {}

export type Candidate = { Id: string, Cost: number }
type GetCandidates = (player: Player) -> { Candidate }

local watchers: { [string]: GetCandidates } = {}

-- [player][key] = the current target, or false for "nothing affordable". A
-- missing key means the pair has never been evaluated.
local states: { [Player]: { [string]: Candidate | false } } = {}

-- The most expensive candidate `cash` covers, or nil.
local function BestAffordable(candidates: { Candidate }, cash): Candidate?
	local best: Candidate? = nil
	for _, candidate in candidates do
		local better = not best or candidate.Cost > best.Cost
		if better and BigNumber.IsGreaterOrEqual(cash, BigNumber.New(candidate.Cost)) then
			best = candidate
		end
	end
	return best
end

-- [player][key] = the dearest Cost announced this session. Only a target
-- above it is news: after Cash is spent and earned back, the same item (or a
-- cheaper one) isn't announced again.
local announcedCost: { [Player]: { [string]: number } } = {}

local function IsNews(player: Player, key: string, target: Candidate): boolean
	local playerAnnounced = announcedCost[player]
	return playerAnnounced ~= nil and target.Cost > (playerAnnounced[key] or -math.huge)
end

local function Announce(player: Player, key: string, target: Candidate)
	-- the "!" mark still moves during the tutorial; only the popup waits for it to end
	if DataManager.Get(player, "TutorialCompleted") then
		announcedCost[player][key] = target.Cost
		Net:RemoteEvent(RemoteConfig.Affordability.NewAffordable.Name):FireClient(player, key, target.Id)
	end
end

local function Evaluate(player: Player, key: string, notify: boolean)
	local getCandidates = watchers[key]
	local playerStates = states[player]
	if not getCandidates or not playerStates or not DataManager.GetData(player) then
		return -- unregistered, player gone, or profile not loaded yet (SetupPlayer re-runs once it is)
	end

	local cash = BigNumber.FromAny(DataManager.Get(player, "Cash"))
	local target = BestAffordable(getCandidates(player), cash)
	local old = playerStates[key]
	local newId = if target then target.Id else nil
	if newId == (if old then old.Id else nil) then
		return
	end
	playerStates[key] = target or false
	player:SetAttribute(AffordabilityConfig.AttributeName(key), newId)

	if notify and target and IsNews(player, key, target) then
		Announce(player, key, target)
	end
end

local function EvaluateAll(player: Player, notify: boolean)
	for key in watchers do
		Evaluate(player, key, notify)
	end
end

-- Registers a feature. Safe to call from any service's Start() regardless of
-- ordering: players already loaded get this key evaluated (silently) right
-- here, players still loading get it from their own SetupPlayer pass.
function AffordabilityService.Register(key: string, getCandidates: GetCandidates)
	if watchers[key] then
		warn(`AffordabilityService: Register called twice for "{key}" - overwriting previous watcher`)
	end
	watchers[key] = getCandidates

	for player in states do
		Evaluate(player, key, false)
	end
end

-- Silent re-evaluation for a feature that just changed the state its
-- getCandidates reads (level up, item granted) - moves the attribute on to
-- the next target.
function AffordabilityService.Refresh(player: Player, key: string)
	Evaluate(player, key, false)
end

local function SetupPlayer(player: Player)
	states[player] = {}
	announcedCost[player] = {}

	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) or not states[player] then
		return
	end

	EvaluateAll(player, false)

	local function OnCashChanged()
		EvaluateAll(player, true)
	end
	player:GetAttributeChangedSignal("CashMantissa"):Connect(OnCashChanged)
	player:GetAttributeChangedSignal("CashExponent"):Connect(OnCashChanged)
end

function AffordabilityService.Start()
	-- Created up front so the client's Net:Connect finds it at boot rather
	-- than on the first popup.
	Net:RemoteEvent(RemoteConfig.Affordability.NewAffordable.Name)

	for _, player in Players:GetPlayers() do
		task.spawn(SetupPlayer, player)
	end
	Players.PlayerAdded:Connect(SetupPlayer)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
		announcedCost[player] = nil
	end)
end

return AffordabilityService
