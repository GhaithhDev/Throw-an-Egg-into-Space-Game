--[[
	GrowingEggsController

	Drives Main.Frames.GrowingEggs: lists every egg growing in the local
	player's own base and lets ready ones be hatched from the UI instead of
	only via the world ProximityPrompt.

	PlayerData.GrowingEggs never replicates to the client (Manager.SyncToClient
	skips table values), so the list is derived from the real Instances that
	already replicate: the owned plot's GrowingEggs folder (EggId/StartTime/
	ReadyTime attributes per model) - same convention EquipAnimalsController
	uses for BaseAnimals, and GrowingEggGuiController already uses for the
	countdown billboard above each egg.

	SkipTime (per-egg) and GrowAllEggs (header) prompt the GrowOneEgg/GrowAllEggs
	dev products (see GrowingEggsService.RequestSkipEggGrowth/RequestGrowAllEggs) -
	the actual skip only happens once MonetizationService confirms the purchase.
	SkipTime has a world twin: the "Instant Grow" ProximityPrompt
	GrowingEggPromptController puts on the egg model while it's still growing.

	The HUD.LeftIcons.Eggs Notice counts the ready-to-hatch eggs (NoticeCount),
	recounted off the same cards whenever one is added or dropped.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)
local GrowingEggsConfig = require(ReplicatedStorage.Shared.Configs.GrowingEggsConfig)
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local TimeFormat = require(ReplicatedStorage.Shared.Packages.TimeFormat)
local UIRef = require(script.Parent.UIRef)
local NoticeCount = require(script.Parent.NoticeCount)

local localPlayer = Players.LocalPlayer

local GrowingEggsController = {}

local activeEggsList: ScrollingFrame
local growingEggTemplate: Frame
local readyEggTemplate: Frame

local eggCards: { [Model]: Frame } = {}
local trackedGrowingCards: { [Model]: { fill: Frame, timeLabel: TextLabel } } = {}
local eggConnections: { [Model]: { RBXScriptConnection } } = {}
local ownedPlotFolder: Instance? = nil
local eggsNotice: ImageLabel? = nil

-- How long to wait before re-checking an egg whose card was dropped on a hatch
-- press. Long enough for the server's IsHatching to come back on a successful
-- hatch, short enough that a refused one is back in the list almost
-- immediately.
local HATCH_RECHECK_DELAY = 0.5

local function FormatCountdown(secondsLeft: number): string
	if secondsLeft <= 0 then
		return "Ready!"
	end
	-- Ceiled first (FormatClock floors) so it ticks with the egg's billboard.
	return TimeFormat.FormatClock(math.ceil(secondsLeft))
end

-- The server drives readiness through the Ready attribute on the egg model
-- (GrowingEggsService.UpdateGrowingEgg/SkipEggGrowthNow), and it's the same
-- attribute ValidateHatchEgg authorizes on and GrowingEggPromptController swaps
-- the world prompt on - so the card and the prompt always flip together.
local function IsEggReady(eggModel: Model): boolean
	return eggModel:GetAttribute("Ready") == true
end

-- Set by GrowingEggsService.PlayHatchSequence and never cleared: the egg is
-- mid-animation and about to be destroyed, so it has no business in the list.
local function IsEggHatching(eggModel: Model): boolean
	return eggModel:GetAttribute("IsHatching") == true
end

-- Counts cards, not the folder: a card exists for exactly the eggs the list
-- shows, so an egg mid-hatch (or just pressed Hatch on) is already off the
-- badge too.
local function RefreshNotice()
	if not eggsNotice then
		return
	end

	local readyCount = 0
	for eggModel in eggCards do
		if IsEggReady(eggModel) then
			readyCount += 1
		end
	end
	NoticeCount.Set(eggsNotice, readyCount)
end

local function DestroyCard(eggModel: Model)
	local card = eggCards[eggModel]
	if card then
		card:Destroy()
		eggCards[eggModel] = nil
	end
	trackedGrowingCards[eggModel] = nil

	local connections = eggConnections[eggModel]
	if connections then
		for _, connection in connections do
			connection:Disconnect()
		end
		eggConnections[eggModel] = nil
	end

	RefreshNotice()
end

local function RenderCard(eggModel: Model, refs: { fill: Frame, timeLabel: TextLabel }, now: number)
	local startTime = eggModel:GetAttribute("StartTime")
	local readyTime = eggModel:GetAttribute("ReadyTime")
	if not (startTime and readyTime) then
		return
	end

	local fraction = if readyTime > startTime
		then math.clamp((now - startTime) / (readyTime - startTime), 0, 1)
		else 1
	refs.fill.Size = UDim2.new(fraction, 0, 1, 0)
	refs.timeLabel.Text = FormatCountdown(readyTime - now)
end

local function AddEggCard(eggModel: Instance)
	if eggCards[eggModel] then
		return
	end
	if IsEggHatching(eggModel :: Model) then
		return
	end

	local eggId = eggModel:GetAttribute("EggId")
	if typeof(eggId) ~= "string" then
		return
	end

	local isReady = IsEggReady(eggModel :: Model)
	local template = if isReady then readyEggTemplate else growingEggTemplate
	local card = template:Clone()
	card.Name = eggId
	card.Visible = true

	local eggName = eggModel:GetAttribute("EggName")
	local eggPicture = card:FindFirstChild("EggPicture") :: ImageLabel?
	if eggPicture then
		eggPicture.Image = EggsConfig.GetEggImage(eggName, eggModel:GetAttribute("Mutation"))
	end

	if isReady then
		local hatchFrame = card:FindFirstChild("HatchEggs")
		local hatchButton = hatchFrame and hatchFrame:FindFirstChildOfClass("TextButton")
		if hatchButton then
			hatchButton.Activated:Connect(function()
				Net:RemoteEvent(RemoteConfig.Eggs.HatchEgg.Name):FireServer(eggId)
				-- Dropped now rather than when IsHatching replicates back, so
				-- the list reacts instantly and the button can't be pressed
				-- twice. The server is still free to refuse (TryStartHatch's
				-- ownership and IsHatching guards), and a refusal changes no
				-- attribute - so the re-check below is the only thing that can
				-- bring the card back. AddEggCard is a no-op once IsHatching
				-- has landed.
				DestroyCard(eggModel :: Model)
				task.delay(HATCH_RECHECK_DELAY, function()
					if eggModel.Parent then
						AddEggCard(eggModel)
					end
				end)
			end)
		end
	else
		local barFrame = card:FindFirstChild("BarFrame")
		local fill = barFrame and barFrame:FindFirstChild("Fill")
		local timeLabel = barFrame and barFrame:FindFirstChild("TextLabel")
		if fill and timeLabel then
			local refs = { fill = fill :: Frame, timeLabel = timeLabel :: TextLabel }
			trackedGrowingCards[eggModel] = refs
			-- Rendered before parenting so the template's placeholder time
			-- never shows while waiting for the next refresh tick.
			RenderCard(eggModel :: Model, refs, Workspace:GetServerTimeNow())
		end

		local skipFrame = card:FindFirstChild("SkipTime")
		local skipButton = skipFrame and skipFrame:FindFirstChildOfClass("TextButton")
		if skipButton then
			skipButton.Activated:Connect(function()
				Net:RemoteEvent(RemoteConfig.Eggs.RequestSkipEggGrowth.Name):FireServer(eggId)
			end)
		end
	end

	card.Parent = activeEggsList
	eggCards[eggModel :: Model] = card
	RefreshNotice()

	eggConnections[eggModel :: Model] = {
		-- Hooked for ready cards too, not just growing ones: a restored fully
		-- grown egg gets Ready applied by the growth loop *after* the model is
		-- parented, so the card can be built before the attribute lands.
		eggModel:GetAttributeChangedSignal("Ready"):Connect(function()
			if IsEggReady(eggModel :: Model) == isReady then
				return
			end
			DestroyCard(eggModel :: Model)
			AddEggCard(eggModel)
		end),
		-- Covers hatches started from the world ProximityPrompt (which never
		-- goes through this card's button) and is the safety net if the
		-- UI-press re-check above put a card back before a slow IsHatching
		-- landed.
		eggModel:GetAttributeChangedSignal("IsHatching"):Connect(function()
			if IsEggHatching(eggModel :: Model) then
				DestroyCard(eggModel :: Model)
			end
		end),
	}
end

local function RemoveEggCard(eggModel: Instance)
	DestroyCard(eggModel :: Model)
end

local function ClearEggCards()
	for eggModel in eggCards do
		DestroyCard(eggModel)
	end
end

-- GrowingEggs is created lazily (only once the player places their first
-- egg), so this has to also run if/when it first shows up under the owned
-- plot, not just once at setup - see WatchOwnedPlot below.
local function HookGrowingEggsFolder(folder: Instance)
	ClearEggCards()
	for _, eggModel in folder:GetChildren() do
		AddEggCard(eggModel)
	end
	folder.ChildAdded:Connect(AddEggCard)
	folder.ChildRemoved:Connect(RemoveEggCard)
end

local function WatchOwnedPlot(plotFolder: Instance)
	local existing = plotFolder:FindFirstChild("GrowingEggs")
	if existing then
		HookGrowingEggsFolder(existing)
	end

	plotFolder.ChildAdded:Connect(function(child: Instance)
		if child.Name == "GrowingEggs" then
			HookGrowingEggsFolder(child)
		end
	end)
	plotFolder.ChildRemoved:Connect(function(child: Instance)
		if child.Name == "GrowingEggs" then
			ClearEggCards()
		end
	end)
end

local function BuildUI(mainFrames: Instance)
	local growingEggsFrame = mainFrames:WaitForChild("GrowingEggs") :: Frame
	activeEggsList = growingEggsFrame:WaitForChild("ActiveEggs") :: ScrollingFrame

	local listLayout = activeEggsList:WaitForChild("UIListLayout")
	growingEggTemplate = listLayout:WaitForChild("GrowingEggTemplate") :: Frame
	readyEggTemplate = listLayout:WaitForChild("ReadytoHatchEggTemplate") :: Frame

	-- The raised header keeps its contents inside Main; the flat one held them
	-- directly.
	local header = growingEggsFrame:WaitForChild("Header")
	while not (header:FindFirstChild("Main") or header:FindFirstChild("GrowAllEggs")) do
		header.ChildAdded:Wait()
	end
	header = header:FindFirstChild("Main") or header
	local growAllFrame = header:FindFirstChild("GrowAllEggs")
	local growAllButton = growAllFrame and growAllFrame:FindFirstChildOfClass("TextButton")
	if growAllButton then
		growAllButton.Activated:Connect(function()
			Net:RemoteEvent(RemoteConfig.Eggs.RequestGrowAllEggs.Name):FireServer()
		end)
	end
end

local function UpdateCountdowns()
	local now = Workspace:GetServerTimeNow()
	for eggModel, refs in trackedGrowingCards do
		if not eggModel.Parent then
			trackedGrowingCards[eggModel] = nil
			continue
		end

		RenderCard(eggModel, refs, now)
	end
end

function GrowingEggsController.Start()
	local mainFrames = UIRef.Await({ "Main", "Frames" })
	BuildUI(mainFrames)
	-- Before any plot is watched, so the first cards already count.
	eggsNotice = UIRef.Await({ "HUD", "LeftIcons", "Eggs", "Main", "Notice" }) :: ImageLabel
	RefreshNotice()

	local plotsFolder = Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots")

	local function ListenToPlot(plotFolder: Instance)
		local function Refresh()
			if plotFolder:GetAttribute(PlotConfig.OWNER_ATTRIBUTE) ~= localPlayer.UserId then
				return
			end
			if ownedPlotFolder == plotFolder then
				return -- already watching this plot
			end
			ownedPlotFolder = plotFolder
			WatchOwnedPlot(plotFolder)
		end
		Refresh()
		plotFolder:GetAttributeChangedSignal(PlotConfig.OWNER_ATTRIBUTE):Connect(Refresh)
	end

	for _, plotFolder in plotsFolder:GetChildren() do
		ListenToPlot(plotFolder)
	end
	plotsFolder.ChildAdded:Connect(ListenToPlot)

	task.spawn(function()
		while true do
			task.wait(GrowingEggsConfig.GUI_REFRESH_INTERVAL)
			UpdateCountdowns()
		end
	end)
end

return GrowingEggsController
