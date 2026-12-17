--!strict
--[[
	GroundUtils

	Finds the floor under a point: one straight-down raycast that skips what
	it's told to. The tutorial's guide line (GuideTrail, TutorialController)
	stands on the ground with it. Ported from Throw Food; the area floors have
	their own, AreaGround.
]]

--//Services
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local GroundUtils = {}

-- What's straight under `position`: casts from `above` studs over it down to
-- `below` studs under it, skipping `exclude` and its descendants. nil when
-- nothing is hit in that span (it may still be streaming in).
function GroundUtils.Hit(position: Vector3, above: number, below: number, exclude: { Instance }?): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude or {}
	local origin = position + Vector3.new(0, above, 0)
	return Workspace:Raycast(origin, Vector3.new(0, -(above + below), 0), params)
end

-- Every player's character plus `extra`, for a floor check that mustn't land
-- on someone standing there.
function GroundUtils.ExcludingCharacters(extra: { Instance }?): { Instance }
	local list = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	if extra then
		table.move(extra, 1, #extra, #list + 1, list)
	end
	return list
end

-- The floor's height under `position`, skipping every character and `ignore`.
function GroundUtils.HeightBelow(position: Vector3, above: number, below: number, ignore: { Instance }?): number?
	local hit = GroundUtils.Hit(position, above, below, GroundUtils.ExcludingCharacters(ignore))
	return hit and hit.Position.Y
end

return GroundUtils
