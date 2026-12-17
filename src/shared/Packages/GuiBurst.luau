--[[
	GuiBurst

	A burst of sparks out of a point on a GUI element: each one a clone of a
	hidden template, flying off in a random direction while it spins, shrinks
	and fades, then destroyed. The template is never touched, so its look
	(colour, image, corner, size) is whatever it's styled as in Studio.

		GuiBurst.Play(timingBar.Spark, timingBar, marker.Position)
		GuiBurst.Play(spark, frame, UDim2.fromScale(0.5, 0.5), { Count = 20, Distance = 1.5 })

	`origin` is in `parent`'s own UDim2 space, and Distance is in widths of
	`parent`, scaled on Y by its aspect so the burst comes out round whatever
	the parent's shape.
]]

local TweenService = game:GetService("TweenService")

local GuiBurst = {}

export type Options = {
	Count: number?, -- sparks per burst
	Distance: number?, -- furthest a spark flies, in parent widths
	MinDistance: number?, -- nearest, as a fraction of Distance
	Time: number?, -- seconds each spark flies
	Tilt: number?, -- +/- degrees a spark starts off the template's Rotation
	Spin: number?, -- +/- degrees it turns on the way
}

local DEFAULTS = {
	Count = 14,
	Distance = 2.5,
	MinDistance = 0.5,
	Time = 0.55,
	Tilt = 45,
	Spin = 180,
}

local rng = Random.new()

local function Setting(options: Options?, key: string): number
	local override = options and (options :: any)[key]
	return if override ~= nil then override else (DEFAULTS :: any)[key]
end

-- Everything a spark tweens on its way out; images also fade their image.
local function FlightGoal(spark: GuiObject, position: UDim2, rotation: number): { [string]: any }
	local goal: { [string]: any } = {
		Position = position,
		Rotation = rotation,
		Size = UDim2.new(),
		BackgroundTransparency = 1,
	}
	if spark:IsA("ImageLabel") or spark:IsA("ImageButton") then
		goal.ImageTransparency = 1
	end
	return goal
end

local function LaunchSpark(template: GuiObject, parent: GuiObject, origin: UDim2, aspect: number, options: Options?)
	local angle = rng:NextNumber(0, math.pi * 2)
	local maxDistance = Setting(options, "Distance")
	local distance = maxDistance * rng:NextNumber(Setting(options, "MinDistance"), 1)
	local goal = origin + UDim2.fromScale(math.cos(angle) * distance, math.sin(angle) * distance * aspect)
	local tilt, spin = Setting(options, "Tilt"), Setting(options, "Spin")

	local spark = template:Clone()
	spark.Position = origin
	spark.Rotation = template.Rotation + rng:NextNumber(-tilt, tilt)
	spark.Visible = true
	spark.Parent = parent

	local tween = TweenService:Create(
		spark,
		TweenInfo.new(Setting(options, "Time"), Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		FlightGoal(spark, goal, spark.Rotation + rng:NextNumber(-spin, spin))
	)
	tween.Completed:Once(function()
		spark:Destroy()
	end)
	tween:Play()
end

-- Bursts `template` clones out of `origin` inside `parent`. Doesn't yield.
function GuiBurst.Play(template: GuiObject, parent: GuiObject, origin: UDim2, options: Options?)
	local size = parent.AbsoluteSize
	local aspect = if size.Y > 0 then size.X / size.Y else 1
	for _ = 1, Setting(options, "Count") do
		LaunchSpark(template, parent, origin, aspect, options)
	end
end

return GuiBurst
