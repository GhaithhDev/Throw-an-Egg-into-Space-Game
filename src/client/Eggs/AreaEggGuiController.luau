--[[
	AreaEggGuiController

	Floats Assets.BillBoards.AreaEggGui over every egg lying out in an area -
	the nest and floor eggs AreaEggsService spawns, and dropped ones: the egg's
	name, and its rarity tinted by that rarity's Assets.Gradients entry (the
	same tint the base eggs' EggGui and the pets' StatsGui use).

	Those eggs all live under Workspace.Functional.Spawns.Eggs, loose or in a
	nest Model. Picking one up reparents it onto the carrier's rig, out of that
	folder, which takes its billboard down; dropping it spawns a fresh egg that
	gets one of its own.

	With streaming on, an egg's parts arrive (and leave) piecemeal, so the
	billboard is re-placed every time one does: measured off a half-streamed
	egg, it sat inside the egg once the rest of it turned up. The template's
	StudsOffset is the gap between the egg's top and the billboard's bottom
	edge; its Size is in studs.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)

--//Packages
local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)
local MutationLabel = require(ReplicatedStorage.Shared.Packages.MutationLabel)
local RarityGradient = require(ReplicatedStorage.Shared.Packages.RarityGradient)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)

local AreaEggGuiController = {}

local eggsFolder: Instance
local template: BillboardGui

type Tracked = {
	billboard: BillboardGui,
	connections: { RBXScriptConnection },
	placeQueued: boolean,
}

local tracked: { [Model]: Tracked } = {}

-- Hangs the billboard off the egg's PrimaryPart (any part until that one has
-- streamed in) and stands it just above the egg's current top. Without a part
-- yet, it waits unadorned, which renders nothing.
local function Place(eggModel: Model, billboard: BillboardGui)
	local part = eggModel.PrimaryPart or eggModel:FindFirstChildWhichIsA("BasePart", true)
	billboard.Adornee = part
	if not part then
		return
	end

	local topAbovePart = ModelUtils.GetModelTop(eggModel).Y - part.Position.Y
	local halfHeight = billboard.Size.Y.Scale / 2
	billboard.StudsOffset = template.StudsOffset + Vector3.new(0, topAbovePart + halfHeight, 0)
end

-- Deferred so a burst of parts streaming in re-places the billboard once, and
-- so a part that's on its way out (DescendantRemoving) is already gone.
local function QueuePlace(eggModel: Model)
	local entry = tracked[eggModel]
	if not entry or entry.placeQueued then
		return
	end
	entry.placeQueued = true
	task.defer(function()
		entry.placeQueued = false
		if tracked[eggModel] == entry then
			Place(eggModel, entry.billboard)
		end
	end)
end

local function Track(eggModel: Model)
	local eggName = eggModel:GetAttribute("EggName")
	local eggConfig = typeof(eggName) == "string" and EggsConfig.Eggs[eggName]
	if not eggConfig or tracked[eggModel] then
		return
	end

	local billboard = template:Clone()
	local frame = billboard:FindFirstChild("Frame")
	local nameLabel = frame and frame:FindFirstChild("EggName")
	local rarityLabel = frame and frame:FindFirstChild("Rarity")
	if nameLabel and nameLabel:IsA("TextLabel") then
		MutationLabel.Apply(nameLabel, eggName, eggModel:GetAttribute("Mutation"))
	end
	if rarityLabel and rarityLabel:IsA("TextLabel") then
		rarityLabel.Text = eggConfig.Rarity
		RarityGradient.Apply(rarityLabel, eggConfig.Rarity)
	end

	local function OnPartChanged(descendant: Instance)
		if descendant:IsA("BasePart") then
			QueuePlace(eggModel)
		end
	end

	tracked[eggModel] = {
		billboard = billboard,
		connections = {
			eggModel.DescendantAdded:Connect(OnPartChanged),
			eggModel.DescendantRemoving:Connect(OnPartChanged),
		},
		placeQueued = false,
	}
	Place(eggModel, billboard)
	billboard.Parent = eggModel
end

local function OnDescendantAdded(descendant: Instance)
	if descendant:IsA("Model") and descendant:GetAttribute("EggName") ~= nil then
		Track(descendant)
	end
end

-- Fires as an egg is picked up (moved onto a rig) or destroyed, but not for
-- the nest-to-folder move that comes first, which stays inside the folder.
local function OnDescendantRemoving(descendant: Instance)
	local entry = descendant:IsA("Model") and tracked[descendant]
	if entry then
		tracked[descendant :: Model] = nil
		for _, connection in entry.connections do
			connection:Disconnect()
		end
		entry.billboard:Destroy()
	end
end

function AreaEggGuiController.Start()
	eggsFolder = Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Eggs")
	template = InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets", "BillBoards", "AreaEggGui" }, "AreaEggGui") :: BillboardGui
	-- RarityGradient reads Assets.Gradients without waiting, so let it arrive first.
	InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets", "Gradients" }, "AreaEggGui")

	eggsFolder.DescendantAdded:Connect(OnDescendantAdded)
	eggsFolder.DescendantRemoving:Connect(OnDescendantRemoving)
	for _, descendant in eggsFolder:GetDescendants() do
		OnDescendantAdded(descendant)
	end
end

return AreaEggGuiController
