--[[
	GuardAlertController

	Client-side "the guard noticed something" cue on egg guards: a red Highlight
	over the whole rig plus the Shared/Assets/BillBoards/NoticeGui "!"
	billboard floating above its head. Both are shown while the guard's
	replicated Mode attribute (set by EggGuardsService.setMode) is WakingUp or
	Chasing and hidden in every other mode.

	The billboard is sized per species from the animal's bounding box - see
	the ALERT_NOTICE_* block in EggGuardsConfig for the numbers. Two facts
	drive how:

	  * BillboardGui Size.Scale is plain studs, independent of the adornee
	    (verified: Scale 1 renders the same on a 1-stud cube, a 10-stud cube
	    and an Attachment). The template's authored 5x5 is therefore a fixed
	    5 studs on anything, so the size has to be computed here rather than
	    inherited from what it's adorned to.
	  * The guards' shapes are all over the place (Yeti tall and thin, Kraken
	    wide and flat, T-Rex long), so no single axis says how big an animal
	    is. ModelUtils.GetOverallSize (cube root of the bounding-box volume)
	    is the shape-agnostic measure - the same one AnimalsService uses to
	    scale one species to visually match another.

	The mark hangs off the HumanoidRootPart (already replicated, already
	carried along by the anchored PivotTo chase - no welded helper part
	needed) with a world-space vertical offset that puts its bottom edge a
	proportional gap above the bounding-box top. World-space rather than the
	object-space StudsOffset so an animation-tilted root can't swing it
	sideways.

	Both measurements come from the species template, stamped on the guard as
	attributes by EggGuardsService (EggGuardsConfig.ALERT_*_ATTRIBUTE), not
	the live rig: the live rig is in its Sleep pose when first seen, and a
	lying-down pose reads shorter than the standing/running one - measured
	live, the mark would sink into the head the moment the guard stands up.
	The live rig is only the fallback for a guard without the attributes.

	Streaming: the guard Model persists on the client but its parts come and
	go with distance (the far-area guards have no HumanoidRootPart at all
	until you get near them). The Highlight lives on the Model, so it's built
	once; the billboard is parented under the root so it disappears with it,
	and is rebuilt every time a root (re)appears - a streamed-back-in root is
	a fresh instance, so re-adorning the old billboard wouldn't work anyway.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local EggGuardsConfig = require(ReplicatedStorage.Shared.Configs.EggGuardsConfig)

--//Packages
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)
local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local NoticeBillboard = require(ReplicatedStorage.Shared.Packages.NoticeBillboard)

--//Cache
-- Resolved on first use, not at module scope: init.client.luau requires every
-- controller synchronously, so a wait out here stalls every controller queued
-- behind this one until the asset replicates.
local animalNoticeTemplate: Instance? = nil
local function AnimalNoticeTemplate(): Instance
	if not animalNoticeTemplate then
		animalNoticeTemplate = InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets", "BillBoards", "NoticeGui" }, "GuardAlert")
	end
	return animalNoticeTemplate :: Instance
end

local ALERT_MODES = { WakingUp = true, Chasing = true }

local GuardAlertController = {}

-- Rest-pose measurements of a guard: how far the top of its bounding box sits
-- above its root part's centre, and the bounding box size itself. Prefers the
-- stamped template measurements (see header); `root` is only needed for the
-- live fallback.
local function MeasureGuard(guard: Model, root: BasePart): (number, Vector3)
	local rootToTop = guard:GetAttribute(EggGuardsConfig.ALERT_ROOT_TO_TOP_ATTRIBUTE)
	local boundingSize = guard:GetAttribute(EggGuardsConfig.ALERT_BOUNDS_SIZE_ATTRIBUTE)
	if typeof(rootToTop) == "number" and typeof(boundingSize) == "Vector3" then
		return rootToTop, boundingSize
	end

	local _, liveSize = guard:GetBoundingBox()
	return ModelUtils.GetModelTop(guard).Y - root.Position.Y, liveSize
end

-- Returns the billboard and the UIScale the pop-in drives. The UIScale is put
-- in place *before* the clone is parented: the Notice image is tagged Wiggle,
-- and parenting is what binds it, so Wiggle's ensureUIScale then finds this
-- one and shares it (its "follow the base" logic composes with the pop tween)
-- instead of adding a second UIScale for the two to fight over.
local function BuildNotice(guard: Model, root: BasePart): (BillboardGui, UIScale)
	local rootToTop, boundingSize = MeasureGuard(guard, root)

	local side = math.clamp(
		ModelUtils.GetOverallSize(boundingSize) * EggGuardsConfig.ALERT_NOTICE_SIZE_FACTOR,
		EggGuardsConfig.ALERT_NOTICE_MIN_SIZE,
		EggGuardsConfig.ALERT_NOTICE_MAX_SIZE
	)
	local gap = side * EggGuardsConfig.ALERT_NOTICE_GAP_FRACTION

	local notice = AnimalNoticeTemplate():Clone() :: BillboardGui
	NoticeBillboard.FitCanvas(notice, side)
	-- The template's authored StudsOffset was for whatever it was last adorned
	-- to; the whole placement is recomputed from this guard's own bounds.
	notice.StudsOffset = Vector3.zero
	-- SizeOffset is 0 so the anchor is the billboard's centre: root -> top of
	-- the bounding box, plus the gap, plus half the mark to lift its bottom
	-- edge up to there.
	notice.StudsOffsetWorldSpace = Vector3.new(0, rootToTop + gap + side / 2, 0)
	notice.Adornee = root
	notice.Enabled = false

	local image = notice:FindFirstChildWhichIsA("GuiObject") or notice
	local popScale = image:FindFirstChildOfClass("UIScale")
	if not popScale then
		popScale = Instance.new("UIScale")
		popScale.Parent = image
	end

	notice.Parent = root
	return notice, popScale :: UIScale
end

-- Occluded rather than AlwaysOnTop: the "!" (AlwaysOnTop from the template)
-- already gives away where the guard is through props, and an 80-stud T-Rex
-- glowing red through the terrain from across the map is noise, not a cue.
local function BuildHighlight(guard: Model): Highlight
	local highlight = Instance.new("Highlight")
	highlight.Name = "AlertHighlight"
	highlight.FillColor = EggGuardsConfig.ALERT_HIGHLIGHT_COLOR
	highlight.OutlineColor = EggGuardsConfig.ALERT_HIGHLIGHT_COLOR
	highlight.FillTransparency = EggGuardsConfig.ALERT_HIGHLIGHT_FILL_TRANSPARENCY
	highlight.OutlineTransparency = EggGuardsConfig.ALERT_HIGHLIGHT_OUTLINE_TRANSPARENCY
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Adornee = guard
	highlight.Enabled = false
	highlight.Parent = guard
	return highlight
end

-- Shows/hides the billboard to match record.alerting; a nil notice means the
-- root is currently streamed out and there's nothing to show on. Pops the
-- mark in from nothing whenever it's being shown.
local function ApplyNotice(record)
	local notice = record.notice
	if not notice then
		return
	end
	notice.Enabled = record.alerting
	if not record.alerting then
		return
	end

	record.popScale.Scale = 0
	TweenService:Create(
		record.popScale,
		TweenInfo.new(EggGuardsConfig.ALERT_NOTICE_POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	):Play()
end

local function SetAlerting(record, alerting: boolean)
	if record.alerting == alerting then
		return
	end
	record.alerting = alerting
	record.highlight.Enabled = alerting
	ApplyNotice(record)
end

-- A root just appeared (first replication, or streamed back in): hang a fresh
-- billboard off it. The old one, if any, went away with the old root.
local function OnRootAdded(record, root: BasePart)
	record.notice, record.popScale = BuildNotice(record.guard, root)
	ApplyNotice(record)
end

local function SetupGuard(guard: Instance)
	if not guard:IsA("Model") then
		return
	end

	local trove = Trove.new()
	trove:AttachToInstance(guard)

	local record = {
		guard = guard,
		alerting = false,
		highlight = trove:Add(BuildHighlight(guard)),
		notice = nil :: BillboardGui?,
		popScale = nil :: UIScale?,
	}

	trove:Connect(guard.ChildAdded, function(child)
		if child.Name == "HumanoidRootPart" and child:IsA("BasePart") then
			OnRootAdded(record, child)
		end
	end)
	trove:Connect(guard.ChildRemoved, function(child)
		if record.notice and child == record.notice.Parent then
			record.notice = nil -- streamed out; Roblox destroyed the billboard with it
			record.popScale = nil
		end
	end)

	local root = guard:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		OnRootAdded(record, root)
	end

	local function Refresh()
		SetAlerting(record, ALERT_MODES[guard:GetAttribute("Mode")] == true)
	end
	trove:Connect(guard:GetAttributeChangedSignal("Mode"), Refresh)
	Refresh()
end

function GuardAlertController.Start()
	InstanceUtils.ObserveChild(workspace:WaitForChild("Functional"):WaitForChild("Spawns"), "EggGuards", function(folder)
		InstanceUtils.ObserveChildren(folder, SetupGuard)
	end)
end

return GuardAlertController
