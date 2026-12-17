--[[
	PlacementPreviewController

	While an animal Tool is equipped and the mouse is over the local player's
	own base, shows a semi-transparent copy of what a click would place,
	standing exactly where it would land - tinted green if the server would
	accept that click, red if it would refuse it. Purely cosmetic: the click
	itself still goes through PlaceAnimalController, and the server re-checks
	everything.

	The checks below mirror AnimalsService.ValidatePlaceAnimal by hand - that
	helper lives in a server-only service, so there's nothing shared to
	require. Change one side, change the other.

	Mouse only: a touch device has no hover, and GetMouseLocation there is just
	the last tap - which is where the previous animal already went.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

--//Configs
local BaseUpgradesConfig = require(ReplicatedStorage.Shared.Configs.BaseUpgradesConfig)
local PlacementPreviewConfig = require(ReplicatedStorage.Shared.Configs.PlacementPreviewConfig)
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)

--//Packages
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local TemplateLoans = require(script.Parent.Parent.Templates.TemplateLoans)

local localPlayer = Players.LocalPlayer

type Preview = {
	tool: Tool,
	model: Model,
	-- Each part's own template Color, so the tint can be re-blended from it
	-- whenever validity flips instead of compounding onto the last tint.
	baseColors: { [BasePart]: Color3 },
	canPlace: boolean?,
	-- Pivot relative to the model's bounding-box bottom-centre, so placing it
	-- each frame is one PivotTo instead of re-measuring the bounding box
	-- (ModelUtils.AlignModelBottom's result, precomputed).
	pivotFromBottom: CFrame,
}

local PlacementPreviewController = {}

-- reused across spawns: :Clean()'d at the start of every ListenToCharacter
-- call so only the current character's connections are ever live
local characterTrove = Trove.new()
-- Owns the ghost model and the RenderStepped loop - cleaned on every tool swap
local previewTrove = Trove.new()
local preview: Preview? = nil
-- Bumped on every tool swap, so a ghost still waiting on its template can
-- tell it was superseded while it waited.
local previewGeneration = 0

local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude

local function IsPlaceableTool(instance: Instance): boolean
	return instance:IsA("Tool") and instance:GetAttribute("AnimalId") ~= nil
end

local function FindOwnedPlotFolder(): Instance?
	local functional = Workspace:FindFirstChild("Functional")
	local spawns = functional and functional:FindFirstChild("Spawns")
	local plotsFolder = spawns and spawns:FindFirstChild("Plots")
	if not plotsFolder then
		return nil
	end

	for _, plotFolder in plotsFolder:GetChildren() do
		if plotFolder:GetAttribute(PlotConfig.OWNER_ATTRIBUTE) == localPlayer.UserId then
			return plotFolder
		end
	end
	return nil
end

local function GetBase(plotFolder: Instance): Model?
	return plotFolder:FindFirstChildWhichIsA("Model")
end

-- AnimalsService.IsWithinBase, with the padding pulled out: 0 answers "is the
-- mouse over the base at all" (show the preview), BASE_EDGE_PADDING answers
-- "would the server accept it" (green vs red).
local function IsWithinBase(base: Model, position: Vector3, padding: number): boolean
	local cframe, size = base:GetBoundingBox()
	local relative = cframe:PointToObjectSpace(position)
	return math.abs(relative.X) <= size.X / 2 - padding and math.abs(relative.Z) <= size.Z / 2 - padding
end

-- AnimalsService's capacity check, against the server's own count of
-- PlayerData.BaseAnimals (not the plot's BaseAnimals folder, which is one
-- short while a base pet is being ridden). No count yet means the profile
-- hasn't loaded, and the server refuses every placement until it has.
local function HasBaseRoom(): boolean
	local count = localPlayer:GetAttribute(BaseUpgradesConfig.BASE_ANIMAL_COUNT_ATTRIBUTE)
	if count == nil then
		return false
	end

	local level = PlayerDataClient.Get("BaseLevel") or 1
	local levelConfig = BaseUpgradesConfig.Levels[level]
	local capacity = levelConfig and levelConfig.AnimalCapacity
	return capacity == nil or count < capacity
end

-- AnimalsService.SnapToGround: straight down from just above the hovered spot.
local function SnapAnimalToGround(position: Vector3, character: Model): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }

	local origin = Vector3.new(position.X, position.Y + 50, position.Z)
	local result = Workspace:Raycast(origin, Vector3.new(0, -100, 0), params)
	return result and result.Position or nil
end

local function Resolve(hit: Vector3, base: Model, character: Model): (Vector3?, boolean)
	local position = SnapAnimalToGround(hit, character)
	if not position then
		return nil, false
	end
	return position, IsWithinBase(base, position, PlotConfig.BASE_EDGE_PADDING) and HasBaseRoom()
end

-- A see-through, inert copy of `template`: nothing on it collides, gets hit by
-- the click raycast, runs, prompts, or carries the template's tags (TagBinder
-- and friends would otherwise bind effects to it the moment it's parented).
local function BuildGhost(template: Model, scale: number): Model
	local model = template:Clone()
	-- Before stripping: animal templates are scaled with their Humanoid still
	-- in, same as AnimalsService.SpawnBaseAnimal, so the ghost matches the
	-- real animal's size.
	model:ScaleTo(scale)

	for _, tag in model:GetTags() do
		model:RemoveTag(tag)
	end

	for _, descendant in model:GetDescendants() do
		for _, tag in descendant:GetTags() do
			descendant:RemoveTag(tag)
		end

		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.CastShadow = false
			descendant.Transparency = math.max(descendant.Transparency, PlacementPreviewConfig.GHOST_TRANSPARENCY)
		elseif descendant:IsA("Decal") then
			descendant.Transparency = math.max(descendant.Transparency, PlacementPreviewConfig.GHOST_TRANSPARENCY)
		elseif
			descendant:IsA("LuaSourceContainer")
			or descendant:IsA("Humanoid")
			or descendant:IsA("ProximityPrompt")
			or descendant:IsA("BillboardGui")
			or descendant:IsA("Sound")
			or descendant:IsA("ParticleEmitter")
		then
			descendant:Destroy()
		end
	end

	return model
end

-- Yields while the template is fetched (TemplateLoans).
local function BuildPreview(tool: Tool): Preview?
	local animalName = tool:GetAttribute("AnimalName")
	local scale = tool:GetAttribute("Scale")
	local template = typeof(animalName) == "string" and TemplateLoans.Get("Animal", animalName, tool:GetAttribute("Mutation"))
	if not (template and template:IsA("Model") and typeof(scale) == "number") then
		return nil
	end

	local model = BuildGhost(template, scale)
	model.Name = "PlacementPreview"

	local baseColors = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			baseColors[descendant] = descendant.Color
		end
	end

	local boundingCFrame, size = model:GetBoundingBox()
	local bottomCenter = boundingCFrame.Position - Vector3.new(0, size.Y / 2, 0)

	return {
		tool = tool,
		model = model,
		baseColors = baseColors,
		canPlace = nil,
		pivotFromBottom = model:GetPivot() - bottomCenter,
	}
end

local function Hide()
	if preview and preview.model.Parent then
		preview.model.Parent = nil
	end
end

local function Update()
	local current = preview
	local camera = Workspace.CurrentCamera
	local character = localPlayer.Character
	if not (current and camera and character and UserInputService.MouseEnabled) then
		Hide()
		return
	end

	local plotFolder = FindOwnedPlotFolder()
	local base = plotFolder and GetBase(plotFolder)
	if not (plotFolder and base) then
		Hide()
		return
	end

	-- GetMouseLocation includes the topbar inset, so it pairs with
	-- ViewportPointToRay (the click's InputObject.Position doesn't, which is
	-- why the click side uses ScreenPointToRay - both cast the same ray).
	local mouse = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
	raycastParams.FilterDescendantsInstances = { character }
	local result = Workspace:Raycast(ray.Origin, ray.Direction * PlacementPreviewConfig.RAYCAST_DISTANCE, raycastParams)
	if not result or not IsWithinBase(base, result.Position, 0) then
		Hide()
		return
	end

	local position, canPlace = Resolve(result.Position, base, character)
	if not position then
		Hide()
		return
	end

	if canPlace ~= current.canPlace then
		current.canPlace = canPlace
		local tint = if canPlace then PlacementPreviewConfig.VALID_COLOR else PlacementPreviewConfig.INVALID_COLOR
		for part, baseColor in current.baseColors do
			part.Color = baseColor:Lerp(tint, PlacementPreviewConfig.TINT_AMOUNT)
		end
	end
	current.model:PivotTo(current.pivotFromBottom + position)
	if not current.model.Parent then
		current.model.Parent = Workspace
	end
end

local function StopPreview()
	previewGeneration += 1
	previewTrove:Clean()
	preview = nil
end

local function StartPreview(tool: Tool)
	StopPreview()
	-- Without a mouse no ghost is ever shown, so a phone never fetches one.
	if not UserInputService.MouseEnabled then
		return
	end

	local generation = previewGeneration
	local newPreview = BuildPreview(tool)
	if not newPreview then
		return
	end
	-- Swapped tools, unequipped or respawned while the template was fetched.
	if generation ~= previewGeneration or tool.Parent ~= localPlayer.Character then
		newPreview.model:Destroy()
		return
	end

	preview = newPreview
	previewTrove:Add(newPreview.model)
	previewTrove:Connect(RunService.RenderStepped, Update)
end

local function ListenToCharacter(character: Model)
	characterTrove:Clean()
	StopPreview()

	for _, child in character:GetChildren() do
		if IsPlaceableTool(child) then
			task.spawn(StartPreview, child :: Tool)
		end
	end

	characterTrove:Connect(character.ChildAdded, function(child)
		if IsPlaceableTool(child) then
			task.spawn(StartPreview, child :: Tool)
		end
	end)
	characterTrove:Connect(character.ChildRemoved, function(child)
		if preview and child == preview.tool then
			StopPreview()
		end
	end)
end

function PlacementPreviewController.Start()
	if localPlayer.Character then
		ListenToCharacter(localPlayer.Character)
	end
	localPlayer.CharacterAdded:Connect(ListenToCharacter)
end

return PlacementPreviewController
