--[[
	AdminTeleportSpots

	Where the Me tab's Teleport to Area picker can send the admin, as a
	CFrame for PlayerTeleportService.TeleportToCFrame:

	  Base     the admin's own base (TeleportToBase does the work)
	  <area>   any area in AreasConfig.AreaOrder: the middle of its floor
	           (Workspace.Functional.AreaFloors.<area>), stood on whatever of
	           that area's floating decorations a ray straight down finds
	           there. The ray stays within the area's own band, so it never
	           lands on the layer above. With nothing under the middle, the
	           admin is put at the floor's height and falls.

	The client's picker lists the same ids (AdminController's Destinations).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local AdminConfig = require(ReplicatedStorage.Shared.Configs.AdminConfig)
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)

local AdminTeleportSpots = {}

AdminTeleportSpots.BASE = "Base"

local function GetFloor(area: string): BasePart?
	local functional = Workspace:FindFirstChild("Functional")
	local floors = functional and functional:FindFirstChild(AreasConfig.FLOORS_NAME)
	local floor = floors and floors:FindFirstChild(area)
	return if floor and floor:IsA("BasePart") then floor else nil
end

-- So the ground ray never lands on someone standing there.
local function PlayerCharacters(): { Instance }
	local characters = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(characters, player.Character)
		end
	end
	return characters
end

local function AreaCFrame(area: string): CFrame?
	local floor = GetFloor(area)
	if not floor then
		return nil
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = PlayerCharacters()
	params.RespectCanCollide = true

	local height = AreasConfig.AREA_HEIGHT * AdminConfig.AREA_TELEPORT_RAY_SPAN
	local point = floor.Position
	local origin = Vector3.new(point.X, point.Y + height, point.Z)
	local hit = Workspace:Raycast(origin, Vector3.new(0, -height, 0), params)
	local ground = if hit then hit.Position else point
	local look = floor.CFrame.LookVector * Vector3.new(1, 0, 1)
	return CFrame.lookAt(ground, ground + (if look.Magnitude > 1e-3 then look.Unit else Vector3.zAxis))
end

function AdminTeleportSpots.IsValid(id: unknown): boolean
	return id == AdminTeleportSpots.BASE or (typeof(id) == "string" and table.find(AreasConfig.AreaOrder, id) ~= nil)
end

-- The landing CFrame for an area, or nil if the map is missing its floor.
function AdminTeleportSpots.Resolve(id: string): CFrame?
	return AreaCFrame(id)
end

return AdminTeleportSpots
