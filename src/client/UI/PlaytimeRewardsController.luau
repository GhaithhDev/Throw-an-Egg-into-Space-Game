--[[
	PlaytimeRewardsController

	Drives Main.Frames.PlaytimeRewards: fills each tier card from
	PlaytimeRewardsConfig, counts the session locally from the server's
	PlaytimeSessionStartedAt, and flips cards between locked / ready / claimed
	(a claimed card is covered by its ClaimedOverlay, RewardClaimedOverlay).
	Opened from the HUD.LeftIcons.Playtime button registered with
	PopupController. The button's label counts down to the next tier and reads
	CLAIM! while one is claimable, and its Notice badge shows how many are.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local PlaytimeRewardsConfig = require(ReplicatedStorage.Shared.Configs.PlaytimeRewardsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Configs.ZoneConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local PlayerProgress = require(ReplicatedStorage.Shared.Modules.PlayerProgress)
local UIRef = require(script.Parent.UIRef)
local RewardClaimedOverlay = require(script.Parent.RewardClaimedOverlay)
local NoticeCount = require(script.Parent.NoticeCount)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local ZoneController = require(script.Parent.Parent.Zones.ZoneController)

local ICON_IMAGE = "rbxassetid://106702715360422"
local STARTED_AT_KEY = "PlaytimeSessionStartedAt"
local BEST_AREA_KEY = "BestArea"
local TICK_INTERVAL = 1
-- Grace before complaining about a tier with no card, so a Studio frame that is
-- still replicating isn't reported as missing.
local MISSING_CARD_WARN_DELAY = 10

local READY_COLOR = Color3.new(0.180392, 0.745098, 0.235294)
local IDLE_COLOR = Color3.new(0.38, 0.38, 0.40)
local READY_STROKE = Color3.new(1, 1, 1)
local IDLE_STROKE = Color3.new(0, 0, 0)
local READY_STROKE_THICKNESS = 4
local IDLE_STROKE_THICKNESS = 3
local LOCKED_IMAGE_TINT = Color3.new(0.72, 0.72, 0.72)
local WHITE = Color3.new(1, 1, 1)

local PlaytimeRewardsController = {}

local frame: Frame
local timerLabel: TextLabel
local progressFill: Frame
local progressLabel: TextLabel
local icon: any = nil
local iconLabel: TextLabel? = nil
local iconNotice: ImageLabel? = nil
local notificationController
local playerData: Instance
local cards: { [number]: Frame } = {}
local minutesToIndex: { [number]: number } = {}

local noticeCount = 0

local popupController
local lastStatus
local notifiedReady: { [number]: boolean } = {}
-- Set when a tier becomes ready, cleared once the frame opens (by us or the
-- player) or nothing is claimable any more. Kept pending rather than dropped
-- while the tutorial runs or another panel is up, so it opens once it can.
local autoOpenPending = false
local claiming = false

-- The concrete egg / pet the server has already decided each area tier will
-- pay, by tier index. Cash / Speed tiers never appear here: they stay scaled
-- and are re-resolved from PlayerProgress on every refill.
local rolledRewards: { [number]: PlaytimeRewardsConfig.PlaytimeReward } = {}
-- Cards paint only once those rolls have landed, so one can never flash a
-- placeholder before showing what it will actually pay.
local rollsReady = false
local fillCards: () -> ()

local function formatClock(totalSeconds: number): string
	totalSeconds = math.max(0, math.floor(totalSeconds))
	return string.format("%02d:%02d:%02d", totalSeconds // 3600, (totalSeconds % 3600) // 60, totalSeconds % 60)
end

local function formatCountdown(totalSeconds: number): string
	totalSeconds = math.max(0, math.ceil(totalSeconds))
	local hours = totalSeconds // 3600
	local minutes = (totalSeconds % 3600) // 60
	local seconds = totalSeconds % 60
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, minutes, seconds)
	end
	return string.format("%02d:%02d", minutes, seconds)
end

local function elapsedSeconds(): number
	if not lastStatus then
		return 0
	end
	return Workspace:GetServerTimeNow() - lastStatus.StartedAt
end

local function tierState(tierIndex: number, elapsed: number): "claimed" | "ready" | "locked"
	if lastStatus.Claimed[tierIndex] then
		return "claimed"
	end
	if elapsed >= PlaytimeRewardsConfig.Tiers[tierIndex].Minutes * 60 then
		return "ready"
	end
	return "locked"
end

local function nextLockedTierIndex(elapsed: number): number?
	for tierIndex, tier in PlaytimeRewardsConfig.Tiers do
		if elapsed < tier.Minutes * 60 then
			return tierIndex
		end
	end
	return nil
end

-- What tier `tierIndex` will actually pay: the server's up-front roll for the
-- area tiers, the config entry (still progress-scaled) for everything else.
local function rewardForTier(tierIndex: number): PlaytimeRewardsConfig.PlaytimeReward
	return rolledRewards[tierIndex] or PlaytimeRewardsConfig.Tiers[tierIndex].Reward
end

local function styleCard(card: Frame, ready: boolean, dimmed: boolean, text: string)
	local claim = card.Claim
	local claimButton = claim:FindFirstChild("ClaimButton")
	local main = claimButton and claimButton:FindFirstChild("Main")
	if main then
		-- Raised button: both looks are authored on it (ReadyColor / NotReadyColor
		-- on Main and a matching shade under it), exactly one of each on. Its
		-- strokes are scaled, so only the card's colour changes, not thickness.
		main.TextLabel.Text = text
		main.ReadyColor.Enabled = ready
		main.NotReadyColor.Enabled = not ready
		claimButton.ReadyShade.Visible = ready
		claimButton.NotReadyShade.Visible = not ready
		card.UIStroke.Color = ready and READY_STROKE or IDLE_STROKE
	else
		claim.BackgroundColor3 = ready and READY_COLOR or IDLE_COLOR
		claim.TextLabel.Text = text
		for _, stroke in { card.UIStroke, claim.UIStroke } do
			stroke.Color = ready and READY_STROKE or IDLE_STROKE
			stroke.Thickness = ready and READY_STROKE_THICKNESS or IDLE_STROKE_THICKNESS
		end
	end
	card.LockedOverlay.Visible = dimmed
	card.ItemImage.ImageColor3 = dimmed and LOCKED_IMAGE_TINT or WHITE
end

local function setNotice(readyCount: number)
	if not iconNotice or readyCount == noticeCount then
		return
	end
	noticeCount = readyCount
	NoticeCount.Set(iconNotice, readyCount)
end

local function setIconLabel(text: string)
	if iconLabel then
		iconLabel.Text = text
	end
end

local function applyStatus()
	if not lastStatus then
		timerLabel.Text = `Time played  {formatClock(0)}`
		progressFill.Size = UDim2.fromScale(0, 1)
		progressLabel.Text = "Next reward in --:--"
		for _, card in cards do
			RewardClaimedOverlay.Set(card, false)
			styleCard(card, false, true, "LOCKED")
		end
		setNotice(0)
		setIconLabel("--:--")
		return
	end

	local elapsed = elapsedSeconds()
	timerLabel.Text = `Time played  {formatClock(elapsed)}`

	local nextLocked = nextLockedTierIndex(elapsed)
	local readyCount = 0
	local allClaimed = true
	for tierIndex, card in cards do
		local tier = PlaytimeRewardsConfig.Tiers[tierIndex]
		local state = tierState(tierIndex, elapsed)
		RewardClaimedOverlay.Set(card, state == "claimed")
		if state == "ready" then
			readyCount += 1
			allClaimed = false
			styleCard(card, true, false, "CLAIM")
			if not notifiedReady[tierIndex] and notificationController then
				notifiedReady[tierIndex] = true
				autoOpenPending = true
				local progress = PlayerProgress.Read(PlayerDataClient.AwaitFolder())
				local _, label =
					PlaytimeRewardsConfig.GetDisplay(PlaytimeRewardsConfig.Resolve(rewardForTier(tierIndex), progress))
				notificationController.Show("success", `Playtime reward ready: {label}!`)
			end
		elseif state == "claimed" then
			styleCard(card, false, false, "CLAIMED")
		else
			allClaimed = false
			styleCard(card, false, tierIndex ~= nextLocked, formatCountdown(tier.Minutes * 60 - elapsed))
		end
	end

	if nextLocked then
		local previous = PlaytimeRewardsConfig.Tiers[nextLocked - 1]
		local from = previous and previous.Minutes * 60 or 0
		local target = PlaytimeRewardsConfig.Tiers[nextLocked].Minutes * 60
		progressFill.Size = UDim2.fromScale(math.clamp((elapsed - from) / (target - from), 0, 1), 1)
		progressLabel.Text = `Next reward in {formatCountdown(target - elapsed)}`
	else
		progressFill.Size = UDim2.fromScale(1, 1)
		progressLabel.Text = allClaimed and "All rewards claimed!" or "All rewards unlocked!"
	end

	local anyReady = readyCount > 0
	if anyReady then
		setIconLabel("CLAIM!")
	elseif nextLocked then
		setIconLabel(formatCountdown(PlaytimeRewardsConfig.Tiers[nextLocked].Minutes * 60 - elapsed))
	else
		setIconLabel("Rewards")
	end
	setNotice(readyCount)
	if not anyReady then
		autoOpenPending = false
	end
end

-- Same gates as the daily rewards auto-open: never during the tutorial, and
-- never over another open panel. Also only in the Bases area, so it never
-- blurs the screen mid-climb or mid-steal.
local function tryAutoOpen()
	if not autoOpenPending or not popupController then
		return
	end
	if frame.Visible then
		autoOpenPending = false
		return
	end
	if PlayerDataClient.Get("TutorialCompleted") ~= true then
		return
	end
	if ZoneController.GetZone() ~= ZoneConfig.Zones.Bases then
		return
	end
	for otherFrame in popupController.restingPositions do
		if otherFrame.Visible then
			return
		end
	end
	autoOpenPending = false
	popupController.Open(frame)
end

local function refreshStatus()
	local status = Net:Invoke(RemoteConfig.PlaytimeRewards.GetStatus.Name)
	if not status then
		return
	end
	local claimed = {}
	for _, tierIndex in status.ClaimedTiers do
		claimed[tierIndex] = true
	end
	lastStatus = { StartedAt = status.StartedAt, Claimed = claimed }

	-- Rebuilt, not merged: the server re-rolls every unclaimed tier when the
	-- player reaches a new area, so a stale entry must not survive.
	table.clear(rolledRewards)
	for _, entry in status.RolledTiers or {} do
		local tier = PlaytimeRewardsConfig.Tiers[entry.Tier]
		if tier and entry.Name then
			rolledRewards[entry.Tier] = {
				Type = if tier.Reward.Type == "AreaPet" then "Pet" else "Egg",
				Name = entry.Name,
			}
		end
	end
	rollsReady = true
	fillCards()

	applyStatus()
end

local function onClaimPressed(tierIndex: number)
	if claiming or not lastStatus or tierState(tierIndex, elapsedSeconds()) ~= "ready" then
		return
	end
	claiming = true
	-- Cleared through a pcall: a throwing Invoke used to leave the latch set,
	-- silently refusing every later claim for the rest of the session.
	local ok, err = pcall(Net.Invoke, Net, RemoteConfig.PlaytimeRewards.Claim.Name, tierIndex)
	claiming = false
	if not ok then
		warn(`PlaytimeRewardsController: claiming tier {tierIndex} failed: {err}`)
	end
	refreshStatus()
end

-- Cash / Speed tiers show what they'd pay right now, so cards are refilled
-- whenever the published PlayerProgress changes. The area tiers are fixed for
-- the session by then - rewardForTier hands back the server's roll.
local function fillCard(card: Frame, tierIndex: number, progress: PlayerProgress.Progress)
	local tier = PlaytimeRewardsConfig.Tiers[tierIndex]
	local image, label = PlaytimeRewardsConfig.GetDisplay(PlaytimeRewardsConfig.Resolve(rewardForTier(tierIndex), progress))
	card.ItemImage.Image = image
	card.ItemName.Text = label
	card.TimePill.TimeLabel.Text = `{tier.Minutes} MIN`
end

function fillCards()
	if not rollsReady or not playerData then
		return
	end
	local progress = PlayerProgress.Read(playerData)
	for tierIndex, card in cards do
		-- Isolated: one malformed card must not abort the loop and leave the
		-- rest showing their Studio placeholder art.
		local ok, err = pcall(fillCard, card, tierIndex, progress)
		if not ok then
			warn(`PlaytimeRewardsController: couldn't fill {card.Name}: {err}`)
		end
	end
end

-- Cards are matched to tiers by their Minutes attribute so the Studio frame
-- and the config can be reordered independently.
local function registerCard(card: Instance)
	if not card:IsA("Frame") then
		return
	end
	local minutes = card:GetAttribute("Minutes")
	local tierIndex = minutes and minutesToIndex[minutes]
	if not tierIndex then
		warn(`PlaytimeRewardsController: {card.Name} has Minutes={tostring(minutes)} with no matching tier`)
		card.Visible = false
		return
	end
	if cards[tierIndex] then
		return
	end
	cards[tierIndex] = card

	local claim = card:FindFirstChild("Claim")
	local button = claim and claim:FindFirstChild("ClaimButton")
	if button and button:IsA("GuiButton") then
		button.Activated:Connect(function()
			onClaimPressed(tierIndex)
		end)
	else
		warn(`PlaytimeRewardsController: {card.Name} has no Claim.ClaimButton`)
	end

	-- A card that arrived after the first pass has to catch up on its own.
	if rollsReady then
		fillCards()
		applyStatus()
	end
end

-- Main is hand-built in Studio and replicates in pieces, so a card can land
-- after this first pass. Without ChildAdded it would keep its placeholder image
-- and name for the rest of the session - the very thing the cards are meant to
-- stop doing.
local function collectCards(container: Frame)
	for tierIndex, tier in PlaytimeRewardsConfig.Tiers do
		minutesToIndex[tier.Minutes] = tierIndex
	end

	for _, card in container:GetChildren() do
		registerCard(card)
	end
	container.ChildAdded:Connect(registerCard)

	-- Delayed, because a card that is still replicating is not a missing card.
	task.delay(MISSING_CARD_WARN_DELAY, function()
		for tierIndex, tier in PlaytimeRewardsConfig.Tiers do
			if not cards[tierIndex] then
				warn(`PlaytimeRewardsController: no card for the {tier.Minutes} minute tier`)
			end
		end
	end)
end

-- Runs whether or not the frame is open so the badge and ready toast fire
-- while it is closed.
local function startTickLoop()
	task.spawn(function()
		while true do
			task.wait(TICK_INTERVAL)
			if lastStatus then
				applyStatus()
				tryAutoOpen()
			end
		end
	end)
end

function PlaytimeRewardsController.Start(Controllers)
	notificationController = Controllers and Controllers.NotificationController
	popupController = Controllers and Controllers.PopupController

	frame = UIRef.Await({ "Main", "Frames", "PlaytimeRewards" })
	frame.Visible = false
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
	local progressBar = frame:WaitForChild("ProgressBar")
	progressFill = progressBar:WaitForChild("Clip"):WaitForChild("Fill")
	progressLabel = progressBar:WaitForChild("Label")

	icon = UIRef.Await({ "HUD", "LeftIcons", "Playtime" })
	local iconMain = icon:WaitForChild("Main")
	iconLabel = iconMain:WaitForChild("TextLabel")
	iconNotice = iconMain:WaitForChild("Notice")

	Controllers.PopupController.Register(frame, closeButton, icon)

	collectCards(frame:WaitForChild("Rewards"))
	playerData = PlayerDataClient.AwaitFolder()
	-- Fires immediately on connect, but fillCards is a no-op until the server's
	-- rolls land, so no card paints a placeholder first.
	PlayerProgress.OnChanged(playerData, fillCards)
	applyStatus()

	-- The server pushes this once the profile is loaded (and again when the
	-- Studio debug offset changes), so waiting on it guarantees GetStatus
	-- won't return nil.
	playerData:WaitForChild(STARTED_AT_KEY).Changed:Connect(refreshStatus)
	-- Reaching a new area makes the server re-roll every unclaimed tier, so the
	-- cards have to re-ask for their status when that lands.
	playerData:WaitForChild(BEST_AREA_KEY).Changed:Connect(refreshStatus)

	refreshStatus()
	startTickLoop()
end

return PlaytimeRewardsController
