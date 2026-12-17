local RebirthConfig = {}

export type Tier = {
	PowerRequired: number,
	Multiplier: number,
}

-- Rebirths[n] is the n-th rebirth: the Power stat the player must have reached
-- to perform it, and the barbell Power multiplier they keep once it's done.
-- A rebirth resets Power back to a new player's, so each PowerRequired is
-- re-earned from scratch with the previous tier's Multiplier helping.
RebirthConfig.Rebirths = {
	[1] = { PowerRequired = 100_000, Multiplier = 1.5 },
	[2] = { PowerRequired = 500_000, Multiplier = 2 },
	[3] = { PowerRequired = 2_500_000, Multiplier = 2.5 },
	[4] = { PowerRequired = 10_000_000, Multiplier = 3 },
	[5] = { PowerRequired = 50_000_000, Multiplier = 4 },
	[6] = { PowerRequired = 250_000_000, Multiplier = 5 },
	[7] = { PowerRequired = 1_000_000_000, Multiplier = 6 },
	[8] = { PowerRequired = 5_000_000_000, Multiplier = 8 },
	[9] = { PowerRequired = 20_000_000_000, Multiplier = 10 },
	[10] = { PowerRequired = 50_000_000_000, Multiplier = 12 },
} :: { [number]: Tier }

RebirthConfig.MAX_REBIRTHS = #RebirthConfig.Rebirths

-- The barbell multiplier for a player who has done `rebirths` rebirths.
function RebirthConfig.GetMultiplier(rebirths: number): number
	if rebirths <= 0 then
		return 1
	end
	return RebirthConfig.Rebirths[math.min(rebirths, RebirthConfig.MAX_REBIRTHS)].Multiplier
end

-- The rebirth a player who has done `rebirths` would do next, nil once maxed.
function RebirthConfig.GetNext(rebirths: number): Tier?
	return RebirthConfig.Rebirths[rebirths + 1]
end

return RebirthConfig
