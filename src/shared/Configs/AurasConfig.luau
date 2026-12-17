local AurasConfig = {}

export type Item = {
	Name: string,
	CashCost: number,
	Multiplier: number,
}

-- Keyed by name - must match the MonetizationConfig.GamePasses.Auras key
-- exactly (ownership is tracked via MonetizationService.OwnsPass(player,
-- "Auras", id), stored under an "Auras_<id>" key) AND the
-- ReplicatedStorage.Shared.Assets.Auras part name exactly (equip visuals are
-- looked up by this same id).
--
-- Multiplier scales Power gained on the barbell (see
-- TrailsAndAurasService.GetPowerMultiplier) and must match the "x<n> Power
-- Boost" label authored on each card. CashCost is spent through
-- CurrencyService.TrySpend, and the card's price label is written from it.
AurasConfig.Items = {
	Purple = { Name = "Purple Aura", CashCost = 30_000, Multiplier = 1.2 },
	Red = { Name = "Red Aura", CashCost = 4_000_000, Multiplier = 1.5 },
	Yellow = { Name = "Yellow Aura", CashCost = 150_000_000, Multiplier = 2 },
	Green = { Name = "Green Aura", CashCost = 3_000_000_000, Multiplier = 3 },
	Blue = { Name = "Blue Aura", CashCost = 30_000_000_000, Multiplier = 4 },
} :: { [string]: Item }

-- Returns 1 for "" (unequipped) or an unknown id.
function AurasConfig.GetMultiplierForEquipped(id: string): number
	local item = id ~= "" and AurasConfig.Items[id]
	return item and item.Multiplier or 1
end

return AurasConfig
