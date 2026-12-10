--[[
	AnimalIndexController

	Drives Main.Frames.AnimalIndex: pick a biome tab -> Content lists every
	animal that can hatch there (IndexConfig.GetAnimalsForArea), cloning a
	rarity-specific card template per animal (Content.UIListLayout.<Rarity>)
	and dimming/renaming ones never discovered (PlayerData.DiscoveredAnimals,
	fetched via the AnimalIndex.GetStatus remote since it's a table and
	Manager.SyncToClient never replicates those). Clicking a card mirrors it
	into AnimalStatAndRewards' matching rarity panel and shows that animal's
	own Cash/Speed reward (IndexConfig.GetAnimalReward), claimable once it's
	discovered; PetsPanel.ClaimAll takes every unclaimed reward across all
	biomes in one press. Completing the whole biome is what unlocks its bat.

	Since the discovered/claimed tables never replicate, IndexService pushes a
	PlayerData.UnclaimedIndexRewards count instead - that's what drives the
	LeftIcons Index badge while the panel is closed, whether PetsPanel.ClaimAll
	looks ready, and what tells this to re-pull status if a hatch or claim
	lands while it's open.

	Opening/closing the panel itself (ToggleButton/CloseButton) is already
	fully handled by the generic PopupController - this only reacts to the
	frame becoming visible to pick up newly-hatched animals.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)
local IndexConfig = require(ReplicatedStorage.Shared.Configs.IndexConfig)
local BatsConfig = require(ReplicatedStorage.Shared.Configs.BatsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local UIRef = require(script.Parent.UIRef)
local NoticeCount = require(script.Parent.NoticeCount)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)


local RARITIES = EggsConfig.RARITY_ORDER

local DISCOVERED_COLOR = Color3.new(1, 1, 1)
local UNDISCOVERED_COLOR = Color3.new(0, 0, 0)

local AnimalIndexController = {}

local animalIndexFrame: Frame
local biomesList: ScrollingFrame
local content: ScrollingFrame
local rarityTemplates: { [string]: Frame } = {}
local statFrames: { [string]: Frame } = {}
local rewardFrame: Frame
local speedRewardLabel: TextLabel
local moneyRewardLabel: TextLabel
local claimButton: TextButton
local claimLabel: TextLabel
local claimAllButton: TextButton
local noticeImage: ImageLabel
local unclaimedValue: NumberValue
local unlockedCounterLabel: TextLabel
local fillFrame: Frame
local tabProgressFrame: Frame
local equipBatFrame: Frame
local equipBatButton: TextButton
local equipBatLabel: TextLabel
local equippedBatValue: StringValue

local status = { Discovered = {}, Claimed = {} }
local contentCards: { Frame } = {}
local currentBiomeButtonName: string? = nil
local currentAnimalName: string? = nil
local claimingAll = false

local function RefreshStatus()
	local result = Net:Invoke(RemoteConfig.AnimalIndex.GetStatus.Name)
	if result then
		status = result
	end
end

local function ApplyDiscoveredLook(imageLabel: ImageLabel, nameLabel: TextLabel, animalName: string, discovered: boolean)
	imageLabel.Image = AnimalsConfig.Pets[animalName] and AnimalsConfig.Pets[animalName].Image or ""
	imageLabel.ImageColor3 = discovered and DISCOVERED_COLOR or UNDISCOVERED_COLOR
	nameLabel.Text = discovered and animalName or "???"
end

local function RefreshReward(animalName: string)
	local reward = IndexConfig.GetAnimalReward(animalName)
	if not reward then
		return
	end

	if moneyRewardLabel then
		moneyRewardLabel.Text = NumberFormat.Format(reward.Cash)
	end
	if speedRewardLabel then
		speedRewardLabel.Text = NumberFormat.Format(reward.Speed)
	end

	local discovered = status.Discovered[animalName] == true
	local claimed = status.Claimed[animalName] == true

	if claimLabel then
		claimLabel.Text = if claimed then "Claimed!" elseif discovered then "Claim!" else "Locked"
	end
end

local function ShowAnimalStats(animalName: string)
	local rarity = AnimalsConfig.GetRarity(animalName)
	if not rarity then
		return
	end

	currentAnimalName = animalName
	RefreshReward(animalName)

	local discovered = status.Discovered[animalName] == true
	local petConfig = AnimalsConfig.Pets[animalName]

	for statRarity, frame in statFrames do
		frame.Visible = statRarity == rarity
	end

	local statFrame = statFrames[rarity]
	if not statFrame then
		return
	end

	local imageLabel = statFrame:FindFirstChild("ImageLabel") :: ImageLabel?
	local petNameLabel = statFrame:FindFirstChild("PetName") :: TextLabel?
	local rarityLabel = statFrame:FindFirstChild("Rarity") :: TextLabel?
	local amountLabel = statFrame:FindFirstChild("AmountPerSec") :: TextLabel?

	if imageLabel and petNameLabel then
		ApplyDiscoveredLook(imageLabel, petNameLabel, animalName, discovered)
	end
	if rarityLabel then
		rarityLabel.Text = rarity
	end
	if amountLabel then
		amountLabel.Text = if petConfig then `${NumberFormat.Format(petConfig.MoneyPerSecond)}/s` else ""
	end
end

local function ClearContent()
	for _, card in contentCards do
		card:Destroy()
	end
	table.clear(contentCards)
end

local function CreateCard(animalName: string)
	local rarity = AnimalsConfig.GetRarity(animalName)
	local template = rarity and rarityTemplates[rarity]
	if not template then
		return
	end

	local card = template:Clone()
	local item = card:FindFirstChild("Item") :: TextButton?
	if not item then
		card:Destroy()
		return
	end

	local imageLabel = item:FindFirstChild("ImageLabel") :: ImageLabel?
	local nameLabel = item:FindFirstChild("ItemName") :: TextLabel?
	if imageLabel and nameLabel then
		ApplyDiscoveredLook(imageLabel, nameLabel, animalName, status.Discovered[animalName] == true)
	end

	item.Activated:Connect(function()
		ShowAnimalStats(animalName)
	end)

	card.Visible = true
	card.Parent = content
	table.insert(contentCards, card)
end

local function CountDiscovered(animals: { string }): number
	local discoveredCount = 0
	for _, animalName in animals do
		if status.Discovered[animalName] then
			discoveredCount += 1
		end
	end
	return discoveredCount
end

local function IsComplete(animals: { string }): boolean
	return #animals > 0 and CountDiscovered(animals) >= #animals
end

local function RefreshProgress(area: string, animals: { string })
	local discoveredCount = CountDiscovered(animals)

	if unlockedCounterLabel then
		unlockedCounterLabel.Text = `{discoveredCount}/{#animals}`
	end

	local batArea = BatsConfig.Items[area]
	if not batArea then
		warn(`No bat config found for area {area}`)
		return
	end

	local batImageLabel = tabProgressFrame:WaitForChild("ImageLabel") :: ImageLabel
	if  batImageLabel then
		batImageLabel.Image = batArea.Image or ""
	else
		warn(`No ImageLabel found in tabprogressframe for area {area}`)
	end

	local equipBatImage = equipBatFrame:WaitForChild("ImageLabel") :: ImageLabel
	if  equipBatImage then
		equipBatImage.Image = batArea.Image or ""
	else
		warn(`No ImageLabel found in equipBatFrame for area {area}`)
	end

	if fillFrame then
		local ratio = if #animals > 0 then discoveredCount / #animals else 0
		fillFrame.Size = UDim2.new(ratio, 0, fillFrame.Size.Y.Scale, fillFrame.Size.Y.Offset)
	end
end

-- Completing a biome earns its bat, so EquipBat takes TabProgressFrame's place
-- once there's no progress left to show. The two were authored over the same
-- rect, so this is a straight swap with no repositioning.
local function RefreshBat(area: string, animals: { string })
	if not equipBatFrame or not tabProgressFrame then
		return
	end

	local complete = IsComplete(animals)
	equipBatFrame.Visible = complete
	tabProgressFrame.Visible = not complete

	if equipBatLabel then
		local equipped = equippedBatValue and equippedBatValue.Value == area
		equipBatLabel.Text = if equipped then "Equipped!" else "Equip Bat!"
	end
end

local function SelectBiome(biomeButtonName: string)
	local area = IndexConfig.BiomeButtonToArea[biomeButtonName]
	if not area then
		return
	end

	currentBiomeButtonName = biomeButtonName
	local animals = IndexConfig.GetAnimalsForArea(area)
	ClearContent()
	for _, animalName in animals do
		CreateCard(animalName)
	end

	-- Re-selecting the same biome (status refresh, bat change) keeps the
	-- animal the player was looking at; a new biome starts on its first one.
	local selected = if currentAnimalName and table.find(animals, currentAnimalName) then currentAnimalName else animals[1]
	if selected then
		ShowAnimalStats(selected)
	end

	RefreshProgress(area, animals)
	RefreshBat(area, animals)
end

local function RefreshCurrentBiome()
	if currentBiomeButtonName then
		SelectBiome(currentBiomeButtonName)
	end
end

local function OnClaimPressed()
	local animalName = currentAnimalName
	if not animalName or status.Claimed[animalName] then
		return
	end

	local success = Net:Invoke(RemoteConfig.AnimalIndex.ClaimAnimalReward.Name, animalName)
	if success then
		status.Claimed[animalName] = true
		RefreshReward(animalName)
	end
end

-- The server owns the "which ones" decision and sends the success toast
-- itself, so this only has to re-pull status once it's done. Nothing to claim
-- means the button is already showing it isn't ready, so a press does nothing.
local function OnClaimAllPressed()
	if claimingAll or not unclaimedValue or unclaimedValue.Value <= 0 then
		return
	end
	claimingAll = true
	local claimedCount = Net:Invoke(RemoteConfig.AnimalIndex.ClaimAllAnimalRewards.Name)
	claimingAll = false

	if claimedCount and claimedCount > 0 then
		RefreshStatus()
		RefreshCurrentBiome()
	end
end

-- The button carries both looks - a ReadyColor / NotReadyColor gradient on
-- Main and a matching shade under it - and exactly one of each is on.
local function SetClaimAllReady(ready: boolean)
	local main = claimAllButton.Main
	main.ReadyColor.Enabled = ready
	main.NotReadyColor.Enabled = not ready
	claimAllButton.ReadyShade.Visible = ready
	claimAllButton.NotReadyShade.Visible = not ready
end

-- Badge follows the server's pushed count so it's right while the panel is
-- closed; if the panel is open when the count moves (a hatch, a claim), the
-- cards and claim button are re-pulled too, since Visible won't fire again.
-- Claim All rides the same count, looking ready only while there's something
-- to take.
local function OnUnclaimedChanged()
	local hasUnclaimed = unclaimedValue.Value > 0

	if noticeImage then
		NoticeCount.Set(noticeImage, unclaimedValue.Value)
	end
	SetClaimAllReady(hasUnclaimed)
	if animalIndexFrame.Visible then
		RefreshStatus()
		RefreshCurrentBiome()
	end
end

-- Pressing the button on the bat you're already holding takes it off again -
-- the Normal Bat is what you hold when no biome bat is equipped, so "" is how
-- you get back to it.
local function OnEquipBatPressed()
	if not currentBiomeButtonName then
		return
	end

	local area = IndexConfig.BiomeButtonToArea[currentBiomeButtonName]
	if not area then
		return
	end

	local equipped = equippedBatValue and equippedBatValue.Value == area
	Net:Invoke(RemoteConfig.Bats.EquipBat.Name, if equipped then "" else area)
end

local function BuildUI()
	local mainFrames = UIRef.Await({ "Main", "Frames" })
	animalIndexFrame = mainFrames:WaitForChild("AnimalIndex") :: Frame

	claimAllButton = animalIndexFrame:WaitForChild("PetsPanel"):WaitForChild("ClaimAll"):WaitForChild("TextButton") :: TextButton
	claimAllButton.Activated:Connect(OnClaimAllPressed)

	noticeImage = UIRef.Await({ "HUD", "LeftIcons", "Index", "Main", "Notice" }) :: ImageLabel

	biomesList = animalIndexFrame:WaitForChild("Biomes"):WaitForChild("BiomesList"):WaitForChild("ScrollingFrame") :: ScrollingFrame
	content = animalIndexFrame:WaitForChild("Content") :: ScrollingFrame

	local contentListLayout = content:WaitForChild("UIListLayout")
	for _, rarity in RARITIES do
		local template = contentListLayout:FindFirstChild(rarity)
		if template and template:IsA("Frame") then
			rarityTemplates[rarity] = template
		end
	end

	local animalStatAndRewards = animalIndexFrame:WaitForChild("AnimalStatAndRewards")
	for _, rarity in RARITIES do
		local frame = animalStatAndRewards:FindFirstChild(rarity)
		if frame and frame:IsA("Frame") then
			statFrames[rarity] = frame
		end
	end

	rewardFrame = animalStatAndRewards:WaitForChild("Reward") :: Frame
	local speedFrame = rewardFrame:WaitForChild("SpeedFrame")
	local moneyFrame = rewardFrame:WaitForChild("MoneyFrame")
	speedRewardLabel = speedFrame:WaitForChild("Rewards") :: TextLabel
	moneyRewardLabel = moneyFrame:WaitForChild("Rewards") :: TextLabel

	local claimRewardsFrame = rewardFrame:WaitForChild("ClaimRewards")
	claimButton = claimRewardsFrame:WaitForChild("TextButton") :: TextButton
	claimLabel = claimButton:WaitForChild("Main"):WaitForChild("TextLabel") :: TextLabel
	claimButton.Activated:Connect(OnClaimPressed)

	tabProgressFrame = animalIndexFrame:WaitForChild("TabProgressFrame") :: Frame
	unlockedCounterLabel = tabProgressFrame:WaitForChild("UnlockedCounter") :: TextLabel
	fillFrame = tabProgressFrame:WaitForChild("Fill") :: Frame

	equipBatFrame = animalIndexFrame:WaitForChild("EquipBat") :: Frame
	equipBatButton = equipBatFrame:WaitForChild("TextButton") :: TextButton
	equipBatLabel = equipBatButton:WaitForChild("Main"):WaitForChild("TextLabel") :: TextLabel
	equipBatButton.Activated:Connect(OnEquipBatPressed)

	-- The server is the only writer, so the label follows PlayerData rather than
	-- an optimistic local guess about whether the equip took.
	equippedBatValue = PlayerDataClient.Await("EquippedBat") :: StringValue
	equippedBatValue.Changed:Connect(RefreshCurrentBiome)

	-- Pushed by IndexService once the profile loads (not part of the saved
	-- template), so waiting on it also guarantees GetStatus won't return nil.
	unclaimedValue = PlayerDataClient.Await("UnclaimedIndexRewards") :: NumberValue
	unclaimedValue.Changed:Connect(OnUnclaimedChanged)

	for _, biomeFrame in biomesList:GetChildren() do
		if not biomeFrame:IsA("Frame") then
			continue
		end
		local button = biomeFrame:FindFirstChildOfClass("TextButton")
		if button then
			button.Activated:Connect(function()
				SelectBiome(biomeFrame.Name)
			end)
		end
	end

	animalIndexFrame:GetPropertyChangedSignal("Visible"):Connect(function()
		if animalIndexFrame.Visible then
			RefreshStatus()
			RefreshCurrentBiome()
		end
	end)
end

function AnimalIndexController.Start()
	BuildUI()

	RefreshStatus()
	OnUnclaimedChanged()

	local defaultBiomeName = "GreenFields"
	if not biomesList:FindFirstChild(defaultBiomeName) then
		for _, biomeFrame in biomesList:GetChildren() do
			if biomeFrame:IsA("Frame") then
				defaultBiomeName = biomeFrame.Name
				break
			end
		end
	end
	SelectBiome(defaultBiomeName)
end

return AnimalIndexController
