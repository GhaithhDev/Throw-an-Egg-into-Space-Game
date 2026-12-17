export type BoostScope = "Player" | "Server"

export type BoostEntry = {
	-- Also the name of its icon in Assets.BoostsIcon.
	Id: string,
	-- Hover tooltip on the boost's icon.
	DisplayName: string,
	Scope: BoostScope,
	-- Player scope: LocalPlayer.PlayerData[ValueName].Value
	-- Server scope: workspace:GetAttribute(ValueName)
	ValueName: string,
	-- Optional: read the same way as ValueName (per Scope) and appended as
	-- tooltip as "{DisplayName} x{n}" instead of "{DisplayName}".
	MultiplierValueName: string?,
}

-- Each entry drives one icon in the shared HUD.ActiveEvents strip (see
-- ActiveBoostsController / ActiveIconsBar) whenever its remaining-seconds
-- source is > 0. Adding a future boost is a new entry here plus its icon in
-- Assets.BoostsIcon - no controller changes needed.
return {
	{
		Id = "PowerBoost",
		DisplayName = "Power Boost",
		Scope = "Player",
		ValueName = "PowerBoostRemainingSeconds",
		MultiplierValueName = "PowerBoostMultiplier",
	},
	{
		Id = "MoneyBoost",
		DisplayName = "Money Boost",
		Scope = "Player",
		ValueName = "MoneyBoostRemainingSeconds",
		MultiplierValueName = "MoneyBoostMultiplier",
	},
	{
		Id = "ServerBoost",
		DisplayName = "Server Boost",
		Scope = "Server",
		ValueName = "ServerBoostRemainingSeconds",
		MultiplierValueName = "ServerBoostMultiplier",
	},
	{
		Id = "AdminXpBoost",
		DisplayName = "Admin Power Boost",
		Scope = "Server",
		ValueName = "AdminXpRemainingSeconds",
		MultiplierValueName = "AdminXpMultiplier",
	},
} :: { BoostEntry }
