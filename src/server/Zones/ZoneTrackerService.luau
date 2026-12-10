--This service tracks which side of the map (Animals area or Bases area) each
--player is on, and notifies the inventory service when a player crosses from
--Animals into Bases while carrying an egg, so that egg gets claimed.
--Falling off the map (ZoneConfig.FALL_OUT_DEPTH under the ground) teleports
--the player home rather than leaving them to die at FallenPartsDestroyHeight.
--Whatever eggs they were carrying are lost - they only count as stolen at the
--border, so the map edge isn't a guard-free way home.

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WorldConfig = require(ReplicatedStorage.Shared.Configs.WorldConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Configs.ZoneConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local FunnelAnalytics = require(ServerScriptService.Server.Analytics.FunnelAnalytics)
local CarryEggsService = require(ServerScriptService.Server.Eggs.CarryEggsService)
local InventoryService = require(ServerScriptService.Server.Inventory.InventoryService)
local TutorialService = require(ServerScriptService.Server.Tutorial.TutorialService)
-- Injected in Start() from Services rather than require()d: it reaches
-- PlotAssignment -> GrowingEggsService -> NestResetService, which requires
-- this module.
local PlayerTeleportService

local ZoneTrackerService = {}

local playerZones: { [Player]: string } = {}
-- Players being sent home after a fall: the teleport yields while their base
-- streams in, and the poll mustn't start a second one meanwhile.
local rescuing: { [Player]: true } = {}

-- Bound in Start; also read by GetPlayerZone so a caller asking about a player
-- the poll hasn't reached yet still gets a real answer instead of nil.
local borderPart: BasePart?

local function GetZone(rootPart: BasePart, borderZ: number): string
	if rootPart.Position.Z < borderZ then
		return ZoneConfig.Zones.Animals
	end
	return ZoneConfig.Zones.Bases
end

-- claims whatever eggs the rig is carrying (if any) into the player's
-- inventory instead of them staying carried/dropped. A full load is one run,
-- so it gets one toast, one flash and one confetti rather than five of each.
local function ClaimCarriedEggIfAny(player: Player, rig: Model)
	local eggs = CarryEggsService.ClaimCarriedEggs(rig)
	if #eggs == 0 then
		return
	end

	local firstName
	for _, egg in eggs do
		local eggName = egg:GetAttribute("EggName") or egg.Name
		local eggScale = egg:GetAttribute("EggScale") or 1
		local mutation = egg:GetAttribute("Mutation")
		FunnelAnalytics.LogEggStolen(player, egg:GetAttribute("Area"))
		egg:Destroy()

		firstName = firstName or MutationsConfig.DisplayName(eggName, mutation)
		InventoryService.GrantEgg(player, eggName, eggScale, mutation)
	end

	-- The world models vanish the instant they cross the border, so without
	-- this the reward for a whole run is a few Tools quietly appearing in the
	-- backpack.
	local message = if #eggs == 1 then `Secured a {firstName}!` else `Secured {#eggs} eggs!`
	Notify.Send(player, "success", message)
	Net:RemoteEvent(RemoteConfig.UIEffects.FlashScreen.Name):FireClient(player, "Green")
	Net:RemoteEvent(RemoteConfig.Notifications.Confetti.Name):FireClient(player)
	TutorialService.CompleteSection(player, "Escape")
end

-- Fell off the map: whatever eggs they were carrying go with the fall (claimed
-- off the carry registry so their speed resets, then destroyed rather than
-- granted, same as the border does with a claimed one), and they're sent home.
local function RescueFallenPlayer(player: Player, rig: Model)
	local eggs = CarryEggsService.ClaimCarriedEggs(rig)
	for _, egg in eggs do
		egg:Destroy()
	end
	if #eggs > 0 then
		Notify.Send(player, "error", if #eggs == 1 then "Your egg fell off the map!" else "Your eggs fell off the map!")
	end
	PlayerTeleportService.TeleportToBase(player)
end

-- Snapshot of every player currently tracked as being in `zoneName` - used by
-- NestResetService to find who needs pulling back across the border when a
-- night event starts.
function ZoneTrackerService.GetPlayersInZone(zoneName: string): { Player }
	local players = {}
	for player, zone in playerZones do
		if zone == zoneName then
			table.insert(players, player)
		end
	end
	return players
end

-- Mirror of GetPlayersInZone for a single player. Falls back to computing the
-- zone right now when the CHECK_INTERVAL poll hasn't ticked for them yet (a
-- character that spawned in the last 0.05s), so callers gating an action on
-- "are they in Bases" never see a spurious nil.
function ZoneTrackerService.GetPlayerZone(player: Player): string?
	local cached = playerZones[player]
	if cached then
		return cached
	end

	local rig = player.Character
	local rootPart = rig and rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rootPart or not borderPart then
		return nil
	end
	return GetZone(rootPart, borderPart.Position.Z)
end

function ZoneTrackerService.Start(Services)
	PlayerTeleportService = Services.PlayerTeleportService

	local border = workspace.Functional.ZoneBorders:WaitForChild("AnimalsBasesAreas") :: BasePart
	borderPart = border

	Players.PlayerRemoving:Connect(function(player)
		playerZones[player] = nil
		rescuing[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(ZoneConfig.CHECK_INTERVAL)

			local borderZ = border.Position.Z
			for _, player in Players:GetPlayers() do
				local rig = player.Character
				local rootPart = rig and rig:FindFirstChild("HumanoidRootPart") :: BasePart?
				if not rig or not rootPart then
					continue
				end

				if rootPart.Position.Y < WorldConfig.GroundHeight - ZoneConfig.FALL_OUT_DEPTH then
					local humanoid = rig:FindFirstChildOfClass("Humanoid")
					if humanoid and humanoid.Health > 0 and not rescuing[player] then
						rescuing[player] = true
						task.spawn(function()
							RescueFallenPlayer(player, rig)
							rescuing[player] = nil
						end)
					end
					continue
				end

				local newZone = GetZone(rootPart, borderZ)
				local oldZone = playerZones[player]
				playerZones[player] = newZone

				if oldZone == ZoneConfig.Zones.Animals and newZone == ZoneConfig.Zones.Bases then
					ClaimCarriedEggIfAny(player, rig)
				end
			end
		end
	end)
end

return ZoneTrackerService
