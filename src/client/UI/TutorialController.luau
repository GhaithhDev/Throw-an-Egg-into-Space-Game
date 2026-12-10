--[[
	TutorialController

	Walks a new player through TutorialConfig.Sections, in order, showing the step
	banner (TutorialBanner) and guiding them to each step's target with both a line
	of arrows on the ground (GuideTrail, feet -> the floor under the target) and an
	ObjectiveIndicator arrow with the focus overlay. The server (TutorialService) owns
	progress: it tells us which sections are done over TutorialInfoUpdated and we show
	the first one that isn't.

	While a step is active the HUD is held away (HideHUDController), leaving only the
	groups that step needs (TutorialConfig.KeepHUD). The banner steps aside while a
	popup is open: then the spotlit button is the instruction.

	Targets that can change under the player (nearest egg, the egg that's ready) are re-picked every TutorialConfig.TargetRefreshInterval seconds
	from one RenderStepped loop, which also ticks the WaitEgg countdown.

	The UI sections (BuyTrail, DailyReward) are "flows": while
	their frame is closed the arrow + guide line lead to the shop stand (DailyRewards has no
	stand, so it is opened outright and reopened if closed early); once it is open the
	3D pointer stops and UIHighlightController spotlights the button to press. When the
	server marks the section done while the frame is still open, the X is spotlit
	instead and the next section waits for the frame to close.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TrailsConfig = require(ReplicatedStorage.Shared.Configs.TrailsConfig)
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local TimeFormat = require(ReplicatedStorage.Shared.Packages.TimeFormat)

--//Controllers
local DailyRewardsController = require(script.Parent.DailyRewardsController)
local GrowingEggGuiController = require(script.Parent.Parent.Eggs.GrowingEggGuiController)
local GuideTrail = require(script.Parent.GuideTrail)
local HideHUDController = require(script.Parent.HideHUDController)
local ObjectiveIndicatorController = require(script.Parent.ObjectiveIndicatorController)
local PopupController = require(script.Parent.PopupController)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local TreadmillController = require(script.Parent.Parent.Plot.TreadmillController)
local UIHighlightController = require(script.Parent.UIHighlightController)
local UIRef = require(script.Parent.UIRef)

--//Modules
local TutorialBanner = require(script.Parent.Tutorial.TutorialBanner)
local TutorialSpots = require(script.Parent.Tutorial.TutorialSpots)

local localPlayer = Players.LocalPlayer
local sectionsOrder = TutorialConfig.Sections

-- The key the tutorial holds the HUD away under (HideHUDController.SetHold).
local HUD_HOLD = "Tutorial"
-- What a step missing from TutorialConfig.KeepHUD keeps: one shared table, so
-- SyncHUDHold can tell by identity whether the kept groups changed.
local KEEP_NOTHING: { string } = {}

local TutorialController = {}

--//UI
local framesFolder: Instance

--//Cache
local tutorialInfo = nil
local activeTutorial: string? = nil
local character: Model? = nil
local renderConnection: RBXScriptConnection? = nil
local playerBase: Instance? = nil
local currentTarget: Instance? = nil -- what the guide line and the indicator point at right now
local heldKeep: { string }? = nil -- the HUD groups the tutorial's hold keeps; nil while it holds nothing
local nextTargetRefresh = 0
local reopenAt: number? = nil -- when a flow's self-opened frame gets reopened after being closed early
local closing: { frame: Frame, connection: RBXScriptConnection }? = nil -- the close phase, while a done section's frame is still open

------------------------------------------------------------------------
-- Lookups
------------------------------------------------------------------------

local function CharacterPosition(): Vector3?
	return if character then character:GetPivot().Position else nil
end

local function GetPlayerBase(): Instance?
	for _, base in Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots"):GetChildren() do
		if base:GetAttribute("Owner") == localPlayer.UserId and base:IsA("Folder") then
			return base
		end
	end
	return nil
end

local function WaitUntilBase()
	while not playerBase do
		playerBase = GetPlayerBase()
		if not playerBase then
			task.wait()
		end
	end
end

-- The PlotLevelN model (the pen itself), not the UpgradeSign that sits next to it.
local function GetBaseModel(): Model?
	if not playerBase then
		return nil
	end
	for _, child in playerBase:GetChildren() do
		if child:IsA("Model") and child.Name:match("^PlotLevel") then
			return child
		end
	end
	return playerBase:FindFirstChildWhichIsA("Model")
end

-- Eggs sit inside nest models under Spawns.Eggs (dropped ones directly in the folder);
-- the egg model is the one carrying the EggName attribute.
local function NearestEgg(): Model?
	local origin = CharacterPosition()
	local functional = Workspace:FindFirstChild("Functional")
	local spawns = functional and functional:FindFirstChild("Spawns")
	local eggsFolder = spawns and spawns:FindFirstChild("Eggs")
	if not origin or not eggsFolder then
		return nil
	end
	local best: Model? = nil
	local bestDistance = math.huge
	for _, descendant in eggsFolder:GetDescendants() do
		if descendant:IsA("Model") and descendant:GetAttribute("EggName") ~= nil then
			local distance = (descendant:GetPivot().Position - origin).Magnitude
			if distance < bestDistance then
				best, bestDistance = descendant, distance
			end
		end
	end
	return best
end

-- The egg growing in our base: a Ready one if there is one, else the first.
local function GrowingEgg(): Model?
	local folder = playerBase and playerBase:FindFirstChild("GrowingEggs")
	if not folder then
		return nil
	end
	local first: Model? = nil
	for _, egg in folder:GetChildren() do
		if egg:IsA("Model") then
			if egg:GetAttribute("Ready") then
				return egg
			end
			first = first or egg
		end
	end
	return first
end

-- The client-spawned treadmill model, or its marker part before it exists.
local function TreadmillTarget(): Instance?
	local model = TreadmillController.GetTreadmillModel()
	if model then
		return model
	end
	local plotNumber = playerBase and playerBase.Name:match("%d+")
	local functional = Workspace:FindFirstChild("Functional")
	local markersFolder = functional and functional:FindFirstChild("BaseItemsSpawnCFrames")
	local markers = plotNumber and markersFolder and markersFolder:FindFirstChild(plotNumber)
	return markers and markers:FindFirstChild("TreadmillCFrame")
end

-- A Hub shop's model (Map.Hub.<shop>.<shop>, the thing AffordNoticeController hangs the
-- "!" on) to walk to. It streams, so while it is out the walk-up marker part
-- (Functional.OpenFrames.<frame>, an invisible box) stands in - arrow only, no box.
local function ShopTarget(shopName: string, frameName: string): (Instance?, boolean)
	local map = Workspace:FindFirstChild("Map")
	local hub = map and map:FindFirstChild("Hub")
	local folder = hub and hub:FindFirstChild(shopName)
	local model = folder and folder:FindFirstChild(shopName)
	if model and model:IsA("Model") then
		return model, true
	end
	local functional = Workspace:FindFirstChild("Functional")
	local openFrames = functional and functional:FindFirstChild("OpenFrames")
	return openFrames and openFrames:FindFirstChild(frameName), false
end

-- The cheapest item still for sale, by the same rule the server grants cash for
-- (lowest CashCost, ties on id): `isForSale(id)` reads the card, since a card's buy
-- button is only shown while the item is unowned.
local function CheapestForSale(items: { [string]: { CashCost: number } }, isForSale: (string) -> boolean): string?
	local bestId: string?, bestCost: number?
	for id, item in items do
		if not isForSale(id) then
			continue
		end
		if not bestCost or item.CashCost < bestCost or (item.CashCost == bestCost and id < bestId :: string) then
			bestId, bestCost = id, item.CashCost
		end
	end
	return bestId
end

-- Aura/Trail.Trails.<trailId>.BuywithCash.<TextButton> (TrailsAndAurasController
-- hides the BuywithCash frame once owned).
local function NextTrailButton(frame: Instance): GuiObject?
	local list = frame:FindFirstChild("Trails")
	local function buyFrame(id: string): GuiObject?
		local card = list and list:FindFirstChild(id)
		local buy = card and card:FindFirstChild("BuywithCash")
		return if buy and buy:IsA("GuiObject") then buy else nil
	end
	local id = CheapestForSale(TrailsConfig.Items, function(trailId)
		local buy = buyFrame(trailId)
		return buy ~= nil and buy.Visible
	end)
	local buy = id and buyFrame(id)
	return buy and buy:FindFirstChildOfClass("TextButton")
end

-- The frame's registered close button (PopupController's CloseButton ObjectValue), or
-- Header.X for frames registered in code (DailyRewards).
local function CloseButtonOf(frame: Instance): GuiObject?
	local value = frame:FindFirstChild("CloseButton")
	local button = if value and value:IsA("ObjectValue") then value.Value else nil
	if not button then
		local header = frame:FindFirstChild("Header")
		button = header and header:FindFirstChild("X")
	end
	return if button and button:IsA("GuiObject") then button else nil
end

------------------------------------------------------------------------
-- Guide line + indicator
------------------------------------------------------------------------

local function ClearTarget()
	if currentTarget then
		ObjectiveIndicatorController.Stop(currentTarget)
		currentTarget = nil
	end
	GuideTrail.Hide()
end

local function ClearHighlight()
	if UIHighlightController.IsHighlighting() then
		UIHighlightController.Clear()
	end
end

local function SetTarget(target: Instance?, sectionName: string, showBox: boolean)
	if target == currentTarget then
		return
	end
	ClearTarget()
	if not target then
		return
	end
	currentTarget = target
	ObjectiveIndicatorController.Point(target, {
		Label = TutorialConfig.IndicatorLabel[sectionName],
		ShowBox = showBox,
		Focus = true,
	})
	local goal = TutorialSpots.GroundUnder(target)
	if goal then
		GuideTrail.Show(goal)
	end
end

local function SetHighlight(button: GuiObject?)
	if not button then
		ClearHighlight()
	elseif not UIHighlightController.IsHighlighting(button) then
		UIHighlightController.Highlight(button)
	end
end

-- What each section points at, and whether the indicator should box it (the base is
-- the whole floor, so no box there).
local sectionTargets: { [string]: () -> (Instance?, boolean) } = {
	Steal = function()
		return NearestEgg(), true
	end,
	Escape = function()
		return GetBaseModel().PrimaryPart, false
	end,
	PlaceEgg = function()
		return GetBaseModel().PrimaryPart, false
	end,
	HatchEgg = function()
		return GrowingEgg(), true
	end,
	PlacePet = function()
		return GetBaseModel().PrimaryPart, false
	end,
	Treadmill = function()
		return TreadmillTarget(), true
	end,
}

-- The UI sections. Frame = the Main.Frames popup the step happens in (nil for a
-- button that is always on screen); Stand = where to walk while it is closed; Open =
-- open it ourselves instead; Button = what to spotlight once it is open; the X is
-- CloseButtonOf(frame).
type Flow = {
	Frame: string?,
	Stand: (() -> (Instance?, boolean))?,
	Open: boolean?,
	Button: (frame: Instance?) -> GuiObject?,
}

local sectionFlows: { [string]: Flow } = {
	BuyTrail = {
		Frame = "Aura/Trail",
		Stand = function()
			return ShopTarget("Aura & Trail Shop", "Aura/Trail")
		end,
		Button = function(frame)
			return frame and NextTrailButton(frame)
		end,
	},
	DailyReward = {
		Frame = "DailyRewards",
		Open = true,
		Button = function()
			return DailyRewardsController.GetClaimButton()
		end,
	},
}

local function FlowFrame(flow: Flow): Frame?
	local frame = flow.Frame and framesFolder:FindFirstChild(flow.Frame)
	return if frame and frame:IsA("Frame") then frame else nil
end

-- Frame closed: lead to the stand (or open it ourselves); frame open: spotlight the button.
local function RefreshFlow(sectionName: string, flow: Flow)
	local frame = FlowFrame(flow)
	if flow.Frame and not (frame and frame.Visible) then
		ClearHighlight()
		if flow.Open and frame then
			local now = os.clock()
			if not reopenAt then
				reopenAt = now + TutorialConfig.ReopenDelay
			elseif now >= reopenAt then
				reopenAt = nil
				PopupController.Open(frame)
			end
		end
		local target, showBox = nil, false
		if flow.Stand then
			target, showBox = flow.Stand()
		end
		SetTarget(target, sectionName, showBox)
		return
	end
	ClearTarget()
	SetHighlight(flow.Button(frame))
end

-- A popup's header and X sit under the banner, so it steps aside while one is
-- open; the spotlit button (or X) is the instruction then.
local function BannerShouldShow(): boolean
	return activeTutorial ~= nil and not PopupController.IsAnyOpen()
end

local function RefreshTarget()
	if closing then
		return -- the X is spotlit; nothing else to point at until the frame closes
	end
	local flow = activeTutorial and sectionFlows[activeTutorial]
	if flow then
		RefreshFlow(activeTutorial :: string, flow)
		return
	end
	local pick = activeTutorial and sectionTargets[activeTutorial]
	if not pick then
		ClearTarget()
		return
	end
	local target, showBox = pick()
	SetTarget(target, activeTutorial :: string, showBox)
end

------------------------------------------------------------------------
-- Sections
------------------------------------------------------------------------

local function ShowSection(sectionName: string)
	TutorialBanner.ShowStep(sectionName, table.find(sectionsOrder, sectionName) or 1, #sectionsOrder)
	TutorialBanner.SetVisible(BannerShouldShow())
	nextTargetRefresh = 0
	reopenAt = os.clock() -- a flow that opens its own frame does so right away
	RefreshTarget()
end

local function Update()
	TutorialBanner.SetVisible(BannerShouldShow()) -- every frame, so it's gone before a popup grows over it
	local now = os.clock()
	if now >= nextTargetRefresh then
		nextTargetRefresh = now + TutorialConfig.TargetRefreshInterval
		RefreshTarget()
	end

	if activeTutorial == "WaitEgg" then
		local egg = GrowingEgg()
		local secondsLeft = egg and GrowingEggGuiController.GetSecondsLeft(egg)
		if not secondsLeft then
			return -- no egg yet / billboard hasn't rendered; keep the static section text
		end
		if secondsLeft <= 0 then
			TutorialBanner.SetTitle(TutorialConfig.EggReadyText)
		else
			TutorialBanner.SetTitle(`{TutorialConfig.Text.WaitEgg} {TimeFormat.FormatClock(secondsLeft)}`)
		end
	end
end

-- Holds the HUD away while a step is active, keeping that step's groups
-- (TutorialConfig.KeepHUD). A hold's kept groups are fixed when it is taken, so
-- a step that keeps different ones releases it and takes it again; both land in
-- one frame, so the groups that stay hidden never come back in between. The
-- hold also hides the Hide Gui icon and ignores Tab (HideGuiButtonController).
local function SyncHUDHold()
	local keep = if activeTutorial then TutorialConfig.KeepHUD[activeTutorial] or KEEP_NOTHING else nil
	if keep == heldKeep then
		return
	end
	HideHUDController.SetHold(HUD_HOLD, false)
	if keep then
		HideHUDController.SetHold(HUD_HOLD, true, keep)
	end
	heldKeep = keep
end

local function OnSectionCompleted()
	activeTutorial = nil
	for _, sectionName in sectionsOrder do
		if not tutorialInfo[sectionName] then
			activeTutorial = sectionName
			break
		end
	end

	ClearTarget()
	ClearHighlight()
	SyncHUDHold()

	if not activeTutorial then
		TutorialBanner.SetVisible(false)
		if renderConnection then
			renderConnection:Disconnect()
			renderConnection = nil
		end
	end
end

-- Re-derives the active section from the progress table and shows it if it changed.
-- A section completed out of order (a trail bought during PlacePet) leaves the active
-- one alone, so it isn't shown again.
local function SyncActiveSection()
	local previous = activeTutorial
	OnSectionCompleted()
	if activeTutorial and activeTutorial ~= previous then
		ShowSection(activeTutorial)
	elseif activeTutorial then
		RefreshTarget()
	end
end

local function ExitClosePhase()
	local phase = closing
	if not phase then
		return
	end
	closing = nil
	phase.connection:Disconnect()
	ClearHighlight()
end

-- The section is done but its frame is still up: spotlight the X and hold the next
-- section until the frame closes (the X, walking out of the shop's zone, or a
-- section change while we wait all count).
local function EnterClosePhase(frame: Frame)
	ExitClosePhase()
	ClearTarget()
	SetHighlight(CloseButtonOf(frame))
	closing = {
		frame = frame,
		connection = frame:GetPropertyChangedSignal("Visible"):Connect(function()
			if not frame.Visible then
				ExitClosePhase()
				SyncActiveSection()
			end
		end),
	}
end

function TutorialController.Start()
	local mainGui = UIRef.Main()
	framesFolder = mainGui:WaitForChild("Frames")
	TutorialBanner.Await()

	tutorialInfo = Net:RemoteFunction(RemoteConfig.Tutorial.GetTutorialData.Name):InvokeServer()
	if not tutorialInfo then
		warn("Tutorial data cannot be found")
		return
	end
	if tutorialInfo == "Completed" then
		return
	end

	character = localPlayer.Character or localPlayer.CharacterAdded:Wait()
	localPlayer.CharacterAdded:Connect(function(newCharacter)
		character = newCharacter
		-- re-point from the new character on the next tick
		ClearTarget()
		nextTargetRefresh = 0
	end)

	Net:RemoteEvent(RemoteConfig.Tutorial.TutorialInfoUpdated.Name).OnClientEvent:Connect(function(newTutorialInfo)
		--SoundController.PlayLocalSound(SoundService.SFX.sparkles)
		tutorialInfo = newTutorialInfo
		if closing then
			return -- already holding for a frame to close; SyncActiveSection runs then
		end
		-- the active section just finished inside its frame: close it before moving on
		local flow = activeTutorial and newTutorialInfo[activeTutorial] and sectionFlows[activeTutorial]
		local frame = flow and FlowFrame(flow)
		if frame and frame.Visible then
			EnterClosePhase(frame)
			return
		end
		SyncActiveSection()
	end)

	OnSectionCompleted()
	if not activeTutorial then
		return
	end

	renderConnection = RunService.RenderStepped:Connect(Update)
	WaitUntilBase()
	if activeTutorial then
		ShowSection(activeTutorial)
	end
end

return TutorialController
