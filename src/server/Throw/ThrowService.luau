--!strict
--[[
	ThrowService

	The server half of a throw. The client (ThrowController) plays the whole
	thing - the timing bar, the flight up through the areas, the landing, the
	hatch and reveal - but everything that decides what the player wins is rolled
	here, on Throw.Request:

	  height    the Power thrown with and the timing section they stopped on
	            (ThrowConfig.GetPeakHeight). The client only gets a say in
	            the section (the most it can claim is green) and the Power,
	            which is capped to PlayerData.Power - the power adjuster can
	            only turn a throw down
	  area      the one that height is in (AreasConfig.GetAreaAtHeight)
	  animal    a weighted pick from that area (AreasConfig.RollAnimal)
	  mutation  MutationsConfig.Roll
	  size      AnimalsConfig.RollScale
	  new       whether the animal was missing from DiscoveredAnimals before
	            this throw (the reveal's NEW! badge)

	The animal is saved into InventoryAnimals right away, so leaving mid-reveal
	can't lose it, but its Tool and claim card wait for Throw.Finish (the reveal
	dismissed), so the reveal stays a surprise.

	A player counts as mid-throw from Request until Finish, a death, or
	ThrowConfig.MAX_SEQUENCE_TIME if Finish never comes (the Tool is handed over
	then instead). A second Request inside that window is refused, and so is any
	before ThrowConfig.GetMinSequenceTime after the last one, even if Finish came
	early: the soonest a real client could play the whole sequence. So are one
	with the inventory full, one while training, and one from outside the hub.

	A throw that fell just short of the next area (NEAR_MISS_STUDS) offers the
	Power pack that reaches it once the reveal is dismissed
	(PainPointOffersService.OfferPower).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local ThrowZone = require(ReplicatedStorage.Shared.Modules.ThrowZone)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local FunnelAnalytics = require(ServerScriptService.Server.Analytics.FunnelAnalytics)
local InventoryService = require(ServerScriptService.Server.Inventory.InventoryService)
local PainPointOffersService = require(ServerScriptService.Server.Monetization.PainPointOffersService)
local TutorialService = require(ServerScriptService.Server.Tutorial.TutorialService)
-- Injected in Start() from Services, the way InventoryService takes them -
-- they sit on the far side of require cycles through InventoryService.
local AnimalsService
local MountService
local TrainingService

local ThrowService = {}

-- ToolGiven: the timeout already handed the Tool over. TurnedDown: thrown
-- with less than full Power (the power adjuster), so falling short was chosen.
type Pending = { AnimalId: string, Height: number, TurnedDown: boolean, ToolGiven: boolean? }

local pending: { [Player]: Pending } = {}
-- os.clock() before which the player's next Request is refused.
local nextThrowAt: { [Player]: number } = {}
-- Admin: the area the player's next throw reaches whatever their Power.
local forcedArea: { [Player]: string } = {}

local rng = Random.new()

-- The player's next throw lands in `area` (the admin Me tab).
function ThrowService.ForceNextThrow(player: Player, area: string)
	forcedArea[player] = area
end

-- A fired remote proves nothing about where the player is standing, so the hub's
-- box (plus ZONE_SLACK) is re-checked here, along with them being alive.
local function IsReadyInHub(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (character and humanoid) or humanoid.Health <= 0 then
		return false
	end
	return ThrowZone.Contains(character:GetPivot().Position, ThrowConfig.ZONE_SLACK)
end

-- A throw whose Tool went out on the timeout no longer blocks the next one.
function ThrowService.IsMidThrow(player: Player): boolean
	local current = pending[player]
	return current ~= nil and not current.ToolGiven
end

-- The throw's Tool and claim card, handed over once: a later call (a Finish
-- after the timeout) just finds the Tool, so the card can't show twice.
local function HandOver(player: Player, entry: Pending): Tool?
	if entry.ToolGiven then
		return InventoryService.FindAnimalTool(player, entry.AnimalId)
	end
	entry.ToolGiven = true
	return InventoryService.GiveSavedAnimalTool(player, entry.AnimalId)
end

-- MAX_SEQUENCE_TIME passed without a Finish (an AFK player still on the reveal
-- card, or a hung client): hand the animal over anyway.
local function ExpireIfStill(player: Player, entry: Pending)
	if pending[player] == entry then
		HandOver(player, entry)
	end
end

-- Dying or resetting ends the throw wherever the client was, even in a phase
-- that never sends Finish. The respawn rebuilds the Tool from the profile; this
-- only makes sure the claim card shows now instead of on the timeout.
local function OnCharacterRemoving(player: Player)
	local current = pending[player]
	if current then
		pending[player] = nil
		HandOver(player, current)
	end
end

local function CanThrow(player: Player): boolean
	if ThrowService.IsMidThrow(player) then
		return false
	end
	if os.clock() < (nextThrowAt[player] or 0) then
		Notify.Send(player, "error", ThrowConfig.TOO_SOON_TEXT)
		return false
	end
	if TrainingService.IsLocked(player) or TrainingService.IsTransitioning(player) or MountService.GetRiddenAnimalId(player) then
		return false
	end
	if DataManager.GetData(player) == nil or not IsReadyInHub(player) then
		return false
	end
	if InventoryService.IsFull(player) then
		Notify.Send(player, "error", ThrowConfig.INVENTORY_FULL_TEXT)
		return false
	end
	return true
end

-- The Power the throw uses: what the client asked for (its power adjuster),
-- capped to the player's real Power - turning it down is allowed, going over
-- never is. Anything that isn't a sane number means full Power.
local function ResolvePower(player: Player, requested: unknown): number
	local power = DataManager.Get(player, "Power") or 0
	if typeof(requested) ~= "number" or requested ~= requested then
		return power
	end
	return math.clamp(requested, 0, power)
end

local function RollHeight(player: Player, section: number, power: number): number
	local forced = forcedArea[player]
	if forced then
		forcedArea[player] = nil
		return AreasConfig.GetAreaStart(forced) + AreasConfig.AREA_HEIGHT / 2
	end
	return ThrowConfig.GetPeakHeight(power, section)
end

-- Saves `height` if it's the player's best. The first throw ever sets it without
-- counting as a record, since there was nothing to beat.
local function TrySetRecord(player: Player, height: number): boolean
	local best = DataManager.Get(player, "BestHeight") or 0
	if height <= best then
		return false
	end
	DataManager.Set(player, "BestHeight", height)
	return best > 0
end

-- Every roll of the throw, and the save. Nil if the profile couldn't take it.
local function Roll(player: Player, section: number, power: number): ThrowConfig.Result?
	local height = RollHeight(player, section, power)
	local area = AreasConfig.GetAreaAtHeight(height)
	local animalName = AreasConfig.RollAnimal(area, rng)
	local mutation = MutationsConfig.Roll(rng)
	local roll = AnimalsConfig.RollScale()
	local scale = AnimalsConfig.GetScaleForRoll(animalName, roll)

	-- Read before SaveAnimal, which marks it discovered.
	local isNew = not DataManager.Owns(player, "DiscoveredAnimals", animalName)
	-- Saved only: the Tool and claim card come on Finish, after the reveal.
	local animalId = InventoryService.SaveAnimal(player, animalName, scale, mutation)
	if not animalId then
		return nil
	end
	return {
		Section = section,
		Height = height,
		Area = area,
		AnimalName = animalName,
		Mutation = mutation,
		Roll = roll,
		Scale = scale,
		AnimalId = animalId,
		MoneyPerSecond = AnimalsService.GetAnimalMoneyPerSecond(player, animalName, scale, mutation),
		NewRecord = TrySetRecord(player, height),
		IsNew = isNew,
	}
end

local function OnRequest(player: Player, section: unknown, requestedPower: unknown): ThrowConfig.Result?
	-- The table lookup also refuses fractions, NaN and anything off the bar.
	if typeof(section) ~= "number" or ThrowConfig.TIMING_SECTIONS[section] == nil or not CanThrow(player) then
		return nil
	end
	local power = ResolvePower(player, requestedPower)
	local result = Roll(player, section, power)
	if not result then
		return nil
	end

	nextThrowAt[player] = os.clock() + ThrowConfig.GetMinSequenceTime(result.Height)
	local entry: Pending = {
		AnimalId = result.AnimalId,
		Height = result.Height,
		-- Only a number the client actually sent counts; nil means full Power.
		TurnedDown = typeof(requestedPower) == "number" and power < (DataManager.Get(player, "Power") or 0),
	}
	pending[player] = entry
	task.delay(ThrowConfig.MAX_SEQUENCE_TIME, ExpireIfStill, player, entry)
	FunnelAnalytics.LogThrowLanded(player, result.Area)
	TutorialService.CompleteSection(player, "Throw")
	return result
end

-- The next area's floor was within NEAR_MISS_STUDS: offer the Power to reach it.
local function OfferAfterNearMiss(player: Player, height: number)
	local index = AreasConfig.GetAreaIndex(AreasConfig.GetAreaAtHeight(height))
	local nextArea = index and AreasConfig.AreaOrder[index + 1]
	if nextArea and AreasConfig.GetAreaStart(nextArea) - height <= ThrowConfig.NEAR_MISS_STUDS then
		PainPointOffersService.OfferPower(player, nextArea)
	end
end

-- The reveal was dismissed: hand over what was won, in hand.
local function OnFinish(player: Player)
	local current = pending[player]
	if not current then
		return
	end
	pending[player] = nil

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local tool = HandOver(player, current)
	if humanoid and tool then
		humanoid:EquipTool(tool)
	end
	if not current.TurnedDown then
		OfferAfterNearMiss(player, current.Height)
	end
end

local function WatchCharacter(player: Player)
	player.CharacterRemoving:Connect(function()
		OnCharacterRemoving(player)
	end)
end

function ThrowService.Start(Services)
	AnimalsService = Services.AnimalsService
	MountService = Services.MountService
	TrainingService = Services.TrainingService

	Net:Handle(RemoteConfig.Throw.Request.Name, OnRequest)
	Net:Connect(RemoteConfig.Throw.Finish.Name, OnFinish)

	Players.PlayerAdded:Connect(WatchCharacter)
	for _, player in Players:GetPlayers() do
		WatchCharacter(player)
	end

	Players.PlayerRemoving:Connect(function(player)
		pending[player] = nil
		nextThrowAt[player] = nil
		forcedArea[player] = nil
	end)
end

return ThrowService
