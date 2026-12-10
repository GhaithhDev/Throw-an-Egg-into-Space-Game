--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local CarryEggsService =  nil

--//Configs
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)
local GrowingEggsConfig = require(ReplicatedStorage.Shared.Configs.GrowingEggsConfig)
local InventoryConfig = require(ReplicatedStorage.Shared.Configs.InventoryConfig)
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)
local WeightConfig = require(ReplicatedStorage.Shared.Configs.WeightConfig)
local WorldConfig = require(ReplicatedStorage.Shared.Configs.WorldConfig)
local GroundHeight = WorldConfig.GroundHeight
local IsTesting = false
--//Packages
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local MutationModels = require(ServerScriptService.Server.Templates.MutationModels)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local PartUtils = require(ReplicatedStorage.Shared.Packages.PartUtils)
local ProximityPromptsUtils = require(ReplicatedStorage.Shared.Packages.ProximityPromptsUtils)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Assets
local NestModel = ReplicatedStorage.Shared.Assets.NestModel:FindFirstChildWhichIsA("Model")

local SpawnsEggsService = {}

local SpawnedEggsFolder = workspace.Functional.Spawns.Eggs

local function SpawnNest(eggModel: Model)
    --Spawn nest NestModel and position it so that it's bottom is at the egg bottom
    -- nest model scale should be modified so that visible horizontal size should be 125% than the egg visible horizontal size
    local pivotPosition = eggModel:GetPivot().Position
    local _, eggSize = eggModel:GetBoundingBox()
    local eggHorizontalSize = math.max(eggSize.X, eggSize.Z)
    local eggBottom = Vector3.new(pivotPosition.X, ModelUtils.GetModelBottom(eggModel), pivotPosition.Z)

    local nest = NestModel:Clone()
    local _, nestSize = nest:GetBoundingBox()
    local nestHorizontalSize = math.max(nestSize.X, nestSize.Z)

    nest:ScaleTo((eggHorizontalSize * EggsConfig.NEST_SCALE_MULTIPLIER) / nestHorizontalSize)
    ModelUtils.AlignModelBottom(nest, eggBottom)
    ModelUtils.DisableDescendantsCollision(nest, false)

    nest.Parent = eggModel.Parent
    eggModel.Parent = nest
end


function SpawnsEggsService.GetEggFootprintRadius(eggName: string, eggScale: number, scaleFraction: number?): number?
    local template = MutationModels.GetEgg(eggName)
    if not template then
        warn(`SpawnsEggsService: no egg model named "{eggName}" in ServerStorage.ServerAssets.Eggs`)
        return nil
    end

    local _, size = template:GetBoundingBox()
    return (math.max(size.X, size.Z) / 2) * eggScale * (scaleFraction or 1)
end

-- Shape-agnostic overall size (see ModelUtils.GetOverallSize) - used to scale a
-- hatched animal to visually match its egg's size (AnimalsService.ComputeAnimalScale),
-- unlike GetEggFootprintRadius above which is specifically a horizontal footprint
-- radius for ground-spacing eggs apart (AreaEggsService/GrowingEggsService).
function SpawnsEggsService.GetEggOverallSize(eggName: string, eggScale: number, scaleFraction: number?): number?
    local template = MutationModels.GetEgg(eggName)
    if not template then
        return nil
    end

    local _, size = template:GetBoundingBox()
    return ModelUtils.GetOverallSize(size) * eggScale * (scaleFraction or 1)
end

-- Weight represents the real (full-grown) creature, not whatever
-- baby-fraction-shrunk visual it's currently rendered at - so this always
-- uses the unscaled template bounding box times the full eggScale, never
-- scaleFraction (unlike GetEggFootprintRadius/GetEggOverallSize above).
function SpawnsEggsService.GetEggWeight(eggName: string, eggScale: number): number?
    local template = MutationModels.GetEgg(eggName)
    if not template then
        return nil
    end

    local _, size = template:GetBoundingBox()
    return WeightConfig.ComputeWeight(size * eggScale)
end

-- AlwaysOnTop so the egg reads through terrain and props from across the map.
-- Only for eggs lying on the ground - CarryEggsService strips it on pickup.
-- Named SecretHighlight for every rarity - CarryEggsService strips it by that name.
local function AddHighlight(eggModel: Model, color: Color3, fillTransparency: number, outlineTransparency: number)
    local highlight = Instance.new("Highlight")
    highlight.Name = "SecretHighlight"
    highlight.FillColor = color
    highlight.OutlineColor = color
    highlight.FillTransparency = fillTransparency
    highlight.OutlineTransparency = outlineTransparency
    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    highlight.Parent = eggModel
end

-- A rarity highlight wins over a mutation one: a Gold Secret still reads as a Secret.
local function AddSpotHighlight(eggModel: Model, eggName: string, mutation: string?)
    local rarityColor = EggsConfig.RARITY_HIGHLIGHT_COLORS[EggsConfig.Eggs[eggName].Rarity]
    if rarityColor then
        AddHighlight(eggModel, rarityColor, EggsConfig.SECRET_HIGHLIGHT_FILL_TRANSPARENCY, EggsConfig.SECRET_HIGHLIGHT_OUTLINE_TRANSPARENCY)
    elseif mutation then
        local settings = MutationsConfig.EggHighlight
        local config = MutationsConfig.Mutations[mutation]
        AddHighlight(eggModel, config.Color, config.HighlightFillTransparency or settings.FillTransparency, settings.OutlineTransparency)
    end
end

local function AddCarryPrompt(eggModel: Model, mutation: string?)
    local part = eggModel.PrimaryPart or eggModel:FindFirstChildWhichIsA("BasePart", true)
    if not part then
        return
    end

    local prompt = ProximityPromptsUtils.Create()
    prompt.Name = "CarryPrompt"
    prompt.ActionText = EggsConfig.CARRY_PROMPT_ACTION_TEXT
    prompt.ObjectText = MutationsConfig.DisplayName(eggModel.Name, mutation)
    prompt.HoldDuration = EggsConfig.CARRY_PROMPT_HOLD_DURATION
    prompt.MaxActivationDistance = EggsConfig.CARRY_PROMPT_MAX_DISTANCE
    prompt.RequiresLineOfSight = false
    prompt.Parent = part

    local carryPromptTrove = Trove.new()
    carryPromptTrove:Add(prompt.Triggered:Connect(function(player: Player)
        if CarryEggsService then
            CarryEggsService.ValidatePlayerCarryEgg(player, eggModel)
        end
    end))

    local function clearPromptTrove()
        carryPromptTrove:Destroy()
    end
    eggModel.Destroying:Connect(clearPromptTrove)
    prompt.Destroying:Connect(clearPromptTrove)
end

-- `mutation` (a MutationsConfig name, nil for a normal egg) picks the
-- recoloured model and rides along as the Mutation attribute through carry,
-- drop and claim, so the hatched animal gets it too.
function SpawnsEggsService.SpawnEgg(eggName: string, eggScale: number, spawnPosition: Vector3, addNest: boolean?, area: string?, scaleFraction: number?, mutation: string?): Model?
	--spawn egg model and position so that it's bottom is at the ground
    mutation = MutationsConfig.Clean(mutation)
    local template = MutationModels.GetEgg(eggName, mutation)
    if not template then
        warn(`SpawnsEggsService: no egg model named "{eggName}" in ServerStorage.ServerAssets.Eggs`)
        return nil
    end

    local eggModel = template:Clone()

    ModelUtils.AnchorModel(eggModel)
    eggModel:ScaleTo(eggScale * (scaleFraction or 1))
    eggModel:SetAttribute("EggName", eggName)
    eggModel:SetAttribute("EggScale", eggScale)
    eggModel:SetAttribute("Area", area)
    eggModel:SetAttribute("Mutation", mutation)
    -- spawnPosition.Y is the ground the caller wants the egg's bottom on (a
    -- EggsAreas marker, a nest slot, or a raycast hit for a dropped egg)
    ModelUtils.AlignModelBottom(eggModel, spawnPosition)
    -- Non-queryable: a map egg is only ever taken via its ProximityPrompt, and
    -- staying out of raycasts keeps it from blocking the ones aimed AT it - an
    -- egg guard's line-of-sight ray ends at the egg's center, so a queryable
    -- egg reported itself as an obstacle. Base eggs (GrowingEggsService) stay
    -- queryable for placement.
    ModelUtils.DisableDescendantsCollision(eggModel, false)
    eggModel.Parent = SpawnedEggsFolder

    if addNest then
        SpawnNest(eggModel)
    end

    AddSpotHighlight(eggModel, eggName, mutation)
    AddCarryPrompt(eggModel, mutation)

    return eggModel
end

-- Converts an egg template into a Tool a player can carry in their Backpack -
-- every part becomes a direct child of the Tool (Roblox requires the grip
-- part to be named "Handle" and be a direct child, not nested in a Model) -
-- welded to the (renamed) primary part exactly like SpawnEgg does for the
-- carried-in-hand version.
function SpawnsEggsService.CreateEggTool(eggName: string, eggScale: number, eggId: string, mutation: string?): Tool?
    mutation = MutationsConfig.Clean(mutation)
    local template = MutationModels.GetEgg(eggName, mutation)
    if not template then
        return nil
    end

    local eggModel = template:Clone()
    eggModel:ScaleTo(eggScale * EggsConfig.BABY_SCALE_FRACTION)

    local primaryPart = eggModel.PrimaryPart
    if not primaryPart then
        eggModel:Destroy()
        warn(`Egg {eggName} doesn't have a primary part therefore it can't be turned into a tool`)
        return nil
    end

    --Weld model to itself
    for _, part in eggModel:GetDescendants() do
        if not part:IsA("BasePart") then
            continue
        end
        part.Anchored = false
        part.CanCollide = false
        part.CanQuery = false
        part.Massless = true
        if part ~= primaryPart then
            local weld = part:FindFirstChildWhichIsA("WeldConstraint") or Instance.new("WeldConstraint")
            weld.Part0 = primaryPart
            weld.Part1 = part
            weld.Parent = part
        end
    end

    --Tool creation
    local tool = Instance.new("Tool")
    local handle = PartUtils.createToolHandle()
    handle.Parent = tool

    --Tool name
    local displayName = MutationsConfig.DisplayName(eggName, mutation)
    tool.Name = displayName
    local weight = SpawnsEggsService.GetEggWeight(eggName, eggScale)
    if weight then
        tool.Name = `{displayName} ({NumberFormat.Format(weight)} Kg)`
        tool:SetAttribute("WeightKg", weight)
    end
    
    --Tool settings
    tool.RequiresHandle = true
    tool.TextureId = EggsConfig.GetEggImage(eggName, mutation)
    tool:SetAttribute("EggName", eggName)
    tool:SetAttribute("EggScale", eggScale)
    tool:SetAttribute("EggId", eggId)
    tool:SetAttribute(GrowingEggsConfig.FOOTPRINT_RADIUS_ATTRIBUTE, SpawnsEggsService.GetEggFootprintRadius(eggName, eggScale))
    -- Read by GrowingEggsService (carried into the placed egg) and
    -- PlacementPreviewController (the ghost). Nil for a normal egg.
    tool:SetAttribute("Mutation", mutation)
    tool:SetAttribute("Category","Eggs")
    tool:SetAttribute(InventoryConfig.RARITY_ATTRIBUTE, EggsConfig.Eggs[eggName].Rarity)

    eggModel.Parent = tool
	
    local size = eggModel:GetExtentsSize()
	local newWeld = Instance.new("WeldConstraint",primaryPart)
    eggModel:PivotTo(CFrame.new( handle.Position + Vector3.new(0, size.y/2,-size.z/2))  )
	newWeld.Part0 = handle 
	newWeld.Part1 = primaryPart

    return tool
end

local function TestEggs()
    if not IsTesting then return end
    for i = -5,5,1 do
        local spawnPosition = Vector3.new(i * 10, GroundHeight, -10)
        local name, scale = EggsConfig.GetRandomEgg("Forest")
        SpawnsEggsService.SpawnEgg(name, scale, spawnPosition, true)
    end
end

function SpawnsEggsService.Start(Services)
    CarryEggsService = Services.CarryEggsService
    TestEggs()
end

return SpawnsEggsService
