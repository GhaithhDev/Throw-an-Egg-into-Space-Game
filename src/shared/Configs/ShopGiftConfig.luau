--!strict
--[[
	ShopGiftConfig

	Gifting the Robux shop's items to another player in the server
	(ShopGiftService, ShopGiftController). Every giftable item is an entry in
	Items, keyed by a gift id, with its own developer product in
	MonetizationConfig.DevProducts.Gifts[giftId] (0 until created on the
	Creator Dashboard; free in Studio). A Kind says how the server delivers it:

	  Pass       grants MonetizationConfig.GamePasses[Category][PassId]; can't be
	             sent to someone who owns it already
	  Pack       pays PacksConfig[Section][Index] (Money or Speed) at the
	             recipient's own progress

	To make a new shop item giftable: add an entry here, its product id under
	DevProducts.Gifts, and a `Gift` button on its tile in Studio (ShopController
	finds it through the tile, see GIFT_BUTTON).
]]

local PacksConfig = require(script.Parent.PacksConfig)

export type Item = {
	Kind: "Pass" | "Pack",
	-- Shown in the picker and the toasts.
	Name: string,
	Category: string?,
	PassId: string?,
	Section: string?, -- Pack only: "Money" / "Speed"
	Index: number?,
	-- Pass only: the money pack (PacksConfig index) its recipient gets instead
	-- if, when it lands, they and the buyer both own the pass already.
	FallbackPack: number?,
}

local ShopGiftConfig = {}

ShopGiftConfig.Items = {
	Money2x = { Kind = "Pass", Name = "2x Money", Category = "Boosts", PassId = "Money2x", FallbackPack = 5 },
	HatchSpeed2x = { Kind = "Pass", Name = "2x Hatch Speed", Category = "Boosts", PassId = "HatchSpeed2x", FallbackPack = 5 },
} :: { [string]: Item }

-- The gift id of a pack tile: MoneyPack1, SpeedPack3...
function ShopGiftConfig.PackId(section: string, index: number): string
	return `{section}Pack{index}`
end

-- One per pack, in PacksConfig order.
for _, section in { { Key = "Money", Name = "Cash Pack" }, { Key = "Speed", Name = "Speed Pack" } } do
	for index in (PacksConfig :: any)[section.Key] do
		ShopGiftConfig.Items[ShopGiftConfig.PackId(section.Key, index)] = { Kind = "Pack", Name = section.Name, Section = section.Key, Index = index }
	end
end

-- The gift id of a pass tile, or nil if that pass can't be gifted.
function ShopGiftConfig.PassId(category: string, passId: string): string?
	for giftId, item in ShopGiftConfig.Items do
		if item.Kind == "Pass" and item.Category == category and item.PassId == passId then
			return giftId
		end
	end
	return nil
end

-- The button on each shop tile that opens the picker.
ShopGiftConfig.GIFT_BUTTON = "Gift"

-- Seconds between two gift requests from one player.
ShopGiftConfig.REQUEST_GAP = 1

-- The DataStore holding gifts whose recipient left before the purchase went
-- through, delivered when they next join, and the MessagingService topic
-- that tells their server to deliver now.
ShopGiftConfig.MAILBOX_STORE = "ShopGiftMailbox_v1"
ShopGiftConfig.MAILBOX_TOPIC = "ShopGiftMailbox"
-- Seconds a joining player's profile is waited for before the mailbox is left
-- for next time.
ShopGiftConfig.PROFILE_WAIT = 20

-- The picker: a side panel on the Shop's left (Main.Frames.Shop.GiftShop,
-- Studio) that grows in from its right edge. Seconds, and the scale it pops
-- from when switching to another item while open.
ShopGiftConfig.PANEL = {
	OPEN_TIME = 0.35,
	CLOSE_TIME = 0.2,
	SWITCH_SCALE = 0.92,
	-- When the panel wouldn't fit beside the Shop, the Shop shrinks and
	-- slides over this long so both fit, keeping this share of the screen's
	-- width clear at each side.
	FIT_TIME = 0.3,
	SCREEN_MARGIN = 0.015,
}

-- The picker's texts. {item}: the item's name.
ShopGiftConfig.TEXT = {
	TITLE = "Gift {item}",
	SEND = "GIFT",
	EMPTY = "Nobody else is here to gift to.",
}

-- Toasts. {item}, {player} (the other one's display name), {amount}.
ShopGiftConfig.TOASTS = {
	SENT = { Kind = "success", Text = "You gifted {item} to {player}!" },
	RECEIVED = { Kind = "success", Text = "{player} gifted you {item}!" },
	RECEIVED_PACK = { Kind = "success", Text = "{player} gifted you {amount} {unit}!" },
	ALREADY_OWNED = { Kind = "error", Text = "{player} already owns {item}." },
	NOT_HERE = { Kind = "error", Text = "That player isn't in this server." },
	NOT_AVAILABLE = { Kind = "error", Text = "Gifting isn't available for that yet." },
	-- The recipient got the pass some other way before the gift landed (the
	-- buyer gets it; if they own it too, the recipient gets its FallbackPack of Cash).
	REDIRECTED = { Kind = "info", Text = "{player} already had {item}, so it's yours instead." },
}

return ShopGiftConfig
