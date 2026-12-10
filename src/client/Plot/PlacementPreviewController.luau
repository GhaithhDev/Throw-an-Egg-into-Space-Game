--[[
	PlacementPreviewController

	While an egg or animal Tool is equipped and the mouse is over the local
	player's own base, shows a semi-transparent copy of what a click would
	place, standing exactly where it would land - tinted green if the server
	would accept that click, red if it would refuse it. Purely cosmetic: the
	click itself still goes through PlaceEggController/PlaceAnimalController,
	and the server re-checks everything.

	An egg's ghost is the baby size it actually appears at, and sits on a flat
	disc (Assets.PlacementFootprint) as wide as the egg will be full-grown.
	Every egg already growing in the base gets the same disc while the ghost is
	up. The too-close-to-another-egg check is against those full-grown sizes,
	and each disc is drawn half of MIN_EGG_GAP wider, so a spot is too close
	exactly when the ghost's disc overlaps another; the ones in the way go red.

	The checks below mirror GrowingEggsService.ValidatePlaceEgg and
	AnimalsService.ValidatePlaceAnimal by hand - those helpers live in
	server-only services, so there's nothing shared to require. Change one side,
	change the other.

	The ghost is cloned from a template borrowed through TemplateLoans, so it
	appears a round trip after the Tool is equipped the first time. The
	footprint radii come from the FOOTPRINT_RADIUS_ATTRIBUTE the server puts on
	egg Tools and growing eggs (GrowingEggsConfig).

	Mouse only: a touch device has no hover, and GetMouseLocation there is just
	the last tap - which is where the previous egg/animal already went. Without
	a mouse no ghost is built, so a phone never fetches the templates.
]]

--//Services
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

--//Configs
local BaseUpgradesConfig = require(ReplicatedStorage.Shared.Configs.BaseUpgradesConfig)
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)
local GrowingEggsConfig = require(ReplicatedStorage.Shared.Configs.GrowingEggsConfig)
local PlacementPreviewConfig = require(ReplicatedStorage.Shared.Configs.PlacementPreviewConfig)
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)
local WorldConfig = require(ReplicatedStorage.Shared.Configs.WorldConfig)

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
	-- An egg ghost's full-grown footprint disc, inside `model` so it moves
	-- with it; flat-tinted rather than blended, so it's not in baseColors.
	footprint: BasePart?,
	-- Egg ghosts only: the growing eggs' discs, in a folder shown and hidden
	-- along with the ghost, keyed by the egg model they sit under.
	neighborFolder: Folder?,
	neighborDiscs: { [Instance]: BasePart },
	canPlace: boolean?,
	-- Pivot relative to the model's bounding-box bottom-centre, so placing it
	-- each frame is one PivotTo instead of re-measuring the bounding box
	-- (ModelUtils.AlignModelBottom's result, precomputed).
	pivotFromBottom: CFrame,
	-- Ground-snaps the hovered point and decides validity, mirroring the
	-- matching server validator. nil position = nowhere to stand it. Eggs
	-- also return the growing eggs too close to that point.
	resolve: (
		hit: Vector3,
		plotFolder: Instance,
		base: Model,
		character: Model
	) -> (Vector3?, boolean, { [Instance]: boolean }?),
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
	return instance:IsA("Tool") and (instance:GetAttribute("EggId") ~= nil or instance:GetAttribute("AnimalId") ~= nil)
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

-- GrowingEggsService.IsWithinBase / AnimalsService.IsWithinBase, with the
-- padding pulled out: 0 answers "is the mouse over the base at all" (show the
-- preview), EDGE_PADDING answers "would the server accept it" (green vs red).
local function IsWithinBase(base: Model, position: Vector3, padding: number): boolean
	local cframe, size = base:GetBoundingBox()
	local relative = cframe:PointToObjectSpace(position)
	return math.abs(relative.X) <= size.X / 2 - padding and math.abs(relative.Z) <= size.Z / 2 - padding
end

-- The full-grown footprint radius the server stamped on an egg Tool or a
-- growing egg model.
local function GetFootprintRadius(instance: Instance): number?
	local radius = instance:GetAttribute(GrowingEggsConfig.FOOTPRINT_RADIUS_ATTRIBUTE)
	return if typeof(radius) == "number" then radius else nil
end

-- GrowingEggsService.IsFreeInBase, read off the replicated egg models'
-- footprint and RestPosition attributes - but returning every egg that's
-- too close rather than stopping at the first, so each one's disc can go red.
-- Empty = free.
local function FindBlockingEggs(plotFolder: Instance, position: Vector3, radius: number): { [Instance]: boolean }
	local blocking = {}
	local growingEggsFolder = plotFolder:FindFirstChild("GrowingEggs")
	if not growingEggsFolder then
		return blocking
	end

	for _, eggModel in growingEggsFolder:GetChildren() do
		local otherPosition = eggModel:GetAttribute("RestPosition")
		local otherRadius = GetFootprintRadius(eggModel)
		if not (typeof(otherPosition) == "Vector3" and otherRadius) then
			continue
		end

		local minDistance = radius + otherRadius + GrowingEggsConfig.MIN_EGG_GAP
		local distance = (Vector2.new(position.X, position.Z) - Vector2.new(otherPosition.X, otherPosition.Z)).Magnitude
		if distance < minDistance then
			blocking[eggModel] = true
		end
	end
	return blocking
end

-- Assets.PlacementFootprint for an egg whose full-grown footprint is `radius`,
-- lying on the ground at `groundPosition`. Drawn MIN_EGG_GAP / 2 wider than
-- the egg, so two eggs are too close exactly when their discs overlap. The
-- template is a cylinder, whose axis is X: X stays its thickness and Y/Z
-- become the diameter, turned so the axis points up. nil without the
-- template - the ghost still works, just without discs.
local function BuildFootprintDisc(radius: number, groundPosition: Vector3): BasePart?
	local template = ReplicatedStorage.Shared.Assets:FindFirstChild("PlacementFootprint")
	if not (template and template:IsA("BasePart")) then
		return nil
	end

	local disc = template:Clone()
	local thickness = disc.Size.X
	local diameter = (radius + GrowingEggsConfig.MIN_EGG_GAP / 2) * 2
	disc.Size = Vector3.new(thickness, diameter, diameter)
	disc.CFrame = CFrame.new(groundPosition + Vector3.new(0, thickness / 2 + PlacementPreviewConfig.FOOTPRINT_LIFT, 0))
		* CFrame.Angles(0, 0, math.pi / 2)
	return disc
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

local function ResolveEgg(radius: number)
	return function(hit: Vector3, plotFolder: Instance, base: Model): (Vector3?, boolean, { [Instance]: boolean }?)
		-- GrowingEggsService.SnapToGround
		local position = Vector3.new(hit.X, WorldConfig.GroundHeight, hit.Z)
		local blocking = FindBlockingEggs(plotFolder, position, radius)
		local canPlace = IsWithinBase(base, position, GrowingEggsConfig.EDGE_PADDING) and next(blocking) == nil
		return position, canPlace, blocking
	end
end

local function ResolveAnimal(hit: Vector3, _plotFolder: Instance, base: Model, character: Model): (Vector3?, boolean)
	local position = SnapAnimalToGround(hit, character)
	if not position then
		return nil, false
	end
	return position, IsWithinBase(base, position, GrowingEggsConfig.EDGE_PADDING) and HasBaseRoom()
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
	local template: Instance?, scale: number?, resolve
	local footprintRadius: number? = nil
	local eggName = tool:GetAttribute("EggName")
	local animalName = tool:GetAttribute("AnimalName")
	if tool:GetAttribute("EggId") and typeof(eggName) == "string" then
		-- The baby size the egg actually appears at (GrowingEggsService spawns
		-- it at step 0); its full-grown size is shown by the footprint disc.
		local eggScale = tool:GetAttribute("EggScale")
		scale = eggScale and eggScale * EggsConfig.BABY_SCALE_FRACTION
		footprintRadius = GetFootprintRadius(tool)
		resolve = footprintRadius and ResolveEgg(footprintRadius)
		template = resolve and TemplateLoans.Get("Egg", eggName, tool:GetAttribute("Mutation"))
	elseif tool:GetAttribute("AnimalId") and typeof(animalName) == "string" then
		scale = tool:GetAttribute("Scale")
		resolve = ResolveAnimal
		template = TemplateLoans.Get("Animal", animalName, tool:GetAttribute("Mutation"))
	end
	if not (template and template:IsA("Model") and scale and resolve) then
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

	-- Added after measuring, so it doesn't stretch the bounding box the ghost
	-- is stood up by.
	local footprint = footprintRadius and BuildFootprintDisc(footprintRadius, bottomCenter)
	if footprint then
		footprint.Parent = model
	end

	local neighborFolder: Folder? = nil
	if footprintRadius then
		neighborFolder = Instance.new("Folder")
		neighborFolder.Name = "PlacementFootprints"
	end

	return {
		tool = tool,
		model = model,
		baseColors = baseColors,
		footprint = footprint,
		neighborFolder = neighborFolder,
		neighborDiscs = {},
		canPlace = nil,
		pivotFromBottom = model:GetPivot() - bottomCenter,
		resolve = resolve,
	}
end

local function Hide()
	if preview and preview.model.Parent then
		preview.model.Parent = nil
	end
	if preview and preview.neighborFolder then
		preview.neighborFolder.Parent = nil
	end
end

-- One disc under each egg growing in the base, kept in step every frame:
-- eggs hatch, and their attributes can replicate after the model itself.
-- Red for the eggs `blocking` the hovered spot, neutral for the rest.
local function SyncNeighborDiscs(current: Preview, plotFolder: Instance, blocking: { [Instance]: boolean })
	local folder = current.neighborFolder
	if not folder then
		return
	end

	local present: { [Instance]: boolean } = {}
	local growingEggsFolder = plotFolder:FindFirstChild("GrowingEggs")
	for _, eggModel in growingEggsFolder and growingEggsFolder:GetChildren() or {} do
		local disc = current.neighborDiscs[eggModel]
		if not disc then
			local restPosition = eggModel:GetAttribute("RestPosition")
			local radius = GetFootprintRadius(eggModel)
			disc = radius and typeof(restPosition) == "Vector3" and BuildFootprintDisc(radius, restPosition) or nil
			if not disc then
				continue
			end
			disc.Parent = folder
			current.neighborDiscs[eggModel] = disc
		end

		present[eggModel] = true
		disc.Color = if blocking[eggModel]
			then PlacementPreviewConfig.INVALID_COLOR
			else PlacementPreviewConfig.NEIGHBOR_FOOTPRINT_COLOR
	end

	for eggModel, disc in current.neighborDiscs do
		if not present[eggModel] then
			disc:Destroy()
			current.neighborDiscs[eggModel] = nil
		end
	end

	if not folder.Parent then
		folder.Parent = Workspace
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

	local position, canPlace, blocking = current.resolve(result.Position, plotFolder, base, character)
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
		if current.footprint then
			current.footprint.Color = tint
		end
	end
	current.model:PivotTo(current.pivotFromBottom + position)
	if not current.model.Parent then
		current.model.Parent = Workspace
	end
	SyncNeighborDiscs(current, plotFolder, blocking or {})
end

local function StopPreview()
	previewGeneration += 1
	previewTrove:Clean()
	preview = nil
end

local function StartPreview(tool: Tool)
	StopPreview()
	if not UserInputService.MouseEnabled then
		return
	end

	local generation = previewGeneration
	local newPreview = BuildPreview(tool)
	-- Swapped tools, unequipped or respawned while the template was fetched.
	if generation ~= previewGeneration or tool.Parent ~= localPlayer.Character then
		if newPreview then
			newPreview.model:Destroy()
			if newPreview.neighborFolder then
				newPreview.neighborFolder:Destroy()
			end
		end
		return
	end
	if not newPreview then
		return
	end

	preview = newPreview
	previewTrove:Add(newPreview.model)
	if newPreview.neighborFolder then
		previewTrove:Add(newPreview.neighborFolder)
	end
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
