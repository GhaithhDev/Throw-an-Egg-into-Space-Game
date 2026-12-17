--[[
	PlayerDataClient

	One way to read Player.PlayerData on the client, replacing the
	`localPlayer:WaitForChild("PlayerData"):WaitForChild(x)` chain that every
	controller used to spell out for itself.

	Observe is the one to reach for. Almost every call site wanted the same two
	things - the current value, and a callback on every change - and wrote them as
	a blocking wait followed by GetPropertyChangedSignal. Observe does both without
	yielding, so a controller's Start finishes immediately and its numbers light up
	whenever the value lands. That matters because a Start that parks on a slow
	value never completes: init.client.luau pcalls it but cannot interrupt a yield,
	so the controller is simply absent for the session with nothing logged.

	Nothing here ever gives up. A value in the profile template will replicate; the
	only question is when, and treating "late" as "missing" is what this module
	exists to stop.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)

local LocalPlayer = Players.LocalPlayer

local PlayerDataClient = {}

-- Keys that are in the profile template but never reach PlayerData, so waiting on
-- one is an infinite hang by construction: Manager.SyncToClient drops any value
-- whose type is table. Cash is the trap worth naming - it replicates as the
-- CashMantissa/CashExponent attributes on the Player instead (see CurrencyService),
-- which is what CashDisplayController reads. The rest are
-- collections the server exposes through their own remotes.
local NEVER_REPLICATED: { [string]: string } = {
	Cash = "read the CashMantissa/CashExponent attributes on the Player instead",
	InventoryAnimals = "server-owned collection - use the Inventory remotes",
	BaseAnimals = "server-owned collection - use the Inventory remotes",
	OwnedPasses = "server-owned collection - use the Shop remotes",
	DiscoveredAnimals = "server-owned collection - use the AnimalIndex remotes",
	ClaimedIndexRewards = "server-owned collection - use the AnimalIndex remotes",
}

local function Guard(valueName: string): boolean
	local reason = NEVER_REPLICATED[valueName]
	if reason then
		warn(`[PlayerData] "{valueName}" is never replicated to PlayerData - {reason}.`)
		return false
	end
	return true
end

-- The PlayerData folder itself, for the few callers that hand it to something
-- else wholesale - PlayerProgress.Read takes the folder, not a value. Note the
-- folder arriving says nothing about its contents: the server parents it before
-- adding a single child, so anything reading a specific value still goes through
-- Await or Observe.
function PlayerDataClient.AwaitFolder(): Instance
	return InstanceUtils.AwaitPath(LocalPlayer, { "PlayerData" }, "PlayerData")
end

-- Yields until PlayerData.<valueName> exists, however long that takes. Returns nil
-- only for a name that can never arrive.
function PlayerDataClient.Await(valueName: string): ValueBase?
	if not Guard(valueName) then
		return nil
	end
	return InstanceUtils.AwaitPath(LocalPlayer, { "PlayerData", valueName }, "PlayerData") :: ValueBase
end

-- The value right now, or nil if it hasn't replicated yet. For callers that can
-- act on a partial picture and don't need to be told about changes.
function PlayerDataClient.Get(valueName: string): any?
	local playerData = LocalPlayer:FindFirstChild("PlayerData")
	local value = playerData and playerData:FindFirstChild(valueName)
	if not value then
		return nil
	end
	-- Returned through an if, not `value and value.Value or nil`: half of these are
	-- BoolValues, and that idiom turns a stored false into nil - which would read as
	-- "hasn't replicated yet" for a value that is present and genuinely false.
	return (value :: any).Value
end

-- Runs `callback(value)` as soon as PlayerData.<valueName> exists and again on
-- every change. Never yields the caller.
function PlayerDataClient.Observe(valueName: string, callback: (value: any) -> ())
	if not Guard(valueName) then
		return
	end

	InstanceUtils.ObservePath(LocalPlayer, { "PlayerData", valueName }, function(resolved: Instance)
		local value = resolved :: any
		callback(value.Value)
		value:GetPropertyChangedSignal("Value"):Connect(function()
			callback(value.Value)
		end)
	end, "PlayerData")
end

return PlayerDataClient
