--[[
	AffordNoticeController

	The "!" half of the "you can now afford X" cue (AffordabilityConfig has the
	overview): a Shared/Assets/BillBoards/NoticeGui clone floating above a
	sign, shown while any of its feature keys' Affordable* Player attributes
	(published by the server's AffordabilityService) is set, and popped in
	again whenever one of them changes to a new target.

	Attach(anchor, keys, side, title?) is the reusable piece - TreadmillController
	and PlotUpgradeController call it on their client-cloned plot signs, Start()
	calls it on the Hub's Aura & Trail Shop sign, stacked above that shop's
	title billboard (Workspace.Map.Hub["Aura & Trail Shop"]["Aura & Trail Shop"]
	.BillboardGui, whose NoticeTitleSize attribute is its size in studs).
	NoticeBillboard sizes the mark to `side` studs, so each caller passes the
	side length that suits its anchor. Without a title the mark is lifted by
	the anchor's world-space half-height (its axis-aligned extent, not Size.Y -
	the plot signs are rotated) plus a gap plus half the mark.

	Lifetime rides on the billboard instance: it's parented under the anchor,
	so it goes away with the sign clone (ClearSetup) or with the anchor
	streaming out, and the Trove attached to it drops the attribute listeners
	at the same time. The Hub anchors are re-attached whenever they stream
	back in.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local AffordabilityConfig = require(ReplicatedStorage.Shared.Configs.AffordabilityConfig)

--//Packages
local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)
local NoticeBillboard = require(ReplicatedStorage.Shared.Packages.NoticeBillboard)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Cache
-- Resolved on first use, not at module scope: init.client.luau requires every
-- controller synchronously, so a wait out here stalls every controller queued
-- behind this one until the asset replicates.
local noticeTemplate: Instance? = nil
local function NoticeTemplate(): Instance
	if not noticeTemplate then
		noticeTemplate = InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets", "BillBoards", "NoticeGui" }, "AffordNotice")
	end
	return noticeTemplate :: Instance
end

local localPlayer = Players.LocalPlayer

local AffordNoticeController = {}

-- Half of the part's axis-aligned extent along world Y - what "the top of
-- the anchor" means once the part is rotated.
local function GetWorldHalfHeight(part: BasePart): number
	local cframe, size = part.CFrame, part.Size
	return (
		math.abs(cframe.RightVector.Y) * size.X
		+ math.abs(cframe.UpVector.Y) * size.Y
		+ math.abs(cframe.LookVector.Y) * size.Z
	) / 2
end

-- Stacks both billboards in camera space so tilting the view keeps the gap:
-- the "!" shares the title's placement and sits NOTICE_GAP studs above its top
-- edge. The title's size in studs is its NoticeTitleSize attribute (Studio),
-- since BillboardTextScaler redraws it in pixels. The title's adornee streams
-- on its own; while it's out the "!" is hidden (RefreshVisible in Attach)
-- rather than jumping to the anchor with the title's offsets.
local function AlignWithTitle(notice: BillboardGui, title: BillboardGui, side: number, canvas: number)
	notice.Adornee = title.Adornee
	notice.StudsOffset = title.StudsOffset
	notice.StudsOffsetWorldSpace = title.StudsOffsetWorldSpace
	notice.ExtentsOffset = title.ExtentsOffset
	notice.ExtentsOffsetWorldSpace = title.ExtentsOffsetWorldSpace
	notice.MaxDistance = title.MaxDistance
	local titleSize = title:GetAttribute("NoticeTitleSize") or Vector2.new(title.Size.X.Scale, title.Size.Y.Scale)
	local lift = side / 2 + AffordabilityConfig.NOTICE_GAP
	notice.SizeOffset = Vector2.new(
		title.SizeOffset.X * titleSize.X / canvas,
		((title.SizeOffset.Y + 0.5) * titleSize.Y + lift) / canvas
	)
end

-- Clones the "!" onto `anchor` and keeps it in step with the given keys'
-- Affordable* attributes until the billboard is destroyed.
function AffordNoticeController.Attach(anchor: BasePart, keys: { string }, side: number, title: BillboardGui?)
	local template = NoticeTemplate()
	-- Template resolution can yield. Check ownership after it returns.
	if anchor:FindFirstChild(template.Name) then
		return
	end
	local notice = template:Clone() :: BillboardGui
	local canvas = NoticeBillboard.FitCanvas(notice, side)
	-- The template's authored StudsOffset was for whatever it was last adorned
	-- to; the placement is recomputed from this anchor's own bounds.
	notice.StudsOffset = Vector3.zero
	-- SizeOffset is 0 so the anchor point is the billboard's centre: top of the
	-- part, plus the gap, plus half the mark to lift its bottom edge up to there.
	notice.StudsOffsetWorldSpace = Vector3.new(0, GetWorldHalfHeight(anchor) + AffordabilityConfig.NOTICE_GAP + side / 2, 0)
	notice.Adornee = anchor
	notice.Enabled = false

	-- UIScale in place *before* parenting: the Notice image is tagged Wiggle,
	-- and parenting is what binds it, so Wiggle's ensureUIScale finds this one
	-- and shares it (its "follow the base" logic composes with the pop tween)
	-- instead of adding a second UIScale for the two to fight over.
	local image = notice:FindFirstChildWhichIsA("GuiObject") or notice
	local popScale = image:FindFirstChildOfClass("UIScale")
	if not popScale then
		popScale = Instance.new("UIScale")
		popScale.Parent = image
	end

	notice.Parent = anchor

	local trove = Trove.new()
	trove:AttachToInstance(notice)

	if title then
		AlignWithTitle(notice, title, side, canvas)
	end

	local function Pop()
		popScale.Scale = 0
		TweenService:Create(
			popScale,
			TweenInfo.new(AffordabilityConfig.NOTICE_POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		):Play()
	end

	local function RefreshVisible()
		if title and not title.Adornee then
			notice.Enabled = false
			return
		end
		for _, key in keys do
			if localPlayer:GetAttribute(AffordabilityConfig.AttributeName(key)) ~= nil then
				notice.Enabled = true
				return
			end
		end
		notice.Enabled = false
	end

	for _, key in keys do
		local attributeName = AffordabilityConfig.AttributeName(key)
		trove:Connect(localPlayer:GetAttributeChangedSignal(attributeName), function()
			RefreshVisible()
			-- A new target for this key (first affordable, or moved on after a
			-- purchase) - not a key going nil while another keeps the mark up.
			if localPlayer:GetAttribute(attributeName) ~= nil then
				Pop()
			end
		end)
	end

	if title then
		trove:Connect(title:GetPropertyChangedSignal("Adornee"), function()
			local wasShown = notice.Enabled
			AlignWithTitle(notice, title, side, canvas)
			RefreshVisible()
			if notice.Enabled and not wasShown then
				Pop()
			end
		end)
	end

	RefreshVisible()
	if notice.Enabled then
		Pop()
	end
end

-- Workspace.Map.Hub.<shop folder>.<shop model>.Anchor: Map/Hub/the shop
-- folder are Folders (always replicated), the inner Model and its Anchor
-- stream - so each level below the folder is observed persistently and a
-- streamed-back Anchor gets a fresh billboard. A streamed-out Anchor is
-- destroyed client-side together with the billboard under it.
local function WatchShop(hub: Instance, shopName: string, keys: { string })
	InstanceUtils.ObserveChild(hub, shopName, function(folder)
		InstanceUtils.ObserveChildPersistent(folder, shopName, function(model)
			InstanceUtils.ObserveChildPersistent(model, "Anchor", function(anchor)
				if anchor:IsA("BasePart") then
					-- Stacked over the shop's title when it has one; a plain mark
					-- over the anchor otherwise.
					local title = model:FindFirstChild("BillboardGui")
					local titleGui = if title and title:IsA("BillboardGui") then title else nil
					AffordNoticeController.Attach(anchor, keys, AffordabilityConfig.NOTICE_SIZE_SHOP, titleGui)
				end
			end)
		end)
	end)
end

function AffordNoticeController.Start()
	local hub = workspace:WaitForChild("Map"):WaitForChild("Hub")
	WatchShop(hub, "Aura & Trail Shop", { "Trail", "Aura" })
end

return AffordNoticeController
