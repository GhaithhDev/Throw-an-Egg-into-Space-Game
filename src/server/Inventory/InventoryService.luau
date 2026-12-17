--//Services
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local InventoryConfig = require(ReplicatedStorage.Shared.Configs.InventoryConfig)
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)
local WeightConfig = require(ReplicatedStorage.Shared.Configs.WeightConfig)

--//Modules
local ClaimShowcase = require(ReplicatedStorage.Shared.Modules.ClaimShowcase)

--//Packages
local AnimalStatsGui = require(ReplicatedStorage.Shared.Packages.AnimalStatsGui)
local MutationModels = require(ServerScriptService.Server.Templates.MutationModels)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local PartUtils = require(ReplicatedStorage.Shared.Packages.PartUtils)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MountService = require(ServerScriptService.Server.Mount.MountService)
-- Injected in Start() from Services rather than require()d here - IndexService
-- pulls in CurrencyService -> AnimalsService -> this module, so a require
-- would cycle. Only read from GrantAnimal, which can't run before a profile
-- has loaded, well after every Start has assigned it.
local IndexService
-- Same reason, same injection: AnimalsService sits on the far side of that
-- cycle. Only read from BuildAnimalModel, which needs a Tool in a player's
-- hand and so likewise can't run before Start.
local AnimalsService
-- Same again: SellService requires this module. Read when a Tool is built,
-- which needs a loaded profile and so can't run before Start either.
local SellService


local InventoryService = {}

-- The Handle's weld to the built model. Named so the teardown can find it:
-- it hangs off the Handle, which survives, so an unnamed one would be left
-- pointing at a destroyed part and pile up a new one on every re-equip.
local GRIP_WELD_NAME = "AnimalGrip"

-- Weight per animal per scale, so a Tool can be named before its model exists.
--
-- Measured off a real scaled clone rather than the template's bounding box times
-- the scale, because ScaleTo is NOT a plain geometric scale on these templates:
-- they are NPC rigs with a Humanoid, and scaling one renormalises the rig. For
-- 46 of the 48 templates the two agree, but Chicken's bounding box grows
-- (3.19,5.12,5.85 -> 5.67,9.12,10.42) and Goose's shrinks under ScaleTo(1.0)
-- alone - and those two are what every new player starts with, so the shortcut
-- would have silently restated the weight in their tool names.
--
-- The probe clone is never parented, so this costs a little server CPU and
-- replicates nothing - which is the whole point: it is the models left sitting
-- in the Backpack that cost the client, not the measuring. Keyed by name and
-- scale, both fixed for a granted animal, so a player's respawn rebuild is all
-- cache hits.
local weightCache: { [string]: number } = {}

function InventoryService.GetAnimalWeight(animalName: string, scale: number): number?
	local key = `{animalName}|{scale}`
	local cached = weightCache[key]
	if cached then
		return cached
	end

	local template = MutationModels.GetAnimal(animalName)
	if not template or not template:IsA("Model") then
		return nil
	end

	local probe = template:Clone()
	probe:ScaleTo(scale)
	local _, size = probe:GetBoundingBox()
	probe:Destroy()

	local weight = WeightConfig.ComputeWeight(size)
	weightCache[key] = weight
	return weight
end

-- Strips a Tool back to its Handle. Idempotent, and also clears the grip weld
-- under the Handle, which isn't a child of the Tool and so survives on its own.
local function DestroyAnimalModel(tool: Tool)
	for _, child in tool:GetChildren() do
		if child.Name ~= "Handle" then
			child:Destroy()
		end
	end

	local handle = tool:FindFirstChild("Handle")
	local grip = handle and handle:FindFirstChild(GRIP_WELD_NAME)
	if grip then
		grip:Destroy()
	end
end

-- Builds the animal into `tool`, next to the Handle that is always there.
-- Called on Equipped only: a backpack full of animals is a backpack full of
-- meshes, and at 20-55 MeshParts each that was the bulk of what a joining
-- client had to replicate before it could do anything. Only the held one needs
-- to exist, so only the held one is built.
local function BuildAnimalModel(tool: Tool)
	local animalName = tool:GetAttribute("AnimalName")
	local scale = tool:GetAttribute("Scale")
	local handle = tool:FindFirstChild("Handle") :: BasePart?
	if typeof(animalName) ~= "string" or typeof(scale) ~= "number" or not handle then
		return
	end

	-- Rebuild rather than stack: Equipped firing on an already-built Tool would
	-- otherwise leave two models welded to the one Handle.
	DestroyAnimalModel(tool)

	local template = MutationModels.GetAnimal(animalName, tool:GetAttribute("Mutation"))
	if not template or not template:IsA("Model") then
		return
	end

	local animalModel = template:Clone()

	local primaryPart = animalModel.PrimaryPart or animalModel:FindFirstChild("HumanoidRootPart")
	if not primaryPart then
		animalModel:Destroy()
		warn(`Animal {animalName} doesn't have a primary part therefore it can't be turned into a tool`)
		return
	end

	-- The same billboard a placed animal wears, so a pet reads the same in hand
	-- as it does standing in the base - including its size, which is why this
	-- has to happen before the ScaleTo below: ScaleTo scales a BillboardGui's
	-- Size and StudsOffset along with the parts, and attaching afterwards is
	-- what left a giant pet wearing a normal-sized label. Measuring the model
	-- here, still unposed and upright, is also what makes the label sit square
	-- over the animal's head: GetBoundingBox is oriented to the model's pivot,
	-- so measuring it after the PivotTo into a tilted hand put the label a stud
	-- or more off.
	--
	-- Equipping is what reparents the Tool onto the character, the same
	-- assumption EquipService.GetEquippedTool makes - but read defensively,
	-- since a missing rate only blanks one label whereas an error here would
	-- abandon a half-built animal on the Handle.
	local character = tool.Parent
	local player = character and Players:GetPlayerFromCharacter(character)
	if player and AnimalsService then
		tool:SetAttribute("MoneyPerSecond", AnimalsService.GetAnimalMoneyPerSecond(player, animalName, scale, tool:GetAttribute("Mutation")))
	end
	local guiRoot = AnimalStatsGui.Attach(animalModel, animalName, tool, primaryPart)

	animalModel:ScaleTo(scale)

	--Weld model to itself
    for _, part in animalModel:GetDescendants() do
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

	-- The live-NPC rig template ships with its own Humanoid (+ Animator) -
	-- a held/backpack Tool is a static prop, not a moving NPC, and equipping
	-- a Tool reparents it under the player's Character, so a second Humanoid
	-- left in here would end up as a descendant of the character alongside
	-- the player's own - Roblox's character control scripts get confused
	-- about which Humanoid governs movement when that happens, which is what
	-- was leaving players unable to move after equipping an animal.
	local strayHumanoid = animalModel:FindFirstChildOfClass("Humanoid")
	if strayHumanoid then
		strayHumanoid:Destroy()
	end

	-- Lifted out for the measurement: the gui root is a real part inside the
	-- model now, and letting it into this bounding box would skew the Handle
	-- offset below - the animal would sit wrong in the hand.
	guiRoot.Parent = nil
	local _, size = animalModel:GetBoundingBox()
	guiRoot.Parent = animalModel

	for _, part in animalModel:GetDescendants() do
		if part:IsA("BasePart") then
			part.Massless = true
			part.CanCollide = false
			part.Anchored = false
		elseif part:IsA("Motor6D") then 
			part:Destroy()
		end
	end
	-- Offset in the Handle's own frame, not the world's. This used to read
	-- CFrame.new(handle.Position + offset) - an identity rotation - which was
	-- only ever correct because the Handle was then sitting unrotated at the
	-- origin on an unparented Tool. Built on equip the Handle is already welded
	-- into the player's hand, so an identity rotation here hands the weld a
	-- relative transform that depends on which way the player happened to be
	-- facing, and the animal comes out rotated differently every time. Reduces
	-- to exactly the old expression when the Handle is at the origin unrotated.
	animalModel:PivotTo(handle.CFrame * CFrame.new(0, size.y / 2, -size.z / 2))

	-- Carries the gui root onto the Tool along with the animal's own parts,
	-- which is what lets DestroyAnimalModel - everything but the Handle - tear
	-- the billboard down again on unequip.
	for _, part in animalModel:GetChildren() do
		part.Parent = tool
	end
	animalModel:Destroy()
	-- Pivoted into place relative to the Handle, then WeldConstraint'd there,
	-- so the RightGrip the engine welds on equip carries it.

	local newWeld = Instance.new("WeldConstraint", handle)
	newWeld.Name = GRIP_WELD_NAME
	newWeld.Part0 = handle
	newWeld.Part1 = primaryPart
end

-- The Tool as it sits in the Backpack: a Handle, a name, an icon and the
-- attributes everything downstream actually reads (SellService, GiftingService,
-- AnimalsService.ValidatePlaceAnimal and Satchel's slot rendering all work off
-- these, never off the model). The animal itself arrives on equip.
local function CreateAnimalTool(animalName: string, scale: number, animalId: string, mutation: string?): Tool?
	local entry = AnimalsConfig.Pets[animalName]
	local weight = InventoryService.GetAnimalWeight(animalName, scale)
	if not entry or not weight then
		return nil
	end

	local tool = Instance.new("Tool")
	mutation = MutationsConfig.Clean(mutation)
	tool.Name = `{MutationsConfig.DisplayName(animalName, mutation)} ({NumberFormat.Format(weight)} Kg)`
	tool.RequiresHandle = true
	tool.TextureId = AnimalsConfig.GetAnimalImage(animalName, mutation)
	tool:SetAttribute("Mutation", mutation)
	local mutationTag = MutationsConfig.GetToolTag(mutation)
	if mutationTag then
		tool:AddTag(mutationTag)
	end
	tool:SetAttribute("AnimalName", animalName)
	tool:SetAttribute("Scale", scale)
	tool:SetAttribute("WeightKg", weight)
	tool:SetAttribute("AnimalId", animalId)
	tool:SetAttribute("Category", "Pets")
	tool:SetAttribute(InventoryConfig.RARITY_ATTRIBUTE, AnimalsConfig.GetRarity(animalName))
	-- What the sell panel shows and totals; SellService pays the same figure.
	tool:SetAttribute("SellValue", SellService.GetAnimalValue(animalName, scale, mutation))

	local handle = PartUtils.createToolHandle()
	handle.Parent = tool

	tool.Equipped:Connect(function()
		BuildAnimalModel(tool)
	end)
	tool.Unequipped:Connect(function()
		DestroyAnimalModel(tool)
	end)

	return tool
end

function InventoryService.SetupPlayer(player: Player)
	player:SetAttribute(InventoryConfig.ACTIVE_CATEGORY_ATTRIBUTE, InventoryConfig.DEFAULT_CATEGORY)

	if player.Character then
		InventoryService.GiveInventoryTools(player)
	end
	player.CharacterAdded:Connect(function()
		InventoryService.GiveInventoryTools(player)
	end)
end

function InventoryService.SwitchCategory(player: Player, category: string)
	if not InventoryConfig.Categories[category] then
		return
	end
	player:SetAttribute(InventoryConfig.ACTIVE_CATEGORY_ATTRIBUTE, category)
end

-- Grants a newly won animal to the player: recorded in their profile under
-- InventoryAnimals keyed by a fresh id, and handed over as an equivalent Tool
-- sharing that same id, so any action performed on the Tool can be matched
-- back to its InventoryAnimals entry. Returns that id (nil if nothing was
-- handed over). `showcase` false skips the claim card, for grants that play
-- their own reveal (the throw).
function InventoryService.GrantAnimal(player: Player, animalName: string, scale: number, showcase: boolean?): string?
	IndexService.MarkDiscovered(player, animalName)
	local animalId = HttpService:GenerateGUID(false)
	-- Shown here rather than in GrantAnimalWithId, which also carries a base pet
	-- back into the backpack - that's a move, not a claim.
	if not InventoryService.GrantAnimalWithId(player, animalId, animalName, scale) then
		return nil
	end
	if showcase ~= false then
		ClaimShowcase.Animal(player, animalName)
	end
	return animalId
end

-- The first half of a grant that plays a reveal first (the throw, a fuse):
-- the animal goes into the profile now, so leaving mid-reveal can't lose it,
-- but no Tool and no claim card - GiveSavedAnimalTool hands those over once
-- the reveal is done. Returns the new id (nil if the profile isn't loaded).
function InventoryService.SaveAnimal(player: Player, animalName: string, scale: number, mutation: string?): string?
	local inventoryAnimals = DataManager.Get(player, "InventoryAnimals")
	if not inventoryAnimals then
		return nil
	end
	IndexService.MarkDiscovered(player, animalName)
	local animalId = HttpService:GenerateGUID(false)
	inventoryAnimals[animalId] = { AnimalName = animalName, Scale = scale, Mutation = MutationsConfig.Clean(mutation) }
	return animalId
end

-- Whether the player carries InventoryConfig.MAX_ANIMALS animals already
-- (true while the profile isn't loaded, so nothing is granted into it).
function InventoryService.IsFull(player: Player): boolean
	local inventoryAnimals = DataManager.Get(player, "InventoryAnimals")
	if not inventoryAnimals then
		return true
	end
	local count = 0
	for _ in inventoryAnimals do
		count += 1
	end
	return count >= InventoryConfig.MAX_ANIMALS
end

-- The Tool for animalId, in the Backpack or held.
function InventoryService.FindAnimalTool(player: Player, animalId: string): Tool?
	for _, container in { player:FindFirstChildOfClass("Backpack"), player.Character } do
		for _, tool in container and container:GetChildren() or {} do
			if tool:IsA("Tool") and tool:GetAttribute("AnimalId") == animalId then
				return tool
			end
		end
	end
	return nil
end

-- The second half: hands over the Tool for an animal SaveAnimal put in the
-- profile, and pops its claim card. Nil if it left the profile meanwhile
-- (sold, gifted). A respawn since the save already rebuilt the Tool from the
-- profile, so an existing one is reused rather than duplicated.
function InventoryService.GiveSavedAnimalTool(player: Player, animalId: string): Tool?
	local inventoryAnimals = DataManager.Get(player, "InventoryAnimals")
	local entry = inventoryAnimals and inventoryAnimals[animalId]
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not (entry and backpack) then
		return nil
	end

	local tool = InventoryService.FindAnimalTool(player, animalId)
	if not tool then
		tool = CreateAnimalTool(entry.AnimalName, entry.Scale, animalId, entry.Mutation)
		if not tool then
			return nil
		end
		tool.Parent = backpack
	end
	ClaimShowcase.Animal(player, entry.AnimalName, entry.Mutation)
	return tool
end

-- SaveAnimal now, GiveSavedAnimalTool after toolDelay - for a reveal of a
-- fixed length (the fuse).
function InventoryService.GrantAnimalAfter(player: Player, animalName: string, scale: number, toolDelay: number, mutation: string?)
	local animalId = InventoryService.SaveAnimal(player, animalName, scale, mutation)
	if animalId then
		task.delay(toolDelay, InventoryService.GiveSavedAnimalTool, player, animalId)
	end
end

-- Same as GrantAnimal, but the caller supplies animalId instead of a fresh
-- one being minted - used by AnimalsService.UnequipBaseAnimal so the id stays
-- the same across the BaseAnimals -> InventoryAnimals round trip (a fresh id
-- here would desync it from anything else still referencing the old one).
-- Returns whether the animal was actually handed over.
function InventoryService.GrantAnimalWithId(player: Player, animalId: string, animalName: string, scale: number, mutation: string?): boolean
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return false
	end

	local inventoryAnimals = DataManager.Get(player, "InventoryAnimals")
	if not inventoryAnimals then
		return false -- profile isn't loaded (yet)
	end

	local tool = CreateAnimalTool(animalName, scale, animalId, mutation)
	if not tool then
		return false
	end

	inventoryAnimals[animalId] = { AnimalName = animalName, Scale = scale, Mutation = MutationsConfig.Clean(mutation) }
	tool.Parent = backpack
	return true
end

-- Mirror of GrantAnimal: pulls an animal back out of the player's profile
-- and destroys its matching Tool - checking both the Backpack and the
-- character (a Tool being placed is typically still equipped, i.e. parented
-- to the character). Returns the removed entry, or nil if animalId didn't
-- match anything (already removed / stale tool - a no-op for the caller).
function InventoryService.RemoveAnimal(player: Player, animalId: string): { AnimalName: string, Scale: number, Mutation: string? }?
	local inventoryAnimals = DataManager.Get(player, "InventoryAnimals")
	if not inventoryAnimals or not inventoryAnimals[animalId] then
		return nil
	end

	local removed = inventoryAnimals[animalId]
	inventoryAnimals[animalId] = nil
	-- Selling, gifting or placing the pet being ridden gets off it first.
	MountService.DismountIfRiding(player, animalId)

	local containers = { player:FindFirstChildOfClass("Backpack"), player.Character }
	for _, container in containers do
		if not container then
			continue
		end
		for _, tool in container:GetChildren() do
			if tool:IsA("Tool") and tool:GetAttribute("AnimalId") == animalId then
				tool:Destroy()
			end
		end
	end

	return removed
end

-- Backpack contents aren't guaranteed to survive a respawn, so every
-- CharacterAdded re-derives the player's Tools from their saved
-- InventoryAnimals (the source of truth) instead of relying on the old Tools
-- having stuck around. The old ones are cleared first, so this is safe to call
-- repeatedly without duplicating anything.
--
-- Cheap to repeat, because an animal Tool is a Handle and some attributes until
-- it is equipped (see CreateAnimalTool). This used to rebuild and replicate every
-- animal's full mesh on every single respawn - a loaded inventory was several
-- hundred MeshParts, which is what crowded out PlayerGui and PlayerData at join.
function InventoryService.GiveInventoryTools(player: Player)
	DataManager.YieldUntilLoadedOrReleased(player)
	if not player or not player:IsDescendantOf(Players) then
		return
	end

	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return
	end

	local inventoryAnimals = DataManager.Get(player, "InventoryAnimals")
	if not inventoryAnimals then
		return
	end

	for _, tool in backpack:GetChildren() do
		if tool:IsA("Tool") and tool:GetAttribute("AnimalId") then
			tool:Destroy()
		end
	end

	for animalId, animalData in inventoryAnimals do
		local tool = CreateAnimalTool(animalData.AnimalName, animalData.Scale, animalId, animalData.Mutation)
		if tool then
			tool.Parent = backpack
		end
	end
end

function InventoryService.Start(Services)
	IndexService = Services.IndexService
	AnimalsService = Services.AnimalsService
	SellService = Services.SellService

	for _, player in Players:GetPlayers() do
		InventoryService.SetupPlayer(player)
	end
	Players.PlayerAdded:Connect(InventoryService.SetupPlayer)

	Net:Connect("SwitchCategory", function(player: Player, category: string)
		if typeof(category) ~= "string" then
			return
		end
		InventoryService.SwitchCategory(player, category)
	end)
end

return InventoryService
