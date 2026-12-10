--[[
	AnimalStatsGui

	The "name / rarity / $ per second" billboard an animal wears, built in one
	place for the two states an animal can be seen in: standing in a player's
	base (AnimalsService.SpawnBaseAnimal) and carried in hand as a Tool
	(InventoryService.BuildAnimalModel). Same template, same rarity gradient,
	same live rate, so a pet reads identically whichever way you meet it.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local PartUtils = require(ReplicatedStorage.Shared.Packages.PartUtils)

local AnimalStatsGui = {}

-- The invisible marker the billboard adorns. Named rather than left as "Part"
-- because it no longer only sits inside a base animal's Model, where anything
-- unrecognised is obviously the gui's - inside a Tool it is one anonymous part
-- among the animal's own, and InventoryService's teardown reads by name.
local ROOT_NAME = "StatsGuiRoot"
-- Exposed for HappyBubbleGui, which stacks its bubble on this same root.
AnimalStatsGui.ROOT_NAME = ROOT_NAME

-- Call this BEFORE scaling the model: Model:ScaleTo scales a BillboardGui's
-- Size and StudsOffset along with the parts, which is how a big animal comes
-- to wear a correspondingly big label. Callers that measure the model after
-- attaching must lift the returned root out first - it is a real part and it
-- counts towards the model's bounding box.
--
-- `model` is the animal, measured for where the billboard sits.
--
-- `rateSource` is the instance carrying the MoneyPerSecond attribute the Rate
-- label tracks: the model itself for a base animal, the Tool for a held one -
-- a held animal's parts get scattered across the Tool the moment this returns,
-- so the model isn't around to hold the attribute.
--
-- `anchorPart` is what the gui welds to, defaulting to the model's PrimaryPart.
-- Callers that already resolved a fallback for a template with no PrimaryPart
-- set (InventoryService.BuildAnimalModel takes HumanoidRootPart) pass it, so
-- the weld can't come out with a nil Part0 and let the billboard drift off.
function AnimalStatsGui.Attach(model: Model, animalName: string, rateSource: Instance, anchorPart: BasePart?): Part
	local newStatsGui = ReplicatedStorage.Shared.Assets.BillBoards.StatsGui:Clone()
	-- A mutated copy (ServerAssets.Animals.<Mutation>) carries its mutation as an
	-- attribute, so the title reads "Gold Chicken" in the base and in hand.
	newStatsGui.Frame.AnimalName.Text = MutationsConfig.DisplayName(animalName, model:GetAttribute("Mutation"))
	local rarity = AnimalsConfig.GetRarity(animalName)
	newStatsGui.Frame.Rarity.Text = rarity
	ReplicatedStorage.Shared.Assets.Gradients[rarity]:Clone().Parent = newStatsGui.Frame.Rarity
	local rateLabel = newStatsGui.Frame.Rate
	local function RefreshRate()
		local moneyPerSecond = rateSource:GetAttribute("MoneyPerSecond")
		rateLabel.Text = if moneyPerSecond then `${NumberFormat.Format(moneyPerSecond)}` else ""
	end
	RefreshRate()
	rateSource:GetAttributeChangedSignal("MoneyPerSecond"):Connect(RefreshRate)

	local guiRoot = PartUtils.createInvisiblePart()
	guiRoot.Name = ROOT_NAME
	guiRoot.Anchored = false
	-- A marker, not geometry: welded into a Tool in a player's hand its default
	-- 8 studs of mass is a physics nuisance, and it never wanted mass anywhere.
	guiRoot.Massless = true
	-- Top of the model's own bounding box, along that box's up axis rather than
	-- the world's. GetBoundingBox is oriented to the model's pivot, so for a
	-- model already posed at an angle - an animal welded into a player's hand -
	-- ModelUtils.GetModelTop's world-Y arithmetic mixes the two frames and lands
	-- the label off the animal's head by a stud or more. Identical to it for the
	-- upright models both callers actually pass.
	local boundingCFrame, boundingSize = model:GetBoundingBox()
	guiRoot.Position = (boundingCFrame * CFrame.new(0, boundingSize.Y / 2, 0)).Position
	newStatsGui.Adornee = guiRoot
	newStatsGui.Parent = guiRoot
	local newWeld = Instance.new("WeldConstraint", guiRoot)
	newWeld.Part0 = anchorPart or model.PrimaryPart
	newWeld.Part1 = guiRoot
	guiRoot.Parent = model

	return guiRoot
end

return AnimalStatsGui
