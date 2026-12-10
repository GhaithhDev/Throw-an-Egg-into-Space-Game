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
local SpawnsEggsService = require(ServerScriptService.Server.Eggs.SpawnsEggsService)
local TutorialService = require(ServerScriptService.Server.Tutorial.TutorialService)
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

-- One saved egg (InventoryEggs) and one saved animal (InventoryAnimals, and
-- with its Offset, BaseAnimals). Mutation is a MutationsConfig name, nil for
-- a normal one.
export type EggEntry = { EggName: string, EggScale: number, Mutation: string? }
export type AnimalEntry = { AnimalName: string, Scale: number, Mutation: string? }

-- Only a known mutation is saved or stamped on a Tool.
local CleanMutation = MutationsConfig.Clean

local function NewEggEntry(eggName: string, eggScale: number, mutation: any?): EggEntry
	return { EggName = eggName, EggScale = eggScale, Mutation = CleanMutation(mutation) }
end

local function NewAnimalEntry(animalName: string, scale: number, mutation: any?): AnimalEntry
	return { AnimalName = animalName, Scale = scale, Mutation = CleanMutation(mutation) }
end

-- The Handle's weld to the built model. Named so the teardown can find it:
-- it hangs off the Handle, which survives, so an unnamed one would be left
-- pointing at a destroyed part and pile up a new one on every re-equip.
local GRIP_WELD_NAME = "AnimalGrip"

-- The tags each held Tool took from its animal model, so the teardown takes
-- back exactly those. Weak keys: a destroyed Tool drops out on its own.
local heldModelTags: { [Tool]: { string } } = setmetatable({}, { __mode = "k" }) :: any

-- The animal's parts are moved into the Tool and the model itself is thrown
-- away, so the model's tags (Tags.RainbowAnimal, which RainbowController
-- watches) would go with it. A Tool is a Model too, so it carries them while
-- held instead.
local function CarryModelTags(animalModel: Model, tool: Tool)
	local tags = animalModel:GetTags()
	for _, tag in tags do
		tool:AddTag(tag)
	end
	heldModelTags[tool] = tags
end

local function DropModelTags(tool: Tool)
	for _, tag in heldModelTags[tool] or {} do
		tool:RemoveTag(tag)
	end
	heldModelTags[tool] = nil
end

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

	-- Mutated copies share the normal model's shape, so one weight fits all of them.
	local template = MutationModels.GetAnimal(animalName)
	if not template then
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
	DropModelTags(tool)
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
	if not template then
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
		tool:SetAttribute(
			"MoneyPerSecond",
			AnimalsService.GetAnimalMoneyPerSecond(player, animalName, scale, tool:GetAttribute("Mutation"))
		)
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
	CarryModelTags(animalModel, tool)
	animalModel:Destroy()
	-- Same Handle -> model join the egg tool builds (SpawnsEggsService.CreateEggTool):
	-- pivot the model into place relative to the Handle, then WeldConstraint it
	-- there. Both tool types now hang off their Handle identically, so the
	-- RightGrip the engine welds on equip carries them the same way.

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
	tool.Name = `{MutationsConfig.DisplayName(animalName, mutation)} ({NumberFormat.Format(weight)} Kg)`
	tool.RequiresHandle = true
	tool.TextureId = AnimalsConfig.GetAnimalImage(animalName, mutation)
	tool:SetAttribute("AnimalName", animalName)
	tool:SetAttribute("Scale", scale)
	tool:SetAttribute("WeightKg", weight)
	tool:SetAttribute("AnimalId", animalId)
	-- Read by BuildAnimalModel (which copy to hold), PlacementPreviewController
	-- (the ghost) and the sell panel. Nil for a normal animal.
	tool:SetAttribute("Mutation", mutation)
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

-- SpawnsEggsService builds the egg Tool; the sell price is stamped here, on the
-- side of the require cycle that can see SellService.
local function CreateEggTool(entry: EggEntry, eggId: string): Tool?
	local tool = SpawnsEggsService.CreateEggTool(entry.EggName, entry.EggScale, eggId, entry.Mutation)
	if tool then
		tool:SetAttribute("SellValue", SellService.GetEggValue(entry.EggName, entry.EggScale, entry.Mutation))
	end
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

-- Grants a claimed egg to the player: recorded in their profile under
-- InventoryEggs keyed by a fresh id, and handed over as an equivalent Tool
-- sharing that same id, so any action performed on the Tool can be matched
-- back to its InventoryEggs entry. `mutation` (a MutationsConfig name) makes
-- it a mutated egg, which hatches a mutated animal.
function InventoryService.GrantEgg(player: Player, eggName: string, eggScale: number, mutation: string?)
	InventoryService.GrantEggWithId(player, HttpService:GenerateGUID(false), eggName, eggScale, mutation)
end

-- Same as GrantEgg, but the caller supplies eggId instead of a fresh one being
-- minted - used by GiftingService so the id stays the same as the egg moves
-- between two players' InventoryEggs.
function InventoryService.GrantEggWithId(player: Player, eggId: string, eggName: string, eggScale: number, mutation: string?)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return
	end

	local inventoryEggs = DataManager.Get(player, "InventoryEggs")
	if not inventoryEggs then
		return -- profile isn't loaded (yet)
	end

	local entry = NewEggEntry(eggName, eggScale, mutation)
	local tool = CreateEggTool(entry, eggId)
	if not tool then
		return
	end

	inventoryEggs[eggId] = entry
	tool.Parent = backpack
	-- Fresh eggs and received gifts both come through here, and both are a claim.
	ClaimShowcase.Egg(player, eggName, entry.Mutation)
end

-- GrantEgg for a grant with a reveal to play first: saved to the profile now,
-- so leaving mid-reveal can't lose it, with the Tool following after toolDelay.
function InventoryService.GrantEggAfter(player: Player, eggName: string, eggScale: number, toolDelay: number, mutation: string?)
	local inventoryEggs = DataManager.Get(player, "InventoryEggs")
	if not inventoryEggs then
		return
	end

	local eggId = HttpService:GenerateGUID(false)
	local entry = NewEggEntry(eggName, eggScale, mutation)
	inventoryEggs[eggId] = entry

	task.delay(toolDelay, function()
		-- Gone from the profile if it was sold during the delay.
		local backpack = player:FindFirstChildOfClass("Backpack")
		if not backpack or not inventoryEggs[eggId] then
			return
		end
		-- Shown as the reveal ends rather than at the grant, along with the Tool.
		ClaimShowcase.Egg(player, eggName, entry.Mutation)

		-- A respawn during the delay rebuilds every Tool from the profile, this one included.
		for _, container in { backpack, player.Character } do
			for _, tool in container and container:GetChildren() or {} do
				if tool:GetAttribute("EggId") == eggId then
					return
				end
			end
		end

		local tool = CreateEggTool(entry, eggId)
		if tool then
			tool.Parent = backpack
		end
	end)
end

-- Mirror of GrantEgg: pulls an egg back out of the player's profile and
-- destroys its matching Tool - checking both the Backpack and the character
-- (a Tool being placed is typically still equipped, i.e. parented to the
-- character, not sitting in the Backpack). Returns the removed entry so the
-- caller knows what was taken (e.g. to spawn its world representation
-- elsewhere), or nil if eggId didn't match anything (already removed /
-- stale tool - up to the caller to treat that as a no-op).
function InventoryService.RemoveEgg(player: Player, eggId: string): EggEntry?
	local inventoryEggs = DataManager.Get(player, "InventoryEggs")
	if not inventoryEggs or not inventoryEggs[eggId] then
		return nil
	end

	local removed = inventoryEggs[eggId]
	inventoryEggs[eggId] = nil

	local containers = { player:FindFirstChildOfClass("Backpack"), player.Character }
	for _, container in containers do
		if not container then
			continue
		end
		for _, tool in container:GetChildren() do
			if tool:IsA("Tool") and tool:GetAttribute("EggId") == eggId then
				tool:Destroy()
			end
		end
	end

	return removed
end

-- Grants a hatched-and-showcased animal to the player: recorded in their
-- profile under InventoryAnimals keyed by a fresh id, and handed over as an
-- equivalent Tool sharing that same id - same shape as GrantEgg.
function InventoryService.GrantAnimal(player: Player, animalName: string, scale: number, mutation: string?)
	IndexService.MarkDiscovered(player, animalName)
	-- Shown here rather than in GrantAnimalWithId, which also carries a base pet
	-- back into the backpack - that's a move, not a claim.
	if InventoryService.GrantAnimalWithId(player, HttpService:GenerateGUID(false), animalName, scale, mutation) then
		ClaimShowcase.Animal(player, animalName, mutation)
	end
	TutorialService.CompleteSection(player, "HatchEgg")
end

-- GrantAnimal for a hatch with a showcase to play first: saved to the profile
-- now, so leaving mid-showcase can't lose it, with the Tool, claim card and
-- tutorial step following after toolDelay. Same shape as GrantEggAfter.
function InventoryService.GrantAnimalAfter(player: Player, animalName: string, scale: number, toolDelay: number, mutation: string?)
	local inventoryAnimals = DataManager.Get(player, "InventoryAnimals")
	if not inventoryAnimals or not AnimalsConfig.Pets[animalName] then
		return
	end

	IndexService.MarkDiscovered(player, animalName)
	local animalId = HttpService:GenerateGUID(false)
	local entry = NewAnimalEntry(animalName, scale, mutation)
	inventoryAnimals[animalId] = entry

	task.delay(toolDelay, function()
		-- Gone from the profile if it was sold, placed or gifted during the delay.
		local backpack = player:FindFirstChildOfClass("Backpack")
		if not backpack or inventoryAnimals[animalId] ~= entry then
			return
		end
		ClaimShowcase.Animal(player, animalName, mutation)
		TutorialService.CompleteSection(player, "HatchEgg")

		-- A respawn during the delay rebuilds every Tool from the profile, this one included.
		for _, container in { backpack, player.Character } do
			for _, tool in container and container:GetChildren() or {} do
				if tool:GetAttribute("AnimalId") == animalId then
					return
				end
			end
		end

		local tool = CreateAnimalTool(animalName, scale, animalId, entry.Mutation)
		if tool then
			tool.Parent = backpack
		end
	end)
end

-- Same as GrantAnimal, but the caller supplies animalId instead of a fresh
-- one being minted - used by AnimalsService.UnequipBaseAnimal so the id stays
-- the same across the BaseAnimals -> InventoryAnimals round trip (a fresh id
-- here would desync it from anything else still referencing the old one).
-- Returns whether the animal was actually handed over. `mutation` travels
-- with it, so a placed, gifted or unplaced animal keeps its mutation.
function InventoryService.GrantAnimalWithId(
	player: Player,
	animalId: string,
	animalName: string,
	scale: number,
	mutation: string?
): boolean
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return false
	end

	local inventoryAnimals = DataManager.Get(player, "InventoryAnimals")
	if not inventoryAnimals then
		return false -- profile isn't loaded (yet)
	end

	local entry = NewAnimalEntry(animalName, scale, mutation)
	local tool = CreateAnimalTool(animalName, scale, animalId, entry.Mutation)
	if not tool then
		return false
	end

	inventoryAnimals[animalId] = entry
	tool.Parent = backpack
	return true
end

-- Mirror of GrantAnimal: pulls an animal back out of the player's profile
-- and destroys its matching Tool - same shape as RemoveEgg.
function InventoryService.RemoveAnimal(player: Player, animalId: string): AnimalEntry?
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
-- CharacterAdded re-derives the player's Tools from their saved InventoryEggs
-- (the source of truth) instead of relying on the old Tools having stuck
-- around. Tools already present (matched by EggId) are left alone so this is
-- safe to call repeatedly without duplicating anything.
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

	local inventoryEggs = DataManager.Get(player, "InventoryEggs")
	local inventoryAnimals = DataManager.Get(player, "InventoryAnimals")
	if not inventoryEggs and not inventoryAnimals then
		return
	end

	for _, tool in backpack:GetChildren() do
		if tool:IsA("Tool") and (tool:GetAttribute("EggId") or tool:GetAttribute("AnimalId")) then
			tool:Destroy()
		end
	end

	if inventoryEggs then
		for eggId, eggData in inventoryEggs do
			local tool = CreateEggTool(NewEggEntry(eggData.EggName, eggData.EggScale, eggData.Mutation), eggId)
			if tool then
				tool.Parent = backpack
			end
		end
	end

	if inventoryAnimals then
		for animalId, animalData in inventoryAnimals do
			local tool = CreateAnimalTool(animalData.AnimalName, animalData.Scale, animalId, CleanMutation(animalData.Mutation))
			if tool then
				tool.Parent = backpack
			end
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
