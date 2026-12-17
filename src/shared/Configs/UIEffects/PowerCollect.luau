-- "+X [Power]" collect effect (see client UIEffects/PowerCollect). When a UFO
-- abduction or the barbell grants Power, frames burst out around the source and
-- fly into HUD.Stats.Power, which pops and shakes as each one lands while the
-- counter ticks up. The grant is split evenly between a source's frames, and each
-- frame shows its share. Other Power gains play no effect.
return {
	-- Passed to Shared.Packages.CollectEffect as Config (see CollectEffect.Defaults for every key).
	Effect = {
		MaxFrames = 30,
		SpawnStagger = 0.03,
		ScatterRadius = 120,
		FrameHeight = 70,
		HopHeight = 50,
		HopTime = 0.35,
		FlyTime = 0.55,
		FlyTimeVariance = 0.15,
		CurveBend = 160,
		EndScale = 0.6,
		PopScale = 1.25,
		PopTime = 0.25,
		ShakePixels = 4,
		ShakeTime = 0.15,
	},

	-- Frames per grant, by source.
	UFO = { Frames = 12 },
	Training = { Frames = 1, BurstSound = false }, -- a grant every second; no burst sound each time

	-- SoundService.SFX child names; "" or a missing child is skipped. The wood cues
	-- until Power has its own.
	Sounds = {
		Burst = "SpeedBoost",
		Land = "UI_Tick",
		LandMinInterval = 0.05,
	},
}
