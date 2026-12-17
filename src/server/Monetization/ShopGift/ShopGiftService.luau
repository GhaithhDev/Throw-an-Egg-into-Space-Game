--!strict
--[[
	ShopGiftService

	Buying a Robux shop item for another player in the server. The picker
	(ShopGiftController) sends the gift id and the recipient
	(ShopGift.Send); the server checks the item (ShopGiftConfig.Items), that
	the recipient is here, isn't the buyer, and doesn't own a pass already,
	saves who it's for on the buyer's profile (PendingShopGift) and prompts
	that gift's own developer product (MonetizationConfig.DevProducts.Gifts).
	The receipt delivers it by the item's Kind: a pass is granted, a Cash or
	Power pack pays at the recipient's own progress (PacksService.Grant). Both players get a toast, and
	the recipient's profile save is confirmed before the receipt is settled.
	A pass nobody can take any more (the recipient got it meanwhile and so had
	the buyer) becomes the item's FallbackPack of cash for the recipient, so a
	paid gift never comes to nothing.

	A recipient who left before the receipt gets it the next time they join
	(ShopGiftMailbox), and a MessagingService ping tells the server they're in
	now to deliver at once. A pass the recipient got meanwhile goes to the
	buyer instead. In Studio a product still at 0 is free, so the flow can be
	tested.
]]

--//Services
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local ShopGiftConfig = require(ReplicatedStorage.Shared.Configs.ShopGiftConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)
local PacksService = require(ServerScriptService.Server.Monetization.PacksService)
local ShopGiftMailbox = require(script.Parent.ShopGiftMailbox)

local PENDING_KEY = "PendingShopGift"

type Toast = { Kind: string, Text: string }

local ShopGiftService = {}

local lastRequestAt: { [Player]: number } = {}

local function toast(player: Player, message: Toast, values: { [string]: any })
	Notify.Send(player, message.Kind, TextTemplate.Fill(message.Text, values))
end

local function productOf(giftId: string): number
	return MonetizationConfig.DevProducts.Gifts[giftId] or 0
end

local function isLoaded(player: Player): boolean
	return player:IsDescendantOf(Players) and DataManager.GetData(player) ~= nil
end

local function ownsGift(player: Player, item: ShopGiftConfig.Item): boolean
	return item.Kind == "Pass" and MonetizationService.OwnsPass(player, item.Category :: string, item.PassId :: string)
end

-- Gives `item` to `player` (loaded) and toasts it; `fromName` is the giver.
-- A pass they already own comes as its FallbackPack of cash instead.
local function give(player: Player, item: ShopGiftConfig.Item, fromName: string)
	if ownsGift(player, item) then
		item = ShopGiftConfig.Items[ShopGiftConfig.PackId("Money", item.FallbackPack :: number)]
	end
	if item.Kind == "Pass" then
		MonetizationService.GrantPass(player, item.Category :: string, item.PassId :: string)
		toast(player, ShopGiftConfig.TOASTS.RECEIVED, { player = fromName, item = item.Name })
	elseif item.Kind == "Pack" then
		local amount, unit = PacksService.Grant(player, item.Section :: string, item.Index :: number)
		toast(player, ShopGiftConfig.TOASTS.RECEIVED_PACK, { player = fromName, amount = NumberFormat.Format(amount), unit = unit })
	end
	Net:RemoteEvent(RemoteConfig.Notifications.Confetti.Name):FireClient(player)
end

-- Delivers a bought gift. The buyer (`payer`) may be the one who gets it, if
-- the recipient is gone and the mailbox can't be reached, or already owns it.
local function deliver(payer: Player?, payerUserId: number, payerName: string, recipientUserId: number, giftId: string)
	local item = ShopGiftConfig.Items[giftId]
	if not item then
		warn(`ShopGiftService: unknown gift {giftId}`)
		return
	end
	local recipient = Players:GetPlayerByUserId(recipientUserId)
	if recipient and isLoaded(recipient) then
		if ownsGift(recipient, item) and payer and isLoaded(payer) and not ownsGift(payer, item) then
			give(payer, item, payerName)
			toast(payer, ShopGiftConfig.TOASTS.REDIRECTED, { player = recipient.DisplayName, item = item.Name })
			return
		end
		-- (Owned by both: give pays its fallback cash.)
		give(recipient, item, payerName)
		if recipient ~= payer then
			MonetizationService.ConfirmSaved(recipient)
		end
		if payer then
			toast(payer, ShopGiftConfig.TOASTS.SENT, { player = recipient.DisplayName, item = item.Name })
			Net:RemoteEvent(RemoteConfig.ShopGift.Sent.Name):FireClient(payer, giftId, recipientUserId)
		end
		return
	end
	if ShopGiftMailbox.Add(recipientUserId, { GiftId = giftId, FromUserId = payerUserId, FromName = payerName }) then
		pcall(MessagingService.PublishAsync, MessagingService, ShopGiftConfig.MAILBOX_TOPIC, recipientUserId)
		if payer then
			Net:RemoteEvent(RemoteConfig.ShopGift.Sent.Name):FireClient(payer, giftId, recipientUserId)
		end
	elseif payer and isLoaded(payer) then
		-- Nowhere to keep it: the buyer gets what they paid for.
		give(payer, item, payerName)
	end
end

local function onSend(player: Player, giftId: any, targetUserId: any)
	local now = os.clock()
	if now - (lastRequestAt[player] or -math.huge) < ShopGiftConfig.REQUEST_GAP then
		return
	end
	lastRequestAt[player] = now
	if typeof(giftId) ~= "string" or typeof(targetUserId) ~= "number" then
		return
	end
	local item = ShopGiftConfig.Items[giftId]
	if not item or targetUserId == player.UserId or not isLoaded(player) then
		return
	end
	local target = Players:GetPlayerByUserId(targetUserId)
	if not (target and isLoaded(target)) then
		toast(player, ShopGiftConfig.TOASTS.NOT_HERE, {})
		return
	end
	if ownsGift(target, item) then
		toast(player, ShopGiftConfig.TOASTS.ALREADY_OWNED, { player = target.DisplayName, item = item.Name })
		return
	end

	local productId = productOf(giftId)
	if productId <= 0 then
		if RunService:IsStudio() then
			deliver(player, player.UserId, player.DisplayName, targetUserId, giftId)
		else
			toast(player, ShopGiftConfig.TOASTS.NOT_AVAILABLE, {})
		end
		return
	end
	DataManager.Set(player, PENDING_KEY, { UserId = targetUserId, GiftId = giftId })
	MonetizationService.PromptPurchaseById(player, productId)
end

-- A gift's receipt: who it's for was saved on the buyer's profile at the
-- prompt. Without it (or for another gift), the buyer gets it themself.
local function onReceipt(payer: Player, giftId: string)
	local pending = DataManager.Get(payer, PENDING_KEY) or {}
	DataManager.Set(payer, PENDING_KEY, {})
	local recipientUserId = if pending.GiftId == giftId and typeof(pending.UserId) == "number"
		then pending.UserId
		else payer.UserId
	deliver(payer, payer.UserId, payer.DisplayName, recipientUserId, giftId)
end

-- Delivers what's waiting in the mailbox, once the player's profile is in.
local function collectMailbox(player: Player)
	local giveUpAt = os.clock() + ShopGiftConfig.PROFILE_WAIT
	while not isLoaded(player) do
		if os.clock() > giveUpAt or not player:IsDescendantOf(Players) then
			return
		end
		task.wait(0.25)
	end
	local entries = ShopGiftMailbox.Take(player.UserId)
	-- Left while the mailbox was being read: back in it for next time.
	if not isLoaded(player) then
		for _, entry in entries do
			ShopGiftMailbox.Add(player.UserId, entry)
		end
		return
	end
	local gave = false
	for _, entry in entries do
		local item = ShopGiftConfig.Items[entry.GiftId]
		if item then
			give(player, item, entry.FromName)
			gave = true
		else
			warn(`ShopGiftService: unknown mailed gift {entry.GiftId} from {entry.FromUserId}`)
		end
	end
	if gave then
		MonetizationService.ConfirmSaved(player)
	end
end

function ShopGiftService.Start()
	Net:Connect(RemoteConfig.ShopGift.Send.Name, onSend)
	for giftId in ShopGiftConfig.Items do
		local productId = productOf(giftId)
		if productId > 0 then
			-- Save-confirmed: the pending recipient it clears must not come back.
			MonetizationService.RegisterConsumable(productId, function(payer: Player)
				onReceipt(payer, giftId)
			end, true)
		end
	end

	for _, player in Players:GetPlayers() do
		task.spawn(collectMailbox, player)
	end
	Players.PlayerAdded:Connect(function(player)
		task.spawn(collectMailbox, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastRequestAt[player] = nil
	end)

	task.spawn(function()
		local ok, err = pcall(MessagingService.SubscribeAsync, MessagingService, ShopGiftConfig.MAILBOX_TOPIC, function(message)
			local player = typeof(message.Data) == "number" and Players:GetPlayerByUserId(message.Data)
			if player then
				task.spawn(collectMailbox, player)
			end
		end)
		if not ok then
			warn(`ShopGiftService: couldn't listen for mailed gifts: {err}`)
		end
	end)
end

return ShopGiftService
