--!strict
--[[
	TutorialSpots

	Where the tutorial's guide line ends. The line leads to the ground, not to
	a target's middle: GroundUnder finds the floor beneath a target's bounds.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)

--//Packages
local GroundUtils = require(ReplicatedStorage.Shared.Packages.GroundUtils)

local TutorialSpots = {}

local function Bounds(target: Instance): (CFrame?, Vector3?)
	if target:IsA("BasePart") then
		return target.CFrame, target.Size
	elseif target:IsA("Model") then
		return target:GetBoundingBox()
	end
	return nil, nil
end

-- The floor under the middle of the target. The target itself is skipped, so
-- a shop's roof or the treadmill's frame doesn't count as the floor.
function TutorialSpots.GroundUnder(target: Instance): Vector3?
	local cf, size = Bounds(target)
	if not cf or not size then
		return nil
	end
	local halfHeight = size.Y / 2
	local top = cf.Position + Vector3.new(0, halfHeight, 0)
	local probe = TutorialConfig.GroundProbe
	local groundY = GroundUtils.HeightBelow(top, probe.Above, size.Y + probe.Below, { target })
	return Vector3.new(cf.Position.X, groundY or (cf.Position.Y - halfHeight), cf.Position.Z)
end

return TutorialSpots
