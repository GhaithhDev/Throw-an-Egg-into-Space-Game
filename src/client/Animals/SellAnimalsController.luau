--[[
	SellAnimalsController

	Drives Main.Frames.SellAnimals, the sell booth's panel. It opens when the
	player walks up to a booth hitbox (Tags.SellAnimalsHitbox) or triggers its
	prompt, and closes again once they walk away.

	The panel lists the egg or pet Tools in the Backpack and character (the Eggs
	/ Pets tabs), sorted by weight or value. Each one is a clone of
	Assets.SellAnimalSlot, priced from the SellValue attribute InventoryService
	stamps on the Tool. Ticked cards add up into the footer's total and Sell
	sends their ids to SellService, which re-prices them itself.
]]

--//Services
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

--//Configs
local InventoryConfig = require(ReplicatedStorage.Shared.Configs.InventoryConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local SellConfig = require(ReplicatedStorage.Shared.Configs.SellConfig)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)

--//Packages
local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Modules
local PopupController = require(script.Parent.Parent.UI.PopupController)
local RaisedButton = require(script.Parent.Parent.UI.RaisedButton)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local SORT_BY_WEIGHT = "Weight"
local SORT_BY_VALUE = "Value"

type Item = {
	Id: string,
	Category: string,
	WeightKg: number,
	SellValue: number,
	Image: string,
}

local localPlayer = Players.LocalPlayer

local SellAnimalsController = {}

local sellFrame: Frame
local list: ScrollingFrame
local emptyText: TextLabel
local slotTemplate: Frame
local sortWeightButton: GuiButton
local sortValueButton: GuiButton
local selectAllButton: GuiButton
local sellButton: GuiButton
local totalLabel: TextLabel
local tabButtons: { [string]: GuiButton } = {}

local items: { [string]: Item } = {}
local selected: { [string]: boolean } = {}
local cards: { [string]: Frame } = {}
local category = InventoryConfig.Categories.Pets
local sortBy = SORT_BY_VALUE
local isSelling = false
local refreshQueued = false
local wasNearBooth = false

-- Every egg and pet Tool carries its id, a Category and a SellValue (see
-- InventoryService); a bat has none of them and is skipped.
local function CollectItems()
	table.clear(items)
	for _, container in { localPlayer:FindFirstChildOfClass("Backpack"), localPlayer.Character } do
		if not container then
			continue
		end
		for _, tool in container:GetChildren() do
			if not tool:IsA("Tool") then
				continue
			end
			local id = tool:GetAttribute("AnimalId") or tool:GetAttribute("EggId")
			local itemCategory = tool:GetAttribute(InventoryConfig.CATEGORY_ATTRIBUTE)
			if typeof(id) == "string" and typeof(itemCategory) == "string" then
				items[id] = {
					Id = id,
					Category = itemCategory,
					WeightKg = tool:GetAttribute("WeightKg") or 0,
					SellValue = tool:GetAttribute("SellValue") or 0,
					Image = tool.TextureId,
				}
			end
		end
	end

	for id in selected do
		if not items[id] then
			selected[id] = nil
		end
	end
end

-- What the item earns each second, recovered from its price: a pet sells for
-- PET_SECONDS_OF_INCOME of its income, an egg for EGG_FRACTION_OF_PET of the
-- pet it hatches into, so for an egg this is that pet's rate.
local function IncomePerSecond(item: Item): number
	local seconds = SellConfig.PET_SECONDS_OF_INCOME
	if item.Category == InventoryConfig.Categories.Eggs then
		seconds *= SellConfig.EGG_FRACTION_OF_PET
	end
	return item.SellValue / seconds
end

local function ShownItems(): { Item }
	local shown = {}
	for _, item in items do
		if item.Category == category then
			table.insert(shown, item)
		end
	end
	return shown
end

local function RenderFooter()
	local total = 0
	local count = 0
	for id in selected do
		total += items[id].SellValue
		count += 1
	end
	totalLabel.Text = `${NumberFormat.Format(total)}`
	RaisedButton.SetReady(sellButton, count > 0 and not isSelling)

	local shown = ShownItems()
	RaisedButton.SetText(selectAllButton, if #shown > 0 and count == #shown then SellConfig.DESELECT_ALL_TEXT else SellConfig.SELECT_ALL_TEXT)
end

local function RenderControls()
	RaisedButton.SetReady(sortWeightButton, sortBy == SORT_BY_WEIGHT)
	RaisedButton.SetReady(sortValueButton, sortBy == SORT_BY_VALUE)
	for tabCategory, tab in tabButtons do
		local outline = tab:FindFirstChild("SelectedOutline", true)
		if outline and outline:IsA("GuiObject") then
			outline.Visible = tabCategory == category
		end
	end
end

local function SetSelected(id: string, isSelected: boolean)
	selected[id] = if isSelected then true else nil
	local card = cards[id]
	local highlight = card and card:FindFirstChild("Selected")
	if highlight and highlight:IsA("GuiObject") then
		highlight.Visible = isSelected
	end
end

local function RenderCards()
	for _, card in cards do
		card:Destroy()
	end
	table.clear(cards)

	local shown = ShownItems()
	table.sort(shown, function(a, b)
		local keyA = if sortBy == SORT_BY_WEIGHT then a.WeightKg else a.SellValue
		local keyB = if sortBy == SORT_BY_WEIGHT then b.WeightKg else b.SellValue
		if keyA ~= keyB then
			return keyA > keyB
		end
		return a.Id < b.Id
	end)

	for order, item in shown do
		local card = slotTemplate:Clone()
		card.Name = item.Id
		card.LayoutOrder = order
		;(card:FindFirstChild("Weight") :: TextLabel).Text = `({NumberFormat.Format(item.WeightKg)}Kg)`
		;(card:FindFirstChild("Icon") :: ImageLabel).Image = item.Image
		;(card:FindFirstChild("MoneyPerSec") :: TextLabel).Text = `${NumberFormat.Format(IncomePerSecond(item))}/s`
		;(card:FindFirstChild("ValueBar"):FindFirstChild("Value") :: TextLabel).Text =
			`${NumberFormat.Format(item.SellValue)}`
		;(card:FindFirstChild("Selected") :: GuiObject).Visible = selected[item.Id] == true
		;(card:FindFirstChild("Button") :: GuiButton).Activated:Connect(function()
			SetSelected(item.Id, not selected[item.Id])
			RenderFooter()
		end)
		card.Parent = list
		cards[item.Id] = card
	end

	emptyText.Visible = #shown == 0
	RenderFooter()
end

-- Deferred so a respawn handing back a whole inventory of Tools at once, or a
-- sale taking several, rebuilds once rather than once per Tool.
local function QueueRefresh()
	if refreshQueued or not sellFrame.Visible then
		return
	end
	refreshQueued = true
	task.defer(function()
		refreshQueued = false
		CollectItems()
		RenderCards()
	end)
end

local function WatchContainer(container: Instance)
	container.ChildAdded:Connect(QueueRefresh)
	container.ChildRemoved:Connect(QueueRefresh)
	QueueRefresh()
end

local function SetCategory(newCategory: string)
	if newCategory == category then
		return
	end
	category = newCategory
	table.clear(selected)
	list.CanvasPosition = Vector2.zero
	RenderControls()
	RenderCards()
end

local function SetSortBy(newSortBy: string)
	sortBy = newSortBy
	RenderControls()
	RenderCards()
end

local function ToggleSelectAll()
	local shown = ShownItems()
	local selectedCount = 0
	for _ in selected do
		selectedCount += 1
	end
	local selectAll = selectedCount < #shown
	for _, item in shown do
		SetSelected(item.Id, selectAll)
	end
	RenderFooter()
end

local function Sell()
	if isSelling or next(selected) == nil then
		return
	end

	local itemIds = {}
	for id in selected do
		table.insert(itemIds, id)
	end

	isSelling = true
	RenderFooter()
	local ok, sold = pcall(Net.Invoke, Net, RemoteConfig.Inventory.SellSelected.Name, itemIds)
	isSelling = false
	if not ok then
		warn(`SellAnimalsController: selling failed: {sold}`)
	elseif sold then
		SoundController.PlayLocalSound(SoundService.SFX.SellBrainrot)
		table.clear(selected)
	end
	-- The sold Tools' removal queues the card rebuild; this just updates the footer now.
	RenderFooter()
end

local function SetPromptsTextTo(text: string)
	for _, prompt in CollectionService:GetTagged(Tags.SellAnimalsPrompt) do
		prompt.ActionText = text
	end
end

local function ToggleFrame()
	if sellFrame.Visible then
		PopupController.Close(sellFrame)
	else
		PopupController.Open(sellFrame)
	end
end

local function IsNearBooth(): boolean
	local character = localPlayer.Character
	if not character then
		return false
	end
	local position = character:GetPivot().Position
	for _, hitbox in CollectionService:GetTagged(Tags.SellAnimalsHitbox) do
		if hitbox:IsA("BasePart") and (hitbox.Position - position).Magnitude <= SellConfig.OPEN_RANGE then
			return true
		end
	end
	return false
end

-- Opens on walking up to the booth and closes on walking away, on the edge
-- only: closing it with the X while still standing there keeps it closed
-- until the player leaves and comes back (or uses the prompt).
local function CheckBoothProximity()
	local isNear = IsNearBooth()
	if isNear == wasNearBooth then
		return
	end
	wasNearBooth = isNear

	if isNear and not sellFrame.Visible then
		PopupController.Open(sellFrame)
	elseif not isNear and sellFrame.Visible then
		PopupController.Close(sellFrame)
	end
end

local function OnPromptAdded(prompt: Instance)
	if prompt:IsA("ProximityPrompt") then
		prompt.Triggered:Connect(ToggleFrame)
	end
end

local function BuildUI()
	sellFrame = UIRef.Await({ "Main", "Frames", "SellAnimals" }) :: Frame
	slotTemplate =
		InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets", "SellAnimalSlot" }, "SellAnimals") :: Frame

	local sortPanel = sellFrame:WaitForChild("SortPanel")
	sortWeightButton = sortPanel:WaitForChild("SortWeight"):WaitForChild("TextButton") :: GuiButton
	sortValueButton = sortPanel:WaitForChild("SortValue"):WaitForChild("TextButton") :: GuiButton
	selectAllButton = sortPanel:WaitForChild("SelectAll"):WaitForChild("TextButton") :: GuiButton

	local itemsPanel = sellFrame:WaitForChild("ItemsPanel")
	list = itemsPanel:WaitForChild("List") :: ScrollingFrame
	emptyText = itemsPanel:WaitForChild("EmptyText") :: TextLabel

	local footer = sellFrame:WaitForChild("Footer")
	totalLabel = footer:WaitForChild("TotalValue"):WaitForChild("Amount") :: TextLabel
	sellButton = footer:WaitForChild("Sell"):WaitForChild("TextButton") :: GuiButton

	local tabs = sellFrame:WaitForChild("Tabs")
	tabButtons[InventoryConfig.Categories.Eggs] = tabs:WaitForChild("Eggs") :: GuiButton
	tabButtons[InventoryConfig.Categories.Pets] = tabs:WaitForChild("Pets") :: GuiButton

	sortWeightButton.Activated:Connect(function()
		SetSortBy(SORT_BY_WEIGHT)
	end)
	sortValueButton.Activated:Connect(function()
		SetSortBy(SORT_BY_VALUE)
	end)
	selectAllButton.Activated:Connect(ToggleSelectAll)
	sellButton.Activated:Connect(Sell)
	for tabCategory, tab in tabButtons do
		tab.Activated:Connect(function()
			SetCategory(tabCategory)
		end)
	end
end

function SellAnimalsController.Start()
	BuildUI()
	RenderControls()

	sellFrame:GetPropertyChangedSignal("Visible"):Connect(function()
		SetPromptsTextTo(if sellFrame.Visible then "Close" else "Open")
		if sellFrame.Visible then
			QueueRefresh()
		else
			table.clear(selected)
		end
	end)

	local backpack = localPlayer:FindFirstChildOfClass("Backpack")
	if backpack then
		WatchContainer(backpack)
	end
	localPlayer.ChildAdded:Connect(function(child)
		if child:IsA("Backpack") then
			WatchContainer(child)
		end
	end)
	if localPlayer.Character then
		WatchContainer(localPlayer.Character)
	end
	localPlayer.CharacterAdded:Connect(WatchContainer)

	for _, prompt in CollectionService:GetTagged(Tags.SellAnimalsPrompt) do
		OnPromptAdded(prompt)
	end
	CollectionService:GetInstanceAddedSignal(Tags.SellAnimalsPrompt):Connect(OnPromptAdded)

	RunService.Heartbeat:Connect(CheckBoothProximity)
end

return SellAnimalsController
