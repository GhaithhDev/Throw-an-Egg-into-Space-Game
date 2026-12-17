--[[
	FreeGiftsController

	Drives Main.Frames.FreeGifts (opened from HUD.Spin through PopupController's
	ToggleButton), HUD.Spin's countdown, and the Main.Frames.GiftSpin strip.

	Each tier card is matched to a FreeGiftsConfig tier by its IntervalMinutes
	attribute and filled with one RewardTemplate clone per pool entry. Spinning
	asks FreeGiftsService, which picks the reward and pays it as the strip
	lands; the strip scrolls onto the entry it picked, and the toast waits for
	it so the result isn't spoiled.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local FreeGiftsConfig = require(ReplicatedStorage.Shared.Configs.FreeGiftsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local ConfettiController = require(script.Parent.Parent.Confetti.ConfettiController)
local HideHUDController = require(script.Parent.HideHUDController)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local PopupController = require(script.Parent.PopupController)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.UIRef)

local TICK_INTERVAL = 1
local STATUS_RETRY_SECONDS = 2
local HUD_HOLD = "GiftSpin"

-- The strip: STRIP_LENGTH entries, landing on WIN_POSITION so there are always
-- a few more past the marker when it stops.
local STRIP_LENGTH = 40
local WIN_POSITION = 34
local SPIN_TWEEN_INFO = TweenInfo.new(FreeGiftsConfig.SpinSeconds, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local WIN_PULSE_INFO = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, true)
local RESULT_HOLD_SECONDS = 1.8
-- How far off-centre (as a fraction of an entry's width) the strip may stop,
-- so it doesn't land dead-centre every time.
local LANDING_JITTER = 0.35
-- Each tick plays at a slightly different pitch so a fast run of them
-- doesn't sound like one sample on repeat.
local TICK_PITCH_MIN = 0.92
local TICK_PITCH_MAX = 1.08

local FreeGiftsController = {}

local frame: Frame
local slotTemplate: Frame
local overlay: Frame
local overlayTitle: TextLabel
local strip: Frame
local itemTemplate: Frame
local hudSpin: GuiObject
local hudTimer: TextLabel
local notificationController

local cards: { [number]: Frame } = {}
-- Server time each tier unlocks at; nil until the first status lands.
local readyAt: { [number]: number } = {}
-- [tierIndex][entryIndex] = the Pet an area entry will pay.
local rolls: { [number]: { [number]: any } } = {}
local wasReady: { [number]: boolean } = {}
local statusLoaded = false
local busy = false

local function formatCountdown(totalSeconds: number): string
	totalSeconds = math.max(0, math.ceil(totalSeconds))
	local hours = totalSeconds // 3600
	local minutes = (totalSeconds % 3600) // 60
	local seconds = totalSeconds % 60
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, minutes, seconds)
	end
	return string.format("%d:%02d", minutes, seconds)
end

local function entryReward(tierIndex: number, entryIndex: number)
	return (rolls[tierIndex] or {})[entryIndex] or FreeGiftsConfig.Tiers[tierIndex].Pool[entryIndex].Reward
end

local function remainingFor(tierIndex: number): number?
	local at = readyAt[tierIndex]
	return at and math.max(0, at - Workspace:GetServerTimeNow())
end

local function fillTier(tierIndex: number)
	local card = cards[tierIndex]
	local container = card and card:FindFirstChild("Rewards")
	if not container then
		return
	end
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	local tier = FreeGiftsConfig.Tiers[tierIndex]
	for entryIndex in tier.Pool do
		local display = FreeGiftsConfig.GetSlotDisplay(entryReward(tierIndex, entryIndex))
		local slot = slotTemplate:Clone()
		slot.Name = `Entry{entryIndex}`
		slot.LayoutOrder = entryIndex
		slot.ItemImage.Image = display.Image
		slot.Amount.Text = display.Amount
		slot.Duration.Text = display.Duration
		slot.Chance.Text = FreeGiftsConfig.FormatChance(FreeGiftsConfig.GetChance(tier, entryIndex))
		slot.Chance.TextColor3 = display.Color
		slot.Splash.BackgroundColor3 = display.Color
		slot.Visible = true
		slot.Parent = container
	end
end

local function fillAllTiers()
	for tierIndex in cards do
		fillTier(tierIndex)
	end
end

-- The button carries both looks - a ReadyColor / NotReadyColor gradient on
-- Main and a matching shade under it - and exactly one of each is on.
local function styleSpinButton(card: Frame, ready: boolean, text: string)
	local spin = card:FindFirstChild("Spin")
	if not spin then
		return
	end
	local main = spin.Main
	main.ReadyColor.Enabled = ready
	main.NotReadyColor.Enabled = not ready
	spin.ReadyShade.Visible = ready
	spin.NotReadyShade.Visible = not ready
	main.TextLabel.Text = text
end

local function applyState()
	if not statusLoaded then
		return
	end

	local anyReady = false
	local soonest: number? = nil
	for tierIndex, tier in FreeGiftsConfig.Tiers do
		local remaining = remainingFor(tierIndex) or 0
		local ready = remaining <= 0
		anyReady = anyReady or ready
		if not ready and (not soonest or remaining < soonest) then
			soonest = remaining
		end

		local card = cards[tierIndex]
		if card then
			styleSpinButton(card, ready, if ready then "SPIN!" else formatCountdown(remaining))
			card.Status.Text = if ready then "Ready!" else "Next gift in"
		end

		if ready and wasReady[tierIndex] == false and notificationController then
			notificationController.Show("success", `Your {tier.IntervalMinutes} min free gift is ready!`)
		end
		wasReady[tierIndex] = ready
	end

	local notice = hudSpin:FindFirstChild("Notice")
	if notice and notice:IsA("GuiObject") then
		notice.Visible = anyReady
	end
	hudTimer.Text = if anyReady then "Ready!" else formatCountdown(soonest or 0)
end

local function refreshStatus(): boolean
	local ok, status = pcall(Net.Invoke, Net, RemoteConfig.FreeGifts.GetStatus.Name)
	if not ok or not status then
		return false
	end

	local now = Workspace:GetServerTimeNow()
	-- Rebuilt, not merged: every spin and every new area re-rolls on the server.
	table.clear(rolls)
	for tierIndex, tierStatus in status.Tiers do
		local tier = FreeGiftsConfig.Tiers[tierIndex]
		if tier then
			readyAt[tierIndex] = now + tierStatus.RemainingSeconds
			local tierRolls = {}
			for _, rolled in tierStatus.Rolled or {} do
				local entry = tier.Pool[rolled.Entry]
				if entry and rolled.Name then
					tierRolls[rolled.Entry] = {
						Type = "Pet",
						Name = rolled.Name,
					}
				end
			end
			rolls[tierIndex] = tierRolls
		end
	end

	statusLoaded = true
	fillAllTiers()
	applyState()
	return true
end

local function pickWeighted(pool: { FreeGiftsConfig.PoolEntry }): number
	local total = 0
	for _, entry in pool do
		total += entry.Weight
	end
	local roll = math.random() * total
	for entryIndex, entry in pool do
		roll -= entry.Weight
		if roll <= 0 then
			return entryIndex
		end
	end
	return #pool
end

-- Pets and anything past x2 get the bigger fanfare.
local function isRare(reward: any): boolean
	if reward.Type == "Pet" then
		return true
	end
	return (reward.Type == "MoneyBoost" or reward.Type == "PowerBoost") and (reward.Multiplier or 2) > 2
end

local function playSfx(name: string): Sound?
	return SoundController.PlayLocalSound(SoundService.SFX:FindFirstChild(name) :: Sound?)
end

local function makeStripItem(display: FreeGiftsConfig.SlotDisplay, order: number): Frame
	local item = itemTemplate:Clone()
	item.Name = `Item{order}`
	item.LayoutOrder = order
	item.ItemImage.Image = display.Image
	item.NameLabel.Text = display.Name
	item.NameLabel.TextColor3 = display.Color
	item.SubLabel.Text = display.Sub
	item.Visible = true
	item.Parent = strip
	return item
end

-- Scrolls the strip onto the reward the server already paid. The filler
-- entries are drawn from the tier's own pool at its own odds, so the strip
-- looks like the panel the player just read.
local function playStrip(tierIndex: number, wonReward: any)
	for _, child in strip:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	local pool = FreeGiftsConfig.Tiers[tierIndex].Pool
	local winner: Frame
	for position = 1, STRIP_LENGTH do
		if position == WIN_POSITION then
			winner = makeStripItem(FreeGiftsConfig.GetSlotDisplay(wonReward), position)
		else
			makeStripItem(FreeGiftsConfig.GetSlotDisplay(entryReward(tierIndex, pickWeighted(pool))), position)
		end
	end

	HideHUDController.SetHold(HUD_HOLD, true)
	overlayTitle.Text = "REWARD ???"
	strip.Position = UDim2.fromScale(0.5, 0.5)
	overlay.Visible = true
	task.wait() -- let the list layout size the entries before measuring them

	-- Strip's left edge sits on the marker, so entry n's centre is (n - 0.5)
	-- widths to its right.
	local width = winner.AbsoluteSize.X
	strip.Position = UDim2.new(0.5, -0.5 * width, 0.5, 0)
	local jitter = (math.random() * 2 - 1) * LANDING_JITTER * width
	local tween = TweenService:Create(strip, SPIN_TWEEN_INFO, {
		Position = UDim2.new(0.5, -(WIN_POSITION - 0.5) * width + jitter, 0.5, 0),
	})

	-- A tick each time a new entry crosses the marker, so they slow down with
	-- the strip. The marker sits -offset pixels from the strip's left edge.
	local entryUnderMarker = 1
	local tickConnection = RunService.RenderStepped:Connect(function()
		local entry = math.floor(-strip.Position.X.Offset / width) + 1
		if entry ~= entryUnderMarker then
			entryUnderMarker = entry
			local tickSound = playSfx("UI_Tick")
			if tickSound then
				tickSound.PlaybackSpeed = TICK_PITCH_MIN + math.random() * (TICK_PITCH_MAX - TICK_PITCH_MIN)
			end
		end
	end)

	playSfx("SpinStart")
	tween:Play()
	tween.Completed:Wait()
	tickConnection:Disconnect()

	playSfx("SpinWheelLand")
	if isRare(wonReward) then
		playSfx("RareSpin")
	end
	overlayTitle.Text = "YOU GOT!"
	local scale = Instance.new("UIScale")
	scale.Parent = winner
	TweenService:Create(scale, WIN_PULSE_INFO, { Scale = 1.2 }):Play()
	task.wait(RESULT_HOLD_SECONDS)

	overlay.Visible = false
	HideHUDController.SetHold(HUD_HOLD, false)
end

local function onSpinPressed(tierIndex: number)
	if busy or not statusLoaded or (remainingFor(tierIndex) or 1) > 0 then
		return
	end
	busy = true

	local ok, result = pcall(Net.Invoke, Net, RemoteConfig.FreeGifts.Spin.Name, tierIndex)
	if ok and result then
		-- Stopped locally right away so the button can't be pressed again
		-- while the strip plays; refreshStatus below brings the server's figure.
		readyAt[tierIndex] = Workspace:GetServerTimeNow() + FreeGiftsConfig.Tiers[tierIndex].IntervalMinutes * 60
		applyState()

		PopupController.Close(frame)
		local played, err = pcall(playStrip, tierIndex, result.Reward)
		if not played then
			warn(`FreeGiftsController: spin strip failed: {err}`)
			overlay.Visible = false
			HideHUDController.SetHold(HUD_HOLD, false)
		end
		ConfettiController.Play()
		if notificationController then
			notificationController.Show("success", `Free gift: {result.Label}!`)
		end
		refreshStatus()
		PopupController.Open(frame)
	elseif not ok then
		warn(`FreeGiftsController: spinning tier {tierIndex} failed: {result}`)
		refreshStatus()
	end

	busy = false
end

local function collectCards()
	local intervalToIndex = {}
	for tierIndex, tier in FreeGiftsConfig.Tiers do
		intervalToIndex[tier.IntervalMinutes] = tierIndex
	end

	for _, card in frame:WaitForChild("Tiers"):GetChildren() do
		if not card:IsA("Frame") then
			continue
		end
		local interval = card:GetAttribute("IntervalMinutes")
		local tierIndex = interval and intervalToIndex[interval]
		if not tierIndex then
			warn(`FreeGiftsController: {card.Name} has IntervalMinutes={tostring(interval)} with no matching tier`)
			card.Visible = false
			continue
		end
		cards[tierIndex] = card
		local spinButton = card:WaitForChild("Spin") :: GuiButton
		spinButton.Activated:Connect(function()
			onSpinPressed(tierIndex)
		end)
	end

	for tierIndex, tier in FreeGiftsConfig.Tiers do
		if not cards[tierIndex] then
			warn(`FreeGiftsController: no card for the {tier.IntervalMinutes} minute tier`)
		end
	end
end

function FreeGiftsController.Start(Controllers)
	notificationController = Controllers and Controllers.NotificationController

	frame = UIRef.Await({ "Main", "Frames", "FreeGifts" })
	slotTemplate = frame:WaitForChild("RewardTemplate")
	slotTemplate.Visible = false

	overlay = UIRef.Await({ "Main", "Frames", "GiftSpin" })
	overlay.Visible = false
	overlayTitle = overlay:WaitForChild("Title")
	strip = overlay:WaitForChild("Band"):WaitForChild("Strip")
	itemTemplate = overlay:WaitForChild("ItemTemplate")
	itemTemplate.Visible = false

	hudSpin = UIRef.Await({ "HUD", "Spin" }) :: GuiObject
	hudTimer = hudSpin:WaitForChild("Time")

	collectCards()

	-- The server re-rolls every area entry before BestArea replicates, so the
	-- slots re-ask for their status when it moves.
	PlayerDataClient.Observe("BestArea", function()
		if statusLoaded then
			refreshStatus()
		end
	end)

	task.spawn(function()
		-- GetStatus answers nil until the server has loaded the profile.
		while not refreshStatus() do
			task.wait(STATUS_RETRY_SECONDS)
		end
		while true do
			task.wait(TICK_INTERVAL)
			applyState()
		end
	end)
end

return FreeGiftsController
