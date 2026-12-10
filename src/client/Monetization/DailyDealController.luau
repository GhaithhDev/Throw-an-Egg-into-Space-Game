--!strict
--[[
	DailyDealController

	The Shop's Daily Deal section (OffersConfig.DAILY_DEAL): today's animal,
	its picture, name, rarity in its gradient, what its species earns,
	a countdown to midnight UTC when the next deal comes in, and a Buy button
	with the product's Robux price, or BOUGHT once today's is bought
	(PlayerData.DailyDealBoughtDay). Today's deal is picked by the UTC date
	(OffersConfig.DealOn), so the client shows the same deal the server
	sells. Buy asks the server (Offers.BuyDailyDeal), which prompts the
	product.

	A product still at 0 is only sold in Studio (free there); in a live game
	the section and its side button stay hidden until the product exists.

	Reads from StarterGui.Main.Frames.Shop: ScrollingFrame.DailyDealFrame.
	Background{AnimalImage, AnimalName, Rarity, Income, Timer, BuyButton} and
	the side button ShopButtons.ListLayout.DailyDeal (ShopController scrolls
	to the section). Tunables: OffersConfig.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local OffersConfig = require(ReplicatedStorage.Shared.Configs.OffersConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local RarityGradient = require(ReplicatedStorage.Shared.Packages.RarityGradient)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)

--//Controllers
local RobuxBuyButton = require(script.Parent.Parent.UI.RobuxBuyButton)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local TEXT = OffersConfig.TEXT

local DailyDealController = {}

type Section = {
	Image: ImageLabel,
	Name: TextLabel,
	Rarity: TextLabel,
	Income: TextLabel,
	Timer: TextLabel,
	Buy: GuiButton,
	Background: Frame,
}

local function productId(): number
	return MonetizationConfig.DevProducts.DailyDeal or 0
end

local function today(): number
	return OffersConfig.DayOf(Workspace:GetServerTimeNow())
end

-- Shows `day`'s deal in the section.
local function show(section: Section, day: number, bought: boolean)
	local deal = OffersConfig.DealOn(day)
	local pet = AnimalsConfig.Pets[deal.Animal]
	section.Image.Image = pet.Image
	section.Name.Text = deal.Name
	local rarity = AnimalsConfig.GetRarity(deal.Animal)
	section.Rarity.Text = rarity or ""
	RarityGradient.Apply(section.Rarity, rarity)
	section.Income.Text = TextTemplate.Fill(TEXT.DEAL_INCOME, { income = BigNumber.Format(BigNumber.New(pet.MoneyPerSecond)) })
	RobuxBuyButton.Set(section.Background, productId(), bought)
end

local function find(background: Frame, name: string): Instance
	return background:WaitForChild(name)
end

local function build(background: Frame)
	local section: Section = {
		Image = find(background, "AnimalImage") :: ImageLabel,
		Name = find(background, "AnimalName") :: TextLabel,
		Rarity = find(background, "Rarity") :: TextLabel,
		Income = find(background, "Income") :: TextLabel,
		Timer = find(background, "Timer") :: TextLabel,
		Buy = find(background, "BuyButton") :: GuiButton,
		Background = background,
	}
	local boughtDay = 0
	local shownDay = -1

	local function refill()
		shownDay = today()
		show(section, shownDay, boughtDay == shownDay)
	end

	PlayerDataClient.Observe("DailyDealBoughtDay", function(value)
		boughtDay = if typeof(value) == "number" then value else 0
		refill()
	end)

	section.Buy.Activated:Connect(function()
		if boughtDay ~= today() then
			Net:RemoteEvent(RemoteConfig.Offers.BuyDailyDeal.Name):FireServer()
		end
	end)

	task.spawn(function()
		while true do
			-- Midnight UTC: the next deal.
			if today() ~= shownDay then
				refill()
			end
			local seconds = OffersConfig.SecondsToNextDeal(Workspace:GetServerTimeNow())
			section.Timer.Text = TextTemplate.Fill(TEXT.NEXT_DEAL, { time = RobuxBuyButton.FormatTime(seconds) })
			task.wait(1)
		end
	end)
end

function DailyDealController.Start()
	UIRef.OnReady({ "Main", "Frames", "Shop" }, function(found)
		local shop = found :: Frame
		local sectionFrame = shop:WaitForChild("ScrollingFrame"):WaitForChild("DailyDealFrame") :: GuiObject
		if productId() <= 0 and not RunService:IsStudio() then
			sectionFrame.Visible = false
			local sideButton = shop:WaitForChild("ShopButtons"):WaitForChild("ListLayout"):FindFirstChild("DailyDeal")
			if sideButton and sideButton:IsA("GuiObject") then
				sideButton.Visible = false
			end
			return
		end
		build(sectionFrame:WaitForChild("Background") :: Frame)
	end)
end

return DailyDealController
