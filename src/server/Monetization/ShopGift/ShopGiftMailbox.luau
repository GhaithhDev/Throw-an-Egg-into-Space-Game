--!strict
--[[
	ShopGiftMailbox

	Holds shop gifts whose recipient left the server before the purchase went
	through, until they next join (ShopGiftService delivers them then). One
	record per recipient UserId in its own DataStore (ShopGiftConfig
	.MAILBOX_STORE): the recipient's profile can only be written by the server
	holding its session. Reads and writes go through UpdateAsync, so servers
	adding and taking at once never overwrite each other. Ported from the
	Keyboard Escape template's GiftMailbox.
]]

--//Services
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local ShopGiftConfig = require(ReplicatedStorage.Shared.Configs.ShopGiftConfig)

export type Entry = { GiftId: string, FromUserId: number, FromName: string }

local ShopGiftMailbox = {}

local store: DataStore? = nil

local function getStore(): DataStore?
	if not store then
		local ok, result = pcall(DataStoreService.GetDataStore, DataStoreService, ShopGiftConfig.MAILBOX_STORE)
		if ok then
			store = result
		else
			warn(`ShopGiftMailbox: no DataStore ({result})`)
		end
	end
	return store
end

-- False if it couldn't be saved.
function ShopGiftMailbox.Add(userId: number, entry: Entry): boolean
	local dataStore = getStore()
	if not dataStore then
		return false
	end
	local ok, err = pcall(dataStore.UpdateAsync, dataStore, tostring(userId), function(old: { Entry }?)
		local list = old or {}
		table.insert(list, entry)
		return list
	end)
	if not ok then
		warn(`ShopGiftMailbox: couldn't hold {entry.GiftId} for {userId}: {err}`)
	end
	return ok
end

-- Takes and clears everything waiting for this player (possibly nothing).
function ShopGiftMailbox.Take(userId: number): { Entry }
	local dataStore = getStore()
	if not dataStore then
		return {}
	end
	local taken: { Entry } = {}
	local ok, err = pcall(dataStore.UpdateAsync, dataStore, tostring(userId), function(old: { Entry }?)
		taken = old or {}
		if #taken == 0 then
			return nil -- nothing to clear; skips the write
		end
		return {}
	end)
	if not ok then
		warn(`ShopGiftMailbox: couldn't read {userId}'s gifts: {err}`)
		return {}
	end
	return taken
end

return ShopGiftMailbox
