local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local AnimalsService = require(ServerScriptService.Server.NPCs.AnimalsService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local GrowingEggsService = require(ServerScriptService.Server.Eggs.GrowingEggsService)
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)
local PlotBaseSpawner = require(script.Parent.PlotBaseSpawner)

local plotSpawns = Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots")

local PlotAssignment = {}

-- Picks a random free plot instead of always the first one, so players joining
-- an empty server don't all get bunched at the same end of the map.
local function FindEmptyPlot(): Instance?
	local emptyPlots = {}
	for _, plotFolder in plotSpawns:GetChildren() do
		local owner = plotFolder:GetAttribute(PlotConfig.OWNER_ATTRIBUTE)
		if owner == nil or owner == PlotConfig.UNOWNED_OWNER_ID then
			table.insert(emptyPlots, plotFolder)
		end
	end

	if #emptyPlots == 0 then
		return nil
	end
	return emptyPlots[math.random(#emptyPlots)]
end

-- Public so other services can find where a player's
-- base is without re-implementing the Owner-attribute scan.
function PlotAssignment.GetOwnedPlotFolder(player: Player): Instance?
	for _, plotFolder in plotSpawns:GetChildren() do
		if plotFolder:GetAttribute(PlotConfig.OWNER_ATTRIBUTE) == player.UserId then
			return plotFolder
		end
	end
	return nil
end

local function GetPlotSpawnLocation(plotFolder: Instance): BasePart?
	local plotNumber = PlotBaseSpawner.GetPlotNumber(plotFolder)
	local spawnLocation = plotNumber and PlotBaseSpawner.GetSpawnLocation(plotNumber)
	if not spawnLocation then
		warn(("PlotAssignment: no spawn location found for '%s'"):format(plotFolder.Name))
	end
	return spawnLocation
end

local function UpdatePlotBase(plotFolder: Instance, upgradeLevel: string): Model?
	local spawnLocation = GetPlotSpawnLocation(plotFolder)
	return spawnLocation and PlotBaseSpawner.SpawnBase(plotFolder, spawnLocation, upgradeLevel)
end

-- Live upgrade's twin of UpdatePlotBase: swaps only the base Model (via
-- PlotBaseSpawner.SwapBaseModel) instead of clearing the whole plot folder -
-- see that function's doc comment for why.
local function SwapPlotBaseModel(plotFolder: Instance, upgradeLevel: string): Model?
	local spawnLocation = GetPlotSpawnLocation(plotFolder)
	return spawnLocation and PlotBaseSpawner.SwapBaseModel(plotFolder, spawnLocation, upgradeLevel)
end

local function SetupPlayerSign(base: Model, player: Player)
	local playerSign = base:FindFirstChild("PlayerSign")
	local billboard = playerSign and playerSign:FindFirstChild("BillboardGui")
	if not billboard then
		return
	end

	local playerName = billboard:FindFirstChild("PlayerName")
	if playerName then
		playerName.Text = player.DisplayName
	end

	local imageHolder = billboard:FindFirstChild("ImageHolder")
	if not imageHolder then
		return
	end

	imageHolder.Visible = true

	local playerImage = imageHolder:FindFirstChild("PlayerImage")
	if playerImage then
		task.spawn(function()
			local content = Players:GetUserThumbnailAsync(
				player.UserId,
				Enum.ThumbnailType.HeadShot,
				Enum.ThumbnailSize.Size100x100
			)
			if playerImage.Parent then
				playerImage.Image = content
			end
		end)
	end
end

local function SpawnPlotNPCs(plotFolder: Instance, player: Player)
	-- TODO: spawn plot NPCs (out of scope for now)
end

-- A PenDoor tagged Tags.PenDoor (Left/Right leaves on hinges) stays and is
-- swung open/shut client-side by PenDoorController. An untagged one is the
-- older solid door with no way to open, so it's removed rather than left
-- blocking the pen.
local function DestroyUntaggedPenDoor(base: Model)
	local penDoor = base:FindFirstChild("PenDoor")
	if penDoor and not CollectionService:HasTag(penDoor, Tags.PenDoor) then
		penDoor:Destroy()
	end
end

-- Every freshly-cloned base model comes with its own PlayerSign/PenDoor -
-- needed after both a full assignment and a live upgrade's model swap, since
-- either way the old base (and its sign/pen-door) was just destroyed.
local function SetupNewBaseCosmetics(base: Model, player: Player)
	SetupPlayerSign(base, player)
	DestroyUntaggedPenDoor(base)
end

-- Only used for a fresh assignment (join/rejoin), where the plot folder is
-- genuinely empty (PlotBaseSpawner.SpawnBase cleared it, or ReleasePlot did
-- on the previous owner's way out) - BaseAnimals/GrowingEggs have nothing to
-- restore from until this runs once.
local function SetupOwnedBase(plotFolder: Instance, player: Player, upgradeLevel: string)
	local base = UpdatePlotBase(plotFolder, upgradeLevel)
	if base then
		SetupNewBaseCosmetics(base, player)
	end

	SpawnPlotNPCs(plotFolder, player)
	GrowingEggsService.RestoreGrowingEggs(plotFolder, player)
	AnimalsService.RestoreBaseAnimals(plotFolder, player)
end

function PlotAssignment.AssignPlot(player: Player)
	local plotFolder = FindEmptyPlot()
	if not plotFolder then
		warn(("PlotAssignment: no empty plot available for '%s'"):format(player.Name))
		player:Kick("No plots are available right now. Please rejoin.")
		return
	end

	plotFolder:SetAttribute(PlotConfig.OWNER_ATTRIBUTE, player.UserId)

	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end

	local baseLevel = DataManager.Get(player, "BaseLevel")
	SetupOwnedBase(plotFolder, player, tostring(baseLevel))
end

-- Called by PlotUpgradeService after a successful base-level upgrade, so the
-- new level's model reflects PlayerData.BaseLevel immediately, without
-- requiring a rejoin. Only the base Model itself is swapped (SwapPlotBaseModel) -
-- BaseAnimals/GrowingEggs/HatchShowcase are siblings of the base, not children
-- of it, and an upgrade doesn't move or despawn anything placed there, so
-- there's nothing to restore.
function PlotAssignment.RefreshPlotBase(player: Player)
	local plotFolder = PlotAssignment.GetOwnedPlotFolder(player)
	if not plotFolder then
		return
	end

	local base = SwapPlotBaseModel(plotFolder, tostring(DataManager.Get(player, "BaseLevel")))
	if base then
		SetupNewBaseCosmetics(base, player)
	end
end

function PlotAssignment.ReleasePlot(player: Player)
	for _, plotFolder in plotSpawns:GetChildren() do
		if plotFolder:GetAttribute(PlotConfig.OWNER_ATTRIBUTE) == player.UserId then
			plotFolder:SetAttribute(PlotConfig.OWNER_ATTRIBUTE, PlotConfig.UNOWNED_OWNER_ID)
			UpdatePlotBase(plotFolder, PlotConfig.DEFAULT_UPGRADE_LEVEL)
			break
		end
	end
end

return PlotAssignment
