--[[
	GiftingService

	Authority for player-to-player gifting. The sender holds an egg or pet and
	triggers the Gift prompt on someone (GiftPromptController), confirms it
	(GiftController), and the target gets ACCEPT_WINDOW seconds to accept or
	decline before the offer lapses.

	The client only ever names a target. What is being gifted comes from the
	sender's equipped Tool as the server sees it, so a forged payload can't
	offer an item the sender isn't actually holding.

	Placed eggs and animals are out of scope for the same reason they are in
	SellService: they live on the plot, not in the backpack, so
	EquipService.GetEquippedTool can't reach them.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local GiftConfig = require(ReplicatedStorage.Shared.Configs.GiftConfig)
local InventoryConfig = require(ReplicatedStorage.Shared.Configs.InventoryConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local ClaimShowcase = require(ReplicatedStorage.Shared.Modules.ClaimShowcase)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local EquipService = require(ServerScriptService.Server.Inventory.EquipService)
local InventoryService = require(ServerScriptService.Server.Inventory.InventoryService)
-- Injected in Start() from Services - same require-cycle reasoning as
-- InventoryService's copy.
local IndexService

type GiftRequest = {
	ItemId: string,
	Category: string,
	ItemName: string,
	TargetUserId: number,
	RequestStartTime: number,
}

local GiftingService = {}

-- [senderUserId] = the single offer that sender has out. Keying on the sender
-- is what makes "one offer at a time, in either direction" answerable from
-- either side - GetActiveGift scans for the player as sender or as target.
local activeGifts: { [number]: GiftRequest } = {}

local function IsExpired(gift: GiftRequest): boolean
	return os.clock() - gift.RequestStartTime > GiftConfig.ACCEPT_WINDOW
end

-- Expired offers are treated as absent so a lapsed one never blocks a new
-- gift, even in the window before its own task.delay has swept it away.
local function GetActiveGift(player: Player): (GiftRequest?, boolean, number?)
	for senderUserId, gift in activeGifts do
		if IsExpired(gift) then
			continue
		end
		if senderUserId == player.UserId then
			return gift, true, senderUserId
		elseif gift.TargetUserId == player.UserId then
			return gift, false, senderUserId
		end
	end

	return nil, false, nil
end

-- Both Tool builders stamp exactly one inventory id: AnimalId in
-- InventoryService.CreateAnimalTool, EggId in SpawnsEggsService.CreateEggTool.
-- A bat has neither, so it can't be gifted.
local function ResolveHeldItem(player: Player): (string?, string?, string?)
	local tool = EquipService.GetEquippedTool(player)
	if not tool then
		return nil, nil, nil
	end

	local animalId = tool:GetAttribute("AnimalId")
	if typeof(animalId) == "string" then
		return animalId, InventoryConfig.Categories.Pets, tool.Name
	end

	local eggId = tool:GetAttribute("EggId")
	if typeof(eggId) == "string" then
		return eggId, InventoryConfig.Categories.Eggs, tool.Name
	end

	return nil, nil, nil
end

local function OwnsItem(player: Player, itemId: string, category: string): boolean
	local key = if category == InventoryConfig.Categories.Eggs then "InventoryEggs" else "InventoryAnimals"
	local inventory = DataManager.Get(player, key)

	return inventory ~= nil and inventory[itemId] ~= nil
end

-- GrantEggWithId and GrantAnimalWithId both bail silently without a Backpack or
-- a loaded profile. On the accept path the item has already left the sender by
-- then, so it would simply cease to exist - hence this runs before the offer
-- goes out and again right before the transfer.
local function CanReceive(player: Player): boolean
	if not player:IsDescendantOf(Players) then
		return false
	end
	if not player:FindFirstChildOfClass("Backpack") then
		return false
	end

	return DataManager.GetData(player) ~= nil
end

-- A fired remote proves nothing about where the sender is standing, so the
-- prompt's own range is re-checked here - loosely, since the two of them are
-- free to drift apart while the offer is open.
local function IsWithinGiftRange(sender: Player, target: Player): boolean
	local senderCharacter = sender.Character
	local targetCharacter = target.Character
	if not senderCharacter or not targetCharacter then
		return false
	end

	local separation = (senderCharacter:GetPivot().Position - targetCharacter:GetPivot().Position).Magnitude

	return separation <= GiftConfig.MAX_GIFT_DISTANCE
end

local function OnSendGiftRequest(player: Player, payload: any)
	if typeof(payload) ~= "table" then
		return
	end

	local target = payload.TargetPlayer
	if typeof(target) ~= "Instance" or not target:IsA("Player") then
		return
	end
	if target == player or not target:IsDescendantOf(Players) then
		return
	end

	if not IsWithinGiftRange(player, target) then
		Notify.Send(player, "error", "Get closer to gift someone!")
		return
	end

	local senderGift, senderIsSender = GetActiveGift(player)
	if senderGift then
		Notify.Send(
			player,
			"error",
			if senderIsSender then "Wait for your last gift to be answered!" else "Answer the gift you were sent first!"
		)
		return
	end

	local targetGift, targetIsSender = GetActiveGift(target)
	if targetGift then
		Notify.Send(
			player,
			"error",
			if targetIsSender
				then `{target.DisplayName} is gifting someone else right now.`
				else `{target.DisplayName} is already being sent a gift.`
		)
		return
	end

	local itemId, category, itemName = ResolveHeldItem(player)
	if not itemId or not category or not itemName then
		Notify.Send(player, "error", "You're not holding anything to gift!")
		return
	end

	-- The Tool is only a view of the profile entry; a stale one left over from
	-- an item that's already gone would otherwise offer something that isn't
	-- there to take at accept time.
	if not OwnsItem(player, itemId, category) then
		Notify.Send(player, "error", "You don't own that anymore!")
		return
	end

	if not CanReceive(target) then
		Notify.Send(player, "error", `{target.DisplayName} can't receive a gift right now.`)
		return
	end

	local gift: GiftRequest = {
		ItemId = itemId,
		Category = category,
		ItemName = itemName,
		TargetUserId = target.UserId,
		RequestStartTime = os.clock(),
	}
	activeGifts[player.UserId] = gift

	Net:RemoteEvent(RemoteConfig.Gifting.OnGiftReceived.Name):FireClient(target, player, itemName)
	Notify.Send(player, "success", "Gift request sent!")

	task.delay(GiftConfig.ACCEPT_WINDOW, function()
		-- Identity check rather than a presence one: this sender may already
		-- have a newer offer out, and clearing that one would be wrong.
		if activeGifts[player.UserId] ~= gift then
			return
		end
		activeGifts[player.UserId] = nil

		if player:IsDescendantOf(Players) then
			Notify.Send(player, "error", "Your gift request timed out!")
		end
		if target:IsDescendantOf(Players) then
			Notify.Send(target, "error", "The gift offer timed out!")
			Net:RemoteEvent(RemoteConfig.Gifting.OnGiftCancelled.Name):FireClient(target)
		end
	end)
end

local function OnAcceptGiftRequest(player: Player)
	local gift, isSender, senderUserId = GetActiveGift(player)
	if not gift or isSender or not senderUserId then
		Notify.Send(player, "error", "That gift offer is no longer available.")
		return
	end

	local sender = Players:GetPlayerByUserId(senderUserId)

	-- Closed out here rather than at the end: every path below either completes
	-- the transfer or abandons it, and none of them leaves the offer open.
	activeGifts[senderUserId] = nil

	if not sender then
		Notify.Send(player, "error", "That gift offer is no longer available.")
		return
	end

	if not CanReceive(player) then
		Notify.Send(player, "error", "You can't receive a gift right now.")
		return
	end

	local isEgg = gift.Category == InventoryConfig.Categories.Eggs

	-- RemoveEgg/RemoveAnimal drop the profile entry, destroy the sender's Tool
	-- in both the Backpack and the character, and hand back what they took. A
	-- nil return means the sender parted with it while the offer was open
	-- (sold, placed) - there's nothing to credit.
	local removed
	if isEgg then
		removed = InventoryService.RemoveEgg(sender, gift.ItemId)
	else
		removed = InventoryService.RemoveAnimal(sender, gift.ItemId)
	end

	if not removed then
		Notify.Send(player, "error", `{sender.DisplayName} doesn't have that anymore!`)
		Notify.Send(sender, "error", "You no longer had that to give!")
		return
	end

	-- The id carries across, the way it does over AnimalsService's
	-- BaseAnimals -> InventoryAnimals round trip: nothing outside the two
	-- profile tables references an inventory id, so it stays unique.
	if isEgg then
		InventoryService.GrantEggWithId(player, gift.ItemId, removed.EggName, removed.EggScale, removed.Mutation)
	else
		-- GrantAnimalWithId leaves the index alone (only GrantAnimal marks it),
		-- but a gifted pet should still count as discovered for the receiver.
		IndexService.MarkDiscovered(player, removed.AnimalName)
		-- GrantAnimalWithId doesn't showcase (it's also the base -> backpack
		-- move), but a received gift is a claim. Eggs showcase by themselves.
		if InventoryService.GrantAnimalWithId(player, gift.ItemId, removed.AnimalName, removed.Scale, removed.Mutation) then
			ClaimShowcase.Animal(player, removed.AnimalName, removed.Mutation)
		end
	end

	Notify.Send(sender, "success", `Gift sent to {player.DisplayName}!`)
	Notify.Send(player, "success", `You got a {gift.ItemName} from {sender.DisplayName}!`)
end

local function OnDeclineGiftRequest(player: Player)
	local gift, isSender, senderUserId = GetActiveGift(player)
	if not gift or isSender or not senderUserId then
		return
	end

	activeGifts[senderUserId] = nil

	local sender = Players:GetPlayerByUserId(senderUserId)
	if sender then
		Notify.Send(sender, "error", `{player.DisplayName} declined your gift.`)
	end
	Notify.Send(player, "error", "You declined the gift.")
end

local function OnPlayerRemoving(player: Player)
	local gift, isSender, senderUserId = GetActiveGift(player)
	if not gift or not senderUserId then
		return
	end

	activeGifts[senderUserId] = nil

	if isSender then
		local target = Players:GetPlayerByUserId(gift.TargetUserId)
		if target then
			Notify.Send(target, "error", "The gift sender left the game.")
			Net:RemoteEvent(RemoteConfig.Gifting.OnGiftCancelled.Name):FireClient(target)
		end
	else
		local sender = Players:GetPlayerByUserId(senderUserId)
		if sender then
			Notify.Send(sender, "error", `{player.DisplayName} left before answering your gift.`)
		end
	end
end

function GiftingService.Start(Services)
	IndexService = Services.IndexService

	Net:Connect(RemoteConfig.Gifting.SendGiftRequest.Name, OnSendGiftRequest)
	Net:Connect(RemoteConfig.Gifting.AcceptGiftRequest.Name, OnAcceptGiftRequest)
	Net:Connect(RemoteConfig.Gifting.DeclineGiftRequest.Name, OnDeclineGiftRequest)

	Players.PlayerRemoving:Connect(OnPlayerRemoving)
end

return GiftingService
