--!strict
--[[
	RainbowController

	Makes Rainbow-mutation animals and eggs shimmer: every coloured part slides
	round the colour wheel. On an animal, parts higher up the body sit further
	along it, so the colours ripple up the animal; eyes and other dark details
	keep their own colour. An egg's shell pieces keep the different colours
	they were painted with and turn round the wheel together, so the pattern
	cycles. This runs on every client, for every Rainbow model it can see: an
	egg in a nest, carried, held or growing in a base, an animal placed, held,
	ridden or in a reveal. Models that are far away, off screen or hidden (the
	Hide pets setting) are skipped, since recolouring a hundred parts nobody
	sees is wasted work on a phone.

	Reads: models tagged Tags.RainbowAnimal or Tags.RainbowEgg (every clone of
	a ServerAssets.Animals.Rainbow or Eggs.Rainbow model carries it; a held
	animal's Tool takes the tag over while it's equipped, InventoryService),
	each part's MutationsConfig.RAINBOW_VALUE_ATTRIBUTE, which marks it as a
	part that cycles and says how bright it stays, and its optional
	RAINBOW_HUE_ATTRIBUTE and RAINBOW_SATURATION_ATTRIBUTE. All are built into the Rainbow models in Studio
	(tools/StampRainbowEggs.luau for the eggs).

	Template copies the client borrowed (TemplateLoans) carry the tags too, and
	are skipped.
	A held model moves between the Backpack and the character without being
	re-added, so being in the Workspace is checked on every update, not just
	once when the model is added.
]]

--//Services
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)

--//Packages
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Modules
local TemplateLoans = require(script.Parent.Parent.Templates.TemplateLoans)

local RainbowController = {}

type RainbowPart = {
	part: BasePart,
	value: number,
	saturation: number,
	-- Where on the colour wheel (0-1) the part sits ahead of the others: its
	-- stamped starting hue, or else how far up the body it is (0 at the feet,
	-- 1 at the top) times HueSpreadPerBody, which ripples the colours upward.
	-- A fraction of the height, so it holds through ScaleTo.
	phase: number,
}

type Tracked = {
	model: Model,
	parts: { [BasePart]: RainbowPart },
	-- Any one tracked part, to tell cheaply whether the model is hidden.
	samplePart: BasePart?,
	trove: any,
}

local SETTINGS = MutationsConfig.Rainbow
local tracked: { [Model]: Tracked } = {}

local function IsRainbowPart(instance: Instance): boolean
	return instance:IsA("BasePart") and typeof(instance:GetAttribute(MutationsConfig.RAINBOW_VALUE_ATTRIBUTE)) == "number"
end

-- The box is the model's bounding box, measured once per batch of parts
-- rather than once per part.
local function AddPart(entry: Tracked, instance: BasePart, boxCFrame: CFrame, boxSize: Vector3)
	local value = instance:GetAttribute(MutationsConfig.RAINBOW_VALUE_ATTRIBUTE) :: number
	local startHue = instance:GetAttribute(MutationsConfig.RAINBOW_HUE_ATTRIBUTE)
	local phase
	if typeof(startHue) == "number" then
		phase = startHue
	else
		local fromBottom = boxCFrame:PointToObjectSpace(instance.Position).Y + boxSize.Y / 2
		local height = if boxSize.Y > 0 then math.clamp(fromBottom / boxSize.Y, 0, 1) else 0
		phase = height * SETTINGS.HueSpreadPerBody
	end
	local saturation = instance:GetAttribute(MutationsConfig.RAINBOW_SATURATION_ATTRIBUTE)
	entry.parts[instance] = {
		part = instance,
		value = value,
		saturation = if typeof(saturation) == "number" then saturation else SETTINGS.Saturation,
		phase = phase,
	}
	entry.samplePart = entry.samplePart or instance
end

local function Untrack(model: Model)
	local entry = tracked[model]
	if entry then
		tracked[model] = nil
		entry.trove:Destroy()
	end
end

local function Track(instance: Instance)
	if not instance:IsA("Model") or tracked[instance] or TemplateLoans.IsLoanedCopy(instance) then
		return
	end
	local entry: Tracked = { model = instance, parts = {}, trove = Trove.new() }
	tracked[instance] = entry

	local boxCFrame, boxSize = instance:GetBoundingBox()
	for _, descendant in instance:GetDescendants() do
		if IsRainbowPart(descendant) then
			AddPart(entry, descendant :: BasePart, boxCFrame, boxSize)
		end
	end
	-- StreamingEnabled can deliver a model's parts after the model itself.
	entry.trove:Connect(instance.DescendantAdded, function(descendant: Instance)
		if IsRainbowPart(descendant) then
			local cframe, size = instance:GetBoundingBox()
			AddPart(entry, descendant :: BasePart, cframe, size)
		end
	end)
	entry.trove:Connect(instance.DescendantRemoving, function(descendant: Instance)
		if descendant:IsA("BasePart") then
			entry.parts[descendant] = nil
			if entry.samplePart == descendant then
				entry.samplePart = next(entry.parts)
			end
		end
	end)
end

-- HidePetsController hides an animal by making its parts fully transparent.
local function IsHidden(entry: Tracked): boolean
	local part = entry.samplePart
	return part == nil or part.Transparency >= 1 or part.LocalTransparencyModifier >= 1
end

local function IsInView(entry: Tracked, camera: Camera): boolean
	local model = entry.model
	if not model:IsDescendantOf(Workspace) or IsHidden(entry) then
		return false
	end
	-- A held animal is tracked as its Tool, whose pivot stays where the Handle
	-- was made, so the position comes from one of the animal's own parts.
	local position = (entry.samplePart :: BasePart).Position
	local distance = (position - camera.CFrame.Position).Magnitude
	if distance > SETTINGS.MaxDistance then
		return false
	end
	if distance <= SETTINGS.OffScreenRange then
		return true
	end
	local _, onScreen = camera:WorldToViewportPoint(position)
	return onScreen
end

local function Paint(entry: Tracked, turn: number)
	for _, rainbowPart in entry.parts do
		local hue = (turn + rainbowPart.phase) % 1
		rainbowPart.part.Color = Color3.fromHSV(hue, rainbowPart.saturation, rainbowPart.value)
	end
end

local function PaintAll()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local turn = os.clock() / SETTINGS.CycleSeconds
	for _, entry in tracked do
		if IsInView(entry, camera) then
			Paint(entry, turn)
		end
	end
end

function RainbowController.Start()
	for _, tag in { Tags.RainbowAnimal, Tags.RainbowEgg } do
		for _, instance in CollectionService:GetTagged(tag) do
			Track(instance)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(Track)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(instance: Instance)
			if instance:IsA("Model") then
				Untrack(instance)
			end
		end)
	end

	local interval = 1 / SETTINGS.UpdateRate
	local sinceLastPaint = 0
	RunService.Heartbeat:Connect(function(deltaTime: number)
		sinceLastPaint += deltaTime
		if sinceLastPaint < interval then
			return
		end
		sinceLastPaint = 0
		PaintAll()
	end)
end

return RainbowController
