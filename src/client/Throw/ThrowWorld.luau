--!strict
--[[
	ThrowWorld

	The hub a throw starts and ends on: what the ground is under a point, which
	way the stack of areas is, and where the egg can come down. The player can
	throw from anywhere in the hub, so the landing spot is looked for around them:
	in front first, then further and further round, until one has level floor and
	nothing solid over it or between it and them. None of this touches the flight
	itself, which nothing in the world can stop.

	Only solid parts count (RespectCanCollide), never characters.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Modules
local ThrowZone = require(ReplicatedStorage.Shared.Modules.ThrowZone)

local ThrowWorld = {}

-- Where the egg comes down, and from where it's best looked at.
export type Spot = {
	Ground: Vector3,
	Facing: Vector3, -- flat, from the egg toward the camera
}

local function Flat(vector: Vector3): Vector3?
	local flat = vector * Vector3.new(1, 0, 1)
	return if flat.Magnitude > 1e-3 then flat.Unit else nil
end

local function Turn(direction: Vector3, degrees: number): Vector3
	return CFrame.Angles(0, math.rad(degrees), 0):VectorToWorldSpace(direction)
end

local function Characters(): { Instance }
	local characters: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(characters, player.Character)
		end
	end
	return characters
end

-- The first solid thing from `from` along `reach`.
local function SolidHit(from: Vector3, reach: Vector3): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = Characters()
	params.RespectCanCollide = true
	return Workspace:Raycast(from, reach, params)
end

-- Whether anything solid is within `radius` of `center`.
local function IsBlocked(center: Vector3, radius: number): boolean
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = Characters()
	params.RespectCanCollide = true
	params.MaxParts = 1
	return #Workspace:GetPartBoundsInRadius(center, radius, params) > 0
end

-- The solid ground under (or up to GROUND_RAY_UP over) `position`.
function ThrowWorld.GroundHit(position: Vector3): RaycastResult?
	local up, down = ThrowConfig.GROUND_RAY_UP, ThrowConfig.GROUND_RAY_DOWN
	return SolidHit(position + Vector3.yAxis * up, -Vector3.yAxis * (up + down))
end

-- The colour of what `hit` struck: a part's Color, or terrain's colour for its
-- material.
function ThrowWorld.GroundColor(hit: RaycastResult): Color3
	local instance = hit.Instance
	if instance:IsA("Terrain") then
		return instance:GetMaterialColor(hit.Material)
	end
	return if instance:IsA("BasePart") then instance.Color else Color3.new(1, 1, 1)
end

-- What the areas are stacked over; `position` itself without one.
function ThrowWorld.Column(position: Vector3): Vector3
	return ThrowZone.Column() or position
end

-- Flat, from `position` toward the stack.
function ThrowWorld.TowardColumn(position: Vector3, fallback: Vector3): Vector3
	return Flat(ThrowWorld.Column(position) - position) or Flat(fallback) or -Vector3.zAxis
end

-- `start`, then evenly round both ways from it, nearest first (degrees).
local function AnglesFrom(start: number): { number }
	local angles = { start }
	local step = 360 / ThrowConfig.LANDING_DIRECTIONS
	for index = 1, ThrowConfig.LANDING_DIRECTIONS // 2 do
		table.insert(angles, start + index * step)
		table.insert(angles, start - index * step)
	end
	return angles
end

-- The ground at `spot` if the egg has room to come down there: level with
-- `standing`, clear all round it, and with nothing between it and the player.
local function ClearGround(spot: Vector3, standing: Vector3): Vector3?
	local hit = ThrowWorld.GroundHit(Vector3.new(spot.X, standing.Y, spot.Z))
	if not hit or math.abs(hit.Position.Y - standing.Y) > ThrowConfig.LANDING_STEP then
		return nil
	end
	local clearance = ThrowConfig.LANDING_CLEARANCE
	-- Half a stud up, so the floor itself doesn't count.
	local middle = hit.Position + Vector3.yAxis * (clearance + 0.5)
	local eyes = standing + Vector3.yAxis * clearance
	return if IsBlocked(middle, clearance) or SolidHit(eyes, middle - eyes) then nil else hit.Position
end

-- Which way round the egg at `ground` the camera has a clear view of it from:
-- VIEW_ANGLE off the player's side if it can, so they don't stand in the way.
-- The roomiest way if none is clear all the way out.
local function FindFacing(ground: Vector3, toPlayer: Vector3): Vector3
	local target = ground + Vector3.yAxis * ThrowConfig.LANDING_CLEARANCE
	local best, bestRoom = Turn(toPlayer, ThrowConfig.VIEW_ANGLE), 0
	for _, angle in AnglesFrom(ThrowConfig.VIEW_ANGLE) do
		local facing = Turn(toPlayer, angle)
		local hit = SolidHit(target, (facing + Vector3.yAxis * ThrowConfig.EGG_CAMERA_HEIGHT) * ThrowConfig.VIEW_DISTANCE)
		if not hit then
			return facing
		elseif hit.Distance > bestRoom then
			best, bestRoom = facing, hit.Distance
		end
	end
	return best
end

-- Where the egg thrown by the player standing at `standing` (on the ground),
-- facing `forward`, comes back down.
function ThrowWorld.FindLanding(standing: Vector3, forward: Vector3): Spot
	for _, angle in AnglesFrom(0) do
		local direction = Turn(forward, angle)
		local ground = ClearGround(standing + direction * ThrowConfig.LANDING_DISTANCE, standing)
		if ground then
			return { Ground = ground, Facing = FindFacing(ground, -direction) }
		end
	end
	-- Boxed in on every side: right in front of their feet.
	local ground = standing + forward * ThrowConfig.LANDING_CLEARANCE
	return { Ground = ground, Facing = FindFacing(ground, -forward) }
end

return ThrowWorld
