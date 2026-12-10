--[[
	DailyRewardsController

	Drives Main.Frames.DailyRewards: fills each day card from
	DailyRewardsConfig, colours its button from the server's streak state
	(CLAIMED / CLAIM / LOCKED), runs the header countdown, and sends claims.
	A claimed card is covered by its ClaimedOverlay (RewardClaimedOverlay).
	Opened from the HUD's Daily icon (HUD.DailyRewards.Button), registered
	with PopupController; its Notice badge shows while a reward is claimable.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local DailyRewardsConfig = require(ReplicatedStorage.Shared.Configs.DailyRewardsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local PlayerProgress = require(ReplicatedStorage.Shared.Modules.PlayerProgress)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local UIRef = require(script.Parent.UIRef)
local RewardClaimedOverlay = require(script.Parent.RewardClaimedOverlay)


local CLAIMED_COLOR = Color3.fromRGB(30, 130, 40)
local CLAIM_COLOR = Color3.fromRGB(46, 190, 60)
local LOCKED_COLOR = Color3.fromRGB(220, 40, 40)
local COUNTDOWN_INTERVAL = 1
local BEST_AREA_KEY = "BestArea"
-- Grace before complaining about a day with no card, so a Studio frame that is
-- still replicating isn't reported as missing.
local MISSING_CARD_WARN_DELAY = 10

local DailyRewardsController = {}

local frame: Frame
local timerLabel: TextLabel
local notice: GuiObject? = nil
local playerData: Instance
local cards: { [number]: Frame } = {}

-- The concrete egg / pet the server has already decided each area day will
-- pay, by day. Cash / Speed days never appear here: they stay scaled and are
-- re-resolved from PlayerProgress on every refill.
local rolledRewards: { [number]: DailyRewardsConfig.DailyReward } = {}
-- Cards paint only once those rolls have landed, so one can never flash a
-- placeholder before showing what it will actually pay.
local rollsReady = false
local fillCards: () -> ()

local lastStatus
local lastStatusAt = 0
local claiming = false

local function formatCountdown(totalSeconds: number): string
	totalSeconds = math.max(0, math.floor(totalSeconds))
	local hours = totalSeconds // 3600
	local minutes = (totalSeconds % 3600) // 60
	local seconds = totalSeconds % 60
	return string.format("%02d:%02d:%02d", hours, minutes, seconds)
end

local function secondsUntilClaim(): number
	if not lastStatus or lastStatus.CanClaim then
		return 0
	end
	return lastStatus.SecondsUntilClaim - (os.clock() - lastStatusAt)
end

local function updateTimer()
	if not lastStatus or lastStatus.CanClaim then
		timerLabel.Visible = false
		return
	end
	timerLabel.Visible = true
	timerLabel.Text = `Next reward in {formatCountdown(secondsUntilClaim())}`
end

-- The raised button carries both looks (ReadyColor / NotReadyColor on Main and
-- a matching shade under it), exactly one of each on; the flat one is recoloured.
local function styleClaim(claim: Frame, text: string, ready: boolean, flatColor: Color3)
	local button = claim:FindFirstChild("ClaimButton")
	local main = button and button:FindFirstChild("Main")
	if main then
		main.TextLabel.Text = text
		main.ReadyColor.Enabled = ready
		main.NotReadyColor.Enabled = not ready
		button.ReadyShade.Visible = ready
		button.NotReadyShade.Visible = not ready
	else
		claim.TextLabel.Text = text
		claim.BackgroundColor3 = flatColor
	end
end

local function applyStatus()
	for day, card in cards do
		RewardClaimedOverlay.Set(card, lastStatus ~= nil and day <= lastStatus.ClaimedCount)
		local claim = card.Claim
		if not lastStatus then
			styleClaim(claim, "...", false, LOCKED_COLOR)
		elseif day <= lastStatus.ClaimedCount then
			styleClaim(claim, "CLAIMED", false, CLAIMED_COLOR)
		elseif day == lastStatus.Day then
			styleClaim(claim, "CLAIM", true, CLAIM_COLOR)
		else
			styleClaim(claim, "LOCKED", false, LOCKED_COLOR)
		end
	end

	if notice then
		notice.Visible = lastStatus ~= nil and lastStatus.CanClaim
	end
	updateTimer()
end

local function refreshStatus()
	local status = Net:Invoke(RemoteConfig.DailyRewards.GetStatus.Name)
	if not status then
		return
	end
	lastStatus = status
	lastStatusAt = os.clock()

	-- Rebuilt, not merged: the server re-rolls every unclaimed day when the
	-- player reaches a new area, so a stale entry must not survive.
	table.clear(rolledRewards)
	for _, entry in status.RolledDays or {} do
		local reward = DailyRewardsConfig.Rewards[entry.Day]
		if reward and entry.Name then
			rolledRewards[entry.Day] = {
				Type = if reward.Type == "AreaPet" then "Pet" else "Egg",
				Name = entry.Name,
			}
		end
	end
	rollsReady = true
	fillCards()

	applyStatus()
end

local function onClaimPressed(day: number, confettiController)
	if claiming or not lastStatus or not lastStatus.CanClaim or day ~= lastStatus.Day then
		return
	end
	claiming = true
	-- Cleared through a pcall: a throwing Invoke used to leave the latch set,
	-- silently refusing every later claim for the rest of the session.
	local ok, success = pcall(Net.Invoke, Net, RemoteConfig.DailyRewards.Claim.Name, day)
	claiming = false
	if not ok then
		warn(`DailyRewardsController: claiming day {day} failed: {success}`)
	elseif success and confettiController then
		confettiController.Play()
	end
	refreshStatus()
end

-- Cash / Speed days show what they'd pay right now, so cards are refilled
-- whenever the published PlayerProgress changes. The area days are fixed for
-- the session by then - the server's roll wins over the config entry.
local function fillCard(card: Frame, day: number, progress: PlayerProgress.Progress)
	local reward = rolledRewards[day] or DailyRewardsConfig.Rewards[day]
	if not reward then
		card.Visible = false
		return
	end
	local image, label = DailyRewardsConfig.GetDisplay(DailyRewardsConfig.Resolve(reward, progress))
	card.ItemImage.Image = image
	card.ItemName.Text = label
	card.DayLabel.Text = `DAY {day}`
end

function fillCards()
	if not rollsReady or not playerData then
		return
	end
	local progress = PlayerProgress.Read(playerData)
	for day, card in cards do
		-- Isolated: one malformed card must not abort the loop and leave the
		-- rest showing their Studio placeholder art.
		local ok, err = pcall(fillCard, card, day, progress)
		if not ok then
			warn(`DailyRewardsController: couldn't fill {card.Name}: {err}`)
		end
	end
end

-- Cards are matched to days by their Day attribute so the Studio frame and the
-- config can be reordered independently.
local function registerCard(card: Instance, confettiController)
	if not card:IsA("Frame") then
		return
	end
	local day = card:GetAttribute("Day")
	if not day then
		warn(`DailyRewardsController: {card.Name} has no Day attribute - it will never be filled`)
		return
	end
	if cards[day] then
		return
	end
	cards[day] = card

	local claim = card:FindFirstChild("Claim")
	local button = claim and claim:FindFirstChild("ClaimButton")
	if button and button:IsA("GuiButton") then
		button.Activated:Connect(function()
			onClaimPressed(day, confettiController)
		end)
	else
		warn(`DailyRewardsController: {card.Name} has no Claim.ClaimButton`)
	end

	-- A card that arrived after the first pass has to catch up on its own.
	if rollsReady then
		fillCards()
		applyStatus()
	end
end

-- Ticks the header countdown whether or not the frame is open, so it never
-- shows a stale value on open, and re-asks the server once it reaches zero
-- so the CLAIM button and icon badge flip over on their own.
local function startCountdownLoop()
	task.spawn(function()
		while true do
			task.wait(COUNTDOWN_INTERVAL)
			if not lastStatus or lastStatus.CanClaim then
				continue
			end
			if secondsUntilClaim() <= 0 then
				refreshStatus()
			else
				updateTimer()
			end
		end
	end)
end

local function autoOpenIfReady(popupController)
	if not DailyRewardsConfig.AutoOpenOnJoin or not popupController then
		return
	end
	task.delay(DailyRewardsConfig.AutoOpenDelaySeconds, function()
		-- Read, don't wait: a 10s WaitForChild here made "still replicating" look
		-- identical to "tutorial not finished", so a slow join silently lost the
		-- auto-open. If the value genuinely isn't here yet, neither is the status
		-- below, and not auto-opening is the right answer either way.
		if PlayerDataClient.Get("TutorialCompleted") ~= true then
			return
		end
		if not lastStatus or not lastStatus.CanClaim then
			return
		end
		-- Waits its turn behind a panel already up (e.g. OfflineEarnings on join)
		-- rather than giving up the session's auto-open.
		local function anotherPopupIsOpen()
			for otherFrame in popupController.restingPositions do
				if otherFrame.Visible then
					return true
				end
			end
			return false
		end
		while anotherPopupIsOpen() do
			if frame.Visible then
				return -- opened by hand in the meantime
			end
			task.wait(0.5)
		end
		if not lastStatus.CanClaim then
			return
		end
		popupController.Open(frame)
	end)
end

-- The CLAIM button of the day that can be claimed right now, or nil while none can -
-- what the tutorial's DailyReward step spotlights.
function DailyRewardsController.GetClaimButton(): GuiButton?
	local card = lastStatus and lastStatus.CanClaim and cards[lastStatus.Day]
	local claim = card and card:FindFirstChild("Claim")
	local button = claim and claim:FindFirstChild("ClaimButton")
	return if button and button:IsA("GuiButton") then button else nil
end

function DailyRewardsController.Start(Controllers)
	frame = UIRef.Await({ "Main", "Frames", "DailyRewards" })
	-- The raised header keeps Timer and X inside its Main; the flat one held them
	-- directly. Whichever arrives first says which this is.
	local header = frame:WaitForChild("Header")
	local headerContent = header
	while not (header:FindFirstChild("Main") or header:FindFirstChild("Timer")) do
		header.ChildAdded:Wait()
	end
	if header:FindFirstChild("Main") then
		headerContent = header.Main
	end
	timerLabel = headerContent:WaitForChild("Timer")
	local closeButton = headerContent:WaitForChild("X")

	local hudIcon = UIRef.Await({ "HUD", "DailyRewards" })
	notice = hudIcon:FindFirstChild("Notice") :: GuiObject?
	Controllers.PopupController.Register(frame, closeButton, hudIcon:WaitForChild("Button") :: GuiButton, true)
	applyStatus()

	local confettiController = Controllers and Controllers.ConfettiController

	-- Main is hand-built in Studio and replicates in pieces, so a card can land
	-- after this first pass. Without ChildAdded it would keep its placeholder
	-- image and name for the rest of the session - the very thing the cards are
	-- meant to stop doing.
	local days = frame:WaitForChild("Days")
	for _, card in days:GetChildren() do
		registerCard(card, confettiController)
	end
	days.ChildAdded:Connect(function(card)
		registerCard(card, confettiController)
	end)
	registerCard(frame:WaitForChild("Day7"), confettiController)

	-- Delayed, because a card that is still replicating is not a missing card.
	task.delay(MISSING_CARD_WARN_DELAY, function()
		for day in DailyRewardsConfig.Rewards do
			if not cards[day] then
				warn(`DailyRewardsController: no card for day {day}`)
			end
		end
	end)

	playerData = PlayerDataClient.AwaitFolder()
	-- Fires immediately on connect, but fillCards is a no-op until the server's
	-- rolls land, so no card paints a placeholder first.
	PlayerProgress.OnChanged(playerData, fillCards)
	applyStatus()

	-- The server is the only writer of these two fields, so re-deriving state
	-- whenever they replicate keeps the cards current before the frame is ever
	-- opened - nothing has to be fetched on open. BestArea is in there because
	-- reaching a new area makes the server re-roll every unclaimed day.
	for _, key in { "DailyRewardStreak", "DailyRewardLastClaimAt", BEST_AREA_KEY } do
		playerData:WaitForChild(key).Changed:Connect(refreshStatus)
	end

	refreshStatus()
	startCountdownLoop()
	autoOpenIfReady(Controllers and Controllers.PopupController)
end

return DailyRewardsController
