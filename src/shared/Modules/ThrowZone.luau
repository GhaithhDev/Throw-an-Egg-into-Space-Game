--!strict
--[[
	ThrowZone

	Where a throw can be made from: anywhere in the hub. The hub is marked out
	by one invisible box part in Studio, Workspace.Functional.ThrowZone, tall
	enough that a base's upper floor or a jump still counts, but no further up:
	the areas' floating decorations are right over the hub, and a throw from up
	there would start above where it's meant to peak. The client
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

-- Whether `position` is in the hub - over the zone's footprint and no higher
-- than its top - give or take `slack` studs.
function ThrowZone.Contains(position: Vector3, slack: number?): boolean
	local zone = Find(ThrowConfig.ZONE_NAME)
	if not (zone and PartUtils.IsOverFootprint(zone, position, slack)) then
		return false
	end
	local top = zone.Position.Y + zone.Size.Y / 2
	return position.Y <= top + (slack or 0)
end

return ThrowZone
