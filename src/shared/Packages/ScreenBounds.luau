--!strict
--[[
	ScreenBounds

	Where an oriented box (a part, or a model's bounding box) lands on screen:
	its 8 corners pushed through Camera:WorldToViewportPoint, min/max taken.
	Corners behind the camera project mirrored, so they're skipped. Used to
	box a target (ObjectiveIndicatorController).
]]

local ScreenBounds = {}

local CORNER_SIGNS = {
	Vector3.new(-1, -1, -1), Vector3.new(1, -1, -1), Vector3.new(-1, 1, -1), Vector3.new(1, 1, -1),
	Vector3.new(-1, -1, 1), Vector3.new(1, -1, 1), Vector3.new(-1, 1, 1), Vector3.new(1, 1, 1),
}

-- Screen-space min/max of the box `cf` / `size`, in pixels relative to
-- `origin` (Vector2.zero for viewport pixels, the GUI inset for GUI pixels).
-- `fallback` (the box's centre, say) is returned for every value when no
-- corner is in front of the camera.
function ScreenBounds.Project(camera: Camera, origin: Vector2, cf: CFrame, size: Vector3, fallback: Vector2): (number, number, number, number)
	local half = size / 2
	local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
	local any = false
	for _, sign in CORNER_SIGNS do
		local p = camera:WorldToViewportPoint(cf * (half * sign))
		if p.Z <= 0 then
			continue
		end
		any = true
		local x, y = p.X - origin.X, p.Y - origin.Y
		minX, maxX = math.min(minX, x), math.max(maxX, x)
		minY, maxY = math.min(minY, y), math.max(maxY, y)
	end
	if not any then
		return fallback.X, fallback.Y, fallback.X, fallback.Y
	end
	return minX, minY, maxX, maxY
end

return ScreenBounds
