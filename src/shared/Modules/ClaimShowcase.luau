--[[
	ClaimShowcase

	Server-side entry point for the row of cards ClaimShowcaseController pops up
	over the hotbar whenever a player gets cash, speed, an egg or an animal.

	Most sources need no call of their own, because the grant primitives fire it:
	CurrencyService.Add (cash), InventoryService.GrantEggWithId / GrantEggAfter
	(eggs) and InventoryService.GrantAnimal (animals). Speed has no such
	primitive, so each speed grant calls Speed here itself - a new speed reward
	has to as well. Passive income (CurrencyService's Tick) and treadmill speed
	go around all of this on purpose: a card a second would bury the real ones.

	Lives in src/shared/Modules for the same reason Notify does: it's the folder
	both bootstraps auto-require. The API is server-only and asserts as much.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local ClaimShowcaseConfig = require(ReplicatedStorage.Shared.Configs.ClaimShowcaseConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

local ClaimShowcase = {}

local function Fire(player: Player, kind: string, value: number | string, mutation: string?)
	assert(RunService:IsServer(), "ClaimShowcase can only be called from the server")
	Net:RemoteEvent(RemoteConfig.Notifications.ClaimShowcase.Name):FireClient(player, kind, value, mutation)
end

function ClaimShowcase.Cash(player: Player, amount: number)
	if amount > 0 then
		Fire(player, ClaimShowcaseConfig.Kinds.Cash, amount)
	end
end

function ClaimShowcase.Speed(player: Player, amount: number)
	if amount > 0 then
		Fire(player, ClaimShowcaseConfig.Kinds.Speed, amount)
	end
end

function ClaimShowcase.Egg(player: Player, eggName: string, mutation: string?)
	Fire(player, ClaimShowcaseConfig.Kinds.Egg, eggName, mutation)
end

function ClaimShowcase.Animal(player: Player, animalName: string, mutation: string?)
	Fire(player, ClaimShowcaseConfig.Kinds.Animal, animalName, mutation)
end

return ClaimShowcase
