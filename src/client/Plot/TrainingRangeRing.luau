--!strict
--[[
	TrainingRangeRing

	The dashed white circle on the floor round the local player's own
	barbell, showing how close they have to walk for the server to
	put them on it (TrainingConfig.TRIGGER_RADIUS). Ported from Throw Food's
	PullUpRangeRing. Cloned from the Studio-built
	ReplicatedStorage.Shared.Assets.BaseModels.<TrainingConfig.RANGE_RING_MODEL>
	(pivot at its centre); only the dashes' distance from the centre is
	changed, so restyle the ring in Studio. TrainingController spawns it with
	the owner's rack, so nobody else sees it.

	It turns slowly round its centre, and bright bands of light run round it
	faster than it turns: each dash lights from its Studio colour up to
	RANGE_RING_SHINE_COLOR as a band passes over it.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

local TrainingRangeRing = {}

-- Slides every dash straight out (or in) from the ring's centre until it sits
-- `radius` away, keeping its size, height and turn, so the ring matches the
-- trigger at any radius without stretching the dashes.
local function LayOut(ring: Model, radius: number)
	local center = ring:GetPivot()
	for _, dash in ring:GetChildren() do
		if not dash:IsA("BasePart") then
			continue
		end
		local relative = center:ToObjectSpace(dash.CFrame)
		local flat = Vector3.new(relative.X, 0, relative.Z)
		if flat.Magnitude > 0 then
			local placed = flat.Unit * radius
			dash.CFrame = center * CFrame.new(placed.X, relative.Y, placed.Z) * relative.Rotation
		end
	end
end

-- How lit a dash at `angle` (degrees round the ring) is with the shine bands
-- at `shine`: 1 under a band's middle, fading to 0 at RANGE_RING_SHINE_WIDTH
-- either side.
local function ShineAt(angle: number, shine: number): number
	local spacing = 360 / TrainingConfig.RANGE_RING_SHINE_BANDS
	local fromBand = (angle - shine) % spacing
	local distance = math.min(fromBand, spacing - fromBand)
	return math.clamp(1 - distance / TrainingConfig.RANGE_RING_SHINE_WIDTH, 0, 1) ^ 2
end

-- Spins `ring` about its pivot `rest` and runs the shine round it every frame,
-- until it's destroyed.
local function Animate(ring: Model, rest: CFrame)
	local dashes: { { Part: BasePart, Angle: number, Color: Color3 } } = {}
	for _, dash in ring:GetChildren() do
		if dash:IsA("BasePart") then
			local offset = rest:PointToObjectSpace(dash.Position)
			table.insert(dashes, { Part = dash, Angle = math.deg(math.atan2(offset.Z, offset.X)), Color = dash.Color })
		end
	end
	local started = os.clock()
	local connection = RunService.PreRender:Connect(function()
		local elapsed = os.clock() - started
		ring:PivotTo(rest * CFrame.Angles(0, math.rad(TrainingConfig.RANGE_RING_SPIN_SPEED * elapsed), 0))
		local shine = TrainingConfig.RANGE_RING_SHINE_SPEED * elapsed
		for _, dash in dashes do
			dash.Part.Color = dash.Color:Lerp(TrainingConfig.RANGE_RING_SHINE_COLOR, ShineAt(dash.Angle, shine))
		end
	end)
	ring.Destroying:Once(function()
		connection:Disconnect()
	end)
end

-- The height of the floor under the rack at `marker`: the first solid
-- surface straight down, skipping the client's own setup (`ignore`, the
-- rack among it) and every character. `fallback` if nothing is there.
local function FloorY(marker: Vector3, ignore: Instance, fallback: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local excluded: { Instance } = { ignore }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(excluded, player.Character)
		end
	end
	params.FilterDescendantsInstances = excluded
	local hit = Workspace:Raycast(marker, Vector3.new(0, -TrainingConfig.RANGE_RING_FLOOR_RAY, 0), params)
	return if hit then hit.Position.Y else fallback
end

-- Puts a ring round the rack standing at `marker` (the plot's
-- TrainingCFrame), on the floor under it, under `parent`. `fallbackY` is
-- used while that floor can't be found. Returns nil, with a warning, while
-- the template is missing from the place.
function TrainingRangeRing.Spawn(parent: Instance, marker: CFrame, fallbackY: number): Model?
	local template = ReplicatedStorage.Shared.Assets.BaseModels:FindFirstChild(TrainingConfig.RANGE_RING_MODEL)
	if not (template and template:IsA("Model")) then
		warn(`[TrainingRangeRing] no Shared.Assets.BaseModels.{TrainingConfig.RANGE_RING_MODEL} model`)
		return nil
	end
	local ring = template:Clone()
	local center = marker.Position
	local floorY = FloorY(center, parent, fallbackY)
	ring:PivotTo(CFrame.new(center.X, floorY + TrainingConfig.RANGE_RING_LIFT, center.Z))
	LayOut(ring, TrainingConfig.TRIGGER_RADIUS)
	ring.Parent = parent
	Animate(ring, ring:GetPivot())
	return ring
end

return TrainingRangeRing
