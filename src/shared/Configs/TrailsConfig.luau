local TrailsConfig = {}

export type Item = {
	Name: string,
	CashCost: number,
	Multiplier: number,
}

-- Keyed by name - must match the MonetizationConfig.GamePasses.Trails key
-- exactly (ownership is tracked via MonetizationService.OwnsPass(player,
-- "Trails", id), stored under a "Trails_<id>" key) AND the
-- ReplicatedStorage.Shared.Assets.Trails folder name exactly (equip visuals
-- are looked up by this same id).
--
-- Multiplier scales Power gained on the barbell (see
-- TrailsAndAurasService.GetPowerMultiplier) and must match the "x<n> Power
-- Boost" label authored on each card. CashCost is spent through
-- CurrencyService.TrySpend, and the card's price label is written from it.
TrailsConfig.Items = {
	Green = { Name = "Green Trail", CashCost = 8_000, Multiplier = 1.5 },
	Blue = { Name = "Blue Trail", CashCost = 1_000_000, Multiplier = 2 },
	Purple = { Name = "Purple Trail", CashCost = 40_000_000, Multiplier = 3 },
	Red = { Name = "Red Trail", CashCost = 1_000_000_000, Multiplier = 4 },
	Yellow = { Name = "Yellow Trail", CashCost = 10_000_000_000, Multiplier = 5 },
} :: { [string]: Item }

-- Returns 1 for "" (unequipped) or an unknown id.
function TrailsConfig.GetMultiplierForEquipped(id: string): number
	local item = id ~= "" and TrailsConfig.Items[id]
	return item and item.Multiplier or 1
end

return TrailsConfig
