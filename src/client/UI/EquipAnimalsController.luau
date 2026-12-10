--[[
	EquipAnimalsController

	Drives Main.Frames.EquipAnimals: shows the animals currently equipped in
	the local player's base and lets them be sent back to inventory, one at a
	time (per-card UnEquip button) or all at once (UnequipAll), plus EquipBest
	(auto-equips from inventory server-side) and UpgradeBaseButton (shows the
	next level's slot increase + cost, fires the same Base.RequestUpgrade
	remote the upgrade sign already uses).

	PlayerData.BaseAnimals never replicates to the client (Manager.SyncToClient
	explicitly skips table values), so the list is derived from the real
	Instances that already replicate instead: the owned plot's BaseAnimals
	folder (AnimalId attribute per model) - same "read off the instance, not
	PlayerData" convention every other client controller in this game follows.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local BaseUpgradesConfig = require(ReplicatedStorage.Shared.Configs.BaseUpgradesConfig)
local MountConfig = require(ReplicatedStorage.Shared.Configs.MountConfig)
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local UIRef = require(script.Parent.UIRef)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local MountController = require(script.Parent.Parent.Mount.MountController)

local localPlayer = Players.LocalPlayer

local UNEQUIP_COLOR = Color3.fromRGB(190, 70, 70) -- matches the template's authored red
local RIDE_COLOR = Color3.fromRGB(70, 170, 90)

local EquipAnimalsController = {}

local equipAnimalsFrame: Frame
local equippedList: ScrollingFrame
local cardTemplate: Frame
local equippedAmountLabel: TextLabel
local upgradeBaseLabel: TextLabel?
local baseLevelValue: NumberValue

local equippedCards: { [string]: Frame } = {}
local moneyLabelConnections: { [string]: RBXScriptConnection } = {}
local rideLabels: { [string]: TextLabel } = {}
local ownedPlotFolder: Instance? = nil
local baseAnimalsFolder: Instance? = nil
local mountedAnimalId: string? = nil

local function GetCapacity(): number?
	local levelConfig = BaseUpgradesConfig.Levels[baseLevelValue.Value]
	return levelConfig and levelConfig.AnimalCapacity
end

local function RefreshEquippedAmount()
	local count = 0
	for _ in equippedCards do
		count += 1
	end

	local capacity = GetCapacity()
	equippedAmountLabel.Text = if capacity then `Equipped ({count}/{capacity})` else `Equipped ({count})`
end

local function RefreshUpgradeBaseButton()
	if not upgradeBaseLabel then
		return
	end

	local level = baseLevelValue.Value
	if level >= BaseUpgradesConfig.MAX_LEVEL then
		upgradeBaseLabel.Text = "MAX"
		return
	end

	local currentConfig = BaseUpgradesConfig.Levels[level]
	local nextConfig = BaseUpgradesConfig.Levels[level + 1]
	if not (currentConfig and nextConfig and nextConfig.UpgradeCost) then
		return
	end

	local slotDelta = nextConfig.AnimalCapacity - currentConfig.AnimalCapacity
	upgradeBaseLabel.Text = `+{slotDelta} Slot ({NumberFormat.Format(nextConfig.UpgradeCost)})`
end

-- reads the model's own MoneyPerSecond attribute (server-authored - size
-- roll + Money2x pass baked in, see AnimalsService.GetAnimalMoneyPerSecond)
-- rather than the config's flat base rate, and stays live if
-- RefreshMoneyPerSecond rewrites it while this card is on screen. Rebound when
-- a ridden pet's model is respawned under a card that outlived the old one.
local function BindMoneyLabel(animalId: string, card: Frame, model: Instance)
	local moneyLabel = card:FindFirstChild("MoneyPerSec") :: TextLabel?
	if not moneyLabel then
		return
	end

	local previous = moneyLabelConnections[animalId]
	if previous then
		previous:Disconnect()
	end

	local function RefreshMoneyLabel()
		local moneyPerSecond = model:GetAttribute("MoneyPerSecond")
		moneyLabel.Text = if moneyPerSecond then `(${NumberFormat.Format(moneyPerSecond)}/s)` else ""
	end
	RefreshMoneyLabel()
	moneyLabelConnections[animalId] = model:GetAttributeChangedSignal("MoneyPerSecond"):Connect(RefreshMoneyLabel)
end

local function RefreshRideLabel(animalId: string)
	local label = rideLabels[animalId]
	if label then
		label.Text = if animalId == mountedAnimalId then MountConfig.DISMOUNT_TEXT else MountConfig.RIDE_TEXT
	end
end

-- The raised buttons keep their label inside Main and their colour in a
-- gradient; the flat ones held the label directly and were tinted by hand.
local function buttonLabel(button: GuiButton): TextLabel?
	local main = button:FindFirstChild("Main")
	return (main and main:FindFirstChildOfClass("TextLabel")) or button:FindFirstChildOfClass("TextLabel")
end

local function isRaised(button: GuiButton): boolean
	return button:FindFirstChild("Main") ~= nil
end

local function CreateCard(animalId: string, animalName: string, model: Instance): Frame
	local card = cardTemplate:Clone()
	card.Name = animalId
	card.Visible = true
	local mutation = model:GetAttribute("Mutation")

	local animalNameLabel = card:FindFirstChild("AnimalName") :: TextLabel?
	if animalNameLabel then
		animalNameLabel.Text = MutationsConfig.DisplayName(animalName, mutation)
	end

	BindMoneyLabel(animalId, card, model)

	local rideFrame = card:FindFirstChild("Ride")
	local rideButton = rideFrame and rideFrame:FindFirstChildOfClass("TextButton")
	if rideButton then
		if not isRaised(rideButton) then
			rideButton.BackgroundColor3 = RIDE_COLOR
		end
		rideLabels[animalId] = buttonLabel(rideButton)
		RefreshRideLabel(animalId)
		rideButton.Activated:Connect(function()
			if animalId == mountedAnimalId then
				MountController.RequestDismount()
			else
				MountController.RequestMount(animalId)
			end
		end)
	end

	local animalPicture = card:FindFirstChild("AnimalPicture") :: ImageLabel?
	if animalPicture then
		animalPicture.Image = AnimalsConfig.GetAnimalImage(animalName, mutation)
	end

	local actionFrame = card:FindFirstChild("UnEquip")
	local actionButton = actionFrame and actionFrame:FindFirstChildOfClass("TextButton")
	if actionButton then
		if not isRaised(actionButton) then
			actionButton.BackgroundColor3 = UNEQUIP_COLOR
		end
		actionButton.Activated:Connect(function()
			Net:RemoteEvent(RemoteConfig.Animals.UnequipAnimal.Name):FireServer(animalId)
		end)
	end

	card.Parent = equippedList
	return card
end

local function DestroyCard(animalId: string)
	local card = equippedCards[animalId]
	if card then
		card:Destroy()
		equippedCards[animalId] = nil
	end
	local connection = moneyLabelConnections[animalId]
	if connection then
		connection:Disconnect()
		moneyLabelConnections[animalId] = nil
	end
	rideLabels[animalId] = nil
end

local function ClearEquippedCards()
	for animalId in equippedCards do
		DestroyCard(animalId)
	end
	RefreshEquippedAmount()
end

local function AddEquippedCard(model: Instance)
	local animalId = model:GetAttribute("AnimalId")
	if typeof(animalId) ~= "string" then
		return
	end
	local existing = equippedCards[animalId]
	if existing then
		BindMoneyLabel(animalId, existing, model)
		return
	end
	equippedCards[animalId] = CreateCard(animalId, model.Name, model)
	RefreshEquippedAmount()
end

local function RemoveEquippedCard(model: Instance)
	local animalId = model:GetAttribute("AnimalId")
	-- A ridden pet leaves the base but still holds its slot.
	if typeof(animalId) ~= "string" or animalId == mountedAnimalId then
		return
	end
	if equippedCards[animalId] then
		DestroyCard(animalId)
		RefreshEquippedAmount()
	end
end

local function HasBaseModel(animalId: string): boolean
	if not baseAnimalsFolder then
		return false
	end
	for _, model in baseAnimalsFolder:GetChildren() do
		if model:GetAttribute("AnimalId") == animalId then
			return true
		end
	end
	return false
end

-- A dismount respawns the pet before the attribute clears, so a card whose
-- pet is still missing afterwards was taken out of the base mid-ride.
local function OnMountedChanged()
	local previous = mountedAnimalId
	local current = localPlayer:GetAttribute(MountConfig.MOUNTED_ATTRIBUTE)
	mountedAnimalId = if typeof(current) == "string" then current else nil

	if previous and previous ~= mountedAnimalId then
		if equippedCards[previous] and not HasBaseModel(previous) then
			DestroyCard(previous)
			RefreshEquippedAmount()
		else
			RefreshRideLabel(previous)
		end
	end
	if mountedAnimalId then
		RefreshRideLabel(mountedAnimalId)
	end
end

-- BaseAnimals is created lazily (only once the player equips their first
-- animal), so this has to also run if/when it first shows up under the owned
-- plot, not just once at setup - see WatchOwnedPlot below. A base-level
-- upgrade only swaps the base Model itself and never touches this folder.
local function HookBaseAnimalsFolder(folder: Instance)
	ClearEquippedCards()
	baseAnimalsFolder = folder
	for _, model in folder:GetChildren() do
		AddEquippedCard(model)
	end
	folder.ChildAdded:Connect(AddEquippedCard)
	folder.ChildRemoved:Connect(RemoveEquippedCard)
end

local function WatchOwnedPlot(plotFolder: Instance)
	local existing = plotFolder:FindFirstChild("BaseAnimals")
	if existing then
		HookBaseAnimalsFolder(existing)
	end

	plotFolder.ChildAdded:Connect(function(child: Instance)
		if child.Name == "BaseAnimals" then
			HookBaseAnimalsFolder(child)
		end
	end)
	plotFolder.ChildRemoved:Connect(function(child: Instance)
		if child.Name == "BaseAnimals" then
			baseAnimalsFolder = nil
			ClearEquippedCards()
		end
	end)
end

local function BuildUI(mainFrames: Instance)
	equipAnimalsFrame = mainFrames:WaitForChild("EquipAnimals") :: Frame
	equippedList = equipAnimalsFrame:WaitForChild("EquippedIAnimals") :: ScrollingFrame

	local listLayout = equippedList:WaitForChild("UIListLayout")
	cardTemplate = listLayout:WaitForChild("EquippedAnimalsFrame") :: Frame

	-- The raised header keeps its contents inside Main; the flat one held them
	-- directly. Whichever arrives first says which this is.
	local header = equipAnimalsFrame:WaitForChild("Header")
	while not (header:FindFirstChild("Main") or header:FindFirstChild("EquippedAmount")) do
		header.ChildAdded:Wait()
	end
	header = header:FindFirstChild("Main") or header
	equippedAmountLabel = header:WaitForChild("EquippedAmount") :: TextLabel

	local upgradeBaseFrame = header:FindFirstChild("UpgradeBaseButton")
	local upgradeBaseButton = upgradeBaseFrame and upgradeBaseFrame:FindFirstChildOfClass("TextButton")
	if upgradeBaseButton then
		upgradeBaseLabel = buttonLabel(upgradeBaseButton)
		upgradeBaseButton.Activated:Connect(function()
			Net:RemoteEvent(RemoteConfig.Base.RequestUpgrade.Name):FireServer()
		end)
	end

	local bulkRow = equipAnimalsFrame:FindFirstChild("EquipBest/UnEquipAll")
	local equipBestFrame = bulkRow and bulkRow:FindFirstChild("EquipBest")
	local equipBestButton = equipBestFrame and equipBestFrame:FindFirstChildOfClass("TextButton")
	if equipBestButton then
		equipBestButton.Activated:Connect(function()
			Net:RemoteEvent(RemoteConfig.Animals.EquipBestAnimals.Name):FireServer()
		end)
	end

	local unequipAllFrame = bulkRow and bulkRow:FindFirstChild("UnequipAll")
	local unequipAllButton = unequipAllFrame and unequipAllFrame:FindFirstChildOfClass("TextButton")
	if unequipAllButton then
		unequipAllButton.Activated:Connect(function()
			Net:RemoteEvent(RemoteConfig.Animals.UnequipAllAnimals.Name):FireServer()
		end)
	end
end

function EquipAnimalsController.Start()
	local mainFrames = UIRef.Await({ "Main", "Frames" })
	BuildUI(mainFrames)

	baseLevelValue = PlayerDataClient.Await("BaseLevel") :: NumberValue
	baseLevelValue:GetPropertyChangedSignal("Value"):Connect(function()
		RefreshEquippedAmount()
		RefreshUpgradeBaseButton()
	end)
	RefreshEquippedAmount()
	RefreshUpgradeBaseButton()

	localPlayer:GetAttributeChangedSignal(MountConfig.MOUNTED_ATTRIBUTE):Connect(OnMountedChanged)
	OnMountedChanged()

	local plotsFolder = Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots")

	local function ListenToPlot(plotFolder: Instance)
		local function Refresh()
			if plotFolder:GetAttribute(PlotConfig.OWNER_ATTRIBUTE) ~= localPlayer.UserId then
				return
			end
			if ownedPlotFolder == plotFolder then
				return -- already watching this plot
			end
			ownedPlotFolder = plotFolder
			WatchOwnedPlot(plotFolder)
		end
		Refresh()
		plotFolder:GetAttributeChangedSignal(PlotConfig.OWNER_ATTRIBUTE):Connect(Refresh)
	end

	for _, plotFolder in plotsFolder:GetChildren() do
		ListenToPlot(plotFolder)
	end
	plotsFolder.ChildAdded:Connect(ListenToPlot)
end

return EquipAnimalsController
