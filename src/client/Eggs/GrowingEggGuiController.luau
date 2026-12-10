--//Services
local MouseService = game:GetService("MouseService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)
local GrowingEggsConfig = require(ReplicatedStorage.Shared.Configs.GrowingEggsConfig)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local MutationLabel = require(ReplicatedStorage.Shared.Packages.MutationLabel)
local PartUtils = require(ReplicatedStorage.Shared.Packages.PartUtils)
local TimeFormat = require(ReplicatedStorage.Shared.Packages.TimeFormat)

local GrowingEggGuiTemplate = ReplicatedStorage.Shared.Assets.BillBoards.EggGui

local GrowingEggGuiController = {}

local trackedBillboards: { [Model]: BillboardGui } = {}

-- The whole-second value each billboard was last rendered from, so other UI
-- (TutorialController's WaitEgg text) can show exactly what the egg shows and
-- flip on the same tick.
local lastSecondsLeft: { [Model]: number } = {}

local function FormatCountdown(secondsLeft: number): string
	if secondsLeft <= 0 then
		return "Ready!"
	end
	return TimeFormat.FormatClock(secondsLeft)
end

local function RenderCountdown(eggModel: Model, billboard: BillboardGui, now: number)
	local textLabel = billboard.Frame:FindFirstChild("TimeToHatch") :: TextLabel?
	local readyTime = eggModel:GetAttribute("ReadyTime")
	if textLabel and readyTime then
		local secondsLeft = math.ceil(readyTime - now)
		lastSecondsLeft[eggModel] = secondsLeft
		textLabel.Text = FormatCountdown(secondsLeft)
		textLabel.Visible = true
	end
end

local function TrackEgg(eggModel: Model)
	if trackedBillboards[eggModel] then
		return
	end
	task.wait(.1)

	local billboard = GrowingEggGuiTemplate:Clone()
	
	billboard.Adornee = eggModel.PrimaryPart
	
	billboard.Size = GrowingEggsConfig.GUI_SIZE
	local distanceToTop = (ModelUtils.GetModelTop(eggModel) - eggModel:GetPivot().Position).Magnitude
	billboard.StudsOffset = Vector3.new(0,distanceToTop,0)
	billboard.Enabled = not eggModel:GetAttribute("IsHatching")

	MutationLabel.Apply(billboard.Frame.EggName, eggModel.Name, eggModel:GetAttribute("Mutation"))
	local eggRarity = EggsConfig.GetEggRarity(eggModel.Name)
	if eggRarity then
		billboard.Frame.Rarity.Text = eggRarity
		ReplicatedStorage.Shared.Assets.Gradients[eggRarity]:Clone().Parent = billboard.Frame.Rarity
	end

	-- Everything is filled in before parenting: the template holds placeholder
	-- text (e.g. TimeToHatch) that would otherwise show until the next
	-- GUI_REFRESH_INTERVAL tick.
	RenderCountdown(eggModel, billboard, Workspace:GetServerTimeNow())
	billboard.Parent = eggModel

	trackedBillboards[eggModel] = billboard

	eggModel:GetAttributeChangedSignal("IsHatching"):Connect(function()
		billboard.Enabled = not eggModel:GetAttribute("IsHatching")
	end)

	-- Instant grow and growth boosts shift ReadyTime - reflect it right away.
	eggModel:GetAttributeChangedSignal("ReadyTime"):Connect(function()
		RenderCountdown(eggModel, billboard, Workspace:GetServerTimeNow())
	end)

	eggModel.Destroying:Connect(function()
		trackedBillboards[eggModel] = nil
		lastSecondsLeft[eggModel] = nil
	end)
end

-- ReadyTime is set a moment after the egg model is parented (see
-- GrowingEggsService.SpawnGrowingEgg), so a DescendantAdded pass may see the
-- Model before the attribute exists - fall back to its changed signal.
local function OnDescendantAdded(descendant: Instance)
	if not descendant:IsA("Model") then
		return
	end

	if descendant:GetAttribute("ReadyTime") then
		TrackEgg(descendant)
		return
	end

	local connection: RBXScriptConnection
	connection = descendant:GetAttributeChangedSignal("ReadyTime"):Connect(function()
		if descendant:GetAttribute("ReadyTime") then
			connection:Disconnect()
			TrackEgg(descendant)
		end
	end)
end

local function Update()
	local now = Workspace:GetServerTimeNow()
	for eggModel, billboard in trackedBillboards do
		if not eggModel.Parent then
			trackedBillboards[eggModel] = nil
			lastSecondsLeft[eggModel] = nil
			continue
		end

		RenderCountdown(eggModel, billboard, now)
	end
end

-- Nil until the egg's billboard has rendered at least once.
function GrowingEggGuiController.GetSecondsLeft(eggModel: Model): number?
	return lastSecondsLeft[eggModel]
end

function GrowingEggGuiController.Start()
	local plotsFolder = Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots")

	for _, descendant in plotsFolder:GetDescendants() do
		OnDescendantAdded(descendant)
	end
	plotsFolder.DescendantAdded:Connect(OnDescendantAdded)

	task.spawn(function()
		while true do
			task.wait(GrowingEggsConfig.GUI_REFRESH_INTERVAL)
			Update()
		end
	end)
end

return GrowingEggGuiController
