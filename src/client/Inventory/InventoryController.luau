local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InventoryConfig = require(ReplicatedStorage.Shared.Configs.InventoryConfig)
local Net = require(ReplicatedStorage.Shared.Packages.Net)

local TAB_ICONS = {
	[InventoryConfig.Categories.Pets] = "rbxassetid://4871217186",
}
local TAB_ORDER = { InventoryConfig.Categories.Pets }

-- Base tab measurements. The whole stack (edge offset, tabs, gaps, bottom margin) is scaled
-- to fill the inventory panel's height, so it always fits beside the panel on any screen -
-- the phone's 2-row panel as much as the PC's 4-row one.
-- One knob on top of that: 1 = fill the panel height, 0.8 = 80% of it. Values above 1 are
-- capped, since the stack would spill past the panel onto the hotbar.
local TAB_SCALE = 1
local TAB_WIDTH = 64
local LABEL_HEIGHT = 22
local TAB_GAP = 14
local EDGE_OFFSET = Vector2.new(-6, 24)
local BOTTOM_MARGIN = 8 -- Space kept between the last tab and the panel's bottom edge
local ACTIVE_COLOR = Color3.fromRGB(0, 162, 255)
local INACTIVE_COLOR = Color3.fromRGB(25, 27, 29)

local localPlayer = Players.LocalPlayer

local InventoryController = {}

local tabIcons: { [string]: ImageLabel } = {}

-- Everything ApplyTabScale resizes. The base* values are what the Studio-authored template
-- carries (its scale-1 look), read once so a restyle there still scales from its own numbers.
type TabParts = {
	tab: Frame,
	label: TextLabel,
	button: TextButton,
	innerLayout: UIListLayout?,
	labelCorner: UICorner?,
	buttonCorner: UICorner?,
	baseTextSize: number,
	baseInnerGap: number,
	baseLabelCorner: UDim?,
	baseButtonCorner: UDim?,
}
local tabParts: { TabParts } = {}
local tabContainer: Frame
local tabContainerLayout: UIListLayout

local function RefreshTabs()
	local activeCategory = localPlayer:GetAttribute(InventoryConfig.ACTIVE_CATEGORY_ATTRIBUTE)
	for category, icon in tabIcons do
		icon.BackgroundColor3 = (category == activeCategory) and ACTIVE_COLOR or INACTIVE_COLOR
	end
end

-- Cloned from the designer-authored CategoryButtonTemplate (see
-- tools/GenerateBackpackGui.lua) instead of being hand-built here, so the look of a tab
-- (label pill + icon square) is something the design team can restyle in Studio.
local function CreateTabButton(template: Frame, category: string, layoutOrder: number): Frame
	local tab = template:Clone()
	tab.Name = category
	tab.LayoutOrder = layoutOrder

	local label = tab:WaitForChild("Label") :: TextLabel
	label.Text = category

	local button = tab:WaitForChild("Icon") :: TextButton
	local icon = button:WaitForChild("IconImage") :: ImageLabel

	local innerLayout = tab:FindFirstChildOfClass("UIListLayout")
	local labelCorner = label:FindFirstChildOfClass("UICorner")
	local buttonCorner = button:FindFirstChildOfClass("UICorner")
	table.insert(tabParts, {
		tab = tab,
		label = label,
		button = button,
		innerLayout = innerLayout,
		labelCorner = labelCorner,
		buttonCorner = buttonCorner,
		baseTextSize = label.TextSize,
		baseInnerGap = innerLayout and innerLayout.Padding.Offset or 0,
		baseLabelCorner = labelCorner and labelCorner.CornerRadius,
		baseButtonCorner = buttonCorner and buttonCorner.CornerRadius,
	})
	icon.Image = TAB_ICONS[category]

	button.Activated:Connect(function()
		Net:RemoteEvent("SwitchCategory"):FireServer(category)
	end)

	tabIcons[category] = button

	return tab
end

-- Docked as a child of Satchel's own Inventory panel (BackpackGui.Backpack.Inventory) so it
-- inherits that panel's Visible toggle for free, and sticks to its left edge like the reference.
local function DockTabs(inventoryFrame: Frame)
	local template = ReplicatedStorage.Shared.Assets:WaitForChild("CategoryButtonTemplate") :: Frame

	local container = Instance.new("Frame")
	container.Name = "CategoryTabs"
	container.AnchorPoint = Vector2.new(1, 0)
	container.AutomaticSize = Enum.AutomaticSize.XY
	container.BackgroundTransparency = 1
	container.Parent = inventoryFrame
	tabContainer = container

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = container
	tabContainerLayout = layout

	for index, category in TAB_ORDER do
		CreateTabButton(template, category, index).Parent = container
	end
end

local function ScaleUDim(base: UDim?, scale: number): UDim?
	if not base then
		return nil
	end
	return UDim.new(base.Scale, math.floor(base.Offset * scale + 0.5))
end

-- Height of the whole stack at scale 1, from the panel's top edge to the bottom margin.
-- Summed from the tabs actually built, so another category or a template restyle still fits.
local function BaseStackHeight(): number
	local height = EDGE_OFFSET.Y + BOTTOM_MARGIN + TAB_GAP * math.max(#tabParts - 1, 0)
	for _, parts in tabParts do
		height += LABEL_HEIGHT + parts.baseInnerGap + TAB_WIDTH
	end
	return height
end

-- Sizes, gaps, corners and label text all scale together, so the tabs look the same on
-- 720p, 4K or a phone - just bigger or smaller to fit the panel beside them.
local function ApplyTabScale(panelHeight: number)
	local scale = panelHeight / BaseStackHeight() * math.min(TAB_SCALE, 1)
	-- Floored, never rounded up, so the scaled pieces can't add up past the panel
	local function px(value: number): number
		return math.floor(value * scale)
	end

	local width = px(TAB_WIDTH)
	for _, parts in tabParts do
		parts.tab.Size = UDim2.fromOffset(width, 0)
		parts.label.Size = UDim2.fromOffset(width, px(LABEL_HEIGHT))
		parts.label.TextSize = px(parts.baseTextSize)
		parts.button.Size = UDim2.fromOffset(width, width)
		if parts.innerLayout then
			parts.innerLayout.Padding = UDim.new(0, px(parts.baseInnerGap))
		end
		if parts.labelCorner then
			parts.labelCorner.CornerRadius = ScaleUDim(parts.baseLabelCorner, scale) :: UDim
		end
		if parts.buttonCorner then
			parts.buttonCorner.CornerRadius = ScaleUDim(parts.baseButtonCorner, scale) :: UDim
		end
	end

	tabContainerLayout.Padding = UDim.new(0, px(TAB_GAP))
	tabContainer.Position = UDim2.fromOffset(px(EDGE_OFFSET.X), px(EDGE_OFFSET.Y))
end

-- The hotbar never changes with category (Satchel places tools there purely by fill
-- order/capacity, independent of us). Only the grid is category-filtered: a grid slot's
-- Category attribute (mirrored from its Tool by SatchelInit.luau) is compared against the
-- active category, and hidden on mismatch. Uncategorized tools never reach the grid at all
-- (SatchelInit.luau's MoveToInventory guard blocks that), so this never needs to hide those.
local function SetupGridCategoryFilter(inventoryFrame: Frame)
	local uiGridFrame = inventoryFrame:WaitForChild("ScrollingFrame"):WaitForChild("UIGridFrame")

	local function ApplyFilter(instance: Instance)
		if not instance:IsA("GuiObject") or instance.Name == "FakeSlot" then
			return
		end
		local slotFrame = instance :: GuiObject

		local activeCategory = localPlayer:GetAttribute(InventoryConfig.ACTIVE_CATEGORY_ATTRIBUTE)
		local slotCategory = slotFrame:GetAttribute(InventoryConfig.CATEGORY_ATTRIBUTE)
		local shouldShow = slotCategory ~= nil and slotCategory == activeCategory

		if slotFrame.Visible ~= shouldShow then
			slotFrame.Visible = shouldShow
		end
	end

	local function WatchSlot(instance: Instance)
		if not instance:IsA("GuiObject") or instance.Name == "FakeSlot" then
			return
		end

		ApplyFilter(instance)
		instance:GetPropertyChangedSignal("Visible"):Connect(function()
			ApplyFilter(instance)
		end)
		instance:GetAttributeChangedSignal(InventoryConfig.CATEGORY_ATTRIBUTE):Connect(function()
			ApplyFilter(instance)
		end)
	end

	for _, slotFrame in uiGridFrame:GetChildren() do
		WatchSlot(slotFrame)
	end
	uiGridFrame.ChildAdded:Connect(WatchSlot)

	localPlayer:GetAttributeChangedSignal(InventoryConfig.ACTIVE_CATEGORY_ATTRIBUTE):Connect(function()
		for _, slotFrame in uiGridFrame:GetChildren() do
			ApplyFilter(slotFrame)
		end
	end)
end

function InventoryController.Start()
	require(ReplicatedStorage.Shared.Packages.Satchel.SatchelInit)

	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local inventoryFrame = playerGui
		:WaitForChild("BackpackGui")
		:WaitForChild("Backpack")
		:WaitForChild("Inventory") :: Frame

	DockTabs(inventoryFrame)

	-- Satchel sizes the panel in pure offsets (LayoutBackpackFrames) and redoes it whenever
	-- the viewport changes, so Size.Y.Offset is exact even while the panel is hidden
	inventoryFrame:GetPropertyChangedSignal("Size"):Connect(function()
		ApplyTabScale(inventoryFrame.Size.Y.Offset)
	end)
	ApplyTabScale(inventoryFrame.Size.Y.Offset)

	SetupGridCategoryFilter(inventoryFrame)
	RefreshTabs()

	localPlayer:GetAttributeChangedSignal(InventoryConfig.ACTIVE_CATEGORY_ATTRIBUTE):Connect(RefreshTabs)
end

return InventoryController
