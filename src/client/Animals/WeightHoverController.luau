--[[
	WeightHoverController

	Hovering the mouse over ANY player's base animal shows a light white
	Highlight on it and fades in Main.WeightFrame near the cursor with its
	weight, fading it back out on hover-end. The weight itself is never
	computed here - it's read off the WeightKg Attribute
	AnimalsService.SpawnBaseAnimal already caches.
]]

--//Services
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

--//Configs
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)
local WeightConfig = require(ReplicatedStorage.Shared.Configs.WeightConfig)

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local localPlayer = Players.LocalPlayer

local WeightHoverController = {}

local trackedHoverables: { [Model]: boolean } = {}

-- One Trove per plot (not a single shared one) - every plot needs to stay
-- tracked simultaneously, unlike BaseAnimalMoneyController which only ever
-- tracks the local player's own single owned plot.
local plotTroves: { [Instance]: any } = {}

local weightFrame: Frame
local weightLabel: TextLabel
local weightStroke: UIStroke

local hoveredModel: Model?
local hoverHighlight: Highlight?

local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude

local function fadeTo(instance: Instance, property: string, value: number)
	TweenService:Create(instance, TweenInfo.new(WeightConfig.FRAME_FADE_TIME), { [property] = value }):Play()
end

local function EndHover()
	if not hoveredModel then
		return
	end
	hoveredModel = nil
	if hoverHighlight then
		hoverHighlight:Destroy()
		hoverHighlight = nil
	end
	fadeTo(weightLabel, "TextTransparency", 1)
	fadeTo(weightStroke, "Transparency", 1)
end

local function untrackHoverable(model: Model)
	trackedHoverables[model] = nil
	if hoveredModel == model then
		EndHover()
	end
end

-- Gates on AnimalId (a base animal) - anything else (players, base props) is
-- ignored.
local function trackHoverable(model: Model)
	if trackedHoverables[model] or not model:GetAttribute("AnimalId") then
		return
	end
	trackedHoverables[model] = true
	model.Destroying:Connect(function()
		untrackHoverable(model)
	end)
end

local function BeginHover(model: Model)
	hoveredModel = model
	weightLabel.Text = `{NumberFormat.Format(model:GetAttribute("WeightKg") or 0)} Kg`

	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.OutlineColor = Color3.new(1, 1, 1)
	highlight.FillTransparency = WeightConfig.HOVER_HIGHLIGHT_FILL_TRANSPARENCY
	highlight.OutlineTransparency = WeightConfig.HOVER_HIGHLIGHT_OUTLINE_TRANSPARENCY
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Adornee = model
	highlight.Parent = model
	hoverHighlight = highlight

	weightFrame.Visible = true
	fadeTo(weightLabel, "TextTransparency", 0)
	fadeTo(weightStroke, "Transparency", 0)
end

-- Walks up every Model ancestor rather than stopping at the nearest one:
-- several rigs group their parts into sub-Models (Ruota Rana's Head/Body/Legs,
-- Udin Din Din Dun's shoes and eyebrows), so the closest Model ancestor of a
-- hit part is usually one of those groups, not the tracked animal itself.
local function ResolveTracked(instance: Instance?): Model?
	local model = instance and instance:FindFirstAncestorOfClass("Model")
	while model do
		if trackedHoverables[model] then
			return model
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

local function UpdateHover(mousePosition: Vector2)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end

	raycastParams.FilterDescendantsInstances = { localPlayer.Character }
	local ray = camera:ViewportPointToRay(mousePosition.X, mousePosition.Y)
	local result = Workspace:Raycast(ray.Origin, ray.Direction * 5000, raycastParams)
	local model = ResolveTracked(result and result.Instance)

	if model == hoveredModel then
		return
	end
	EndHover()
	if model then
		BeginHover(model)
	end
end

local function UpdateFramePosition(mousePosition: Vector2)
	weightFrame.Position = UDim2.fromOffset(
		mousePosition.X + WeightConfig.FRAME_MOUSE_OFFSET.X,
		mousePosition.Y - WeightConfig.FRAME_MOUSE_OFFSET.Y
	)
end

-- Tracks every current+future Model child of `folder` into trackedHoverables,
-- via `trove` (so the caller controls the connection's lifetime).
local function TrackFolder(folder: Instance, trove: any)
	for _, model in folder:GetChildren() do
		if model:IsA("Model") then
			trackHoverable(model)
		end
	end
	trove:Connect(folder.ChildAdded, function(child)
		if child:IsA("Model") then
			trackHoverable(child)
		end
	end)
end

local function ListenToPlot(plotFolder: Instance)
	-- Only ever holds the folder-level ChildAdded connection, which Refresh
	-- genuinely has to re-establish. The plot-level signals below are connected
	-- outside it: they're what *triggers* Refresh, so putting them in the same
	-- trove would have Refresh's Clean disconnect them on its first run and
	-- leave the plot permanently deaf. That matters because BaseAnimals is
	-- created lazily by the server (GetBaseAnimalsFolder) *after*
	-- PlotAssignment sets the owner attribute, so the ChildAdded that carries
	-- it always arrives after the first Refresh.
	-- Plot folders themselves are never destroyed, so these stay for good.
	local trove = Trove.new()
	plotTroves[plotFolder] = trove

	local function Refresh()
		trove:Clean()
		local baseAnimalsFolder = plotFolder:FindFirstChild("BaseAnimals")
		if baseAnimalsFolder then
			TrackFolder(baseAnimalsFolder, trove)
		end
	end

	Refresh()
	plotFolder:GetAttributeChangedSignal(PlotConfig.OWNER_ATTRIBUTE):Connect(Refresh)
	plotFolder.ChildAdded:Connect(Refresh)
end

function WeightHoverController.Start()
	weightFrame = UIRef.Await({ "Main", "WeightFrame" }) :: Frame
	weightLabel = weightFrame:WaitForChild("Weight") :: TextLabel
	weightStroke = weightLabel:WaitForChild("UIStroke") :: UIStroke

	-- Position sits at the frame's bottom-left corner, so it reads up+right of the cursor.
	weightFrame.AnchorPoint = Vector2.new(0, 1)
	weightFrame.Visible = false
	weightLabel.TextTransparency = 1
	weightStroke.Transparency = 1

	local plotsFolder = Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots")
	for _, plotFolder in plotsFolder:GetChildren() do
		ListenToPlot(plotFolder)
	end
	plotsFolder.ChildAdded:Connect(ListenToPlot)

	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseMovement then
			return
		end
		local mousePosition = Vector2.new(input.Position.X, input.Position.Y) + GuiService:GetGuiInset()
		UpdateHover(mousePosition)
		if hoveredModel then
			UpdateFramePosition(mousePosition)
		end
	end)
end

return WeightHoverController
