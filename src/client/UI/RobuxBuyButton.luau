--!strict
--[[
	RobuxBuyButton

	The Buy button of a Robux offer (the Shop's Daily Deal section): a raised
	two-look button showing the product's live Robux price beside the Robux
	icon (Main.RobuxText), or a word (Main.TextLabel: BUY, BOUGHT). Also the
	offer's clock format.

	Tunables: OffersConfig.TEXT.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local OffersConfig = require(ReplicatedStorage.Shared.Configs.OffersConfig)

--//Packages
local ProductPrice = require(ReplicatedStorage.Shared.Packages.ProductPrice)
local TimeFormat = require(ReplicatedStorage.Shared.Packages.TimeFormat)

--//Controllers
local RaisedButton = require(script.Parent.RaisedButton)

local TEXT = OffersConfig.TEXT

local RobuxBuyButton = {}

-- "23:59:59" for a number of seconds.
function RobuxBuyButton.FormatTime(seconds: number): string
	return TimeFormat.FormatClockLong(seconds)
end

-- Bumped per button by each Set, so a price that loads after the
-- button changed (to BOUGHT, say) is dropped.
local buttonGeneration: { [GuiButton]: number } = setmetatable({}, { __mode = "k" }) :: any

-- Shows the price (Main.RobuxText, a number beside the Robux icon, like the
-- gamepass buttons) or a word (Main.TextLabel: BUY, BOUGHT), never both.
local function showPrice(button: GuiButton, price: number?)
	local main = button:FindFirstChild("Main")
	local priceLabel = main and main:FindFirstChild("RobuxText")
	local wordLabel = RaisedButton.Label(button)
	if priceLabel and priceLabel:IsA("TextLabel") then
		priceLabel.Visible = price ~= nil
		if price then
			priceLabel.Text = tostring(price)
		end
		if wordLabel then
			wordLabel.Visible = price == nil
		end
	elseif price then
		-- A button without the icon reads the price as text.
		RaisedButton.SetText(button, `{price} R$`)
	end
end

-- Shows the product's live price on the Buy button (BUY until it loads, or
-- for a product still at 0), or BOUGHT, in its NotReady look.
function RobuxBuyButton.Set(frame: Frame, productId: number, bought: boolean)
	local button = frame:FindFirstChild("BuyButton") :: GuiButton
	local generation = (buttonGeneration[button] or 0) + 1
	buttonGeneration[button] = generation
	RaisedButton.SetReady(button, not bought)
	RaisedButton.SetText(button, if bought then TEXT.BOUGHT else TEXT.BUY_FALLBACK)
	showPrice(button, nil)
	if bought or productId <= 0 then
		return
	end
	task.spawn(function()
		local price = ProductPrice.Get(productId)
		if price and buttonGeneration[button] == generation then
			showPrice(button, price)
		end
	end)
end

return RobuxBuyButton
