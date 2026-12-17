--[[
	AdminInfoCommands

	The panel's read-only cards (AdminPanel.InfoCard on the client), each
	returning { Title, Lines } or nil plus a reason:

	  Inspect      (Mod tab) a player's progress. Live data if they're in this
	               server; otherwise their last saved profile, read without
	               taking a session (ProfileStore:GetAsync), so it never kicks
	               them off the server they're on.
	  ServerInfo   (Server tab) this server's id, players, uptime and events.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local AdminConfig = require(ReplicatedStorage.Shared.Configs.AdminConfig)
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TimeFormat = require(ReplicatedStorage.Shared.Packages.TimeFormat)

-- Injected in Start() from Services.
local DataManager
local EventsService

export type Card = { Title: string, Lines: { string } }
export type Command = (admin: Player, args: { [string]: any }) -> (Card?, string?)

local AdminInfoCommands = {}

local Commands: { [string]: Command } = {}
AdminInfoCommands.Commands = Commands

local startedAt = os.time()

------------------------------------------------------------------
-- Inspect
------------------------------------------------------------------

local function CountKeys(map: { [any]: any }?): number
	local count = 0
	for _ in map or {} do
		count += 1
	end
	return count
end

-- The best pet by base Cash/s with its mutation, across the inventory and the base.
local function BestPet(data): string
	local bestName, bestRate = nil, -1
	for _, list in { data.InventoryAnimals or {}, data.BaseAnimals or {} } do
		for _, entry in list do
			local pet = AnimalsConfig.Pets[entry.AnimalName]
			local rate = if pet then pet.MoneyPerSecond * MutationsConfig.GetMultiplier(entry.Mutation) else 0
			if pet and rate > bestRate then
				bestName, bestRate = MutationsConfig.DisplayName(entry.AnimalName, entry.Mutation), rate
			end
		end
	end
	return bestName or "none"
end

local function OwnedPasses(data): string
	local names = {}
	for key, owned in data.OwnedPasses or {} do
		if owned then
			table.insert(names, key)
		end
	end
	table.sort(names)
	if #names == 0 then
		return "none"
	end
	local listed = table.concat(names, ", ", 1, math.min(#names, AdminConfig.INSPECT_MAX_LISTED_PASSES))
	return if #names > AdminConfig.INSPECT_MAX_LISTED_PASSES then `{listed} +{#names - AdminConfig.INSPECT_MAX_LISTED_PASSES} more` else listed
end

local function FormatCash(cash: any): string
	if typeof(cash) == "table" then
		return "$" .. BigNumber.Format(cash)
	end
	return "$" .. NumberFormat.Format(tonumber(cash) or 0)
end

local function InspectLines(data, source: string): { string }
	return {
		`Data: {source}`,
		`Cash: {FormatCash(data.Cash)}`,
		`Power: {NumberFormat.Format(data.Power or 0)}   Rebirths: {data.Rebirths or 0}`,
		`Pets: {CountKeys(data.InventoryAnimals)} in inventory, {CountKeys(data.BaseAnimals)} on base`,
		`Best throw: {math.floor(data.BestHeight or 0)} studs`,
		`Best pet: {BestPet(data)}`,
		`Discovered: {CountKeys(data.DiscoveredAnimals)} animals`,
		`Base level: {data.BaseLevel or 1}   Barbell: {data.TrainingLevel or 1}`,
		`Passes: {OwnedPasses(data)}`,
		`Tutorial done: {if data.TutorialCompleted then "yes" else "no"}`,
	}
end

-- The last save of someone not in this server, or nil.
local function ReadSaved(userId: number): any?
	local store = DataManager.Store
	if not store then
		return nil
	end
	local ok, profile = pcall(store.GetAsync, store, tostring(userId))
	if not ok then
		warn("AdminInfoCommands: couldn't read a saved profile:", profile)
		return nil
	end
	return profile and profile.Data
end

Commands.Inspect = function(_admin, args)
	local userId = AdminConfig.ParseNumber(args.UserId)
	if not userId then
		return nil, "Set a target player first."
	end

	local player = Players:GetPlayerByUserId(userId)
	local live = player and DataManager.GetData(player)
	if player and live then
		return { Title = player.Name, Lines = InspectLines(live, "live (this server)") }
	end

	local saved = ReadSaved(userId)
	if not saved then
		return nil, "No saved data for that player."
	end
	local name = typeof(args.Name) == "string" and args.Name or tostring(userId)
	return { Title = name, Lines = InspectLines(saved, "last save (not in this server)") }
end

------------------------------------------------------------------
-- Server info
------------------------------------------------------------------

local function ActiveEventLines(): { string }
	local lines = {}
	local now = Workspace:GetServerTimeNow()
	for _, eventData in EventsService.GetActiveEvents() do
		local left = math.max(0, math.floor(eventData.EndsAt - now))
		table.insert(lines, `  {eventData.Config.Name} - {TimeFormat.FormatDuration(left)} left`)
	end
	return lines
end

Commands.ServerInfo = function()
	local players = Players:GetPlayers()
	local names = {}
	for _, player in players do
		table.insert(names, player.Name)
	end
	table.sort(names)

	local events = ActiveEventLines()
	local lines = {
		`Server: {if game.JobId == "" then "Studio" else game.JobId}`,
		`Players: {#players}/{Players.MaxPlayers}  ({table.concat(names, ", ")})`,
		`Uptime: {TimeFormat.FormatDuration(os.time() - startedAt)}`,
		`Events: {if #events == 0 then "none" else ""}`,
	}
	table.move(events, 1, #events, #lines + 1, lines)
	return { Title = "Server Info", Lines = lines }
end

function AdminInfoCommands.Start(Services: { [string]: any })
	DataManager = Services.Manager
	EventsService = Services.EventsService
end

return AdminInfoCommands
