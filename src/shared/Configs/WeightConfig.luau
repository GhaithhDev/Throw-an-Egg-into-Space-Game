local WeightConfig = {}

-- Kg attributed per cubic stud of a model's bounding-box volume - not aiming
-- for real-world density, just tuned so a roughly pet-sized bounding box
-- (a few hundred studs^3) reads as a satisfying few thousand Kg once run
-- through NumberFormat.Format.
WeightConfig.KG_PER_STUD3 = .01
WeightConfig.MIN_WEIGHT_KG = 1

function WeightConfig.ComputeWeight(size: Vector3): number
	return math.max(WeightConfig.KG_PER_STUD3 * size.X * size.Y * size.Z, WeightConfig.MIN_WEIGHT_KG)
end

-- Hover highlight - a passive hover cue, so light and subtle
WeightConfig.HOVER_HIGHLIGHT_FILL_TRANSPARENCY = 0.7
WeightConfig.HOVER_HIGHLIGHT_OUTLINE_TRANSPARENCY = 0.3

-- WeightFrame follows the mouse, offset up+right by this many pixels
WeightConfig.FRAME_MOUSE_OFFSET = Vector2.new(0,0)
WeightConfig.FRAME_FADE_TIME = 0.15

return WeightConfig
