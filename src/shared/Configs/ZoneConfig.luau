local ZoneConfig = {}

ZoneConfig.CHECK_INTERVAL = 0.05

-- Studs below WorldConfig.GroundHeight that count as fallen out of the map:
-- ZoneTrackerService takes any carried eggs (lost, not banked) and teleports
-- them home well before FallenPartsDestroyHeight would kill them.
ZoneConfig.FALL_OUT_DEPTH = 50

ZoneConfig.Zones = {
	Animals = "Animals",
	Bases = "Bases",
}

return ZoneConfig
