--[[
	TrainingController

	Owner-only, single-plot cosmetic setup: when the local player's own plot
	is (re)assigned, clones UpgradeSign/UpgradeTrainingSign/<TrainingConfig.MODELS_FOLDER>.<level>
	at this plot's BaseItemsSpawnCFrames markers, purely client-side - these
	Instances only ever exist in the local player's own Instance tree, never
	replicated or visible to anyone else. Wires the UpgradeTrainingSign's
	button (its SurfaceGui lives on the sign's Anchor part) to fire the
	upgrade remote, hangs the "you can afford this" "!" off that same Anchor
	through AffordNoticeController, and swaps the barbell model (with
	pop-out/pop-in juice) whenever PlayerData.TrainingLevel changes. The
	dashed ring round the rack showing where it triggers (TrainingRangeRing)
	goes with the same setup.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local AffordabilityConfig = require(ReplicatedStorage.Shared.Configs.AffordabilityConfig)
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Packages
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

--//Controllers
local AffordNoticeController = require(script.Parent.Parent.UI.AffordNoticeController)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)

--//Modules
local TrainingRangeRing = require(script.Parent.TrainingRangeRing)

local BaseModels = ReplicatedStorage.Shared.Assets.BaseModels

local localPlayer = Players.LocalPlayer

local TrainingController = {}

-- () whenever a new rack model is standing.
TrainingController.ModelChanged = Signal.new()

-- The rack model for `level`, nil if the folder or level is missing.
local function TrainingTemplate(level: number): Model?
	local folder = BaseModels:FindFirstChild(TrainingConfig.MODELS_FOLDER)
	local template = folder and folder:FindFirstChild(tostring(level))
	return if template and template:IsA("Model") then template else nil
end

-- The floor's height under a rack pivoted at `rest`: the bottom of the
-- level's model there (every level stands on the same floor).
local function FeetY(rest: CFrame, template: Model?): number
	if not template then
		return rest.Position.Y
	end
	local box, size = template:GetBoundingBox()
	return rest.Position.Y + (box.Position.Y - template:GetPivot().Position.Y) - size.Y / 2
end

local setupContainer: Folder? = nil -- holds this session's cloned models; recreated on every (re)assignment
local trainingModel: Model? = nil
local trainingRestCFrame: CFrame? = nil -- the TrainingCFrame marker's CFrame, cached once per assignment
local upgradeSignGui: { Price: TextLabel, Counter: TextLabel } | nil = nil
local ownedPlotFolder: Instance? = nil -- the plot setupContainer currently belongs to, if any

local function ClearSetup()
	if setupContainer then
		setupContainer:Destroy()
		setupContainer = nil
	end
	trainingModel = nil
	trainingRestCFrame = nil
	upgradeSignGui = nil
	ownedPlotFolder = nil
end

local function RefreshSignText(level: number)
	if not upgradeSignGui then
		return
	end
	if level >= TrainingConfig.MAX_LEVEL then
		upgradeSignGui.Price.Text = "MAX"
		upgradeSignGui.Counter.Text = `{level} (MAX)`
		return
	end
	local nextLevel = level + 1
	upgradeSignGui.Price.Text = `${NumberFormat.Format(TrainingConfig.Levels[nextLevel].UpgradeCost)}`
	upgradeSignGui.Counter.Text = `{level} > {nextLevel}`
end

-- "Pop old one out, then swap to new one": the outgoing model grows 30%
-- with a white Highlight (Quad-out, via ModelUtils.TweenScale), gets
-- destroyed, then the new level's model clones in from slightly below its
-- rest CFrame and settles into place with an Elastic-out landing (via
-- ModelUtils.TweenPivot).
local function SwapTrainingModel(restCFrame: CFrame, level: number)
	local newTemplate = TrainingTemplate(level)
	if not newTemplate then
		return
	end

	local outgoing = trainingModel
	trainingModel = nil

	local function placeNew()
		local model = newTemplate:Clone()
		model.Parent = setupContainer
		model:PivotTo(restCFrame - Vector3.new(0, TrainingConfig.MODEL_POP_OUT_HEIGHT, 0))

		ModelUtils.TweenPivot(
			model,
			restCFrame,
			TrainingConfig.MODEL_POP_IN_TIME,
			Enum.EasingStyle.Elastic,
			Enum.EasingDirection.Out
		)

		trainingModel = model
		TrainingController.ModelChanged:Fire()
	end

	if outgoing then
		local highlight = Instance.new("Highlight")
		highlight.FillColor = Color3.new(1, 1, 1)
		highlight.OutlineColor = Color3.new(1, 1, 1)
		highlight.FillTransparency = TrainingConfig.MODEL_POP_HIGHLIGHT_FILL_TRANSPARENCY
		highlight.OutlineTransparency = TrainingConfig.MODEL_POP_HIGHLIGHT_OUTLINE_TRANSPARENCY
		highlight.Parent = outgoing

		ModelUtils.TweenScale(
			outgoing,
			outgoing:GetScale() * TrainingConfig.MODEL_POP_SCALE_MULTIPLIER,
			TrainingConfig.MODEL_POP_OUT_TIME,
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.Out,
			function()
				outgoing:Destroy()
				placeNew()
			end
		)
	else
		placeNew()
	end
end

local function SpawnTrainingSetup(plotFolder: Instance)
	ClearSetup()

	local plotNumber = plotFolder.Name:match("%d+")
	local markers = plotNumber
		and Workspace:WaitForChild("Functional"):WaitForChild("BaseItemsSpawnCFrames"):FindFirstChild(plotNumber)
	if not markers then
		warn(`TrainingController: no BaseItemsSpawnCFrames markers found for plot '{plotFolder.Name}'`)
		return
	end

	local container = Instance.new("Folder")
	container.Name = "ClientTrainingSetup"
	container.Parent = plotFolder
	setupContainer = container

	-- UpgradeTrainingSign: spawn + wire its button.
	local trainingSign = BaseModels.UpgradeTrainingSign:Clone()
	trainingSign:PivotTo((markers:WaitForChild("UpgradeTrainingSignCFrame") :: BasePart).CFrame)
	trainingSign.Parent = container

	local signAnchor = trainingSign.Anchor :: BasePart
	local frame = signAnchor.UpgradeTrainingGui.Frame
	local upgradeButton = frame.UpgradeButton :: TextButton
	upgradeSignGui = {
		Price = upgradeButton.UpgradePrice :: TextLabel,
		Counter = frame.Frame.UpgradeCounter :: TextLabel,
	}
	upgradeButton.Activated:Connect(function()
		Net:RemoteEvent(RemoteConfig.Training.RequestUpgrade.Name):FireServer()
	end)
	-- Goes away with the sign (it's parented under the Anchor), so ClearSetup
	-- needs nothing extra.
	AffordNoticeController.Attach(signAnchor, { "TrainingUpgrade" }, AffordabilityConfig.NOTICE_SIZE_PLOT_SIGN)

	-- Training model, initial placement (no pop animation on first spawn).
	trainingRestCFrame = (markers:WaitForChild("TrainingCFrame") :: BasePart).CFrame

	local level = localPlayer.PlayerData.TrainingLevel.Value
	local template = TrainingTemplate(level)
	if template then
		local model = template:Clone()
		model:PivotTo(trainingRestCFrame)
		model.Parent = container
		trainingModel = model
		TrainingController.ModelChanged:Fire()
	end
	TrainingRangeRing.Spawn(container, trainingRestCFrame, FeetY(trainingRestCFrame, template))

	RefreshSignText(level)
end

-- The local player's barbell model as currently spawned (nil while none is placed or
-- mid level-swap) - exposed so TutorialController can point at it.
function TrainingController.GetTrainingModel(): Model?
	return trainingModel
end

-- Whether `position` is inside our own barbell's ring, where the server starts a curl.
function TrainingController.IsInTrainingRing(position: Vector3): boolean
	return trainingRestCFrame ~= nil and TrainingConfig.IsInTriggerRange(trainingRestCFrame.Position, position)
end

local function SetupPlot(plotFolder: Instance)
	local isOwner = plotFolder:GetAttribute(PlotConfig.OWNER_ATTRIBUTE) == localPlayer.UserId
	if not isOwner then
		-- Start() calls this for every plot, not just the one we own - only
		-- tear down if this plot is the one our setup actually belongs to,
		-- otherwise every other player's unowned plot would wipe it out.
		if ownedPlotFolder == plotFolder then
			ClearSetup()
		end
		return
	end
	ownedPlotFolder = plotFolder
	SpawnTrainingSetup(plotFolder)
end

function TrainingController.Start()
	local trainingLevelValue = PlayerDataClient.Await("TrainingLevel") :: NumberValue

	trainingLevelValue:GetPropertyChangedSignal("Value"):Connect(function()
		local level = trainingLevelValue.Value
		RefreshSignText(level)
		if trainingModel and trainingRestCFrame then
			SwapTrainingModel(trainingRestCFrame, level)
		end
	end)

	local plotsFolder = Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots")

	local function ListenToPlot(plotFolder: Instance)
		local function Refresh()
			SetupPlot(plotFolder)
		end
		Refresh()
		plotFolder:GetAttributeChangedSignal(PlotConfig.OWNER_ATTRIBUTE):Connect(Refresh)
	end

	for _, plotFolder in plotsFolder:GetChildren() do
		ListenToPlot(plotFolder)
	end
	plotsFolder.ChildAdded:Connect(ListenToPlot)
end

return TrainingController
