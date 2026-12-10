--[[
	HidePetsController

	Client-side "Hide your pets" / "Hide other players pets" settings. Makes every
	base animal in a plot invisible (parts transparent, StatsGui disabled) based on
	whether the plot's Owner attribute is the local player. Each part's own
	Transparency is remembered before hiding so unhiding restores it exactly.

	The remembered value is an attribute on the part itself, not a weak-keyed
	table: Roblox's Lua wrapper for a part gets garbage-collected while the part
	is still in the world, which silently dropped the entry and left pets
	invisible after the setting was turned off. The attribute lives exactly as
	long as the part, and is set on the client only so it never replicates.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)

--//Packages
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

local localPlayer = Players.LocalPlayer

local HidePetsController = {}

-- BaseAnimalMoneyController's "+$X" popup keeps showing over hidden animals
local MONEY_GUI_NAME = "GeneratedMoneyGui"

local hideOwnPets = false
local hideOthersPets = false

-- One Trove per plot, every plot stays tracked simultaneously (same shape as
-- WeightHoverController).
local plotTroves: { [Instance]: any } = {}

local ORIGINAL_ATTRIBUTE = PlotConfig.HIDDEN_PET_TRANSPARENCY_ATTRIBUTE

local function HidePart(part: BasePart)
	-- Only the first hide records it: a second one would save the 1 we set.
	if part:GetAttribute(ORIGINAL_ATTRIBUTE) == nil then
		part:SetAttribute(ORIGINAL_ATTRIBUTE, part.Transparency)
	end
	part.Transparency = 1
end

local function ShowPart(part: BasePart)
	local original = part:GetAttribute(ORIGINAL_ATTRIBUTE)
	if typeof(original) == "number" then
		part.Transparency = original
		part:SetAttribute(ORIGINAL_ATTRIBUTE, nil)
	end
end

local function ApplyToInstance(instance: Instance, hidden: boolean)
	if instance:IsA("BasePart") then
		if hidden then
			HidePart(instance)
		else
			ShowPart(instance)
		end
	elseif instance:IsA("BillboardGui") and instance.Name ~= MONEY_GUI_NAME then
		instance.Enabled = not hidden
	end
end

local function ApplyToModel(model: Model, hidden: boolean)
	for _, descendant in model:GetDescendants() do
		ApplyToInstance(descendant, hidden)
	end
end

local function ShouldHide(plotFolder: Instance): boolean
	local isOwner = plotFolder:GetAttribute(PlotConfig.OWNER_ATTRIBUTE) == localPlayer.UserId
	if isOwner then
		return hideOwnPets
	end
	return hideOthersPets
end

local function ApplyToPlot(plotFolder: Instance)
	local baseAnimalsFolder = plotFolder:FindFirstChild("BaseAnimals")
	if not baseAnimalsFolder then
		return
	end
	local hidden = ShouldHide(plotFolder)
	for _, model in baseAnimalsFolder:GetChildren() do
		if model:IsA("Model") then
			ApplyToModel(model, hidden)
		end
	end
end

local function TrackModel(model: Model, plotFolder: Instance, trove: any)
	ApplyToModel(model, ShouldHide(plotFolder))
	-- Parts/billboards that replicate after the model itself
	trove:Connect(model.DescendantAdded, function(descendant)
		ApplyToInstance(descendant, ShouldHide(plotFolder))
	end)
end

local function TrackFolder(baseAnimalsFolder: Instance, plotFolder: Instance, trove: any)
	for _, model in baseAnimalsFolder:GetChildren() do
		if model:IsA("Model") then
			TrackModel(model, plotFolder, trove)
		end
	end
	trove:Connect(baseAnimalsFolder.ChildAdded, function(child)
		if child:IsA("Model") then
			TrackModel(child, plotFolder, trove)
		end
	end)
end

local function ListenToPlot(plotFolder: Instance)
	-- BaseAnimals is created lazily by the server after the Owner attribute is
	-- set, so both signals below re-run Refresh; they live outside the trove so
	-- Refresh's Clean never disconnects them.
	local trove = Trove.new()
	plotTroves[plotFolder] = trove

	local function Refresh()
		trove:Clean()
		local baseAnimalsFolder = plotFolder:FindFirstChild("BaseAnimals")
		if baseAnimalsFolder then
			TrackFolder(baseAnimalsFolder, plotFolder, trove)
		end
	end

	Refresh()
	plotFolder:GetAttributeChangedSignal(PlotConfig.OWNER_ATTRIBUTE):Connect(Refresh)
	plotFolder.ChildAdded:Connect(Refresh)
end

local function RefreshAll()
	for plotFolder in plotTroves do
		ApplyToPlot(plotFolder)
	end
end

function HidePetsController.SetHideOwnPets(hidden: boolean)
	hideOwnPets = hidden
	RefreshAll()
end

function HidePetsController.SetHideOthersPets(hidden: boolean)
	hideOthersPets = hidden
	RefreshAll()
end

function HidePetsController.Start()
	local plotsFolder = Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots")
	for _, plotFolder in plotsFolder:GetChildren() do
		ListenToPlot(plotFolder)
	end
	plotsFolder.ChildAdded:Connect(ListenToPlot)
end

return HidePetsController
