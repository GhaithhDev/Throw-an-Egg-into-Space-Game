--[[
	PainPointOffersService

	Contextual offers for the right Shop pack at the moment a player hits a
	wall, instead of waiting for them to open the Shop and find it.
	  - OfferCash: a purchase failed with "Not Enough Money" -> the smallest
	    MoneyPack that covers the shortfall, or the largest if none does. It
	    follows a failed purchase at a sign or shop, so it prompts the Robux
	    dialog outright.
	  - OfferPower: a throw just missed the next area (ThrowService) -> the
	    smallest PowerPack that would reach it (ThrowConfig.AREA_POWER), or
	    the largest if none does. It prompts outright too.

	The ids belong to packs PacksService already registered as consumables, so
	the grant runs through its handlers - nothing to fulfil here. Pack sizes come from PacksConfig.GetAmount against the player's
	current progress, the same number PacksService will grant. Offers stay off
	until the tutorial is done and the player has reached
	PainPointOffersConfig.MIN_AREA, and are paced per kind plus globally so a
	player on a losing streak isn't buried in them.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local PacksConfig = require(ReplicatedStorage.Shared.Configs.PacksConfig)
local PainPointOffersConfig = require(ReplicatedStorage.Shared.Configs.PainPointOffersConfig)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)
-- Injected in Start(): both of these reach services that require this module.
local IndexService
local RewardsService

type OfferKind = "Cash" | "Power"

local PainPointOffersService = {}

-- os.clock() of each player's last prompt, per kind and across every kind.
local lastOfferAt: { [Player]: { [string]: number } } = {}
local lastAnyOfferAt: { [Player]: number } = {}

-- Index of the smallest pack in `section` ("Money" / "Power") whose amount for
-- this player passes covers(), or the largest pack when none does - a partial
-- top-up still beats no offer. PacksConfig lists run smallest to largest.
local function pickPack(player: Player, section: string, covers: (number) -> boolean): number
	local progress = RewardsService.GetProgress(player)
	local entries = (PacksConfig :: any)[section]
	for index in entries do
		if covers(PacksConfig.GetAmount(section, index, progress)) then
			return index
		end
	end
	return #entries
end

-- nil while the pack's id is still a placeholder.
local function getProductId(productsKey: string, index: number): number?
	local products = MonetizationConfig.DevProducts[productsKey]
	local productId = products and products[index]
	if not productId or productId == 0 then
		return nil
	end
	return productId
end

-- Whether the player has got far enough to be offered anything at all: the
-- furthest area they've ever won an animal from (IndexService.GetBestArea)
-- has to be at least PainPointOffersConfig.MIN_AREA. An unknown area key means
-- the config names an area that doesn't exist - warn once and let offers run
-- rather than silently switching them off for everyone.
local warnedArea = false
local function hasReachedMinArea(player: Player): boolean
	local minIndex = AreasConfig.GetAreaIndex(PainPointOffersConfig.MIN_AREA)
	if not minIndex then
		if not warnedArea then
			warnedArea = true
			warn(`PainPointOffersService: MIN_AREA "{PainPointOffersConfig.MIN_AREA}" isn't an AreasConfig.AreaOrder key - gate ignored`)
		end
		return true
	end
	return (AreasConfig.GetAreaIndex(IndexService.GetBestArea(player)) or 1) >= minIndex
end

-- Claims the player's next offer of this kind: false while the tutorial is
-- still running, before the player has reached MIN_AREA, or while either
-- cooldown hasn't elapsed. Stamps both cooldowns on success, before any prompt
-- goes out, so two triggers in a row can't both pass.
local function tryClaim(player: Player, kind: OfferKind): boolean
	if not DataManager.Get(player, "TutorialCompleted") then
		return false
	end
	if not hasReachedMinArea(player) then
		return false
	end

	local now = os.clock()
	local perKind = lastOfferAt[player]
	local lastOfKind = perKind and perKind[kind]
	if lastOfKind and now - lastOfKind < PainPointOffersConfig.Cooldowns[kind] then
		return false
	end
	local lastAny = lastAnyOfferAt[player]
	if lastAny and now - lastAny < PainPointOffersConfig.GLOBAL_COOLDOWN then
		return false
	end

	if not perKind then
		perKind = {}
		lastOfferAt[player] = perKind
	end
	perKind[kind] = now
	lastAnyOfferAt[player] = now
	return true
end

-- A Cash purchase just failed for lack of money; cost is what it would have
-- charged.
function PainPointOffersService.OfferCash(player: Player, cost: number)
	local cashValue = DataManager.Get(player, "Cash")
	if cashValue == nil then
		return
	end

	local cash = BigNumber.FromAny(cashValue)
	local price = BigNumber.New(cost)
	-- Passive income ticks every second, so the gap may already have closed.
	if BigNumber.IsGreaterOrEqual(cash, price) then
		return
	end

	local shortfall = BigNumber.Subtract(price, cash)
	local index = pickPack(player, "Money", function(amount)
		return BigNumber.IsGreaterOrEqual(BigNumber.New(amount), shortfall)
	end)

	local productId = getProductId("MoneyPack", index)
	if not productId or not tryClaim(player, "Cash") then
		return
	end
	MonetizationService.PromptPurchaseById(player, productId)
end

-- A throw fell just short of `area`.
function PainPointOffersService.OfferPower(player: Player, area: string)
	local power = DataManager.Get(player, "Power")
	if power == nil then
		return
	end
	local needed = ThrowConfig.AREA_POWER[area] - power
	if needed <= 0 then
		return
	end
	local index = pickPack(player, "Power", function(amount)
		return amount >= needed
	end)

	local productId = getProductId("PowerPack", index)
	if not productId or not tryClaim(player, "Power") then
		return
	end
	MonetizationService.PromptPurchaseById(player, productId)
end

function PainPointOffersService.Start(Services)
	IndexService = Services.IndexService
	RewardsService = Services.RewardsService

	Players.PlayerRemoving:Connect(function(player)
		lastOfferAt[player] = nil
		lastAnyOfferAt[player] = nil
	end)
end

return PainPointOffersService
