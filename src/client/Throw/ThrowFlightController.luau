--!strict
--[[
	ThrowFlightController

	Flight: the held egg is swapped for a bigger flying one that goes straight up
	through the areas stacked over the hub and comes straight back down on the
	spot it was thrown from, just in front of the player.

	  Rise   fast off the hands, slowing to a stop at the server's height. At every
	         area's floor it turns into that area's egg (ThrowEgg), with a banner
	         (ThrowAreaBanner) and the height counter popping
	         (ThrowHeightCounter). The camera hangs under it looking up.
	  Peak   it hangs for a moment while the camera swings over the top of it, the
	         counter settling on its height (and the record, if it's one)
	  Fall   back down, faster and faster, the camera looking down past it at the
	         hub. It keeps the egg it became. The last SLOWMO_TIME plays in slow
	         motion, the camera zooming in.

	The rise comes from ThrowConfig.GetFlightPoint and the fall is a straight
	drop onto the spot: the egg is moved by hand and collides with nothing, so no
	decoration of any area can stop it. At the peak, with the camera far above,
	the player is hidden (ThrowPlayer.Hide), since the egg lands right by them.
	ThrowFlightWind, ThrowSpeedLines and ThrowSky follow its speed and height, and
	the areas it's headed for are streamed in while it flies. ThrowLandingController
	takes over at the touchdown.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)
local WorldConfig = require(ReplicatedStorage.Shared.Configs.WorldConfig)

--//Packages
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Modules
local ThrowAreaBanner = require(script.Parent.ThrowAreaBanner)
local ThrowCamera = require(script.Parent.ThrowCamera)
local ThrowEgg = require(script.Parent.ThrowEgg)
local ThrowFlightWind = require(script.Parent.ThrowFlightWind)
local ThrowHeightCounter = require(script.Parent.ThrowHeightCounter)
local ThrowPlayer = require(script.Parent.ThrowPlayer)
local ThrowSky = require(script.Parent.ThrowSky)
local ThrowSpeedLines = require(script.Parent.ThrowSpeedLines)
local ThrowState = require(script.Parent.ThrowState)
local ThrowWorld = require(script.Parent.ThrowWorld)

local localPlayer = Players.LocalPlayer

local HUB_Y = WorldConfig.GroundHeight

local ThrowFlightController = {}

-- Where and how the egg came down, for ThrowLandingController to take over.
export type Touchdown = {
	Egg: ThrowEgg.Egg,
	Spot: ThrowWorld.Spot,
	Position: Vector3, -- the egg's pivot
	RestHeight: number, -- its pivot above its bottom, upright
	Rotation: CFrame, -- its tumble
}

type Flight = {
	Egg: ThrowEgg.Egg,
	Start: Vector3, -- where it left the hands
	Spot: Vector3, -- the ground it's thrown up over and lands back on
	Forward: Vector3, -- flat, the way the player faces
	Height: number, -- above the hub's floor, where it peaks
	SpeedFeel: number, -- 0 to 1, how much of it a throw this high gets
	Elapsed: number, -- seconds in the air, for the tumble
}

-- The camera's side of the egg (flat) and turn (ThrowCamera.Chase) `deltaTime`
-- seconds further into its swing.
type Swing = (deltaTime: number) -> (Vector3, number)

local function SpeedFeel(height: number): number
	local span = ThrowConfig.SPEED_FEEL_FULL - ThrowConfig.SPEED_FEEL_FROM
	return math.clamp((height - ThrowConfig.SPEED_FEEL_FROM) / span, 0, 1)
end

-- End over end, top rolling away from the player, and rolling around that way.
local function Spin(flight: Flight): CFrame
	local over = Vector3.yAxis:Cross(flight.Forward).Unit
	return CFrame.fromAxisAngle(over, math.rad(ThrowConfig.EGG_SPIN_SPEED) * flight.Elapsed)
		* CFrame.fromAxisAngle(-flight.Forward, math.rad(ThrowConfig.EGG_ROLL_SPEED) * flight.Elapsed)
end

-- The areas it's about to pass, lowest first, so they're there when it arrives.
local function StreamAreas(spot: Vector3, areaIndex: number)
	for index = 2, areaIndex do
		if not ThrowState.Is("Playing") then
			return
		end
		local floorY = HUB_Y + AreasConfig.GetAreaStart(AreasConfig.AreaOrder[index])
		pcall(localPlayer.RequestStreamAroundAsync, localPlayer, Vector3.new(spot.X, floorY, spot.Z))
	end
end

-- Everything that follows the egg without moving it. `speed` 0 to 1.
local function Present(flight: Flight, position: Vector3, speed: number, zoom: number)
	local feel = speed * flight.SpeedFeel
	ThrowSpeedLines.Update(feel)
	ThrowCamera.SetFovTarget(ThrowConfig.SPEED_FOV_WIDEN * feel - zoom)
	ThrowFlightWind.Update(speed)
	ThrowSky.Update(position.Y - HUB_Y)
end

local function EnterAreaAt(flight: Flight, height: number)
	local area = AreasConfig.GetAreaAtHeight(height)
	ThrowAreaBanner.Enter(area)
	if ThrowEgg.Enter(flight.Egg, AreasConfig.GetAreaIndex(area) or 1) then
		ThrowHeightCounter.Celebrate()
	end
end

-- Up from the hand to the peak. Returns whether it got there.
local function Rise(flight: Flight): boolean
	local from = flight.Start.Y - HUB_Y
	local lastElapsed = 0
	return ThrowState.Animate("Playing", ThrowConfig.GetRiseTime(flight.Height), function(alpha, elapsed)
		local deltaTime = elapsed - lastElapsed
		lastElapsed = elapsed
		flight.Elapsed += deltaTime
		local height = from + (flight.Height - from) * TweenUtils.Ease(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local position = ThrowConfig.GetFlightPoint(flight.Start, flight.Spot, HUB_Y, height)
		local speed = 1 - alpha

		EnterAreaAt(flight, height)
		ThrowEgg.Move(flight.Egg, position, Spin(flight))
		ThrowHeightCounter.Update(height)
		Present(flight, position, speed, 0)
		ThrowCamera.Chase(position, -flight.Forward, 0, speed * flight.SpeedFeel, HUB_Y, deltaTime)
	end)
end

-- The camera's swing from looking up at the egg to looking down past it, and from
-- behind the player round to `facing`, the landing's side, over CHASE_TURN_TIME.
local function MakeSwing(flight: Flight, facing: Vector3): Swing
	local from = -flight.Forward
	local angle = math.atan2(from:Cross(facing).Y, from:Dot(facing))
	local elapsed = 0
	return function(deltaTime)
		elapsed += deltaTime
		local turn = TweenUtils.Ease(elapsed / ThrowConfig.CHASE_TURN_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
		return CFrame.Angles(0, angle * turn, 0):VectorToWorldSpace(from), turn
	end
end

-- Hangs at the top. Returns whether the throw is still going.
local function Hang(flight: Flight, swing: Swing): boolean
	local position = ThrowConfig.GetFlightPoint(flight.Start, flight.Spot, HUB_Y, flight.Height)
	local lastElapsed = 0
	return ThrowState.Animate("Playing", ThrowConfig.PEAK_HANG_TIME, function(_, elapsed)
		local deltaTime = elapsed - lastElapsed
		lastElapsed = elapsed
		flight.Elapsed += deltaTime
		ThrowEgg.Move(flight.Egg, position, Spin(flight))
		Present(flight, position, 0, 0)
		local back, turn = swing(deltaTime)
		ThrowCamera.Chase(position, back, turn, 0, HUB_Y, deltaTime)
	end)
end

-- Down from the peak to `landing` (the egg's pivot as it touches the ground).
-- Returns whether it got there.
local function Fall(flight: Flight, landing: Vector3, swing: Swing): boolean
	local duration = ThrowConfig.GetFallTime(flight.Height)
	-- Flight time the slow motion covers; it plays out over SLOWMO_TIME.
	local slowMoWindow = ThrowConfig.SLOWMO_TIME * ThrowConfig.SLOWMO_SCALE
	local to = landing.Y - HUB_Y
	local elapsed = 0
	while elapsed < duration do
		local deltaTime = RunService.RenderStepped:Wait()
		if not ThrowState.Is("Playing") then
			return false
		end
		local slowing = duration - elapsed <= slowMoWindow
		local timeScale = if slowing then ThrowConfig.SLOWMO_SCALE else 1
		elapsed = math.min(elapsed + deltaTime * timeScale, duration)
		flight.Elapsed += deltaTime * timeScale

		local alpha = elapsed / duration
		local height = flight.Height + (to - flight.Height) * alpha * alpha
		-- Straight down onto the spot it was thrown from.
		local position = Vector3.new(landing.X, HUB_Y + height, landing.Z)
		local speed = alpha * timeScale
		ThrowEgg.Move(flight.Egg, position, Spin(flight))
		Present(flight, position, speed, if slowing then ThrowConfig.SLOWMO_FOV_ZOOM else 0)
		local back, turn = swing(deltaTime)
		ThrowCamera.Chase(position, back, turn, speed * flight.SpeedFeel, HUB_Y, deltaTime)
	end
	return true
end

-- How high the egg's pivot sits above its bottom when upright, the way it comes
-- to rest. The pivot isn't the bounding box's centre, so half the height would
-- leave it floating.
local function RestHeight(model: Model): number
	local pivot = model:GetPivot()
	model:PivotTo(CFrame.new(pivot.Position))
	local height = pivot.Position.Y - ModelUtils.GetModelBottom(model)
	model:PivotTo(pivot)
	return height
end

-- Swaps the held egg for the flying one and works out its flight up over `spot`.
-- Nil if there's no egg model.
local function Launch(result: ThrowConfig.Result, heldEgg: Model?, root: BasePart, forward: Vector3, spot: Vector3): Flight?
	local start = if heldEgg then heldEgg:GetPivot().Position else root.Position
	if heldEgg then
		heldEgg:Destroy()
	end
	local egg = ThrowEgg.Launch(start, result.Section)
	if not egg then
		return nil
	end
	return {
		Egg = egg,
		Start = start,
		Spot = spot,
		Forward = forward,
		Height = result.Height,
		SpeedFeel = SpeedFeel(result.Height),
		Elapsed = 0,
	}
end

-- Throws the held egg straight up over `spot` to `result`'s height and back
-- down onto it. Returns the
-- touchdown, or nil if the sequence ended first or there's no egg model.
function ThrowFlightController.Play(
	result: ThrowConfig.Result,
	heldEgg: Model?,
	root: BasePart,
	forward: Vector3,
	spot: ThrowWorld.Spot
): Touchdown?
	local flight = Launch(result, heldEgg, root, forward, spot.Ground)
	if not flight then
		return nil
	end
	task.spawn(StreamAreas, flight.Spot, AreasConfig.GetAreaIndex(result.Area) or 1)
	ThrowHeightCounter.Show()
	ThrowFlightWind.Begin()
	ThrowCamera.BeginChase()
	if not Rise(flight) then
		return nil
	end

	ThrowPlayer.Hide()
	ThrowHeightCounter.Peak(result.Height, result.NewRecord)
	ThrowEgg.Settle(flight.Egg)
	local restHeight = RestHeight(flight.Egg.Model)
	local landing = spot.Ground + Vector3.yAxis * restHeight
	local swing = MakeSwing(flight, spot.Facing)
	if not (Hang(flight, swing) and Fall(flight, landing, swing)) then
		return nil
	end
	ThrowFlightWind.Stop()
	ThrowSpeedLines.Hide()
	ThrowSky.Restore()
	return { Egg = flight.Egg, Spot = spot, Position = landing, RestHeight = restHeight, Rotation = Spin(flight) }
end

return ThrowFlightController
