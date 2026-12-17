--[[
	LeaveRewardController

	Shows Main.Frames.LeaveReward - the one-off "don't go" gift - the instant the
	player opens the Roblox escape menu.

	Roblox gives no way to know they pressed Leave, and no way to close its menu
	from a game script, so MenuOpened is the only warning we get and the popup
	goes up immediately underneath it. The menu covers roughly the middle 80% of
	the screen, which is where the popup itself sits - so the popup alone can't
	be seen yet. What has to do the work while the menu is up is everything the
	menu does NOT cover: the ring of screen around it
	(Main.LeaveRewardAttention) and the sound, which no scrim can dim. Those are
	the pitch for closing the menu; the popup is what they find when they do.

	The server owns eligibility and the amounts (LeaveRewardService); this only
	reports the menu event and draws the reply.
]]

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

--//Configs
local DailyRewardsConfig = require(ReplicatedStorage.Shared.Configs.DailyRewardsConfig)
local LeaveRewardConfig = require(ReplicatedStorage.Shared.Configs.LeaveRewardConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.UIRef)

local HOVER_BUTTON_TAG = "HoverButton"
local BACKDROP_NAME = "LeaveRewardBackdrop"
local ATTENTION_NAME = "LeaveRewardAttention"

-- Played together on open, in place of the generic PopupOpen the frame's
-- "NoSound" attribute suppresses. Audio is the one channel the Roblox menu's
-- scrim can't dim, so this is what actually reaches someone staring at the
-- Leave button: Alert to make them look, ChaseStart to make it feel urgent.
local OPEN_SOUNDS = { "congrats", "congrats2", "CONGRATULATIONS!!" }

-- The ring around the escape menu breathes rather than sitting still; a static
-- glow reads as part of the UI, a moving one reads as "something happened".
local RING_PULSE_TIME = 0.6
local RING_DIM = 0.75
local RING_BRIGHT = 0.15

-- On top of the pulse, the whole ring cycles through the hue wheel. Saturation
-- and value are pinned high so every hue stays legible through the menu's
-- scrim - a full HSV sweep would pass through muddy low-value colours.
local RING_HUE_CYCLE_TIME = 3 -- seconds for a full trip around the wheel
local RING_SATURATION = 1
local RING_VALUE = 1

-- Main is authored at DisplayOrder 0, under BackpackGui (120) and
-- ObjectiveIndicator (140) - DisplayOrder beats ZIndex across ScreenGuis, so
-- the hotbar and the tutorial arrow would both draw over the popup and take
-- clicks in front of the backdrop. Lifted above them for as long as it's up.
local MODAL_DISPLAY_ORDER = 200

local LeaveRewardController = {}

local frame: Frame? = nil
local rewardLabels: { [string]: TextLabel } = {}
local rewardIcons: { [string]: ImageLabel } = {}

local backdrop: TextButton? = nil
local attentionRing: Frame? = nil
local ringTweens: { Tween } = {}
local ringHueConnection: RBXScriptConnection? = nil
local ringHue = 0
local mainGui: ScreenGui? = nil
local restingDisplayOrder = 0
local popupController
local shown = false
local claiming = false

local function stopRing()
	for _, tween in ringTweens do
		tween:Cancel()
	end
	table.clear(ringTweens)

	if ringHueConnection then
		ringHueConnection:Disconnect()
		ringHueConnection = nil
	end
end

-- Every bar breathes on the same looping, reversing tween, so the ring pulses as
-- one rather than four bars drifting out of phase.
local function setRing(active: boolean)
	stopRing()

	local ring = attentionRing
	if not ring then
		return
	end
	ring.Visible = active
	if not active then
		return
	end

	local bars: { Frame } = {}
	local info = TweenInfo.new(RING_PULSE_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
	for _, bar in ring:GetChildren() do
		if bar:IsA("Frame") then
			local gradient = bar:FindFirstChildOfClass("UIGradient")
			if gradient then
				table.insert(bars, bar)
				-- Offsetting the whole gradient would slide the falloff; pulsing the
				-- bar's own transparency keeps the edge-to-inward fade intact and
				-- just changes how hot it burns.
				bar.BackgroundTransparency = RING_DIM
				local tween = TweenService:Create(bar, info, { BackgroundTransparency = RING_BRIGHT })
				tween:Play()
				table.insert(ringTweens, tween)
			end
		end
	end

	-- Hue rides on its own accumulator rather than being read back off
	-- BackgroundColor3 each frame: the property is stored as three float32s, so
	-- feeding the read-back value into the next step compounds the rounding and
	-- the cycle drifts. Advanced from a double here, written one way only.
	--
	-- Separate from the pulse because they're different properties - the tween
	-- owns BackgroundTransparency, this owns BackgroundColor3, and neither
	-- fights the other.
	ringHueConnection = RunService.RenderStepped:Connect(function(deltaTime)
		ringHue = (ringHue + deltaTime / RING_HUE_CYCLE_TIME) % 1
		local colour = Color3.fromHSV(ringHue, RING_SATURATION, RING_VALUE)
		for _, bar in bars do
			bar.BackgroundColor3 = colour
		end
	end)
end

-- While the popup is up, the X and CLAIM are the only things that may be
-- pressed. PopupController already slides the HUD away (its own hold), which
-- covers the stats, the top icons and the boost rows - but not the 3D world
-- underneath. An Active, screen-filling TextButton under the frame eats every
-- click that isn't on the popup (including a Tool's Activated).
--
-- Driven off frame.Visible rather than the open/close calls, because closing
-- with the X is PopupController's, not ours - we would never hear about it.
local function setModal(active: boolean)
	if backdrop then
		-- The two are siblings, so the backdrop has to stay under the popup or it
		-- swallows the X and CLAIM too and nothing on screen can be pressed.
		if frame then
			backdrop.ZIndex = math.min(backdrop.ZIndex, frame.ZIndex - 1)
		end
		backdrop.Visible = active
	end
	if mainGui then
		mainGui.DisplayOrder = if active then MODAL_DISPLAY_ORDER else restingDisplayOrder
	end
	setRing(active)
end

-- The flat Green/Red component's own label is a child named "text" (lowercase);
-- the raised button keeps its label in Main as "TextLabel".
local function setButtonText(button: GuiButton, text: string)
	local main = button:FindFirstChild("Main")
	local label = if main then main:FindFirstChild("TextLabel") else button:FindFirstChild("text")
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

local function anotherPopupIsOpen(): boolean
	if not popupController then
		return false
	end
	for otherFrame in popupController.restingPositions do
		if otherFrame.Visible then
			return true
		end
	end
	return false
end

-- Draws the offer the server just resolved. Labels go through the shared
-- GetDisplay so this popup words a reward exactly like the daily and playtime
-- cards do.
local function fill(offer)
	local cashImage, cashLabel = DailyRewardsConfig.GetDisplay({
		Type = "Cash",
		Amount = offer.Cash,
		Image = LeaveRewardConfig.Rewards[1] and LeaveRewardConfig.Rewards[1].Image,
	})
	local boostImage, boostLabel = DailyRewardsConfig.GetDisplay({
		Type = "MoneyBoost",
		DurationMinutes = offer.BoostMinutes,
		Multiplier = offer.BoostMultiplier,
		Image = LeaveRewardConfig.Rewards[2] and LeaveRewardConfig.Rewards[2].Image,
	})

	if rewardLabels.Cash then
		rewardLabels.Cash.Text = cashLabel
	end
	if rewardLabels.Boost then
		rewardLabels.Boost.Text = boostLabel
	end
	if rewardIcons.Cash and cashImage ~= "" then
		rewardIcons.Cash.Image = cashImage
	end
	--[[if rewardIcons.Boost and boostImage ~= "" then
		rewardIcons.Boost.Image = boostImage
	end]]
end

local function tryOffer()
	if shown or not frame or not popupController or popupController.IsBlocked() then
		return
	end
	-- Don't burn the session's one shot on a popup nobody would see, and don't
	-- shove another panel off screen to show it.
	--[[if anotherPopupIsOpen() then
		return
	end]]

	local ok, offer = pcall(Net.Invoke, Net, RemoteConfig.LeaveReward.Request.Name)
	if not ok then
		warn(`LeaveRewardController: requesting the offer failed: {offer}`)
		return
	end
	if not offer then
		-- A refusal, not an error: the gates live server-side and it decided no.
		return
	end

	shown = true
	fill(offer)
	popupController.Open(frame)

	-- After Open, so the fanfare lands with the bounce. The frame's "NoSound"
	-- attribute is what stopped PopupController playing the generic panel sound
	-- over the top of these.
	for _, soundName in OPEN_SOUNDS do
		local sound = SoundService.SFX:FindFirstChild(soundName)
		if sound and sound:IsA("Sound") then
			SoundController.PlayLocalSound(sound)
		else
			warn(`LeaveRewardController: SoundService.SFX.{soundName} is missing`)
		end
	end
end

local function onClaimPressed()
	if claiming or not shown then
		return
	end
	claiming = true
	-- Cleared through a pcall: a throwing Invoke would otherwise leave the latch
	-- set and silently refuse the claim for the rest of the session.
	local ok, err = pcall(Net.Invoke, Net, RemoteConfig.LeaveReward.Claim.Name)
	claiming = false
	if not ok then
		warn(`LeaveRewardController: claiming failed: {err}`)
	end

	if frame and popupController then
		popupController.Close(frame)
	end
end

function LeaveRewardController.Start(Controllers)
	popupController = Controllers.PopupController

	-- Bound locally as well as into the upvalue: everything below is non-optional
	-- from here, which the optional `frame` isn't.
	local leaveFrame = UIRef.Await({ "Main", "Frames", "LeaveReward" }) :: Frame
	frame = leaveFrame

	-- Tells PopupController to skip the generic panel sound; this popup plays
	-- OPEN_SOUNDS instead. Set here rather than in Studio so the two can't drift.
	leaveFrame:SetAttribute("NoSound", true)

	mainGui = leaveFrame:FindFirstAncestorWhichIsA("ScreenGui")
	if mainGui then
		restingDisplayOrder = mainGui.DisplayOrder
	end

	-- Both live beside the popup in Main.Frames. Not in the HUD: PopupController's
	-- HUD hold slides the whole HUD away as the popup opens, which would take the
	-- ring with it. And beside rather than above, because Frames is a Folder -
	-- a child of Main and a child of Main.Frames aren't siblings, so ZIndex alone
	-- wouldn't settle their draw order.
	local ring = leaveFrame.Parent and leaveFrame.Parent:WaitForChild(ATTENTION_NAME, 10)
	if ring and ring:IsA("Frame") then
		attentionRing = ring
		ring.Visible = false
	else
		warn(`LeaveRewardController: Main.Frames.{ATTENTION_NAME} is missing - no attention ring around the escape menu`)
	end

	local backdropInstance = leaveFrame.Parent and leaveFrame.Parent:WaitForChild(BACKDROP_NAME, 10)
	if backdropInstance and backdropInstance:IsA("TextButton") then
		backdrop = backdropInstance
		backdrop.Visible = false
	else
		warn(`LeaveRewardController: Main.Frames.{BACKDROP_NAME} is missing - the popup won't block clicks behind it`)
	end

	-- PopupController flips Visible at both ends (true as the bounce starts,
	-- false only once the close tween lands), so the block covers the whole
	-- animation at each end.
	leaveFrame:GetPropertyChangedSignal("Visible"):Connect(function()
		setModal(leaveFrame.Visible)
	end)

	local rewards = leaveFrame:WaitForChild("Rewards")
	for _, name in { "Cash", "Boost" } do
		local row = rewards:WaitForChild(name)
		local label = row:FindFirstChild("Label")
		if label and label:IsA("TextLabel") then
			rewardLabels[name] = label
		else
			warn(`LeaveRewardController: Rewards.{name} has no Label TextLabel`)
		end

		-- Icon is the authored framed-icon component,
		-- so the picture itself is the ImageLabel one level in, not the frame.
		local iconFrame = row:FindFirstChild("Icon")
		local image = iconFrame and iconFrame:FindFirstChild("Image")
		if image and image:IsA("ImageLabel") then
			rewardIcons[name] = image
		end
	end

	local button = leaveFrame:WaitForChild("ClaimButton")
	if button:IsA("GuiButton") then
		setButtonText(button, "CLAIM")
		if not CollectionService:HasTag(button, HOVER_BUTTON_TAG) then
			CollectionService:AddTag(button, HOVER_BUTTON_TAG)
		end
		button.Activated:Connect(onClaimPressed)
	else
		warn("LeaveRewardController: LeaveReward.ClaimButton isn't a GuiButton")
	end

	-- The only warning Roblox gives that someone may be about to leave. Fired
	-- straight away rather than waiting for MenuClosed: the ring and the sound
	-- need to be going *while* they are looking at the Leave button, not after
	-- they have already decided.
	GuiService.MenuOpened:Connect(function()
		task.delay(LeaveRewardConfig.SHOW_DELAY, tryOffer)
	end)
end

return LeaveRewardController
