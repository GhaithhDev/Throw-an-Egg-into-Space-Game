--[[
	TrainingConfig

	The curl station on every base (TrainingService, TrainingController,
	TrainingCurlController, X2TrainingController): the player walks up to the
	rack, takes its barbell and curls it over and over, gaining Power - how high
	they can throw the egg (ThrowConfig.GetHeight).
]]

local TrainingConfig = {}

TrainingConfig.MAX_LEVEL = 7

-- The folder in ReplicatedStorage.Shared.Assets.BaseModels holding one curl
-- station per level, each named after its level ("1", "2", ...): a rack with
-- that level's barbell on it, a child model called BARBELL_NAME. While its
-- owner trains, the rack's barbell hides and a copy is in their hands
-- (HeldBarbell).
TrainingConfig.MODELS_FOLDER = "CurlStations"
TrainingConfig.BARBELL_NAME = "Barbell"

-- Per level: PowerPerSecond is the Power gained per POWER_TICK_INTERVAL while
-- curling a barbell of that level. UpgradeCost is the Cash cost to upgrade
-- INTO that level (level 1 has none - it's the starting level). RepsPerSecond
-- is how fast the player curls it (looks only; the x2 boost doubles it).
-- Placeholder balance - tune against ThrowConfig.AREA_POWER.
TrainingConfig.Levels = {
	[1] = { PowerPerSecond = 2, RepsPerSecond = 0.8 },
	[2] = { UpgradeCost = 12_000, PowerPerSecond = 6, RepsPerSecond = 0.95 },
	[3] = { UpgradeCost = 100_000, PowerPerSecond = 20, RepsPerSecond = 1.1 },
	[4] = { UpgradeCost = 600_000, PowerPerSecond = 60, RepsPerSecond = 1.25 },
	[5] = { UpgradeCost = 6_000_000, PowerPerSecond = 200, RepsPerSecond = 1.4 },
	[6] = { UpgradeCost = 100_000_000, PowerPerSecond = 700, RepsPerSecond = 1.6 },
	[7] = { UpgradeCost = 1_600_000_000, PowerPerSecond = 2500, RepsPerSecond = 1.8 },
}

TrainingConfig.POWER_TICK_INTERVAL = 1 -- seconds between Power-stat gains while training

-- Where a training player stands, relative to the plot's TrainingCFrame
-- marker (the rack's pivot): this offset in the marker's own space, turned
-- to face the rack, so they curl at it. The marker's -Z (its LookVector) is
-- the rack's front.
-- The Y lets gravity settle them on the floor (the lock only pins X/Z).
TrainingConfig.STAND_OFFSET = Vector3.new(0, -3.5, -7.5)

-- The curl (TrainingCurlController, client side): CURL_ANIMATION
-- (AnimationsConfig) holds exactly one rep of one second and loops, sped up to
-- the level's RepsPerSecond. At the top of every rep (the animation's
-- CURL_TOP_MARKER) REP_SOUND (SoundService.SFX) plays at a pitch picked from
-- REP_PITCH, REP_VOLUME times its own volume, with a REP_HAPTIC buzz
-- (HapticUtils).
TrainingConfig.CURL_ANIMATION = "BarbellCurl"
TrainingConfig.CURL_TOP_MARKER = "Top"
TrainingConfig.REP_SOUND = "BarbellRep"
TrainingConfig.REP_PITCH = NumberRange.new(0.92, 1.08)
TrainingConfig.REP_VOLUME = 0.6
TrainingConfig.REP_HAPTIC = Enum.HapticEffectType.UIClick

-- The Leave button while training (Main.Frames.TrainingLeave, a GuiButton):
-- shown only while training; a press (or a jump) steps off, playing this
-- SoundService.SFX sound.
TrainingConfig.LEAVE_SOUND = "UI_click"

-- The trigger zone: a player whose root comes within TRIGGER_RADIUS studs of
-- their plot's TrainingCFrame marker (measured flat, height ignored) is put
-- on the barbell. Keep it under STAND_OFFSET's distance, or a player stood
-- there after leaving would be put straight back on. The owner sees this
-- circle on the floor as a dashed ring (TrainingRangeRing, client): the
-- Studio-built ReplicatedStorage.Shared.Assets.BaseModels.<RANGE_RING_MODEL>
-- (pivot at its centre), its dashes laid out at exactly this radius, its
-- centre RANGE_RING_LIFT studs above the floor found straight under the
-- marker (looked for up to RANGE_RING_FLOOR_RAY studs down), so the dashes
-- sit half-sunk into it.
TrainingConfig.TRIGGER_RADIUS = 6.5
TrainingConfig.RANGE_RING_MODEL = "TrainingRangeRing"
TrainingConfig.RANGE_RING_LIFT = 0.05
TrainingConfig.RANGE_RING_FLOOR_RAY = 30
-- The ring turns round its centre and shines: bright bands run round it,
-- lighting each dash from its Studio colour up to RANGE_RING_SHINE_COLOR.
TrainingConfig.RANGE_RING_SPIN_SPEED = 25 -- degrees a second the ring turns
TrainingConfig.RANGE_RING_SHINE_COLOR = Color3.fromRGB(255, 255, 255) -- a dash's colour under a band's middle
TrainingConfig.RANGE_RING_SHINE_SPEED = 200 -- degrees a second the bands run round the ring (on top of its turn)
TrainingConfig.RANGE_RING_SHINE_BANDS = 2 -- how many bands go round at once, evenly spaced
TrainingConfig.RANGE_RING_SHINE_WIDTH = 45 -- degrees either side of a band's middle that it still lights

-- Whether `position` is inside the trigger zone of the rack at `marker`
-- (the plot's TrainingCFrame), so the server's check and the ring agree.
function TrainingConfig.IsInTriggerRange(marker: Vector3, position: Vector3): boolean
	local offset = (position - marker) * Vector3.new(1, 0, 1)
	return offset.Magnitude <= TrainingConfig.TRIGGER_RADIUS
end

-- Stepping on and off the barbell (walking into the ring, Leave, a jump)
-- happens behind the black circle transition (UIEffects/CircleTransition):
-- it closes over TIME seconds, the player is moved while it's black, and it
-- opens again after HOLD more seconds (also over TIME).
TrainingConfig.TRANSITION = {
	TIME = 0.3,
	HOLD = 0.15,
}

TrainingConfig.RELEASE_COOLDOWN = 1 -- seconds after a jump-release before re-triggering is allowed

-- Client-local model swap juice: old model scales up with a white highlight,
-- then gets swapped for the new one, which settles in from slightly below.
TrainingConfig.MODEL_POP_SCALE_MULTIPLIER = 1.3 -- old model grows 30% before being swapped out
TrainingConfig.MODEL_POP_HIGHLIGHT_FILL_TRANSPARENCY = 0.7
TrainingConfig.MODEL_POP_HIGHLIGHT_OUTLINE_TRANSPARENCY = 0.3
TrainingConfig.MODEL_POP_OUT_HEIGHT = 4
TrainingConfig.MODEL_POP_OUT_TIME = 0.15
TrainingConfig.MODEL_POP_IN_TIME = 0.45

-- Tap-to-boost while locked: Main.Frames.X2Training pops in at a random spot
-- near screen centre and swings left/right until pressed; a press doubles the
-- per-tick Power gain (and the curling speed) for DURATION, then the
-- button comes back REAPPEAR_DELAY later somewhere else. The server enforces
-- the reappear gap too (minus a small tolerance for latency) so a spammed
-- remote can't hold the boost up permanently.
TrainingConfig.X2Boost = {
	MULTIPLIER = 2,
	DURATION = 5, -- seconds the boost lasts
	REAPPEAR_DELAY = 0, -- seconds after a boost ends before the button shows again
	FIRST_APPEAR_DELAY = 1, -- seconds after locking on before the first show
	RETRY_DELAY = 1, -- if a press never turns into a boost (server rejected), re-show after this
	SERVER_COOLDOWN_TOLERANCE = 0.25, -- seconds of slack the server gives the client's reappear timer

	-- Synced through DataManager.SyncToClient into Player.PlayerData.<name>
	ON_TRAINING_VALUE = "OnTraining",
	X2_ACTIVE_VALUE = "TrainingX2Active",

	-- Button placement: random offset (fraction of the screen) around the centre.
	SPAWN_OFFSET = Vector2.new(0.2, 0.15),
	POP_IN_TIME = 0.3, -- UIScale 0 -> 1, Back/Out
	POP_OUT_TIME = 0.2, -- UIScale 1 -> 0, Back/In
	ROTATION_ANGLE = 25, -- swings -angle <-> +angle
	ROTATION_TIME = 0.6, -- one half-swing, Sine/InOut, repeating + reversing forever

	HIGHLIGHT_COLOR = Color3.fromRGB(0, 170, 255),
	HIGHLIGHT_FILL_TRANSPARENCY = 0.6,
	HIGHLIGHT_OUTLINE_TRANSPARENCY = 0,
}

return TrainingConfig
