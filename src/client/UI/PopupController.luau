--[[
	PopupController

	Opens and closes Main.Frames.<Name> panels: the bounce tween, the blur, the
	HUD hiding, and the Workspace.Functional.OpenFrames proximity triggers.

	Most panels are wired from the frame itself, through two ObjectValues the
	frame carries - CloseButton (its own Header X) and ToggleButton (the HUD icon
	that opens it). A few register themselves in their own Start instead, through
	PopupController.Register (Gift, Settings, DailyRewards, PlaytimeRewards).

	The wiring is deliberately event-driven rather than a single pass: PlayerGui
	replicates in pieces, so a frame, its ObjectValues, and the HUD button a
	ToggleButton points at can each arrive at any time. Reading them once used to
	leave the Index / Shop / pet icons dead for the whole session whenever
	HUD landed after Main (see whenLinkResolves).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")

--//Pacakges
local Vector3Utils = require(ReplicatedStorage.Shared.Packages.Vector3Utils)
local HideHUDController = require(script.Parent.HideHUDController)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.UIRef)

local LocalPlayer = Players.LocalPlayer

local PopupController = {}
PopupController.restingPositions = {}

local BOUNCE_OFFSET = UDim2.new(0, 0, 0.6, 0)
local BOUNCE_IN_TIME = 0.45
local BOUNCE_OUT_TIME = 0.3
local BLUR_SIZE = 24
local BLUR_TIME = 0.3
local HOVER_SCALE = 1.08
local HOVER_TIME = 0.15

-- Workspace.Functional.OpenFrames.<Name> parts trigger Main.<Name> open on
-- approach - default radius, overridable per-part via an optional "Radius"
-- attribute (same attribute-driven convention as ObstaclePaths/TrainingService).
local PROXIMITY_CHECK_INTERVAL = 0.1

-- The whole HUD ScreenGui goes away while a panel is open, so a panel is never
-- read against a screen full of icons, counters and boost timers. One hold name
-- for the whole controller is enough: only one popup is open at a time.
-- A frame that has to keep the HUD up carries a "KeepHUD" attribute (same
-- per-frame attribute convention as NoBlur / OpenPosition / ClosePosition).
local HUD_HOLD = "Popup"

local blur: BlurEffect
local currentOpenFrame: Frame?
local activeTweens: { [Frame]: { Tween } } = {}

-- Main.Frames, resolved by the thread Init spawns. Read by the proximity loop to
-- match OpenFrames marker parts against panels by name.
local framesFolder: Instance

-- True only while a frame is open *because* the player walked into its
-- OpenFrames trigger zone - lets leaving the zone auto-close it, without
-- also closing a frame the player opened manually (icon click) while
-- standing in the same zone.
local openedByProximity: { [Frame]: boolean } = {}

-- One entry per frame once its toggle / close signal is connected. Registration
-- can be attempted more than once for the same frame (a late-replicating
-- ObjectValue, or a controller calling Register for a frame the folder scan
-- already saw), and these keep a second attempt from connecting a duplicate.
local wiredToggles: { [Frame]: boolean } = {}
local wiredCloses: { [Frame]: boolean } = {}

-- Re-pointed at whichever panel is open, by refreshHudHold below.
local openFrameWatch: RBXScriptConnection? = nil

-- Derived from currentOpenFrame rather than set by each of Open/Close, so the
-- two can't disagree: Close(frame) for a frame that isn't the open one leaves
-- the HUD hidden, and Open switching panels releases and re-takes the hold
-- within one resumption, which never reaches the renderer as a flash of HUD.
--
-- HideHUDController ORs this with the player's own Tab toggle, so a player who
-- had already hidden the HUD keeps it hidden after closing a panel.
--
-- The watch is what keeps the hold from outliving the panel: nothing hides a
-- registered frame behind Close's back today, but if something ever does, a
-- stranded hold costs the player their whole HUD for the rest of the session.
local function refreshHudHold()
	if openFrameWatch then
		openFrameWatch:Disconnect()
		openFrameWatch = nil
	end

	local frame = currentOpenFrame
	if frame and not frame.Visible then
		currentOpenFrame = nil
		frame = nil
	end

	HideHUDController.SetHold(HUD_HOLD, frame ~= nil and not frame:GetAttribute("KeepHUD"))

	if frame then
		local openFrame = frame
		openFrameWatch = openFrame:GetPropertyChangedSignal("Visible"):Connect(function()
			-- Close nils currentOpenFrame before its tween flips Visible, so a
			-- normal close has already disconnected this and never lands here.
			if not openFrame.Visible and currentOpenFrame == openFrame then
				currentOpenFrame = nil
				refreshHudHold()
			end
		end)
	end
end

local function ensureBlur()
	if blur then
		return
	end
	blur = Lighting:WaitForChild("PopupBlur")
end

local function cancelTweens(frame: Frame)
	local tweens = activeTweens[frame]
	if not tweens then
		return
	end
	for _, tween in tweens do
		tween:Cancel()
	end
	activeTweens[frame] = nil
end

-- Where the frame was authored, captured the first time we see it. The fallback
-- covers a frame opened before its registration landed: wherever it sits now is
-- its authored spot anyway (nothing has moved it yet), and it's what the bounce
-- tweens need - a nil here used to throw "attempt to perform arithmetic".
local function restingOf(frame: Frame): UDim2
	local resting = PopupController.restingPositions[frame]
	if not resting then
		resting = frame.Position
		PopupController.restingPositions[frame] = resting
	end
	return resting
end

-- Whether any registered panel is open right now.
function PopupController.IsAnyOpen(): boolean
	return currentOpenFrame ~= nil and currentOpenFrame.Visible
end

function PopupController.Open(frame: Frame)
	if PopupController.IsBlocked() then
		return
	end
	ensureBlur()
	if currentOpenFrame and currentOpenFrame ~= frame then
		PopupController.Close(currentOpenFrame)
	end

	cancelTweens(frame)

	local restingPosition = restingOf(frame)
	local startPositionOverwrite = frame:GetAttribute("ClosePosition")
	frame.Position = startPositionOverwrite and startPositionOverwrite or restingPosition - BOUNCE_OFFSET
	frame.Visible = true
	-- "NoSound" is for a panel that wants its own arrival sound instead of the
	-- generic one every other panel shares (LeaveReward plays a reward fanfare).
	-- Same per-frame attribute convention as NoBlur / KeepHUD.
	if not frame:GetAttribute("NoSound") then
		SoundController.PlayLocalSound(SoundService.SFX.PopupOpen)
	end

	local overwriteOpenPosition = frame:GetAttribute("OpenPosition")
	local bounceTween = TweenService:Create(
		frame,
		TweenInfo.new(BOUNCE_IN_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Position = overwriteOpenPosition and overwriteOpenPosition or restingPosition }
	)
	bounceTween:Play()

	local blurTween = TweenService:Create(
		blur,
		TweenInfo.new(BLUR_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = BLUR_SIZE }
	)

	local applyBlur = not frame:GetAttribute("NoBlur")
	if applyBlur then
		blurTween:Play()
	end

	activeTweens[frame] = { bounceTween, applyBlur and blurTween or nil }
	currentOpenFrame = frame
	refreshHudHold()
end

function PopupController.Close(frame: Frame)
	if not frame.Visible then
		return
	end

	ensureBlur()
	cancelTweens(frame)

	local restingPosition = restingOf(frame)
	if not frame:GetAttribute("NoSound") then
		SoundController.PlayLocalSound(SoundService.SFX.PopupClose)
	end

	local overWriteSpawnPosition = frame:GetAttribute("ClosePosition")
	local bounceTween = TweenService:Create(
		frame,
		TweenInfo.new(BOUNCE_OUT_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.In),
		{ Position = overWriteSpawnPosition and overWriteSpawnPosition or restingPosition - BOUNCE_OFFSET }
	)
	bounceTween.Completed:Once(function()
		frame.Visible = false
	end)
	bounceTween:Play()

	local blurTween = TweenService:Create(
		blur,
		TweenInfo.new(BLUR_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Size = 0 }
	)
	blurTween:Play()

	activeTweens[frame] = { bounceTween, blurTween }

	if currentOpenFrame == frame then
		currentOpenFrame = nil
	end

	-- Released as the close tween starts rather than on its Completed, so the HUD
	-- is back while the panel is still sliding away.
	refreshHudHold()
end

-- Holds that keep every panel shut, by name: a full-screen sequence (a throw)
-- sets one so nothing pops up over it. While any is held, Open does nothing and
-- the proximity triggers aren't checked; the auto-openers (daily, playtime and
-- offline rewards) wait it out like they wait behind another panel (IsFree).
local blockHolds: { [string]: boolean } = {}

function PopupController.SetBlocked(key: string, blocked: boolean)
	blockHolds[key] = if blocked then true else nil
end

function PopupController.IsBlocked(): boolean
	return next(blockHolds) ~= nil
end

-- Closes whichever panel is open, if any.
function PopupController.CloseCurrent()
	if currentOpenFrame and currentOpenFrame.Visible then
		PopupController.Close(currentOpenFrame)
	end
end

-- Whether a panel that opens by itself may open now: nothing is blocking panels
-- and no registered panel but `except` is showing.
function PopupController.IsFree(except: Frame?): boolean
	if PopupController.IsBlocked() then
		return false
	end
	for frame in PopupController.restingPositions do
		if frame ~= except and frame.Visible then
			return false
		end
	end
	return true
end

local function ensureUIScale(icon: GuiButton): UIScale
	local uiScale = icon:FindFirstChildOfClass("UIScale")
	if not uiScale then
		uiScale = Instance.new("UIScale")
		uiScale.Scale = 1
		uiScale.Parent = icon
	end
	return uiScale
end

local function wireHover(icon: GuiButton)
	local uiScale = ensureUIScale(icon)

	icon.MouseEnter:Connect(function()
		TweenService:Create(
			uiScale,
			TweenInfo.new(HOVER_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Scale = HOVER_SCALE }
		):Play()
	end)

	icon.MouseLeave:Connect(function()
		TweenService
			:Create(uiScale, TweenInfo.new(HOVER_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 })
			:Play()
	end)
end

------------------------------------------------------------------------
-- Registration
------------------------------------------------------------------------

-- Hands the button behind frame.<valueName> to callback - now if it's already
-- there, otherwise whenever it replicates.
--
-- Three states have to be covered, because PlayerGui arrives in pieces: the
-- ObjectValue is there with its Value set; it's there with a nil Value (its
-- button hasn't replicated yet - a reference property reads nil until its target
-- exists on this client, which is the common case for a ToggleButton, since
-- every one of those points into the HUD ScreenGui rather than Main); or the
-- ObjectValue itself hasn't arrived with the rest of the frame.
--
-- A deliberately unset ObjectValue (GroupReward, Aura/Trail, AdminPanel - panels
-- with no icon) simply never resolves, so this stays quiet about it. What it does
-- report is a *late* resolve, which is the fingerprint of the race this exists
-- for and the only way to see it happening in a live server's log.
local function whenLinkResolves(frame: Frame, valueName: string, callback: (GuiButton) -> ())
	local connections: { RBXScriptConnection } = {}
	local resolved = false
	local waited = false

	local function finish(button: Instance)
		if resolved then
			return
		end
		resolved = true

		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)

		if not button:IsA("GuiButton") then
			return
		end
		if waited then
			warn(`PopupController: "{frame.Name}".{valueName} replicated late - wired "{button.Name}" after the fact`)
		end
		callback(button)
	end

	local function tryValue(objectValue: ObjectValue): boolean
		local button = objectValue.Value
		if not button then
			return false
		end
		finish(button)
		return true
	end

	local function watch(child: Instance)
		if resolved or child.Name ~= valueName or not child:IsA("ObjectValue") then
			return
		end
		if tryValue(child) then
			return
		end

		waited = true
		table.insert(connections, child:GetPropertyChangedSignal("Value"):Connect(function()
			tryValue(child)
		end))
	end

	local existing = frame:FindFirstChild(valueName)
	if existing then
		watch(existing)
	else
		waited = true
	end

	if not resolved then
		table.insert(connections, frame.ChildAdded:Connect(watch))
	end
end

local function wireToggleSignal(frame: Frame, signal: RBXScriptSignal)
	wiredToggles[frame] = true
	signal:Connect(function()
		openedByProximity[frame] = false
		if frame.Visible then
			PopupController.Close(frame)
		else
			PopupController.Open(frame)
		end
	end)
end

local function wireToggle(frame: Frame, icon: GuiButton, skipHover: boolean?)
	if wiredToggles[frame] then
		return
	end

	-- HoverButtonController already scales a tagged button, on the same UIScale.
	if not skipHover and not icon:HasTag("HoverButton") then
		wireHover(icon)
	end
	wireToggleSignal(frame, icon.Activated)
end

local function wireClose(frame: Frame, signal: RBXScriptSignal)
	if wiredCloses[frame] then
		return
	end
	wiredCloses[frame] = true
	signal:Connect(function()
		PopupController.Close(frame)
	end)
end

-- Capturing the resting position is all it takes for Open/Close to work on a
-- frame, so it happens for every frame the moment we see it, whether or not its
-- buttons have resolved yet.
local function registerFrame(frame: Frame)
	restingOf(frame)
end

-- closeButton / icon are both optional - a frame with neither (or with an unset
-- ObjectValue) still gets its resting position captured, so PopupController
-- .Open/.Close work when driven externally (a keybind-only panel like AdminPanel,
-- or the Gift frames), it just has nothing of its own to click.
local function registerPopup(
	frame,
	closeButton: GuiButton?,
	icon: GuiButton?,
	skipHover: boolean?,
	openCloseSignal: RBXScriptSignal?
)
	registerFrame(frame)

	if icon then
		wireToggle(frame, icon, skipHover)
	elseif openCloseSignal then
		if not wiredToggles[frame] then
			wireToggleSignal(frame, openCloseSignal)
		end
	end

	local closeSignal = if closeButton then closeButton.Activated else openCloseSignal
	if closeSignal then
		wireClose(frame, closeSignal)
	end
end

-- Registers every frame in Main.Frames and keeps listening, so a frame that
-- replicates after this runs is wired the same way instead of being dropped.
local function registerFramesFolder(folder: Instance)
	local function onFrame(frame: Instance)
		if not frame:IsA("Frame") then
			return
		end

		registerFrame(frame)
		whenLinkResolves(frame, "CloseButton", function(button)
			wireClose(frame, button.Activated)
		end)
		whenLinkResolves(frame, "ToggleButton", function(icon)
			wireToggle(frame, icon)
		end)
	end

	for _, frame in folder:GetChildren() do
		onFrame(frame)
	end
	folder.ChildAdded:Connect(onFrame)
end

------------------------------------------------------------------------
-- Proximity triggers
------------------------------------------------------------------------

-- Workspace.Functional.OpenFrames.<Name> parts (marker parts, same
-- convention as SpawnZombiePositions/ObstaclePaths) open Main.<Name> when
-- the player walks within range.
--
-- Keyed by part rather than held in an array so a part streaming out is a
-- single nil-out of both tables - workspace.StreamingEnabled is on, so these
-- marker parts come and go as the player moves, and an array would need a
-- linear scan that mutates itself mid-iteration.
local function startProximityTriggers()
	local openFramesFolder = workspace:WaitForChild("Functional"):WaitForChild("OpenFrames")

	local trackedParts: { [BasePart]: boolean } = {}
	local playerInsideZone: { [BasePart]: boolean } = {}

	local function trackPart(part: Instance)
		if part:IsA("BasePart") then
			trackedParts[part] = true
		end
	end

	for _, part in openFramesFolder:GetChildren() do
		trackPart(part)
	end
	openFramesFolder.ChildAdded:Connect(trackPart)
	openFramesFolder.ChildRemoved:Connect(function(part)
		trackedParts[part] = nil
		playerInsideZone[part] = nil
	end)

	-- Started unconditionally, even with nothing tracked yet: with streaming
	-- on, the marker parts routinely haven't replicated by the time this runs,
	-- and they arrive through ChildAdded above - gating the loop on the initial
	-- count would leave those late arrivals in a table nothing ever reads.
	task.spawn(function()
		while true do
			task.wait(PROXIMITY_CHECK_INTERVAL)
			local character = LocalPlayer.Character
			local rootPart = character and character:FindFirstChild("HumanoidRootPart")
			if not rootPart or PopupController.IsBlocked() then
				continue
			end
			for part in trackedParts do
				-- Paired with its panel by name here rather than when the part
				-- arrives: parts and frames replicate independently, so matching
				-- them up front dropped whichever of the two came second.
				local frame = framesFolder:FindFirstChild(part.Name)
				if not (frame and frame:IsA("Frame")) then
					continue
				end

				local wasInside = playerInsideZone[part] or false
				local isInside = Vector3Utils.isInsideBox(rootPart.Position, part)
				if isInside and not wasInside then
					if not frame.Visible then
						openedByProximity[frame] = true
						PopupController.Open(frame)
					end
				elseif not isInside and wasInside then
					if openedByProximity[frame] then
						PopupController.Close(frame)
						openedByProximity[frame] = false
					end
				end

				playerInsideZone[part] = isInside
			end
		end
	end)
end

function PopupController.Register(
	frame,
	closeButton: GuiButton?,
	icon: GuiButton?,
	skipHover: boolean?,
	openCloseSignal: RBXScriptSignal?
)
	registerPopup(frame, closeButton, icon, skipHover, openCloseSignal)
end

-- Nothing here yields: the bootstrap calls every Init inline, so a wait would
-- stall every other controller's Init and every Start behind them. All the
-- waiting happens in this one thread, and registration is written to cope with
-- any arrival order, which is what lets it run off on its own.
function PopupController.Init()
	task.spawn(function()
		ensureBlur()

		local mainGui = UIRef.Main()
		framesFolder = mainGui:WaitForChild("Frames")

		registerFramesFolder(framesFolder)
		startProximityTriggers()
	end)
end

return PopupController
