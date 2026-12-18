--[[
	StackAreas (Edit mode tool, not synced by Rojo)

	Puts the map in the shape the throw expects (AreasConfig, ThrowConfig): every
	area is a layer of floating decorations right over the hub, the same size as
	the hub and centred on it, one layer per AREA_HEIGHT studs. Areas have no
	ground and no walls; this deletes any Walls and Ground folders it finds in
	Workspace.Map.Areas.<Area>.

	Each area's Decorations are spread from the area's old footprint (its
	Workspace.Functional.AreaFloors part) onto the hub's (Workspace.Map.Hub.Ground):
	every decoration keeps its height over the floor and its place relative to the
	footprint, the layout turned a quarter if the area ran the other way to the
	hub, and grown by up to MAX_DECOR_SCALE when the layout got spread out, so a
	layer doesn't look empty. Its AreaFloors part is then resized to the hub and
	laid at the layer's height (admin teleports aim at it).

	Layer heights: area N's floor is (N - 1) * AREA_HEIGHT over the hub, the same
	as AreasConfig.GetAreaStart, except the first area, which can't sit on the
	hub: its decorations float FIRST_LAYER_LIFT studs up instead.

	Run it in Studio's command bar, or through the MCP in the Edit datamodel. It's
	safe to rerun after changing AREA_HEIGHT, AREA_ORDER or FIRST_LAYER_LIFT: a
	layer already the hub's size is only moved up or down. Keep the constants
	matching AreasConfig: an Edit-mode script can't see config edits Studio has
	already required.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")

-- Same as AreasConfig.AREA_HEIGHT and AreasConfig.AreaOrder.
local AREA_HEIGHT = 400
local AREA_ORDER = {
	"GreenFields",
	"WetLands",
	"SandLands",
	"WildWoods",
	"FrozenLands",
	"LavaLands",
	"OceanDepths",
	"AncientLands",
	"CosmicLands",
	"CherryBlossom",
	"Enchanted Mushroom Forest",
	"Stormpeak Highlands",
}

-- Same as AreasConfig.FIRST_LAYER_LIFT: studs over the hub's floor the first
-- area's layer floats, clear of the hub's walls (54 tall) and a zoomed-out
-- camera, and under ThrowConfig.MIN_HEIGHT so even a Power-0 throw reaches it.
local FIRST_LAYER_LIFT = 100

-- The most a decoration is grown when its layer is spread wider than it was.
local MAX_DECOR_SCALE = 2

-- Folders of an area that are ground, not decoration.
local REMOVED = { "Walls", "Ground" }

type Footprint = { Center: Vector3, Size: Vector3, Turned: boolean }

local function Flat(vector: Vector3): Vector3
	return Vector3.new(vector.X, 0, vector.Z)
end

-- Every decoration to move on its own: folders are looked into, anything else
-- moves with its descendants.
local function Pieces(container: Instance, into: { PVInstance }): { PVInstance }
	for _, child in container:GetChildren() do
		if child:IsA("PVInstance") then
			table.insert(into, child)
		else
			Pieces(child, into)
		end
	end
	return into
end

local function Grow(piece: PVInstance, factor: number)
	if factor <= 1 + 1e-3 then
		return
	end
	if piece:IsA("Model") then
		piece:ScaleTo(piece:GetScale() * factor)
	elseif piece:IsA("BasePart") then
		piece.Size *= factor
	end
end

-- The source footprint, turned a quarter if its long side runs the other way to
-- the hub's, so the layout stretches as little as it can.
local function SourceFootprint(floor: BasePart, hubSize: Vector3): Footprint
	local size = floor.Size
	local turned = (size.Z > size.X) ~= (hubSize.Z > hubSize.X)
	return {
		Center = floor.Position,
		Size = if turned then Vector3.new(size.Z, 0, size.X) else Vector3.new(size.X, 0, size.Z),
		Turned = turned,
	}
end

local function LayDecorations(decorations: Instance, from: Footprint, hub: BasePart, layerY: number)
	local spread = Vector3.new(hub.Size.X / from.Size.X, 0, hub.Size.Z / from.Size.Z)
	local growth = math.clamp(math.sqrt(spread.X * spread.Z), 1, MAX_DECOR_SCALE)
	local turn = if from.Turned then CFrame.Angles(0, math.rad(90), 0) else CFrame.identity
	for _, piece in Pieces(decorations, {}) do
		local pivot = piece:GetPivot()
		local offset = turn:VectorToWorldSpace(Flat(pivot.Position - from.Center)) * spread
		local position = Flat(hub.Position) + offset + Vector3.yAxis * (pivot.Y - from.Center.Y + layerY)
		piece:PivotTo(CFrame.new(position) * turn * pivot.Rotation)
		Grow(piece, growth)
	end
end

local areas = workspace.Map.Areas
local floors = workspace.Functional.AreaFloors
local hub = workspace.Map.Hub.Ground :: BasePart
local hubFloorY = hub.Position.Y + hub.Size.Y / 2

local recording = ChangeHistoryService:TryBeginRecording("StackAreas", "Stack the areas over the hub")
for index, name in AREA_ORDER do
	local area = areas[name]
	local floor = floors[name] :: BasePart
	local layerY = hubFloorY + (index - 1) * AREA_HEIGHT + (if index == 1 then FIRST_LAYER_LIFT else 0)
	for _, removed in REMOVED do
		local folder = area:FindFirstChild(removed)
		if folder then
			folder:Destroy()
		end
	end
	LayDecorations(area.Decorations, SourceFootprint(floor, hub.Size), hub, layerY)
	floor.Size = Vector3.new(hub.Size.X, floor.Size.Y, hub.Size.Z)
	floor.CFrame = CFrame.new(hub.Position.X, layerY, hub.Position.Z)
	task.wait()
end
if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end

return "Stacked " .. #AREA_ORDER .. " areas over the hub"
