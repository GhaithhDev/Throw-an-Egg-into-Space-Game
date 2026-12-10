local PenDoorConfig = {}

-- A character's HumanoidRootPart within OPEN_DISTANCE studs of the door's
-- centre swings it open; it only closes again once nobody is within
-- CLOSE_DISTANCE. The gap between the two keeps it from flapping while
-- someone stands right at the edge of the range.
PenDoorConfig.OPEN_DISTANCE = 7
PenDoorConfig.CLOSE_DISTANCE = 8

-- How far each leaf swings around its hinge, in degrees.
PenDoorConfig.OPEN_ANGLE = 90

PenDoorConfig.OPEN_DURATION = 0.45
PenDoorConfig.OPEN_EASING_STYLE = Enum.EasingStyle.Back
PenDoorConfig.CLOSE_DURATION = 0.5
PenDoorConfig.CLOSE_EASING_STYLE = Enum.EasingStyle.Quad

-- Seconds between proximity checks - a door doesn't need per-frame precision.
PenDoorConfig.CHECK_INTERVAL = 0.1

return PenDoorConfig
