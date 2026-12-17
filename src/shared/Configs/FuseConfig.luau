local FuseConfig = {}

FuseConfig.PETS_REQUIRED = 3

-- The fused pet weighs the average of the fused pets times (1 + roll), with the
-- roll drawn uniformly from this range: -0.5 halves it, 1 doubles it.
FuseConfig.ROLL_MIN = -0.5
FuseConfig.ROLL_MAX = 1

-- Name shared by the Main.Frames panel and the Workspace.Functional.OpenFrames
-- zone that opens it.
FuseConfig.STATION_NAME = "Fuse"

-- Server-side slack past the station zone's own extent, so a remote fired from
-- across the map is rejected but one fired while stepping off the pad isn't.
FuseConfig.STATION_SLACK = 15

-- Reveal phases, played locally by FuseRevealController once the server has rolled.
FuseConfig.REVEAL_GATHER_TIME = 0.5 -- pets pop in around the stage
FuseConfig.REVEAL_ORBIT_TIME = 2 -- pets spiral into the middle
FuseConfig.REVEAL_ROLL_TIME = 1.5 -- the new pet spins while the roll ticks
FuseConfig.REVEAL_HOLD_TIME = 1.5 -- final roll and weight on show
FuseConfig.REVEAL_FLY_TIME = 0.6 -- the new pet arcs into the player
FuseConfig.REVEAL_DURATION = FuseConfig.REVEAL_GATHER_TIME
	+ FuseConfig.REVEAL_ORBIT_TIME
	+ FuseConfig.REVEAL_ROLL_TIME
	+ FuseConfig.REVEAL_HOLD_TIME
	+ FuseConfig.REVEAL_FLY_TIME

-- The server hands over the pet's Tool this long after the reveal's length, so
-- it lands in the backpack just after the pet reaches the player rather than
-- a network trip before.
FuseConfig.REVEAL_GRANT_LAG = 0.25

FuseConfig.REVEAL_ROLL_TICK = 0.06
FuseConfig.REVEAL_CAMERA_TWEEN_TIME = 0.5

-- Stage sits above the station's floor, out in front of the machine towards the
-- player; the camera backs off this far from it, looking at the machine.
FuseConfig.REVEAL_STAGE_HEIGHT = 5
-- From the station's centre. Has to clear the machine plus the orbit radius.
FuseConfig.REVEAL_STAGE_DISTANCE = 20
FuseConfig.REVEAL_CAMERA_DISTANCE = 16
FuseConfig.REVEAL_CAMERA_HEIGHT = 3

-- Longest side in studs. Every species and roll is shown at the same size, so
-- a scale-100 pet still fits the shot. RESULT is the fused pet in the middle.
FuseConfig.REVEAL_PET_SIZE = 4
FuseConfig.REVEAL_RESULT_SIZE = 6

FuseConfig.REVEAL_ORBIT_RADIUS = 7
FuseConfig.REVEAL_ORBIT_TURNS = 3
FuseConfig.REVEAL_RESULT_SPIN_SPEED = 120 -- degrees per second

-- Confetti for rolls at or above this.
FuseConfig.REVEAL_CONFETTI_ROLL = 0.5

return FuseConfig
