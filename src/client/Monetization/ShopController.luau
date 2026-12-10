local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local SpeedBoostConfig = require(ReplicatedStorage.Shared.Configs.SpeedBoostConfig)
local BoostPassesConfig = require(ReplicatedStorage.Shared.Configs.BoostPassesConfig)
local PacksConfig = require(ReplicatedStorage.Shared.Configs.PacksConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local ShopGiftConfig = require(ReplicatedStorage.Shared.Configs.ShopGiftConfig)
local PlayerProgress = require(ReplicatedStorage.Shared.Modules.PlayerProgress)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local UIRef = require(script.Parent.Parent.UI.UIRef)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local ShopGiftController = require(script.Parent.ShopGiftController)

local LocalPlayer = Players.LocalPlayer

local ShopController = {}

-- ShopButtons/ListLayout entry -> the ScrollingFrame section it jumps to.
-- ServerBoost has no button of its own; it's part of the Boosts group and sits
-- directly below x2 SpeedFrame.
local SECTION_BUTTONS = {
	{ ButtonName = "DailyDeal", SectionName = "DailyDealFrame" },
	{ ButtonName = "BoostsButton", SectionName = "x2 SpeedFrame" },
	{ ButtonName = "GamePasses", SectionName = "GamepassesFrame" },
	{ ButtonName = "SpeedButton", SectionName = "PurchaseSpeedFrame" },
	{ ButtonName = "Money", SectionName = "PurchaseMoneyFrame" },
}

local SCROLL_TWEEN_INFO = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- Takes the label rather than the button: the Gamepasses tiles hold two
-- TextLabels inside one button (RobuxText/OwnedText), so the caller has to say
-- which one carries the price.
local function tryShowLivePrice(label: TextLabel?, productId: number)
	if not label then return end

	task.spawn(function()
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(productId, Enum.InfoType.Product)
		end)
		if ok and info and info.PriceInRobux then
			label.Text = tostring(info.PriceInRobux)
		end
	end)
end

-- A tile's Gift button (ShopGiftConfig.GIFT_BUTTON, Studio) opens the gift
-- picker for `giftId`. Warns once for a giftable tile without one.
local function wireGiftButton(tile: Instance, giftId: string?)
	if not giftId then
		return
	end
	local button = tile:FindFirstChild(ShopGiftConfig.GIFT_BUTTON, true)
	-- Hidden in a live game until its gift product exists (free in Studio).
	if button and (MonetizationConfig.DevProducts.Gifts[giftId] or 0) <= 0 and not RunService:IsStudio() then
		(button :: GuiObject).Visible = false
		return
	end
	if button and not button:IsA("GuiButton") then
		button = button:FindFirstChildWhichIsA("GuiButton", true)
	end
	if not button then
		warn(`ShopController: {tile:GetFullName()} has no {ShopGiftConfig.GIFT_BUTTON} button`)
		return
	end
	(button :: GuiButton).Activated:Connect(function()
		ShopGiftController.OpenFor(giftId)
	end)
end

-- The raised buttons keep their text inside Main; the older flat ones held it
-- directly.
local function buttonLabel(button: GuiButton): TextLabel?
	local main = button:FindFirstChild("Main")
	return (main and main:FindFirstChildOfClass("TextLabel")) or button:FindFirstChildOfClass("TextLabel")
end

-- DevProducts.SpeedBoost is a plain array, positionally matched to
-- SpeedBoostConfig (index 1 <-> SpeedBoostConfig[1], etc.) rather than keyed by
-- duration - configIndex is SpeedBoostConfig's own iteration index, passed
-- straight through from Start()'s loop.
local function wireTier(frame: Frame, item: SpeedBoostConfig.BoostEntry, configIndex: number)

	local buyFrame = frame:FindFirstChild("Buy")
	local buyButton = buyFrame and buyFrame:FindFirstChildOfClass("TextButton")
	if not buyButton then return end

	buyButton.Activated:Connect(function()
		print("Requesting SpeedBoost for duration: " .. item.DurationMinutes)
		Net:RemoteEvent("RequestSpeedBoost"):FireServer(item.DurationMinutes)
	end)

	local speedBoostProducts = MonetizationConfig.DevProducts.SpeedBoost
	local productId = speedBoostProducts and speedBoostProducts[configIndex]
	if productId and productId ~= 0 then
		tryShowLivePrice(buttonLabel(buyButton), productId)
	end
end

local function wireServerBoost(scrollingFrame: Frame)
	local background = scrollingFrame:WaitForChild("ServerBoost"):WaitForChild("Background")
	local nextTierLabel = background:WaitForChild("NextTierLabel")
	local currentTierLabel = background:WaitForChild("left")
	local buyFrame = background:WaitForChild("Buy")
	local buyButton = buyFrame:FindFirstChildOfClass("TextButton")
	local priceLabel = buyButton and buttonLabel(buyButton)

	local lastPricedProductId: number? = nil

	local function updateUI()
		local currentMultiplier = Workspace:GetAttribute("ServerBoostMultiplier") or 1
		local nextMultiplier = Workspace:GetAttribute("ServerBoostNextTierMultiplier")

		currentTierLabel.Text = `{currentMultiplier}x`

		if nextMultiplier then
			nextTierLabel.Text = `{nextMultiplier}x`

			local nextLevel = nextMultiplier / 2
			local serverBoostProducts = MonetizationConfig.DevProducts.ServerBoost
			local productId = serverBoostProducts and serverBoostProducts[nextLevel]
			if priceLabel and productId and productId ~= 0 and productId ~= lastPricedProductId then
				lastPricedProductId = productId
				tryShowLivePrice(priceLabel, productId)
			end
		else
			nextTierLabel.Text = "Max"
			if priceLabel then
				priceLabel.Text = "Max"
			end
		end
	end

	updateUI()
	Workspace:GetAttributeChangedSignal("ServerBoostMultiplier"):Connect(updateUI)
	Workspace:GetAttributeChangedSignal("ServerBoostNextTierMultiplier"):Connect(updateUI)

	if buyButton then
		buyButton.Activated:Connect(function()
			Net:RemoteEvent("RequestServerBoost"):FireServer()
		end)
	end
end

-- PurchaseMoneyFrame and PurchaseSpeedFrame are structurally identical (down to
-- both reusing the "MoneyPacks" folder name), so one function drives both.
-- PacksConfig.GetAmount is the source of truth for the amount: packs scale with
-- the player's income / treadmill rate, so the labels are redrawn from the
-- published PlayerProgress whenever it changes, and PacksService grants the
-- same figure - the two can't drift.
local function wirePackSection(sectionFrame: Frame, entries, productIds, packType: string, prefix: string)
	local packsFolder = sectionFrame:WaitForChild("MoneyPacks")
	local playerData = PlayerDataClient.AwaitFolder()
	local amountLabels: { [number]: TextLabel } = {}

	local function refreshAmounts()
		local progress = PlayerProgress.Read(playerData)
		for index, amountLabel in amountLabels do
			amountLabel.Text = `{prefix}{NumberFormat.WithCommas(PacksConfig.GetAmount(packType, index, progress) or 0)}`
		end
	end

	for index in entries do
		local packFrame = packsFolder:FindFirstChild(tostring(index))
		if not packFrame then
			continue
		end

		amountLabels[index] = packFrame:FindFirstChildOfClass("TextLabel")
		wireGiftButton(packFrame, ShopGiftConfig.PackId(packType, index))

		local buyFrame = packFrame:FindFirstChild("Buy")
		local buyButton = buyFrame and buyFrame:FindFirstChildOfClass("TextButton")
		if not buyButton then
			continue
		end

		buyButton.Activated:Connect(function()
			Net:RemoteEvent(RemoteConfig.Shop.RequestPackPurchase.Name):FireServer(packType, index)
		end)

		local productId = productIds and productIds[index]
		if productId and productId ~= 0 then
			tryShowLivePrice(buttonLabel(buyButton), productId)
		end
	end

	refreshAmounts()
	PlayerProgress.OnChanged(playerData, refreshAmounts)
end

-- Unlike every other section, these tiles carry two TextLabels inside the same
-- button (RobuxText and OwnedText), so they're resolved by name -
-- FindFirstChildOfClass would pick either one. Searched recursively, since the
-- raised buttons keep them inside Main.
local function wireGamepasses(scrollingFrame: Frame)
	local background = scrollingFrame:WaitForChild("GamepassesFrame"):WaitForChild("Background")

	local tiles = {}
	for _, boost in BoostPassesConfig do
		local tileFrame = background:FindFirstChild(boost.FrameName)
		if tileFrame then
			wireGiftButton(tileFrame, ShopGiftConfig.PassId("Boosts", boost.PassId))
		end
		local buttonFrame = tileFrame and tileFrame:FindFirstChild("Frame")
		local button = buttonFrame and buttonFrame:FindFirstChildOfClass("TextButton")
		if not button then
			continue
		end

		local tile = {
			Boost = boost,
			Button = button,
			RobuxText = button:FindFirstChild("RobuxText", true),
			OwnedText = button:FindFirstChild("OwnedText", true),
			Owned = false,
		}
		table.insert(tiles, tile)

		button.Activated:Connect(function()
			if tile.Owned then
				return
			end
			Net:RemoteEvent(RemoteConfig.Shop.RequestGamePassPurchase.Name):FireServer("Boosts", boost.PassId)
		end)

		local productId = MonetizationConfig.GamePasses.Boosts[boost.PassId]
		if productId and productId ~= 0 then
			tryShowLivePrice(tile.RobuxText, productId)
		end
	end

	local function refresh()
		local status = Net:Invoke(RemoteConfig.Shop.GetShopStatus.Name)
		local owned = (status and status.Boosts) or {}

		for _, tile in tiles do
			tile.Owned = owned[tile.Boost.PassId] == true
			if tile.RobuxText then
				tile.RobuxText.Visible = not tile.Owned
			end
			if tile.OwnedText then
				tile.OwnedText.Visible = tile.Owned
			end
		end
	end

	-- These passes are Developer Products used as one-time unlocks (see
	-- MonetizationService.processReceipt), so the product-purchase signal is the
	-- right one here - the same one SpeedPassController listens on.
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, _productId, isPurchased)
		if isPurchased and userId == LocalPlayer.UserId then
			refresh()
		end
	end)

	refresh()
end

-- Category nav: scrolls the ScrollingFrame so the pressed button's section sits
-- flush at the top. Opening/closing the Shop itself stays with PopupController
-- (driven by the frame's ToggleButton/CloseButton ObjectValues).
local function wireShopButtons(shopFrame: Frame, scrollingFrame: ScrollingFrame)
	local listLayout = shopFrame:WaitForChild("ShopButtons"):WaitForChild("ListLayout")

	-- The same gap the first section already has above it at rest, so every
	-- section lands with consistent breathing room rather than clipped flush -
	-- measured from the sections themselves, so it holds whether that gap comes
	-- from a UIPadding or a spacer.
	local function topGap(): number
		local gap = math.huge
		for _, entry in SECTION_BUTTONS do
			local section = scrollingFrame:FindFirstChild(entry.SectionName)
			if section then
				gap = math.min(gap, section.AbsolutePosition.Y - scrollingFrame.AbsolutePosition.Y + scrollingFrame.CanvasPosition.Y)
			end
		end
		return if gap == math.huge then 0 else gap
	end

	local activeTween: Tween? = nil

	for _, entry in SECTION_BUTTONS do
		local buttonFrame = listLayout:FindFirstChild(entry.ButtonName)
		local button = buttonFrame and buttonFrame:FindFirstChildOfClass("TextButton")
		local section = scrollingFrame:FindFirstChild(entry.SectionName)

		if not (button and section) then
			warn(`ShopController: can't wire "{entry.ButtonName}" -> "{entry.SectionName}" (button or section missing)`)
			continue
		end

		button.Activated:Connect(function()
			-- AbsolutePosition already accounts for the current scroll, so this
			-- stays correct even when a previous tween is still in flight.
			local target = section.AbsolutePosition.Y - scrollingFrame.AbsolutePosition.Y + scrollingFrame.CanvasPosition.Y - topGap()
			local maxScroll = math.max(0, scrollingFrame.AbsoluteCanvasSize.Y - scrollingFrame.AbsoluteWindowSize.Y)

			if activeTween then
				activeTween:Cancel()
			end

			local tween = TweenService:Create(scrollingFrame, SCROLL_TWEEN_INFO, {
				CanvasPosition = Vector2.new(scrollingFrame.CanvasPosition.X, math.clamp(target, 0, maxScroll)),
			})
			activeTween = tween
			tween:Play()
		end)
	end
end

function ShopController.Start()
	local shopFrame = UIRef.Await({ "Main", "Frames", "Shop" })
	local scrollingFrame = shopFrame:WaitForChild("ScrollingFrame")

	local x2SpeedFrame = scrollingFrame:WaitForChild("x2 SpeedFrame")
	local background = x2SpeedFrame:WaitForChild("Background")

	for index, item in SpeedBoostConfig do
		local tierFrame = background:FindFirstChild(`Tier{index}`)
		wireTier(tierFrame, item, index)
	end

	wireServerBoost(scrollingFrame)

	wirePackSection(
		scrollingFrame:WaitForChild("PurchaseMoneyFrame"),
		PacksConfig.Money,
		MonetizationConfig.DevProducts.MoneyPack,
		"Money",
		"$"
	)
	wirePackSection(
		scrollingFrame:WaitForChild("PurchaseSpeedFrame"),
		PacksConfig.Speed,
		MonetizationConfig.DevProducts.SpeedPack,
		"Speed",
		"+"
	)

	wireGamepasses(scrollingFrame)

	wireShopButtons(shopFrame, scrollingFrame)
end

return ShopController
