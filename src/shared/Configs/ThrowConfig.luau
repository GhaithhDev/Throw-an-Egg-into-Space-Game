--[[
	ThrowConfig

	Everything about a throw that both sides need to agree on.

	The player stands anywhere in the hub and throws an egg straight up at the
	sky. The areas are stacked above the hub (AreasConfig), and how high the egg
	gets comes from two things only:

	  Power   the player's PlayerData.Power (bicep curls, packs, boosts).
	          AREA_POWER gives the Power that reaches exactly each area's floor,
	          and GetHeight interpolates linearly between those breakpoints, so
	          "Power 250 reaches SandLands" is a table lookup, and retuning one
	          area never shifts another's.
	  Timing  where the player stopped the timing bar. TIMING_SECTIONS scales
	          that height from 0.8 (red, the first section) to 1.05 (green, the
	          last).

	The egg leaves the hand as the first area's egg and turns into each next
	area's egg as it crosses that area's floor. It lands back in the hub as the
	egg of the furthest area it reached, and that area is what it hatches from.

	The flight is drawn from these numbers alone (GetFlightPoint): nothing in
	the world can stop it.

	The server (ThrowService) rolls the result; the client (ThrowController)
	only plays it out, so nothing below the "Presentation" line affects what a
	player wins.

	Every number below is a placeholder to tune.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)

local ThrowConfig = {}

-- What the server rolled for a throw.
export type Result = {
	Section: number, -- the timing bar section the throw used
	Height: number, -- studs above the hub the egg peaks at
	Area: string, -- the furthest area it reached
	AnimalName: string,
	Mutation: string?, -- a MutationsConfig name, nil for a normal one
	Roll: number, -- the size roll (AnimalsConfig.RollScale)
	Scale: number, -- AnimalsConfig.GetScaleForRoll(AnimalName, Roll)
	AnimalId: string, -- its InventoryAnimals id
	MoneyPerSecond: number,
	NewRecord: boolean, -- Height beat the player's saved BestHeight
	IsNew: boolean, -- first time the player has had this animal
}

------------------------------------------------------------------------
-- Power -> height
------------------------------------------------------------------------

-- The Power at which a x1 throw reaches exactly each area's floor. Must rise
-- with AreasConfig.AreaOrder.
ThrowConfig.AREA_POWER = {
	GreenFields = 0,
	WetLands = 50,
	SandLands = 250,
	WildWoods = 1_200,
	FrozenLands = 5_000,
	LavaLands = 20_000,
	OceanDepths = 75_000,
	AncientLands = 250_000,
	CosmicLands = 1_000_000,
	CherryBlossom = 4_000_000,
	["Enchanted Mushroom Forest"] = 15_000_000,
	["Stormpeak Highlands"] = 50_000_000,
}

-- Power that reaches the top of the last area; nothing goes higher.
ThrowConfig.MAX_POWER = 200_000_000

-- How high a Power-0 throw goes, studs - a proper toss over the hub, up into
-- the first area's floating decorations (AreasConfig.FIRST_LAYER_LIFT).
ThrowConfig.MIN_HEIGHT = AreasConfig.FIRST_LAYER_LIFT + 30

-- Studs kept clear of the top of the last area.
ThrowConfig.TOP_MARGIN = 60

-- Height multipliers, first (red, bottom of the bar) to last (green, top). The
-- bar is split evenly into one section per entry; its look (colours, the
-- "x0.8" labels) is StarterGui.ThrowGui.TimingBar's, so keep the two in step.
ThrowConfig.TIMING_SECTIONS = { 0.8, 0.85, 0.9, 0.95, 1, 1.025, 1.05 }
-- What TimingBar.Result says for a press on each section, same order.
ThrowConfig.TIMING_RATINGS = { "Bad", "Okay", "Good", "Good", "GREAT!", "GREAT!", "PERFECT!" }

local MAX_HEIGHT = AreasConfig.TOTAL_HEIGHT - ThrowConfig.TOP_MARGIN

-- (power, height) pairs, ascending, built once from the table above.
local breakpoints: { { Power: number, Height: number } } = {}
for index, area in AreasConfig.AreaOrder do
	local power = ThrowConfig.AREA_POWER[area]
	assert(power, `ThrowConfig.AREA_POWER has no entry for "{area}"`)
	table.insert(breakpoints, {
		Power = power,
		Height = if index == 1 then ThrowConfig.MIN_HEIGHT else AreasConfig.GetAreaStart(area),
	})
end
table.insert(breakpoints, { Power = ThrowConfig.MAX_POWER, Height = MAX_HEIGHT })
for index = 2, #breakpoints do
	assert(breakpoints[index].Power > breakpoints[index - 1].Power, "ThrowConfig.AREA_POWER must rise with AreaOrder")
end

-- How high a x1 throw with this much Power goes, studs above the hub.
function ThrowConfig.GetHeight(power: number): number
	if power <= breakpoints[1].Power then
		return breakpoints[1].Height
	end
	for index = 1, #breakpoints - 1 do
		local lower, upper = breakpoints[index], breakpoints[index + 1]
		if power <= upper.Power then
			local progress = (power - lower.Power) / (upper.Power - lower.Power)
			return lower.Height + (upper.Height - lower.Height) * progress
		end
	end
	return breakpoints[#breakpoints].Height
end

-- The Power a x1 throw needs to peak at `height` studs: GetHeight run
-- backwards (the power adjuster's slider runs along height). The lowest Power
-- that gets there, clamped to 0..MAX_POWER.
function ThrowConfig.GetPowerForHeight(height: number): number
	if height <= breakpoints[1].Height then
		return breakpoints[1].Power
	end
	for index = 1, #breakpoints - 1 do
		local lower, upper = breakpoints[index], breakpoints[index + 1]
		if height <= upper.Height then
			local progress = (height - lower.Height) / (upper.Height - lower.Height)
			return lower.Power + (upper.Power - lower.Power) * progress
		end
	end
	return breakpoints[#breakpoints].Power
end

-- How high the egg actually peaks for a throw stopped on `section`.
function ThrowConfig.GetPeakHeight(power: number, section: number): number
	local multiplier = ThrowConfig.TIMING_SECTIONS[section] or 1
	return math.min(ThrowConfig.GetHeight(power) * multiplier, MAX_HEIGHT)
end

------------------------------------------------------------------------
-- Server rules
------------------------------------------------------------------------

-- Where a throw can be made from: an invisible box part,
-- Workspace.Functional.<ZONE_NAME>, laid over the whole hub. Anywhere over its
-- footprint counts. ZONE_SLACK studs are added server-side, so a request from
-- someone on its very edge isn't refused.
ThrowConfig.ZONE_NAME = "ThrowZone"
ThrowConfig.ZONE_SLACK = 10

-- Seconds a throw holds the player before the server gives up on its Finish
-- (a client that left mid-reveal, or never answered) and hands the animal over.
ThrowConfig.MAX_SEQUENCE_TIME = 60

-- Seconds the fastest real sequence spends besides the flight itself, with
-- every skip pressed: the throw animation, the landing, the hatch wobble and a
-- skipped reveal. With the flight this makes GetMinSequenceTime, the soonest
-- the server allows the next throw, so a client that skips the whole show
-- can't farm.
ThrowConfig.MIN_SEQUENCE_AROUND_FLIGHT = 3

-- The toasts when a throw is refused: no room for another animal, and the last
-- throw's GetMinSequenceTime isn't up yet.
ThrowConfig.INVENTORY_FULL_TEXT = "Your inventory is full! Sell or place some animals."
ThrowConfig.TOO_SOON_TEXT = "Give your arm a second to rest!"

-- A throw that peaked within this many studs under the next area's floor is a
-- near miss: the reveal card is followed by the Power pack offer
-- (PainPointOffersService.OfferPower).
ThrowConfig.NEAR_MISS_STUDS = 40

------------------------------------------------------------------------
-- Presentation (client only)
------------------------------------------------------------------------

-- The Throw Egg button (HUD.ThrowEgg): the key and gamepad button that press it
-- too, its sound, and how often (seconds) it's checked whether it should show.
ThrowConfig.BUTTON_KEY = Enum.KeyCode.F
ThrowConfig.BUTTON_GAMEPAD = Enum.KeyCode.ButtonY
ThrowConfig.BUTTON_SOUND = "UI_click"
ThrowConfig.BUTTON_REFRESH_INTERVAL = 0.15

-- Stance: where the camera sits while the bar sweeps - low and behind the
-- player's right shoulder, looking up past them at the stack of areas.
ThrowConfig.STANCE_CAMERA_OFFSET = Vector3.new(4.5, -0.6, 9) -- right, up, back (character space)
ThrowConfig.STANCE_CAMERA_LOOK_OFFSET = Vector3.new(0, 5, -6) -- character space
ThrowConfig.STANCE_CAMERA_TWEEN_TIME = 0.4 -- seconds to ease there
-- While aiming the camera drifts a little so the shot never sits dead still:
-- up to this far (studs) and this much (degrees), about this many slow swings a
-- second.
ThrowConfig.STANCE_CAMERA_SWAY_DISTANCE = 0.15
ThrowConfig.STANCE_CAMERA_SWAY_ANGLE = 0.8
ThrowConfig.STANCE_CAMERA_SWAY_SPEED = 0.3

-- The egg held between both hands while aiming, longest side in studs (about
-- the gap between the palms in the hold animation), and in flight: bigger than
-- in the hands, so it still reads from the chase camera.
ThrowConfig.HELD_EGG_SIZE = 2
-- Where the held egg sits relative to the point between the palms, in studs
-- along the character's own axes: X to its right, Y up, Z forward. Forward
-- keeps the egg clear of the bent thighs at the bottom of the hold's pump.
ThrowConfig.HELD_EGG_GRIP_OFFSET = Vector3.new(0, 0.2, 1.7)
ThrowConfig.FLYING_EGG_SIZE = 3

-- Timing bar marker: one red -> green -> red round trip takes this long.
ThrowConfig.BAR_CYCLE_TIME = 1.6
-- The bar pops in (Back out) when aiming starts and shrinks away (Back in) once
-- the throw is under way.
ThrowConfig.BAR_SHOW_TIME = 0.35
ThrowConfig.BAR_HIDE_TIME = 0.25
-- After a press the marker takes the colour of its section and Result replaces
-- Hint, growing in from RESULT_POP_FROM of its size. The bar stays up at least
-- RESULT_HOLD_TIME seconds after the press so it can be read.
ThrowConfig.MARKER_TINT_TIME = 0.15
ThrowConfig.RESULT_POP_TIME = 0.3
ThrowConfig.RESULT_POP_FROM = 0.5
ThrowConfig.RESULT_HOLD_TIME = 0.9
-- PlusShowcase: on the press, "+5 power" - the Power the section's multiplier is
-- worth - fades and grows in level with the marker, in the section's colour,
-- then floats up PLUS_FLOAT_DISTANCE bar heights over PLUS_FLOAT_TIME, fading
-- out once it's in. Keep PLUS_FLOAT_TIME within RESULT_HOLD_TIME, or the bar
-- closes on it.
ThrowConfig.PLUS_POP_TIME = 0.2
ThrowConfig.PLUS_POP_FROM = 0.6
ThrowConfig.PLUS_FLOAT_DISTANCE = 0.2
ThrowConfig.PLUS_FLOAT_TIME = 0.9
-- The press itself: the marker squashes (width, height multipliers) and springs
-- back, the field of view kicks in by PRESS_FOV_PUNCH degrees and eases out
-- (every FOV punch of the throw uses the two times), and a CameraShakePresets
-- shake and a haptic play.
ThrowConfig.MARKER_SQUASH = Vector2.new(1.3, 0.5)
ThrowConfig.MARKER_SQUASH_TIME = 0.3
ThrowConfig.PRESS_FOV_PUNCH = 8
ThrowConfig.PRESS_FOV_IN_TIME = 0.06
ThrowConfig.PRESS_FOV_OUT_TIME = 0.35
ThrowConfig.PRESS_SHAKE = "ThrowPress"
ThrowConfig.PRESS_HAPTIC = Enum.HapticEffectType.GameplayCollision
-- A press on the last section (PERFECT!) bursts this many TimingBar.Spark
-- clones out of the marker, up to BURST_DISTANCE bar widths away.
ThrowConfig.BURST_SPARKS = 14
ThrowConfig.BURST_DISTANCE = 2.5
ThrowConfig.BURST_TIME = 0.55
-- SoundService.SFX names: a tick each time the marker crosses into another
-- section, a thunk on the press, and a sting pitched per section (same order as
-- TIMING_SECTIONS), rising toward PERFECT!.
ThrowConfig.TICK_SOUND = "UI_Tick"
ThrowConfig.PRESS_SOUND = "PlaceWood"
ThrowConfig.STING_SOUND = "Win"
ThrowConfig.STING_PITCH = { 0.65, 0.72, 0.8, 0.9, 1, 1.12, 1.25 }

-- While the bar sweeps the player holds the egg low in both hands, pumping it
-- up and down (AnimationsConfig key, looped), easing into the pose over
-- HOLD_FADE_TIME seconds. The throw animation takes over from it, crossfading
-- over THROW_FADE_TIME seconds.
ThrowConfig.HOLD_ANIMATION = "PlayerHoldEgg"
ThrowConfig.HOLD_FADE_TIME = 0.2
ThrowConfig.THROW_FADE_TIME = 0.12

-- Throw animation (AnimationsConfig key) and the marker in it at which the egg
-- leaves the hands. If the marker never fires (the track failed to load), the egg
-- lets go RELEASE_FALLBACK_TIME seconds in instead, so keep that after the
-- marker: tools/EggAnimations.luau releases 0.5s in.
ThrowConfig.THROW_ANIMATION = "PlayerThrowUp"
ThrowConfig.RELEASE_MARKER = "Release"
ThrowConfig.RELEASE_FALLBACK_TIME = 0.6
-- As the egg leaves: a whoosh, and a field-of-view kick in degrees.
ThrowConfig.RELEASE_SOUND = "Slide"
ThrowConfig.RELEASE_FOV_PUNCH = 10

-- Rise: seconds up = RISE_TIME_BASE + height / RISE_STUDS_PER_SECOND, capped at
-- RISE_TIME_MAX - a higher throw flies faster rather than taking forever. It
-- leaves fast and slows to a stop at the peak.
ThrowConfig.RISE_TIME_BASE = 1.1
ThrowConfig.RISE_STUDS_PER_SECOND = 600
ThrowConfig.RISE_TIME_MAX = 8
-- Seconds it hangs at the top, the area it reached shown, before it drops.
ThrowConfig.PEAK_HANG_TIME = 0.7
-- Fall: the same sums, faster, speeding up all the way down.
ThrowConfig.FALL_TIME_BASE = 0.8
ThrowConfig.FALL_STUDS_PER_SECOND = 2400
ThrowConfig.FALL_TIME_MAX = 2.4

-- The areas are stacked right over the hub, so the egg goes straight up over
-- the spot it's thrown from (the landing spot, LANDING_DISTANCE in front of the
-- player) and straight back down onto it. It leaves the hands a little off that
-- spot and eases over it within the first RELEASE_BLEND_HEIGHT studs.
ThrowConfig.RELEASE_BLEND_HEIGHT = 8

-- The egg tumbles on two axes the whole way, degrees a second each.
ThrowConfig.EGG_SPIN_SPEED = 270 -- end over end
ThrowConfig.EGG_ROLL_SPEED = 180 -- around the way it's heading
-- Shared.Assets.VFX trail the egg leaves - the gold one after a press on the
-- last (PERFECT!) section.
ThrowConfig.TRAIL = "EggTrail"
ThrowConfig.PERFECT_TRAIL = "EggTrailPerfect"

-- Transform: crossing into an area turns the egg into that area's. On the same
-- frame the new egg pops to TRANSFORM_POP times its size and springs back over
-- TRANSFORM_POP_TIME, Shared.Assets.VFX.<TRANSFORM_VFX> bursts on it in the
-- area's colour (AreasConfig.Eggs), the screen flashes that colour from
-- TRANSFORM_FLASH transparency over TRANSFORM_FLASH_TIME (it also hides the
-- camera going through the floor), the camera kicks and shakes, the phone
-- buzzes and TRANSFORM_SOUND plays, TRANSFORM_PITCH_STEP higher per area.
ThrowConfig.TRANSFORM_POP = 1.9
ThrowConfig.TRANSFORM_POP_TIME = 0.35
ThrowConfig.TRANSFORM_VFX = "AnimalReveal"
ThrowConfig.TRANSFORM_VFX_SCALE = 0.8
ThrowConfig.TRANSFORM_FLASH = 0.55
ThrowConfig.TRANSFORM_FLASH_TIME = 0.3
ThrowConfig.TRANSFORM_FOV_PUNCH = 7
ThrowConfig.TRANSFORM_SHAKE = "ThrowPress"
ThrowConfig.TRANSFORM_HAPTIC = Enum.HapticEffectType.GameplayCollision
ThrowConfig.TRANSFORM_SOUND = "Pop_Up_Sound"
ThrowConfig.TRANSFORM_PITCH_STEP = 0.05

-- Chase camera. Rising it hangs under and behind the egg looking up at it, so
-- the next area's floor comes at the screen; falling it sits over the egg
-- looking down at the hub rushing up. CHASE_TURN_TIME is how long the swing from
-- one to the other takes at the peak. The camera gets onto the egg
-- over CHASE_IN_TIME seconds as it leaves the hand, hangs back by up to
-- CHASE_SPEED_PULL more of its distance at full speed (0.4 = 40% further), and
-- stays CHASE_FLOOR_CLEARANCE studs off the hub's floor.
ThrowConfig.CHASE_BACK = 13
ThrowConfig.CHASE_RISE_UP = -5
ThrowConfig.CHASE_FALL_UP = 15
ThrowConfig.CHASE_TURN_TIME = 0.6
ThrowConfig.CHASE_IN_TIME = 0.4
ThrowConfig.CHASE_SPEED_PULL = 0.4
ThrowConfig.CHASE_FLOOR_CLEARANCE = 1.5
-- Studs past the egg (up when rising, down when falling) the camera looks.
ThrowConfig.CHASE_LOOK_AHEAD = 4

-- Speed feel: the faster the egg goes, the wider the field of view (by up to
-- SPEED_FOV_WIDEN degrees) and the stronger ThrowGui.SpeedLines along the
-- screen's edges, up to SPEED_LINES_OPACITY, swapping SPEED_LINES_FLICKER times
-- a second (each line reaching in by its own Reach attribute times
-- SPEED_LINES_REACH_SCALE). Scales with the throw's height, from nothing at
-- SPEED_FEEL_FROM studs to full at SPEED_FEEL_FULL. The field of view eases
-- toward its target at FOV_SMOOTHING (higher = snappier).
ThrowConfig.SPEED_FEEL_FROM = 150
ThrowConfig.SPEED_FEEL_FULL = 1200
ThrowConfig.SPEED_FOV_WIDEN = 18
ThrowConfig.SPEED_LINES_OPACITY = 0.7
ThrowConfig.SPEED_LINES_FLICKER = 20
ThrowConfig.SPEED_LINES_REACH_SCALE = 1
-- Pixels each speed line carries on past the screen's edge, so its outer end
-- never shows.
ThrowConfig.SPEED_LINE_OVERSHOOT = 8
ThrowConfig.FOV_SMOOTHING = 8

-- The sky on the way to space: as the egg climbs from SKY_FROM to SKY_FULL studs
-- the clock slides toward SKY_CLOCK_TIME (night, stars out) and back on the way
-- down. Only on the thrower's own screen.
ThrowConfig.SKY_FROM = 1600
ThrowConfig.SKY_FULL = 4000
ThrowConfig.SKY_CLOCK_TIME = 18.6

-- Slow motion: the last SLOWMO_TIME seconds before the egg hits play at
-- SLOWMO_SCALE speed, the camera zooming in by SLOWMO_FOV_ZOOM degrees.
ThrowConfig.SLOWMO_TIME = 0.35
ThrowConfig.SLOWMO_SCALE = 0.3
ThrowConfig.SLOWMO_FOV_ZOOM = 12

-- Height counter (ThrowGui.HeightCounter, top centre): "1,234 m" counting up
-- with the egg. Its text and background run through HEIGHT_COLORS as it climbs
-- (blended between neighbours; Area is the place in AreaOrder each is reached
-- at). It pops to HEIGHT_POP_SCALE and back over HEIGHT_POP_TIME and bursts
-- HEIGHT_BURST_SPARKS of its Spark at each new area. At the peak a new best shows
-- Record, with RECORD_SOUND.
ThrowConfig.HEIGHT_TEXT = "{height} m"
ThrowConfig.HEIGHT_COLORS = {
	{ Area = 1, Text = Color3.fromRGB(255, 255, 255), Background = Color3.fromRGB(30, 30, 30) },
	{ Area = 2, Text = Color3.fromRGB(150, 255, 140), Background = Color3.fromRGB(20, 80, 30) },
	{ Area = 4, Text = Color3.fromRGB(120, 205, 255), Background = Color3.fromRGB(20, 50, 115) },
	{ Area = 6, Text = Color3.fromRGB(225, 150, 255), Background = Color3.fromRGB(70, 20, 110) },
	{ Area = 8, Text = Color3.fromRGB(255, 215, 80), Background = Color3.fromRGB(120, 70, 0) },
	{ Area = 10, Text = Color3.fromRGB(255, 120, 95), Background = Color3.fromRGB(125, 20, 20) },
}
ThrowConfig.HEIGHT_SHOW_TIME = 0.25
ThrowConfig.HEIGHT_POP_SCALE = 1.3
ThrowConfig.HEIGHT_POP_TIME = 0.3
ThrowConfig.HEIGHT_BURST_SPARKS = 10
ThrowConfig.RECORD_POP_SCALE = 1.6
ThrowConfig.RECORD_POP_TIME = 0.4
ThrowConfig.RECORD_SOUND = "Levelup"

-- A wind loop while it flies: faded in and out over FLIGHT_WIND_FADE, its volume
-- (FLIGHT_WIND_QUIET of FLIGHT_WIND_VOLUME up to all of it) and pitch following
-- the egg's speed - quietest at the top.
ThrowConfig.FLIGHT_WIND_SOUND = "wind_loop"
ThrowConfig.FLIGHT_WIND_VOLUME = 0.7
ThrowConfig.FLIGHT_WIND_QUIET = 0.35
ThrowConfig.FLIGHT_WIND_PITCH = NumberRange.new(0.85, 1.25)
ThrowConfig.FLIGHT_WIND_FADE = 0.25

-- Area banners: as the egg crosses into an area, ThrowGui.AreaBanners.<Area>
-- slides BANNER_SLIDE screen heights down into place and fades in, holds, then
-- slides on down and fades out. AREA_SOUND plays with each, its pitch rising
-- AREA_PITCH_STEP per area.
ThrowConfig.BANNER_IN_TIME = 0.25
ThrowConfig.BANNER_HOLD_TIME = 2
ThrowConfig.BANNER_OUT_TIME = 0.4
ThrowConfig.BANNER_SLIDE = 0.08
ThrowConfig.AREA_SOUND = "Count"
ThrowConfig.AREA_PITCH_STEP = 0.04

-- The spot it's thrown from and comes back down on: LANDING_DISTANCE studs from
-- the player's feet (about where the hands let go), in front of them if there's
-- room, otherwise the nearest clear direction round them (LANDING_DIRECTIONS
-- are tried). The player is hidden from the peak on (ThrowPlayer.Hide), so the
-- egg and the animal never end up inside them. Clear means floor within LANDING_STEP studs of
-- the one they stand on, and nothing solid within LANDING_CLEARANCE studs of the
-- egg or between it and them. The reveal camera then stands wherever round the
-- egg it can see from VIEW_DISTANCE studs away, VIEW_ANGLE degrees off the
-- player's side if it can.
-- The ground is looked for from GROUND_RAY_UP studs over a point to
-- GROUND_RAY_DOWN under it.
ThrowConfig.GROUND_RAY_UP = 6
ThrowConfig.GROUND_RAY_DOWN = 60
ThrowConfig.LANDING_DISTANCE = 4
ThrowConfig.LANDING_DIRECTIONS = 12
ThrowConfig.LANDING_STEP = 5
ThrowConfig.LANDING_CLEARANCE = 4
ThrowConfig.VIEW_DISTANCE = 30
ThrowConfig.VIEW_ANGLE = 50

-- Landing: the egg hits the ground still tumbling - LAND_VFX (a Shared.Assets.VFX
-- Attachment) bursts there, its GroundTint emitters in the ground's colour
-- lightened by LAND_DUST_LIGHTEN - with a camera shake, a haptic and a thud. Then
-- it hops BOUNCE_HEIGHT studs over BOUNCE_TIME, its tumble slowing to come down
-- upright, and settles with a smaller puff (SETTLE_VFX_SCALE of the counts) and
-- a softer sound.
ThrowConfig.LAND_VFX = "EggImpact"
ThrowConfig.LAND_DUST_LIGHTEN = 0.25
ThrowConfig.LAND_SHAKE = "FoodLand"
ThrowConfig.LAND_HAPTIC = Enum.HapticEffectType.GameplayCollision
ThrowConfig.IMPACT_SOUND = "GroundSmash"
ThrowConfig.BOUNCE_HEIGHT = 4
ThrowConfig.BOUNCE_TIME = 0.5
ThrowConfig.SETTLE_VFX_SCALE = 0.35
ThrowConfig.SETTLE_SOUND = "WoodUILand"
ThrowConfig.SETTLE_PITCH = 1.2
ThrowConfig.SETTLE_VOLUME = 0.6
-- Studs a dust burst is raised off the ground, so its flat ring doesn't z-fight
-- the floor.
ThrowConfig.DUST_LIFT = 0.15
-- Squash and stretch: on impact the egg squashes SQUASH_AMOUNT along the vertical
-- (and bulges sideways), then springs back to shape, SQUASH_SPRING times a
-- second, dying away at SQUASH_DAMPING. The settle does the same at
-- SETTLE_SQUASH_AMOUNT over SETTLE_SQUASH_TIME seconds.
ThrowConfig.SQUASH_AMOUNT = 0.35
ThrowConfig.SQUASH_SPRING = 2.5
ThrowConfig.SQUASH_DAMPING = 6
ThrowConfig.SETTLE_SQUASH_AMOUNT = 0.15
ThrowConfig.SETTLE_SQUASH_TIME = 0.25

-- The camera on the landed egg: EGG_CAMERA_DISTANCE times its size away,
-- EGG_CAMERA_HEIGHT of that up, eased to over EGG_CAMERA_TIME.
ThrowConfig.EGG_CAMERA_DISTANCE = 2.6
ThrowConfig.EGG_CAMERA_HEIGHT = 0.3
ThrowConfig.EGG_CAMERA_TIME = 0.5

-- The size climb: the egg grows a step at a time from roll 1 to the rolled
-- size, ThrowGui.Egg.Odds reading "[1 in N]" (AnimalsConfig.GetRollOdds) and
-- ThrowGui.Egg.Size the size tier (AnimalsConfig.SIZE_TIERS, in its colour)
-- for each whole step. A step takes CLIMB_STEP_TIME, shortened so the whole
-- climb fits in CLIMB_MAX_TIME. Every step pops the egg (EGG_STEP_POP of its
-- size) and the labels, and ticks CLIMB_SOUND higher (CLIMB_PITCH across the
-- climb); a new tier plays TIER_SOUND with sparks. The egg is
-- FLYING_EGG_SIZE * roll ^ EGG_GROW_EXPONENT studs long at each roll, capped at
-- EGG_MAX_SIZE.
ThrowConfig.CLIMB_STEP_TIME = 0.35
ThrowConfig.CLIMB_MAX_TIME = 4
ThrowConfig.CLIMB_START_DELAY = 0.3
ThrowConfig.EGG_STEP_POP = 1.12
ThrowConfig.EGG_GROW_EXPONENT = 0.5
ThrowConfig.EGG_MAX_SIZE = 14
ThrowConfig.CLIMB_SOUND = "Count"
ThrowConfig.CLIMB_PITCH = NumberRange.new(0.9, 1.6)
ThrowConfig.TIER_SOUND = "Sparkle"
ThrowConfig.TIER_SPARKS = 14
ThrowConfig.LABEL_POP = 1.25
ThrowConfig.LABEL_POP_TIME = 0.25
-- The odds label's text; {odds} is N in "1 in N". Hidden while the odds are 1 in 1.
ThrowConfig.EGG_ODDS_TEXT = "[1 in {odds}]"

-- The hatch: the egg wobbles harder and harder for HATCH_WOBBLE_TIME (up to
-- HATCH_WOBBLE_ANGLE degrees, HATCH_WOBBLE_SPEED swings a second, HATCH_SOUND
-- ticking), then bursts in a quick white flash (a FlashScreen mode, HATCH_FLASH,
-- short enough not to hide the reveal's pull-out) with
-- Shared.Assets.VFX.<HATCH_VFX>, HATCH_BURST_SOUND, a shake and a vibration,
-- and the animal is standing where it was.
ThrowConfig.HATCH_WOBBLE_TIME = 0.9
ThrowConfig.HATCH_WOBBLE_ANGLE = 18
ThrowConfig.HATCH_WOBBLE_SPEED = 7
ThrowConfig.HATCH_SOUND = "UI_Tick"
-- HATCH_SOUND's pitch, rising from Min to Max as the wobble builds.
ThrowConfig.HATCH_PITCH = NumberRange.new(1, 1.5)
ThrowConfig.HATCH_FLASH = "Burst"
ThrowConfig.HATCH_VFX = "AnimalReveal"
ThrowConfig.HATCH_BURST_SOUND = "GroundSmash"
ThrowConfig.HATCH_SHAKE = "AnimalReveal"
ThrowConfig.HATCH_HAPTIC = Enum.HapticEffectType.GameplayExplosion

-- The spin, between the hatch and the reveal (ThrowRevealSpin): other
-- animals of the area flick past on the egg's spot, blacked out by
-- Shared.Assets.VFX.<REVEAL_SILHOUETTE> (a Highlight, solid black fill),
-- slowing down, then the animal won slams down, still black.
ThrowConfig.REVEAL_SPIN_COUNT = 8 -- silhouettes shown before the real one (plus the rarity's ExtraCount)
ThrowConfig.REVEAL_SPIN_INTERVAL = NumberRange.new(0.08, 0.42) -- seconds each shows, first flick to last (Quad In)
-- Rarer prizes spin longer: ExtraCount more flicks, and the last decoy holds
-- Tease times its interval, as if the spin might stop on it. Rarities not
-- listed get neither.
ThrowConfig.REVEAL_SPIN_RARITY = {
	Epic = { ExtraCount = 1, Tease = 1.3 },
	Legendary = { ExtraCount = 2, Tease = 1.6 },
	Mythic = { ExtraCount = 3, Tease = 2 },
	Secret = { ExtraCount = 4, Tease = 2.4 },
	Cosmic = { ExtraCount = 4, Tease = 2.4 },
	Eternal = { ExtraCount = 5, Tease = 2.8 },
}
-- Each flick: it swings in from REVEAL_SPIN_TURN degrees round (alternating
-- sides) and pops from REVEAL_SPIN_POP times its size, both settling over
-- REVEAL_SPIN_POP_TIME (Back Out); its silhouette flashes from
-- REVEAL_SPIN_FLASH_COLOR to black over REVEAL_SPIN_FLASH_TIME; a dust puff
-- REVEAL_SPIN_PUFF times the landing's kicks up; the camera ticks
-- REVEAL_SPIN_FOV_PUNCH degrees; REVEAL_SPIN_SOUND plays, climbing through
-- REVEAL_SPIN_PITCH; a REVEAL_SPIN_HAPTIC buzz.
ThrowConfig.REVEAL_SPIN_TURN = 40 -- degrees each flick swings in from
ThrowConfig.REVEAL_SPIN_POP = 1.3 -- size each flick pops in from, times its own
ThrowConfig.REVEAL_SPIN_POP_TIME = 0.14 -- seconds to settle from the swing and pop
ThrowConfig.REVEAL_SPIN_FLASH_COLOR = Color3.fromRGB(255, 255, 255) -- silhouette colour the instant each shows
ThrowConfig.REVEAL_SPIN_FLASH_TIME = 0.12 -- seconds to fade from the flash to black
ThrowConfig.REVEAL_SPIN_PUFF = 0.3 -- dust per flick, times the egg landing's
ThrowConfig.REVEAL_SPIN_FOV_PUNCH = 1.5 -- degrees the field of view ticks in per flick
ThrowConfig.REVEAL_SPIN_SOUND = "UI_Tick" -- SoundService.SFX sound per flick
ThrowConfig.REVEAL_SPIN_PITCH = NumberRange.new(0.85, 1.5) -- its pitch, first flick to last
ThrowConfig.REVEAL_SPIN_HAPTIC = Enum.HapticEffectType.UIClick
-- The camera through the spin: in front of the spot, back far enough for the
-- biggest animal in it to fill REVEAL_SPIN_CAMERA_FILL of the screen (what
-- faces the camera, not its length; at least REVEAL_SPIN_CAMERA_MIN_DISTANCE
-- studs), REVEAL_SPIN_CAMERA_HEIGHT of that distance up, eased to over
-- REVEAL_SPIN_CAMERA_TIME seconds, then creeping REVEAL_SPIN_CAMERA_PUSH (a
-- fraction of that distance) closer by the landing.
ThrowConfig.REVEAL_SPIN_CAMERA_FILL = 0.5 -- share of the screen the biggest animal fills
ThrowConfig.REVEAL_SPIN_CAMERA_MIN_DISTANCE = 10 -- studs
ThrowConfig.REVEAL_SPIN_CAMERA_HEIGHT = 0.3 -- camera height, as a fraction of its distance
ThrowConfig.REVEAL_SPIN_CAMERA_TIME = 0.35 -- seconds to ease from the egg's framing
ThrowConfig.REVEAL_SPIN_CAMERA_PUSH = 0.15 -- fraction of the distance it creeps in by the landing
-- The landing: after REVEAL_SPIN_LAND_GAP seconds of an empty spot, the animal
-- won drops from REVEAL_SPIN_LAND_DROP times its height up over
-- REVEAL_SPIN_LAND_DROP_TIME (Quad In), its silhouette flashing, and hits
-- squashed REVEAL_SPIN_LAND_SQUASH, springing back (SQUASH_SPRING,
-- SQUASH_DAMPING) with a dust burst REVEAL_SPIN_LAND_DUST times the egg's, a
-- REVEAL_SPIN_LAND_FOV_PUNCH degree kick, the REVEAL_SPIN_LAND_SHAKE preset,
-- REVEAL_SPIN_LAND_SOUND and a REVEAL_SPIN_LAND_HAPTIC. It holds
-- REVEAL_SPIN_LAND_HOLD seconds (counted from the hit) before the pull-out.
ThrowConfig.REVEAL_SPIN_LAND_GAP = 0.1 -- seconds the spot stays empty before the slam
ThrowConfig.REVEAL_SPIN_LAND_DROP = 0.8 -- drop height, times the animal's height
ThrowConfig.REVEAL_SPIN_LAND_DROP_TIME = 0.14 -- seconds to fall
ThrowConfig.REVEAL_SPIN_LAND_SQUASH = 0.3 -- squash on the hit (0 none, 1 flat)
ThrowConfig.REVEAL_SPIN_LAND_DUST = 0.8 -- dust on the hit, times the egg landing's
ThrowConfig.REVEAL_SPIN_LAND_FOV_PUNCH = 5 -- degrees the field of view kicks in on the hit
ThrowConfig.REVEAL_SPIN_LAND_SHAKE = "AnimalReveal" -- CameraShakePresets name
ThrowConfig.REVEAL_SPIN_LAND_SOUND = "GroundSmash" -- SoundService.SFX sound
ThrowConfig.REVEAL_SPIN_LAND_HAPTIC = Enum.HapticEffectType.GameplayCollision
ThrowConfig.REVEAL_SPIN_LAND_HOLD = 0.65 -- seconds held after the hit before the pull-out
-- The black drains off over REVEAL_SILHOUETTE_FLOOD_TIME seconds as the name completes.
ThrowConfig.REVEAL_SILHOUETTE = "RevealSilhouette"
ThrowConfig.REVEAL_SILHOUETTE_FLOOD_TIME = 0.35

-- Reveal: the camera pulls out from the spin's view to the animal's framing
-- over the zoom time (REVEAL_ZOOM_TIME, or the
-- rarity's REVEAL_HYPE ZoomTime): in front of it, swung REVEAL_CAMERA_ANGLE
-- degrees to one side, back far enough for it to fill REVEAL_CAMERA_FILL of
-- the screen (at least REVEAL_CAMERA_MIN_DISTANCE studs), REVEAL_CAMERA_HEIGHT
-- of that distance up, then
-- drifting. ThrowGui.Reveal spells the name out over the zoom (one "_" per
-- letter, REVEAL_LETTER_SOUND climbing through REVEAL_LETTER_PITCH) with a
-- drum roll under it; a press skips to the end.
ThrowConfig.REVEAL_ZOOM_TIME = 1.6
ThrowConfig.REVEAL_CAMERA_FILL = 0.4 -- share of the screen the animal fills at the end of the pull-out (below the spin's, so it's wider)
ThrowConfig.REVEAL_PULL_MIN_RATIO = 1.25 -- the pull-out ends at least this many times as far away as it starts
ThrowConfig.REVEAL_CAMERA_MIN_DISTANCE = 10 -- studs, so a tiny animal isn't shot from inside the lens
ThrowConfig.REVEAL_CAMERA_HEIGHT = 0.35
ThrowConfig.REVEAL_CAMERA_ANGLE = 25
ThrowConfig.REVEAL_DRIFT_DISTANCE = 0.12
ThrowConfig.REVEAL_DRIFT_ANGLE = 0.5
ThrowConfig.REVEAL_DRIFT_SPEED = 0.25
ThrowConfig.REVEAL_DRUMROLL_SOUND = "DrumRoll"
ThrowConfig.REVEAL_DRUMROLL_PITCH = NumberRange.new(0.95, 1.2)
ThrowConfig.REVEAL_DRUMROLL_FADE = 0.12
ThrowConfig.REVEAL_SKIP_SOUND = "UI_click"
ThrowConfig.REVEAL_SKIP_FADE_TIME = 0.2
ThrowConfig.REVEAL_LETTER_SOUND = "UI_Tick"
ThrowConfig.REVEAL_LETTER_PITCH = NumberRange.new(0.9, 1.6)
ThrowConfig.REVEAL_LETTER_POP = 1.12
ThrowConfig.REVEAL_LETTER_POP_TIME = 0.15

-- The last letter: the name takes its rarity gradient and pops to
-- REVEAL_NAME_POP, bursting REVEAL_NAME_SPARKS rarity-coloured sparks;
-- REVEAL_VFX bursts on the animal (REVEAL_VFX_SIZE studs = 1x) and REVEAL_GLOW
-- glows under it (REVEAL_GLOW_SIZE times its footprint, its light reaching
-- REVEAL_GLOW_LIGHT_RANGE times its largest side at
-- REVEAL_GLOW_LIGHT_BRIGHTNESS, easing in over REVEAL_GLOW_IN_TIME); the camera
-- kicks REVEAL_FOV_PUNCH degrees and shakes; the rarity's sting plays
-- (REVEAL_SOUND, or its REVEAL_HYPE Sound); the animal hops for joy.
ThrowConfig.REVEAL_NAME_POP = 1.5
ThrowConfig.REVEAL_NAME_POP_TIME = 0.5
ThrowConfig.REVEAL_NAME_SPARKS = 18
ThrowConfig.REVEAL_VFX = "AnimalReveal"
ThrowConfig.REVEAL_VFX_SIZE = 5
ThrowConfig.REVEAL_GLOW = "RevealGlow"
ThrowConfig.REVEAL_GLOW_SIZE = 1.8
ThrowConfig.REVEAL_GLOW_LIGHT_RANGE = 1.5
ThrowConfig.REVEAL_GLOW_LIGHT_BRIGHTNESS = 2
ThrowConfig.REVEAL_GLOW_IN_TIME = 0.4
ThrowConfig.REVEAL_FOV_PUNCH = 6
ThrowConfig.REVEAL_SHAKE = "AnimalReveal"
ThrowConfig.REVEAL_HAPTIC = Enum.HapticEffectType.GameplayExplosion
ThrowConfig.REVEAL_SOUND = "Success"

-- The hop: it crouches REVEAL_HOP_CROUCH over REVEAL_HOP_CROUCH_TIME, springs
-- REVEAL_HOP_HEIGHT of its height (at least REVEAL_HOP_MIN_HEIGHT studs) up
-- over REVEAL_HOP_TIME, stretched REVEAL_HOP_STRETCH, and lands with a
-- REVEAL_HOP_LAND_SQUASH that springs back over REVEAL_HOP_SETTLE_TIME.
ThrowConfig.REVEAL_HOP_CROUCH = 0.2
ThrowConfig.REVEAL_HOP_CROUCH_TIME = 0.1
ThrowConfig.REVEAL_HOP_HEIGHT = 0.35
ThrowConfig.REVEAL_HOP_MIN_HEIGHT = 1
ThrowConfig.REVEAL_HOP_TIME = 0.45
ThrowConfig.REVEAL_HOP_STRETCH = 0.15
ThrowConfig.REVEAL_HOP_LAND_SQUASH = 0.25
ThrowConfig.REVEAL_HOP_SETTLE_TIME = 0.5
ThrowConfig.REVEAL_HOP_SOUND = "HopBoing"
ThrowConfig.REVEAL_HOP_LAND_SOUND = "WoodUILand"
-- REVEAL_HOP_LAND_SOUND's volume, as a multiple of the sound's own (a softer echo of the hatch).
ThrowConfig.REVEAL_HOP_LAND_VOLUME = 0.5
-- CameraShakePresets name played as it lands.
ThrowConfig.REVEAL_HOP_SHAKE = "AnimalStep"

-- Hype by rarity (anything not listed gets the plain reveal): a longer zoom, a
-- screen flash (ThrowGui.Flash) in the rarity's colour from Flash transparency
-- fading over REVEAL_FLASH_TIME, a sunburst (RayBackground) behind the name
-- REVEAL_RAYS_SPREAD times its diagonal wide turning every REVEAL_RAYS_PERIOD
-- seconds, the confetti shower, its own sting (Sound) and a cheer (Cheer).
ThrowConfig.REVEAL_HYPE = {
	Legendary = { ZoomTime = 2.2, Flash = 0.6, Rays = true, Confetti = false, Sound = "Success" },
	Mythic = { ZoomTime = 2.8, Flash = 0.4, Rays = true, Confetti = false, Sound = "Success", Cheer = "congrats" },
	Secret = { ZoomTime = 3.3, Flash = 0.25, Rays = true, Confetti = true, Sound = "Secret/Eternal Spawning", Cheer = "congrats2" },
	Cosmic = { ZoomTime = 3.3, Flash = 0.25, Rays = true, Confetti = true, Sound = "Secret/Eternal Spawning", Cheer = "congrats2" },
	Eternal = { ZoomTime = 3.8, Flash = 0.1, Rays = true, Confetti = true, Sound = "Secret/Eternal Spawning" },
}
ThrowConfig.REVEAL_FLASH_TIME = 0.6
ThrowConfig.REVEAL_RAYS_SPREAD = 1.1
ThrowConfig.REVEAL_RAYS_PERIOD = 6

-- Then the rest of the card, REVEAL_DETAIL_STAGGER apart: Rarity fades in under
-- the name, its "1 in X" odds beside it (REVEAL_ODDS_* below); Income pops in and counts up from $0 over REVEAL_INCOME_COUNT_TIME;
-- Size shows the size tier ("LARGE") in its colour; NEW! bursts in the first
-- time this animal's been had, spinning REVEAL_BADGE_SPIN degrees into place
-- with REVEAL_BADGE_SPARKS sparks. Last, Continue fades in and breathes
-- between 1 and REVEAL_CONTINUE_PULSE every REVEAL_CONTINUE_PULSE_TIME; only
-- then does a press dismiss it.
ThrowConfig.REVEAL_DETAIL_STAGGER = 0.2
ThrowConfig.REVEAL_RARITY_FADE_TIME = 0.25
ThrowConfig.REVEAL_INCOME_POP_TIME = 0.35
ThrowConfig.REVEAL_INCOME_COUNT_TIME = 0.6
ThrowConfig.REVEAL_INCOME_SOUND = "Pop_Up_Sound"
-- The income label's text; {money} is the formatted $ per second.
ThrowConfig.REVEAL_INCOME_TEXT = "+${money}/s"
ThrowConfig.REVEAL_SIZE_POP_TIME = 0.35
ThrowConfig.REVEAL_SIZE_SOUND = "Count"
-- The size label's text; {tier} is the size tier's name in capitals, {roll}
-- the size roll to one decimal.
ThrowConfig.REVEAL_SIZE_TEXT = "{tier} x{roll}"
ThrowConfig.REVEAL_NEW_SOUND = "Sparkle"
ThrowConfig.REVEAL_BADGE_TIME = 0.5
ThrowConfig.REVEAL_BADGE_SPIN = 25
ThrowConfig.REVEAL_BADGE_SPARKS = 14
ThrowConfig.REVEAL_CONTINUE_SOUND = "PopupOpen"
ThrowConfig.REVEAL_CONTINUE_FADE_TIME = 0.3
ThrowConfig.REVEAL_CONTINUE_PULSE = 1.06
ThrowConfig.REVEAL_CONTINUE_PULSE_TIME = 0.8

-- "1 in X" odds (AreasConfig.GetShownOdds). {odds} is X: below
-- ODDS_COMMAS_BELOW it's written in full with commas ("1 in 2,500"), above it
-- shortened ("1 in 4.9M").
ThrowConfig.ODDS_TEXT = "1 in {odds}"
ThrowConfig.ODDS_COMMAS_BELOW = 100_000
-- What the spin's odds read while the animal won is still a silhouette.
ThrowConfig.ODDS_HIDDEN_TEXT = "1 in ???"

-- The spin's odds (ThrowGui.SpinOdds, over the silhouettes): each decoy's
-- "1 in X" in its rarity gradient pops in from REVEAL_ODDS_FLICK_POP times its
-- size and tilts REVEAL_ODDS_FLICK_TILT degrees to the side the silhouette
-- swings from, settling over REVEAL_SPIN_POP_TIME. The animal won slams in as
-- ODDS_HIDDEN_TEXT from REVEAL_ODDS_LAND_POP times its size over
-- REVEAL_ODDS_LAND_POP_TIME seconds, then trembles REVEAL_ODDS_TREMBLE degrees
-- (REVEAL_ODDS_TREMBLE_SPEED shakes a second) until the pull-out, where it
-- fades over REVEAL_ODDS_FADE_TIME seconds.
ThrowConfig.REVEAL_ODDS_FLICK_POP = 1.35
ThrowConfig.REVEAL_ODDS_FLICK_TILT = 8
ThrowConfig.REVEAL_ODDS_LAND_POP = 1.8
ThrowConfig.REVEAL_ODDS_LAND_POP_TIME = 0.3
ThrowConfig.REVEAL_ODDS_TREMBLE = 3
ThrowConfig.REVEAL_ODDS_TREMBLE_SPEED = 18
ThrowConfig.REVEAL_ODDS_FADE_TIME = 0.25

-- The card's odds (Reveal.Odds, beside Rarity): fades in with Rarity and
-- counts up from "1 in 1" to the real X over REVEAL_ODDS_COUNT_TIME seconds
-- (quick, then settling) while REVEAL_ODDS_COUNT_SOUND ticks every
-- REVEAL_ODDS_TICK_INTERVAL seconds, climbing through REVEAL_ODDS_TICK_PITCH.
-- When it lands it pops to REVEAL_ODDS_DONE_POP times its size over
-- REVEAL_ODDS_DONE_POP_TIME seconds with REVEAL_ODDS_DONE_SOUND; odds of
-- REVEAL_ODDS_SPARKS_FROM or rarer also burst REVEAL_ODDS_SPARKS sparks.
ThrowConfig.REVEAL_ODDS_COUNT_TIME = 0.8
ThrowConfig.REVEAL_ODDS_COUNT_SOUND = "UI_Tick"
ThrowConfig.REVEAL_ODDS_TICK_INTERVAL = 0.05
ThrowConfig.REVEAL_ODDS_TICK_PITCH = NumberRange.new(0.9, 1.7)
ThrowConfig.REVEAL_ODDS_DONE_POP = 1.3
ThrowConfig.REVEAL_ODDS_DONE_POP_TIME = 0.3
ThrowConfig.REVEAL_ODDS_DONE_SOUND = "Count"
ThrowConfig.REVEAL_ODDS_SPARKS_FROM = 1_000
ThrowConfig.REVEAL_ODDS_SPARKS = 12
-- How far the sparks fly, as a fraction of the reveal card's size.
ThrowConfig.REVEAL_ODDS_SPARK_DISTANCE = 0.25

-- Seconds after a hyped reveal's sting that its cheer plays.
ThrowConfig.CHEER_DELAY = 0.15

-- Covering the cut back to the player once the reveal is dismissed (a
-- UIEffects/CircleTransition): Time to cover the screen and to shrink back, Hold
-- covered between.
ThrowConfig.END_TRANSITION = { Time = 0.3, Hold = 0.15 }

-- Seconds up, and back down, for a throw `height` studs high.
function ThrowConfig.GetRiseTime(height: number): number
	return math.min(ThrowConfig.RISE_TIME_BASE + height / ThrowConfig.RISE_STUDS_PER_SECOND, ThrowConfig.RISE_TIME_MAX)
end

function ThrowConfig.GetFallTime(height: number): number
	return math.min(ThrowConfig.FALL_TIME_BASE + height / ThrowConfig.FALL_STUDS_PER_SECOND, ThrowConfig.FALL_TIME_MAX)
end

-- Where the egg is `height` studs above the hub's floor (`hubY`), thrown up
-- from `hand` over `spot` (the landing spot): over the hand when level with it,
-- straight over the spot from RELEASE_BLEND_HEIGHT studs above the hand.
function ThrowConfig.GetFlightPoint(hand: Vector3, spot: Vector3, hubY: number, height: number): Vector3
	local alpha = math.clamp((hubY + height - hand.Y) / ThrowConfig.RELEASE_BLEND_HEIGHT, 0, 1)
	local blend = alpha * alpha * (3 - 2 * alpha)
	return Vector3.new(hand.X + (spot.X - hand.X) * blend, hubY + height, hand.Z + (spot.Z - hand.Z) * blend)
end

-- The soonest, in seconds after a throw `height` studs high, that the same
-- player may throw again (see MIN_SEQUENCE_AROUND_FLIGHT).
function ThrowConfig.GetMinSequenceTime(height: number): number
	return ThrowConfig.GetRiseTime(height) + ThrowConfig.PEAK_HANG_TIME + ThrowConfig.GetFallTime(height) + ThrowConfig.MIN_SEQUENCE_AROUND_FLIGHT
end

-- The egg's length in studs at size roll `roll`.
function ThrowConfig.GetEggSize(roll: number): number
	return math.min(ThrowConfig.FLYING_EGG_SIZE * roll ^ ThrowConfig.EGG_GROW_EXPONENT, ThrowConfig.EGG_MAX_SIZE)
end

return ThrowConfig
