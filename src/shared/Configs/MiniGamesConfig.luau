--[[
	MiniGamesConfig

	The mini games a player can play while locked on their treadmill
	(HUD.MiniGames opens Main.Frames.MiniGames, MiniGamesController). Flappy Bird
	is the only one so far; its panel is Main.Frames.FlappyBird, run by
	FlappyBirdGame on the client and paid out by MiniGamesService.

	Every Flappy Bird distance is in playfield heights (1 = the Playfield frame's
	height), so the game plays the same on any screen - the panel is wider than
	it is tall, and widths are measured in heights too.
]]

local MiniGamesConfig = {}

MiniGamesConfig.FlappyBird = {
	-- Bird
	BirdX = 0.25, -- where the bird sits, as a fraction of the playfield's width
	StartY = 0.45, -- where the bird waits before the first flap, in heights from the top
	Gravity = 3.2, -- heights/s² pulling the bird down
	FlapVelocity = 0.95, -- heights/s upward a flap sets the bird to
	MaxFallSpeed = 1.6, -- heights/s; falling never gets faster than this
	HitboxShrink = 0.8, -- the bird's hitbox is this fraction of its drawn size, so grazes feel fair
	MaxTilt = 60, -- degrees nose-down at full fall speed (nose-up is a third of this)

	-- Pipes
	PipeSpeed = 0.5, -- heights/s the pipes scroll left
	PipeWidth = 0.14, -- heights
	FirstPipeDelay = 1, -- seconds from the first flap until the first pipe spawns
	PipeInterval = 1.5, -- seconds between pipes
	GapSize = 0.3, -- heights of open space between the top and bottom pipe
	GapMinY = 0.25, -- the gap's centre is rolled between these (0 = top, 1 = bottom)
	GapMaxY = 0.62,

	-- Reward: each pipe passed pays this many seconds of the player's base
	-- treadmill Speed/s (TreadmillService.GetBaseSpeedPerSecond), never less
	-- than MinSpeedPerPipe.
	SecondsOfSpeedPerPipe = 3,
	MinSpeedPerPipe = 5,

	-- Anti-cheat (MiniGamesService): a run reports its own score, so the server
	-- caps it at what was physically possible in the time the run took. The
	-- first pipe can't reach the bird sooner than FirstPipeTime seconds after the
	-- first flap, and after that one more every PipeInterval.
	FirstPipeTime = 2,
	MaxPipesPerRun = 200,

	ReadyBobHeight = 0.02, -- heights the bird bobs up and down before the first flap
	ReadyBobSpeed = 4, -- radians/s of that bob
}

return MiniGamesConfig
