-- Golden Hour: every player's base income is multiplied while it runs, the sky
-- turns gold (Assets.EventSkies.GoldenHour) and coins tumble through the air
-- in front of the camera (CameraIconRainConfig's GoldenHour preset). See server Events/GoldenHourEvent and client
-- Events/GoldenHourEventController.
local GoldenHourEventConfig = {}

-- Multiplier on every placed animal's Cash/s while the event runs. Like the
-- timed x2 money boost it's left out of the "Cash/s" column and of the base
-- rate that sizes rewards and packs (IncomeBoosts).
GoldenHourEventConfig.MONEY_MULTIPLIER = 2

-- The start beat, played on each client the moment it begins (not for a
-- player who joins mid-event). EventsService's own "has started!" toast is the
-- text; EventsConfig's Description says what it does.
-- FlashScreen mode (Configs/UIEffects/FlashScreen.Modes) for the golden pop;
-- the mode carries the cash sting.
GoldenHourEventConfig.START_FLASH = "Gold"
-- Controller vibration on the start beat - a notification buzz, stronger than
-- a UI tick, for an event that doubles income.
GoldenHourEventConfig.START_HAPTIC = Enum.HapticEffectType.UINotification

-- The coins falling through the air in front of the camera for the whole
-- event: a preset name in CameraIconRainConfig.Presets, where its density,
-- speed, depth and size are tuned.
GoldenHourEventConfig.RAIN_PRESET = "GoldenHour"

return GoldenHourEventConfig
