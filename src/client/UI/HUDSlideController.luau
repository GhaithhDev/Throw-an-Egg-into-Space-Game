--[[
	HUDSlideController

	The HUD leaving and coming back. HideHUDController used to flip HUD.Enabled,
	which made the whole HUD pop out of existence in a frame; this slides each
	element off its nearest screen edge instead - left icons left, teleport up,
	the monetization buttons up-right, the stats down-left, and so on.

	Enabled is still used, it just moves to the ends of the animation: false once
	the slide out has landed, true at the instant the slide in starts. That keeps
	a hidden HUD free to render and unable to take a click.

	The hidden state is "disabled, everything back at its resting position", not
	"disabled, everything parked off screen". Snapping the elements home as the
	slide out finishes is what keeps this from fighting everyone else who owns a
	HUD element's Position: ActiveIconsBar retimes Night/Morning between its
	two authored attributes whenever an event or boost icon shows, and elements
	replicate at any time. All of that lands normally while the HUD is away, and the next slide out reads
	each element's live Position as its resting spot - so what comes back is
	where the owner wants it, not a stale copy taken at boot.

	A hide can keep some groups up (SetShown's `keep`, top-level HUD child
	names - the tutorial's Treadmill step keeps Stats, so the speed it earns shows).
	Then the HUD stays enabled for them, and the rest stay parked off screen
	at the end of their slide, still held as mid-transition (SetRestingPosition
	still reaches them), until they come back or the whole HUD goes away.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local HUDSlideConfig = require(ReplicatedStorage.Shared.Configs.UIEffects.HUDSlide)

--//Packages
local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)
local UIRef = require(script.Parent.UIRef)

--//Controllers
local Floaty = require(script.Parent.Parent.UIEffects.Floaty)

local OUT_TWEEN = TweenInfo.new(
	HUDSlideConfig.OutTime,
	HUDSlideConfig.OutEasingStyle,
	HUDSlideConfig.OutEasingDirection
)
local IN_TWEEN =
	TweenInfo.new(HUDSlideConfig.InTime, HUDSlideConfig.InEasingStyle, HUDSlideConfig.InEasingDirection)

local HUDSlideController = {}

type Entry = {
	element: GuiObject,
	-- The top-level HUD child this came in under, which is what Directions is
	-- keyed by - an element inside a Folder takes the Folder's entry.
	groupName: string,

	-- Held only for the length of a transition. nil means the element is at rest
	-- and belongs to whoever else writes its Position, so the next slide out
	-- reads it live.
	resting: UDim2?,
	hidden: UDim2?,
	tween: Tween?,

	-- The element's rendered size as a fraction of the viewport, and the edge it
	-- leaves by. Both survive a transition, because they can only be measured
	-- while the HUD is still enabled and the slide back in needs them when it
	-- isn't.
	spanX: number?,
	spanY: number?,
	direction: string?,

	-- Whether it is on screen (or sliding there) as opposed to away.
	shown: boolean,
}

local hud: ScreenGui? = nil
local entries: { [GuiObject]: Entry } = {}

-- What was last asked for: the whole HUD, or only the kept groups. What is on
-- screen is each entry's `shown`; the two differ only between a SetShown and
-- the deferred apply that acts on it.
local requestedShown = true
local requestedKeep: { [string]: true }? = nil
local applyQueued = false

-- False while Init registers what is already there, so a group that starts
-- hidden is parked on the spot rather than played off a HUD nobody saw.
local booted = false

-- Bumped by every transition, so a task.delay left over from the one before can
-- tell it has been superseded and stay out of the way.
local generation = 0

------------------------------------------------------------------------
-- Geometry
------------------------------------------------------------------------

-- Taken from the element's rendered size rather than its authored Size, which is
-- what makes it right for the ones under a UIAspectRatioConstraint
-- (Stats, Night/Morning), for ActiveBoosts, whose height is entirely
-- AutomaticSize, and for anything sized in offsets.
--
-- Only meaningful while the HUD is enabled and laid out, so the last good
-- reading is kept rather than overwritten with zeroes - a freshly replicated
-- element has no size until the layout pass after it arrives.
local function measure(entry: Entry)
	local viewport = (hud :: ScreenGui).AbsoluteSize
	if viewport.X <= 0 or viewport.Y <= 0 then
		return
	end

	local size = entry.element.AbsoluteSize
	if size.X <= 0 and size.Y <= 0 then
		return
	end

	entry.spanX = size.X / viewport.X
	entry.spanY = size.Y / viewport.Y
end

-- Where the element would have to sit to be just off the screen. The axis it
-- isn't leaving by keeps whatever it rests at, so this is rebuilt from the
-- current resting position every time rather than cached whole.
local function hiddenPositionFor(entry: Entry, resting: UDim2, direction: string): UDim2
	local spanX = entry.spanX or 0
	local spanY = entry.spanY or 0
	local anchor = entry.element.AnchorPoint
	local margin = HUDSlideConfig.MarginScale
	local x, y = resting.X, resting.Y

	if string.find(direction, "Left") then
		x = UDim.new(-(1 - anchor.X) * spanX - margin, 0)
	elseif string.find(direction, "Right") then
		x = UDim.new(1 + anchor.X * spanX + margin, 0)
	end

	if string.find(direction, "Up") then
		y = UDim.new(-(1 - anchor.Y) * spanY - margin, 0)
	elseif string.find(direction, "Down") then
		y = UDim.new(1 + anchor.Y * spanY + margin, 0)
	end

	return UDim2.new(x, y)
end

-- Whichever edge the element already sits nearest, for anything the config
-- doesn't name - so an icon added in Studio animates without a code change.
local function deriveDirection(entry: Entry, resting: UDim2): string
	local anchor = entry.element.AnchorPoint
	local centreX = resting.X.Scale + (0.5 - anchor.X) * (entry.spanX or 0)
	local centreY = resting.Y.Scale + (0.5 - anchor.Y) * (entry.spanY or 0)

	local low, high = HUDSlideConfig.DeriveEdgeLow, HUDSlideConfig.DeriveEdgeHigh
	local direction = ""
	if centreY < low then
		direction ..= "Up"
	elseif centreY > high then
		direction ..= "Down"
	end
	if centreX < low then
		direction ..= "Left"
	elseif centreX > high then
		direction ..= "Right"
	end

	if direction ~= "" then
		return direction
	end

	-- Near the middle on both axes: send it out the side it is closest to.
	local toLeft, toRight = centreX, 1 - centreX
	local toTop, toBottom = centreY, 1 - centreY
	local nearest = math.min(toLeft, toRight, toTop, toBottom)
	if nearest == toLeft then
		return "Left"
	elseif nearest == toRight then
		return "Right"
	elseif nearest == toTop then
		return "Up"
	end
	return "Down"
end

local function directionFor(entry: Entry, resting: UDim2): string
	local override = entry.element:GetAttribute("HideDirection")
	if typeof(override) == "string" and override ~= "" then
		return override
	end

	local configured = HUDSlideConfig.Directions[entry.groupName]
	if configured then
		return configured
	end

	return deriveDirection(entry, resting)
end

------------------------------------------------------------------------
-- Per-element transition
------------------------------------------------------------------------

-- Floaty rewrites Position every Heartbeat, so it and a slide tween would fight
-- over the same property. Held for the transition and released once the element
-- is home. Hold puts the element back on its base position on the spot - which is
-- why resting is read after this, not before. (Not done by removing the tag: that
-- cleanup is deferred, so resting picked up the bob and the button drifted.)
local function holdFloaty(entry: Entry)
	Floaty.Hold(entry.element)
end

local function releaseFloaty(entry: Entry)
	Floaty.Release(entry.element)
end

local function cancelTween(entry: Entry)
	-- Cancel rather than Pause: it stops the tween without putting the property
	-- back, which is what lets a reversed transition pick up from where the last
	-- one got to.
	if entry.tween then
		entry.tween:Cancel()
		entry.tween = nil
	end
end

-- Reads where the element rests and where it has to go, for a transition that is
-- starting from home. Mid-transition both are already held and must not be
-- re-read, since the element's Position is ours at that point.
local function captureEndpoints(entry: Entry)
	if entry.resting then
		return
	end

	holdFloaty(entry)
	local resting = entry.element.Position
	entry.resting = resting
	entry.direction = directionFor(entry, resting)
	entry.hidden = hiddenPositionFor(entry, resting, entry.direction :: string)
end

local function wanted(entry: Entry): boolean
	return requestedShown or (requestedKeep ~= nil and requestedKeep[entry.groupName] == true)
end

-- Straight to off screen, no tween: for an element at rest under a disabled HUD
-- that is about to be enabled for the groups being kept.
local function park(entry: Entry)
	cancelTween(entry)
	measure(entry)
	captureEndpoints(entry)
	entry.element.Position = entry.hidden :: UDim2
end

-- A parked element is drawn (the HUD is enabled for the kept groups), so its
-- off-screen spot must follow its size: one that arrived before it was laid out
-- (no size yet) or that grows (ActiveBoosts gaining a row) would otherwise poke
-- back onto the screen. Re-measured and snapped out again on every resize.
local function keepParked(entry: Entry)
	local hudGui = hud
	if entry.shown or not entry.resting or not hudGui or not hudGui.Enabled then
		return
	end
	if entry.tween and entry.tween.PlaybackState == Enum.PlaybackState.Playing then
		return -- still sliding out (a size-pulsing effect resizes every frame); the next resize catches it
	end
	measure(entry)
	entry.hidden = hiddenPositionFor(entry, entry.resting :: UDim2, entry.direction :: string)
	entry.element.Position = entry.hidden :: UDim2
end

local function slideOut(entry: Entry)
	cancelTween(entry)
	measure(entry) -- the HUD is still enabled here, so this is the good reading
	captureEndpoints(entry)

	local tween = TweenService:Create(entry.element, OUT_TWEEN, { Position = entry.hidden })
	entry.tween = tween
	tween:Play()
end

local function slideIn(entry: Entry)
	cancelTween(entry)

	-- No resting means the slide out finished and the element was put back home,
	-- so it has to start from off screen again. Otherwise the slide out is still
	-- running and the element just turns around from wherever it got to.
	local wasHome = entry.resting == nil
	captureEndpoints(entry)
	if wasHome then
		entry.element.Position = entry.hidden
	end

	local tween = TweenService:Create(entry.element, IN_TWEEN, { Position = entry.resting })
	entry.tween = tween
	tween:Play()
end

-- Back to the authored spot with the transition's bookkeeping dropped, so the
-- element is once again owned by whoever else writes its Position.
local function settle(entry: Entry)
	cancelTween(entry)
	if entry.resting then
		entry.element.Position = entry.resting
		entry.resting = nil
		entry.hidden = nil
	end
	releaseFloaty(entry)
end

------------------------------------------------------------------------
-- Transitions
------------------------------------------------------------------------

-- Whether any element should be on screen, and whether any isn't where it
-- should be.
local function survey(): (boolean, boolean)
	local anyShown, changed = false, false
	for _, entry in entries do
		local want = wanted(entry)
		anyShown = anyShown or want
		changed = changed or want ~= entry.shown
	end
	-- Also when the gui itself is off from what the entries need: a kept group
	-- that registered under a disabled HUD, or keep naming groups not there.
	local hudGui = hud :: ScreenGui
	return anyShown, changed or anyShown ~= hudGui.Enabled
end

local function moveEntries(anyShown: boolean)
	for _, entry in entries do
		local want = wanted(entry)
		if want and not entry.shown then
			entry.shown = true
			slideIn(entry)
		elseif not want and entry.shown then
			entry.shown = false
			slideOut(entry)
		elseif not want and anyShown and not entry.resting then
			park(entry) -- at rest under a disabled HUD that is about to show again
		end
	end
end

local function apply()
	local hudGui = hud
	if not hudGui then
		return
	end
	local anyShown, changed = survey()
	if not changed then
		return
	end

	generation += 1
	local thisGeneration = generation

	moveEntries(anyShown)
	if anyShown then
		-- After the elements are off screen, so no frame renders the HUD at rest.
		hudGui.Enabled = true
	end

	task.delay(HUDSlideConfig.InTime, function()
		if thisGeneration ~= generation then
			return
		end
		for _, entry in entries do
			if entry.shown and entry.resting then
				settle(entry)
			end
		end
	end)

	task.delay(HUDSlideConfig.OutTime, function()
		if thisGeneration ~= generation or anyShown then
			return -- kept groups are up: the rest stay parked off screen
		end
		-- Both in one resumption: nothing renders between the HUD going dark and
		-- the elements being put back.
		hudGui.Enabled = false
		for _, entry in entries do
			if entry.resting then
				settle(entry)
			end
		end
	end)
end

-- For an owner whose element's resting spot moves at runtime. At rest the element is theirs, so the write
-- lands directly. Mid-transition the Position is ours and settle() would undo a
-- direct write, so the new spot replaces the held endpoints instead, and a slide in
-- already under way is retargeted to land on it.
function HUDSlideController.SetRestingPosition(element: GuiObject, position: UDim2)
	local entry = entries[element]
	if not entry or not entry.resting then
		element.Position = position
		return
	end

	entry.resting = position
	entry.hidden = hiddenPositionFor(entry, position, entry.direction :: string)
	if entry.shown then
		cancelTween(entry)
		local tween = TweenService:Create(entry.element, IN_TWEEN, { Position = position })
		entry.tween = tween
		tween:Play()
	end
end

-- Tweens a HUD element the caller owns to a new resting spot. At rest that's
-- just the caller's own tween; mid-transition the Position is ours, so it goes
-- through SetRestingPosition instead and lands when the slide does.
function HUDSlideController.TweenRestingPosition(element: GuiObject, position: UDim2, tweenInfo: TweenInfo): Tween?
	local entry = entries[element]
	if entry and entry.resting then
		HUDSlideController.SetRestingPosition(element, position)
		return nil
	end
	local tween = TweenService:Create(element, tweenInfo, { Position = position })
	tween:Play()
	return tween
end

-- Deferred rather than run here, because SetHold can be called twice within one
-- resumption: PopupController.Open switching panels closes the old one (dropping
-- the hold) and opens the new one (retaking it) without yielding in between.
-- With an instant Enabled that never reached the renderer, and it still must
-- not - task.defer resumes at the end of the resumption cycle, before the frame
-- is drawn, so the pair collapses into nothing instead of playing a whole slide.
--
-- `keep` (only read when hiding) names top-level HUD groups that stay up.
function HUDSlideController.SetShown(nextShown: boolean, keep: { [string]: true }?)
	requestedShown = nextShown
	requestedKeep = if nextShown then nil else keep
	if applyQueued then
		return
	end
	applyQueued = true

	task.defer(function()
		applyQueued = false
		apply()
	end)
end

------------------------------------------------------------------------
-- Registration
------------------------------------------------------------------------

local function register(element: Instance, groupName: string)
	if not element:IsA("GuiObject") or entries[element] or HUDSlideConfig.Skip[element.Name] then
		return
	end

	local entry: Entry = {
		element = element,
		groupName = groupName,
		resting = nil,
		hidden = nil,
		tween = nil,
		spanX = nil,
		spanY = nil,
		direction = nil,
		shown = true,
	}
	entry.shown = wanted(entry)
	entries[element] = entry

	local hudGui = hud :: ScreenGui
	local resized = element:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		keepParked(entry)
	end)
	element.AncestryChanged:Connect(function()
		if not element:IsDescendantOf(hudGui) then
			entries[element] = nil
			resized:Disconnect()
		end
	end)

	-- Measured now, while the HUD is almost certainly still enabled, so a slide
	-- back in has the numbers even if the first thing that ever happens is a
	-- hide. A zero reading (the element only just replicated) is skipped and
	-- taken again at the next slide out.
	measure(entry)

	-- Not wanted on an enabled HUD (mid-transition, or kept groups are up):
	-- join the others off screen so it isn't left on screen alone - parked on
	-- the spot during Init, slid otherwise. A late arrival while the HUD is
	-- simply away needs nothing at all - at rest under a disabled ScreenGui is
	-- already what hidden looks like here.
	if not entry.shown and hudGui.Enabled then
		if booted then
			slideOut(entry)
		else
			park(entry)
		end
	elseif entry.shown and not hudGui.Enabled and booted then
		-- A kept group arriving while the HUD is away for everything else: the
		-- gui has to come back on for it.
		HUDSlideController.SetShown(requestedShown, requestedKeep)
	end
end

local function registerGroup(child: Instance, groupName: string)
	if child:IsA("Folder") then
		-- A Folder has no Position of its own, so what moves is its children -
		-- under the Folder's name, so Directions stays keyed by the group.
		InstanceUtils.ObserveChildren(child, function(grandChild)
			registerGroup(grandChild, groupName)
		end)
		return
	end
	register(child, groupName)
end

-- Nothing here yields: init.client.luau calls every Init inline, and HUD is
-- regularly the last ScreenGui to replicate (see UIRef). SetShown works before
-- this lands - apply no-ops without a hud, and whatever was asked for in the
-- meantime is picked up below.
function HUDSlideController.Init()
	UIRef.OnReady({ "HUD" }, function(resolved)
		local hudGui = resolved :: ScreenGui
		hud = hudGui

		-- Something took the HUD away before it was here to take away (the
		-- tutorial's hold is the one that does this). Snapped rather than played:
		-- the HUD has not been on screen yet, so there is nothing to animate off
		-- it. With nothing kept the HUD just starts disabled, elements at rest;
		-- with kept groups the others are parked as they register.
		if not requestedShown and not (requestedKeep and next(requestedKeep)) then
			hudGui.Enabled = false
		end

		InstanceUtils.ObserveChildren(hudGui, function(child)
			registerGroup(child, child.Name)
		end)
		booted = true
	end)
end

return HUDSlideController
