--[[
	NewItemPopupController

	The "Treadmill Upgrade! / Base Upgrade! / New Trail! / New Aura!"
	popup that slides down from the top of the screen when a Cash gain makes
	the next thing a feature sells affordable. AffordabilityService decides
	when (a cash change, tutorial done) and fires Affordability.NewAffordable
	(key, id); this queues them and shows one at a time in
	Main.Frames.NewItemPopup (authored hidden in StarterGui, refilled for each
	one) - in NewItemPopupConfig.ORDER (treadmill, base, trail, aura)
	when several are waiting. NewItemPopupItems
	fills it in, and its button takes the player to where they buy the item
	(an upgrade buys it; a trail or aura opens its panel).

	A popup leaves when its Timer bar runs out, on its X, on Buy, or as soon as
	it's stale: the key's Affordable<key> attribute moved off its id (bought,
	something better became affordable, or the Cash got spent). It waits for,
	and is cut short by, anything holding the HUD hidden - an open panel, the
	tutorial.

	The frame rests where it's authored; it slides down from above the screen
	to there and back up. PopupController captures its resting position like
	every Main.Frames panel but never opens it - it has no CloseButton or
	ToggleButton link.

	What this reads from the frame:
	  Header.Main.Title      the kind's header ("New Trail!")
	  Header.Main.X          closes it
	  Body.Subtitle          "You can now buy" / "You can now upgrade to"
	  Body.ItemName          the item's name
	  Body.Price             its Cash cost
	  Body.StatPill.Stat     what it gives ("+3 Animal Slots", "x2 Speed Boost")
	  Body.IconCard.Icon     the item's image, or -
	  Body.IconCard.Preview  a ViewportFrame showing its model
	  Body.Buy               the raised button that upgrades / opens the panel
	  Body.Timer.Fill        shrinks from full width over SHOW_TIME
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

--//Configs
local AffordabilityConfig = require(ReplicatedStorage.Shared.Configs.AffordabilityConfig)
local NewItemPopupConfig = require(ReplicatedStorage.Shared.Configs.NewItemPopupConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local ViewportPreview = require(ReplicatedStorage.Shared.Packages.ViewportPreview)

--//Controllers
local HideHUDController = require(script.Parent.HideHUDController)
local NewItemPopupItems = require(script.Parent.NewItemPopupItems)
local RaisedButton = require(script.Parent.RaisedButton)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.UIRef)

local LocalPlayer = Players.LocalPlayer

type Entry = { Key: string, Id: string }

local NewItemPopupController = {}

local queue: { Entry } = {}
local running = false

-- Main.Frames.NewItemPopup and where it rests, resolved in Start.
local popup: Frame
local shownPosition: UDim2

-- The entry on screen, and whether its X / button has been pressed.
local current: { Entry: Entry, Closed: boolean }? = nil

local function IsStale(entry: Entry): boolean
	return LocalPlayer:GetAttribute(AffordabilityConfig.AttributeName(entry.Key)) ~= entry.Id
end

local function IsBlocked(): boolean
	return HideHUDController.IsHidden()
end

-- Yields until the HUD has been up for HUD_SETTLE_TIME - always at least that
-- long, which also lets every popup one Cash change fires arrive (and sort
-- into ORDER) before the first is taken.
local function WaitForHud()
	local upSince = if IsBlocked() then nil else os.clock()
	while not upSince or os.clock() - upSince < NewItemPopupConfig.HUD_SETTLE_TIME do
		task.wait(NewItemPopupConfig.WAIT_FOR_HUD_INTERVAL)
		if IsBlocked() then
			upSince = nil
		elseif not upSince then
			upSince = os.clock()
		end
	end
end

local function SetText(path: { string }, text: string)
	local label: Instance? = popup
	for _, name in path do
		label = label and label:FindFirstChild(name)
	end
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

-- Drops the last item's model and camera.
local function ClearPreview(preview: ViewportFrame)
	for _, child in preview:GetChildren() do
		if child:IsA("Model") or child:IsA("Camera") then
			child:Destroy()
		end
	end
end

local function FillPicture(card: Instance, item: NewItemPopupItems.Item)
	local icon = card:FindFirstChild("Icon")
	local preview = card:FindFirstChild("Preview")
	local hasImage = item.Image ~= nil and icon ~= nil and icon:IsA("ImageLabel")
	if hasImage then
		(icon :: ImageLabel).Image = item.Image :: string
	end
	if icon and icon:IsA("GuiObject") then
		icon.Visible = hasImage
	end
	if preview and preview:IsA("ViewportFrame") then
		ClearPreview(preview)
		preview.Visible = not hasImage and item.Model ~= nil
		if preview.Visible then
			ViewportPreview.Show(preview, item.Model :: Model)
		end
	end
end

local function Fill(entry: Entry, item: NewItemPopupItems.Item)
	local kind = NewItemPopupConfig.Kinds[entry.Key]
	SetText({ "Header", "Main", "Title" }, kind.Header)
	SetText({ "Body", "Subtitle" }, kind.Subtitle)
	SetText({ "Body", "ItemName" }, item.Name)
	SetText({ "Body", "Price" }, `${NumberFormat.Format(item.Price)}`)
	SetText({ "Body", "StatPill", "Stat" }, item.Stat)
	FillPicture(popup.Body.IconCard, item)

	local buy = popup.Body.Buy :: GuiButton
	RaisedButton.SetText(buy, kind.Button)
	RaisedButton.SetReady(buy, true)
end

local function PlaySound()
	local sfx = SoundService:FindFirstChild("SFX")
	local sound = sfx and sfx:FindFirstChild(NewItemPopupConfig.SOUND)
	if sound and sound:IsA("Sound") then
		SoundController.PlayLocalSound(sound)
	end
end

-- Slides the popup down from above the screen to where it rests. Returns the
-- position it hides at.
local function SlideIn(): UDim2
	popup.Position = shownPosition
	local hidden = shownPosition - UDim2.fromOffset(0, popup.AbsolutePosition.Y + popup.AbsoluteSize.Y * NewItemPopupConfig.OFFSCREEN_HEIGHTS)
	popup.Position = hidden
	popup.Visible = true
	TweenService:Create(popup, NewItemPopupConfig.SLIDE_IN, { Position = shownPosition }):Play()
	PlaySound()
	return hidden
end

local function SlideOut(hidden: UDim2)
	local tween = TweenService:Create(popup, NewItemPopupConfig.SLIDE_OUT, { Position = hidden })
	tween:Play()
	tween.Completed:Wait()
	popup.Visible = false
end

-- Refills the Timer bar, drains it and yields until the popup should go:
-- time's up, X or the button pressed, it went stale, or the HUD got hidden.
local function WaitToClose(entry: Entry)
	local fill = popup.Body.Timer.Fill :: Frame
	fill.Size = UDim2.fromScale(1, fill.Size.Y.Scale)
	local drain = TweenService:Create(fill, TweenInfo.new(NewItemPopupConfig.SHOW_TIME, Enum.EasingStyle.Linear), {
		Size = UDim2.fromScale(0, fill.Size.Y.Scale),
	})
	drain:Play()
	local deadline = os.clock() + NewItemPopupConfig.SHOW_TIME
	while os.clock() < deadline and current and not current.Closed and not IsStale(entry) and not IsBlocked() do
		task.wait()
	end
	drain:Cancel()
end

local function Show(entry: Entry)
	local item = NewItemPopupItems.Describe(entry.Key, entry.Id)
	if not item or not NewItemPopupConfig.Kinds[entry.Key] then
		return
	end

	Fill(entry, item)
	current = { Entry = entry, Closed = false }
	local hidden = SlideIn()
	WaitToClose(entry)
	SlideOut(hidden)
	current = nil
end

local function OnClose()
	if current then
		current.Closed = true
	end
end

-- The button takes the player to where they buy the item, and the popup goes.
local function OnOpen()
	if current and not current.Closed then
		current.Closed = true
		task.spawn(NewItemPopupItems.Open, current.Entry.Key, current.Entry.Id)
	end
end

-- Entries that went stale while waiting (bought, or replaced by a better one
-- in the meantime) are dropped when their turn comes.
local function RunQueue()
	running = true
	while #queue > 0 do
		WaitForHud()
		local entry = table.remove(queue, 1)
		if entry and not IsStale(entry) then
			Show(entry)
		end
	end
	running = false
end

local function Rank(key: string): number
	return table.find(NewItemPopupConfig.ORDER, key) or math.huge
end

-- Where `key` goes in the waiting queue: after everything ranked at or above it.
local function QueueSlot(key: string): number
	local rank = Rank(key)
	for index, waiting in queue do
		if Rank(waiting.Key) > rank then
			return index
		end
	end
	return #queue + 1
end

-- A newer target for a key replaces the one still waiting, so a big Cash jump
-- shows each feature once, at its latest item.
local function Enqueue(key: string, id: string)
	for index, waiting in queue do
		if waiting.Key == key then
			table.remove(queue, index)
			break
		end
	end
	table.insert(queue, QueueSlot(key), { Key = key, Id = id })
	if not running then
		task.spawn(RunQueue)
	end
end

function NewItemPopupController.Start()
	popup = UIRef.Await({ "Main", "Frames", "NewItemPopup" }) :: Frame
	shownPosition = popup.Position
	popup.Visible = false
	popup.Header.Main.X.Activated:Connect(OnClose)
	popup.Body.Buy.Activated:Connect(OnOpen)

	Net:Connect(RemoteConfig.Affordability.NewAffordable.Name, Enqueue)
end

return NewItemPopupController
