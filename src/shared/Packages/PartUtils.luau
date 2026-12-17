local PartUtils = {}

-- Cylinders run along their X axis; this stands one up.
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))

-- Stands cylinder `part` up from `bottom`, `height` studs tall and `width`
-- across (its own width when not given).
function PartUtils.StandCylinder(part: BasePart, bottom: Vector3, height: number, width: number?)
	local across = width or part.Size.Y
	part.Size = Vector3.new(math.max(height, 0.05), across, across)
	part.CFrame = CFrame.new(bottom + Vector3.yAxis * height / 2) * UPRIGHT
end

-- Whether `position` is over `part`'s top/bottom footprint (its own X/Z),
-- give or take `slack` studs. Height is ignored: a jumping player is still
-- on a pad.
function PartUtils.IsOverFootprint(part: BasePart, position: Vector3, slack: number?): boolean
	local relative = part.CFrame:PointToObjectSpace(position)
	local extra = slack or 0
	return math.abs(relative.X) <= part.Size.X / 2 + extra and math.abs(relative.Z) <= part.Size.Z / 2 + extra
end

-- Creates an invisible, anchored part that nothing can collide with, query, or
-- touch. Use it as an attachment point / positional marker rather than building
-- the same set of property assignments at every call site.
function PartUtils.createInvisiblePart(): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Parent = workspace
	return part
end

-- A Tool's Handle: same invisible non-interacting part, but unanchored and
-- never routed through workspace. createInvisiblePart's anchored-in-workspace
-- shape is wrong for a Handle twice over - an anchored Handle welded into a
-- character on equip pins the character in place, and the brief stop at the
-- world origin puts the part somewhere a physics step can see it.
-- Parent is left to the caller so it is set last, after every property.
function PartUtils.createToolHandle(): Part
	local part = Instance.new("Part")
	part.Name = "Handle"
	part.Anchored = false
	part.Massless = true
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	return part
end

return PartUtils
