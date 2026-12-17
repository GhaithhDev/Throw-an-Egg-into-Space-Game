--[[
	StackAreas (Edit mode tool, not synced by Rojo)

	Puts the map in the shape the throw expects (AreasConfig, ThrowConfig): every
	Workspace.Map.Areas.<Area> folder, with its Workspace.Functional.AreaFloors
	part, stacked AREA_HEIGHT studs apart over the far side of the hub, all with
	their near edge in line with GreenFields'. GreenFields itself is the ground.

	Run it in Studio's command bar, or through the MCP in the Edit datamodel. It
	moves each area from wherever it is now, so it's safe to rerun after changing
	AREA_HEIGHT or AREA_ORDER. Keep both matching AreasConfig: an Edit-mode
	script can't see config edits Studio has already required.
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

-- Moves everything in `container` by `offset`. Models and parts take their own
-- descendants along, so only folders are looked into.
local function Shift(container: Instance, offset: Vector3)
	for _, child in container:GetChildren() do
		if child:IsA("PVInstance") then
			child:PivotTo(child:GetPivot() + offset)
		else
			Shift(child, offset)
		end
	end
end

local function NearEdge(floor: BasePart): number
	return floor.Position.Z + floor.Size.Z / 2
end

local areas = workspace.Map.Areas
local floors = workspace.Functional:FindFirstChild("AreaFloors") or workspace.Functional.SpawnEggFloors

local recording = ChangeHistoryService:TryBeginRecording("StackAreas", "Stack the areas")
floors.Name = "AreaFloors"
local ground = floors[AREA_ORDER[1]]
for index, name in AREA_ORDER do
	local floor = floors[name]
	local height = ground.Position.Y + (index - 1) * AREA_HEIGHT
	local offset = Vector3.new(0, height - floor.Position.Y, NearEdge(ground) - NearEdge(floor))
	if offset.Magnitude > 1e-3 then
		Shift(areas[name], offset)
		floor.Position += offset
	end
	task.wait()
end
if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end

return "Stacked " .. #AREA_ORDER .. " areas"
