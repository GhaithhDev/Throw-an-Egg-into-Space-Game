local UFOEventConfig = {}

UFOEventConfig.MaxConcurrentUFOs = 7
UFOEventConfig.MinSpawnSeparation = 40
UFOEventConfig.WanderSpeed = 12 -- studs per second

-- Part under Workspace.Functional.EventAreas whose X/Z footprint is where
-- UFOs spawn and wander; its Y is the flight altitude.
UFOEventConfig.AREA_PART_NAME = "UFO"

-- Seconds after landing before the same player can be abducted again.
UFOEventConfig.CooldownSeconds = 2

UFOEventConfig.CharacterMovingUpDuration = 1.5
UFOEventConfig.ApplyingRewardDuration = 1
UFOEventConfig.CharacterMovingDownDuration = 1
UFOEventConfig.TotalSequenceDuration = UFOEventConfig.CharacterMovingUpDuration
	+ UFOEventConfig.ApplyingRewardDuration
	+ UFOEventConfig.CharacterMovingDownDuration

-- Seconds of the player's base Power/s (TrainingService.GetBasePowerPerSecond:
-- barbell level, Power Pass, trail/aura - no timed boosts) granted per
-- abduction, so the reward scales with progress like packs and daily rewards.
UFOEventConfig.RewardSeconds = 60

function UFOEventConfig.GetPowerReward(powerPerSecond: number): number
	return math.max(1, math.floor(powerPerSecond * UFOEventConfig.RewardSeconds))
end

return UFOEventConfig
