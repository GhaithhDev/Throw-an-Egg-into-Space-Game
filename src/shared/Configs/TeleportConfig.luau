local TeleportConfig = {}

-- The floor raycast under a landing spot starts FLOOR_RAY_UP studs above it and
-- casts FLOOR_RAY_DOWN studs down. The base pivot sits ~3 studs above the pen's
-- ground with nothing collidable between them, and the bases have no roof, so
-- 10 up is safely under anything above the floor.
TeleportConfig.FLOOR_RAY_UP = 10
TeleportConfig.FLOOR_RAY_DOWN = 30

-- Rigs (other players, pets, a parked dummy) standing on the landing spot are
-- skipped rather than landed on; this caps how many the raycast steps past.
TeleportConfig.FLOOR_RAY_MAX_RIG_SKIPS = 4

-- Seconds between checks for a joining player's first character before
-- sending them to their base (PlotStart).
TeleportConfig.CHARACTER_POLL_INTERVAL = 0.1

return TeleportConfig
