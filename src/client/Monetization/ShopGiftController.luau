--!strict
--[[
	ShopGiftController

	The gift picker for the Robux shop. Each giftable shop tile has a Gift
	button (ShopController calls OpenFor with its gift id); the picker lists
	everyone else in the server with their headshot and a GIFT button.
	Pressing GIFT asks ShopGiftService, which checks they don't own it already
	and prompts the purchase; the picker closes once the server says the gift
	went through.

	The picker is a side panel on the Shop's left (Main.Frames.Shop.GiftShop,
	Studio), not a popup of its own: the Shop stays open behind it, the way a
	drawer pops out. It grows in from its right edge (its
	UIScale, ShopGiftConfig.PANEL), goes with the Shop when the Shop closes, and
	a second press on the same Gift button closes it again. When the panel
	wouldn't fit on screen beside the Shop (a narrow screen), the Shop shrinks
	and slides right while it's open (its GiftFit UIScale and Position), so the
	panel, the Shop and its side buttons all fit; it goes back as the panel
	closes. Header.Main{Title,
	X}, List (a ScrollingFrame) holding the hidden PlayerTemplate{Avatar,
	PlayerName, Send}, and Empty (shown when nobody else is here).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local ShopGiftConfig = require(ReplicatedStorage.Shared.Configs.ShopGiftConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Controllers
local PopupController = require(script.Parent.Parent.UI.PopupController)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local localPlayer = Players.LocalPlayer

local ShopGiftController = {}

type Ui = {
	Frame: Frame,
	Shop: Frame,
	Scale: UIScale,
	ShopFit: UIScale,
	Title: TextLabel,
	List: ScrollingFrame,
	Template: GuiObject,
	Empty: TextLabel,
}

local ui: Ui? = nil
local openGiftId: string? = nil
local rows = Trove.new()
local scaleTween: Tween? = nil
local fitTweens: { Tween } = {}

local function cancelFit()
	for _, tween in fitTweens do
		tween:Cancel()
	end
	table.clear(fitTweens)
end

-- The Shop's scale and position that fit the picker, the Shop and its side
-- buttons on screen at once (1 and where it rests when they already fit).
local function fitFor(current: Ui): (number, UDim2)
	local shop = current.Shop
	local resting = PopupController.restingPositions[shop] or shop.Position
	local screen = shop:FindFirstAncestorOfClass("ScreenGui")
	if not screen then
		return 1, resting
	end
	local screenWidth = screen.AbsoluteSize.X
	local width = shop.AbsoluteSize.X / math.max(current.ShopFit.Scale, 0.01)
	if width <= 0 or screenWidth <= 0 then
		return 1, resting
	end
	local margin = screenWidth * ShopGiftConfig.PANEL.SCREEN_MARGIN
	-- Extents from the Shop's middle, as shares of its width.
	local gift = current.Frame
	local left = 0.5 - gift.Position.X.Scale + gift.Size.X.Scale
	local right = 0.5
	for _, child in shop:GetChildren() do
		if child:IsA("GuiObject") and child ~= gift and child.Visible then
			right = math.max(right, child.Position.X.Scale + child.Size.X.Scale * (1 - child.AnchorPoint.X) - 0.5)
		end
	end
	local centre = shop.AbsolutePosition.X + shop.AbsoluteSize.X / 2 - screen.AbsolutePosition.X
	if centre - left * width >= margin then
		return 1, resting
	end
	local scale = math.min(1, (screenWidth - margin * 2) / ((left + right) * width))
	-- Centre the whole group: the panel, the Shop and its side buttons.
	local wanted = screenWidth / 2 + (left - right) / 2 * width * scale
	local shift = wanted - centre
	return scale, resting + UDim2.fromOffset(shift, 0)
end

local function applyFit(current: Ui, opening: boolean)
	cancelFit()
	local scale, position
	if opening then
		scale, position = fitFor(current)
	else
		scale = 1
		position = PopupController.restingPositions[current.Shop] or current.Shop.Position
	end
	local info = TweenInfo.new(ShopGiftConfig.PANEL.FIT_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local scaleTweenFit = TweenService:Create(current.ShopFit, info, { Scale = scale })
	local moveTween = TweenService:Create(current.Shop, info, { Position = position })
	table.insert(fitTweens, scaleTweenFit)
	table.insert(fitTweens, moveTween)
	scaleTweenFit:Play()
	moveTween:Play()
end

local function buttonText(button: GuiButton, text: string)
	local main = button:FindFirstChild("Main")
	local label = main and main:FindFirstChildWhichIsA("TextLabel") or button:FindFirstChildWhichIsA("TextLabel")
	if label then
		(label :: TextLabel).Text = text
	end
end

local function addRow(current: Ui, player: Player, order: number)
	local row = rows:Add(current.Template:Clone())
	row.Name = `Player_{player.UserId}`
	row.LayoutOrder = order
	row.Visible = true
	local nameLabel = row:FindFirstChild("PlayerName", true)
	if nameLabel and nameLabel:IsA("TextLabel") then
		nameLabel.Text = player.DisplayName
	end
	local avatar = row:FindFirstChild("Avatar", true)
	if avatar and avatar:IsA("ImageLabel") then
		task.spawn(function()
			local ok, image = pcall(Players.GetUserThumbnailAsync, Players, player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
			if ok and avatar.Parent then
				avatar.Image = image
			end
		end)
	end
	local send = row:FindFirstChild("Send", true)
	if send and send:IsA("GuiButton") then
		buttonText(send, ShopGiftConfig.TEXT.SEND)
		send.Activated:Connect(function()
			if openGiftId then
				Net:RemoteEvent(RemoteConfig.ShopGift.Send.Name):FireServer(openGiftId, player.UserId)
			end
		end)
	end
	row.Parent = current.List
end

local function refresh()
	local current = ui
	local giftId = openGiftId
	if not (current and giftId) then
		return
	end
	rows:Clean()
	local count = 0
	for _, player in Players:GetPlayers() do
		if player ~= localPlayer then
			count += 1
			addRow(current, player, count)
		end
	end
	current.Empty.Text = ShopGiftConfig.TEXT.EMPTY
	current.Empty.Visible = count == 0
end

local function playSound(name: string)
	local sfx = SoundService:FindFirstChild("SFX")
	local sound = sfx and sfx:FindFirstChild(name)
	if sound then
		SoundController.PlayLocalSound(sound)
	end
end

local function tweenScale(current: Ui, target: number, time: number, direction: Enum.EasingDirection): Tween
	if scaleTween then
		scaleTween:Cancel()
	end
	local tween = TweenService:Create(current.Scale, TweenInfo.new(time, Enum.EasingStyle.Back, direction), { Scale = target })
	scaleTween = tween
	tween:Play()
	return tween
end

-- Hides the panel at once, without the shrink (the Shop closing takes it
-- along). `keepFit` leaves the Shop's way back running (the panel's own close).
local function hideNow(current: Ui, keepFit: boolean?)
	if scaleTween then
		scaleTween:Cancel()
		scaleTween = nil
	end
	openGiftId = nil
	current.Frame.Visible = false
	current.Scale.Scale = 1
	if not keepFit then
		-- The Shop's own open and close place it; only its size is put back.
		cancelFit()
		current.ShopFit.Scale = 1
	end
	rows:Clean()
end

function ShopGiftController.Close()
	local current = ui
	if not (current and current.Frame.Visible and openGiftId) then
		return
	end
	openGiftId = nil
	playSound("PopupClose")
	if current.Shop.Visible then
		applyFit(current, false)
	end
	local tween = tweenScale(current, 0, ShopGiftConfig.PANEL.CLOSE_TIME, Enum.EasingDirection.In)
	tween.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed and openGiftId == nil then
			hideNow(current, true)
		end
	end)
end

-- Opens the picker for a gift id from ShopGiftConfig.Items, beside the Shop.
-- Pressing the same item's Gift button again closes it.
function ShopGiftController.OpenFor(giftId: string)
	local current = ui
	local item = ShopGiftConfig.Items[giftId]
	if not (current and item) then
		return
	end
	if openGiftId == giftId and current.Frame.Visible then
		ShopGiftController.Close()
		return
	end
	local wasOpen = openGiftId ~= nil and current.Frame.Visible
	openGiftId = giftId
	current.Title.Text = TextTemplate.Fill(ShopGiftConfig.TEXT.TITLE, { item = item.Name })
	refresh()
	if wasOpen then
		-- Switching items: a small pop instead of growing in again.
		current.Scale.Scale = ShopGiftConfig.PANEL.SWITCH_SCALE
	else
		current.Scale.Scale = 0
		current.Frame.Visible = true
		applyFit(current, true)
	end
	playSound("PopupOpen")
	tweenScale(current, 1, ShopGiftConfig.PANEL.OPEN_TIME, Enum.EasingDirection.Out)
end

local function hook(frame: Instance)
	local shop = frame.Parent :: Frame
	local headerMain = frame:WaitForChild("Header"):WaitForChild("Main")
	local list = frame:WaitForChild("List") :: ScrollingFrame
	local template = list:WaitForChild("PlayerTemplate") :: GuiObject
	template.Visible = false
	local scale = frame:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Parent = frame
	local shopFit = shop:FindFirstChild("GiftFit") :: UIScale?
	if not shopFit then
		local newFit = Instance.new("UIScale")
		newFit.Name = "GiftFit"
		newFit.Parent = shop
		shopFit = newFit
	end
	local current: Ui = {
		Frame = frame :: Frame,
		Shop = shop,
		Scale = scale,
		ShopFit = shopFit :: UIScale,
		Title = headerMain:WaitForChild("Title") :: TextLabel,
		List = list,
		Template = template,
		Empty = frame:WaitForChild("Empty") :: TextLabel,
	}
	ui = current
	hideNow(current)
	;(headerMain:WaitForChild("X") :: GuiButton).Activated:Connect(ShopGiftController.Close)
	-- The Shop closing (its X, its icon, another panel opening) takes the picker
	-- with it; it starts closed the next time the Shop opens.
	shop:GetPropertyChangedSignal("Visible"):Connect(function()
		if not shop.Visible then
			hideNow(current)
		end
	end)
end

function ShopGiftController.Start()
	UIRef.OnReady({ "Main", "Frames", "Shop", "GiftShop" }, hook)
	-- Someone joining or leaving while it's open.
	Players.PlayerAdded:Connect(refresh)
	Players.PlayerRemoving:Connect(function()
		task.defer(refresh)
	end)
	Net:Connect(RemoteConfig.ShopGift.Sent.Name, function()
		ShopGiftController.Close()
	end)
end

return ShopGiftController
