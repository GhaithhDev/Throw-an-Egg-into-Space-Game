--!strict
--[[
	ThrowZone

	Where a throw can be made from: anywhere over the hub. The hub is marked out
	by one invisible box part in Studio, Workspace.Functional.ThrowZone, and
	height is ignored, so a base's upper floor or a jump still counts. The client
	uses it to show the Throw Egg button, the server (ThrowService) to check a
	request.

	StreamingEnabled: the part is a single anchored box over the whole hub, in a
	Persistent model in Studio, so it's always on the client.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Packages
local PartUtils = require(ReplicatedStorage.Shared.Packages.PartUtils)

local ThrowZone = {}

local function Find(name: string): BasePart?
	local functional = Workspace:FindFirstChild("Functional")
	local part = functional and functional:FindFirstChild(name, true)
	return if part and part:IsA("BasePart") then part else nil
end

-- Whether `position` is over the hub, give or take `slack` studs.
function ThrowZone.Contains(position: Vector3, slack: number?): boolean
	local zone = Find(ThrowConfig.ZONE_NAME)
	return zone ~= nil and PartUtils.IsOverFootprint(zone, position, slack)
end

-- The point on the ground the areas are stacked over, nil if it's missing.
function ThrowZone.Column(): Vector3?
	local column = Find(ThrowConfig.COLUMN_NAME)
	return column and column.Position
end

return ThrowZone
