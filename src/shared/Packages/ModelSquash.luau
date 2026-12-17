--[[
	ModelSquash

	Squash and stretch for an anchored model: every part's size and its
	offset from the pivot are scaled along one world axis (and the other way
	across it, so the volume roughly holds). Parts keep their own rotation, so
	a part turned off the axis only approximates the shape - fine for the
	quick, springy squash it's for.

		local rest = ModelSquash.Capture(model)
		ModelSquash.Apply(rest, pivot, Vector3.yAxis, 0.3) -- squashed 30%
		ModelSquash.Apply(rest, pivot, Vector3.yAxis, 0) -- back to shape

	Spring gives the amount for a springy hit: squashed, rebounding stretched,
	dying away.
]]

local ModelSquash = {}

type PartRest = { Part: BasePart, Size: Vector3, Offset: CFrame }
export type Rest = { Model: Model, Parts: { PartRest } }

-- The model's shape as it is now, to squash from.
function ModelSquash.Capture(model: Model): Rest
	local pivot = model:GetPivot()
	local parts = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			table.insert(parts, { Part = part, Size = part.Size, Offset = pivot:ToObjectSpace(part.CFrame) })
		end
	end
	return { Model = model, Parts = parts }
end

-- `vector` scaled by `along` in the direction of `axis` (unit) and by
-- `across` perpendicular to it.
local function Stretch(vector: Vector3, axis: Vector3, along: number, across: number): Vector3
	local parallel = axis * vector:Dot(axis)
	return parallel * along + (vector - parallel) * across
end

-- Places the model at `pivot`, squashed by `amount` along the world `axis`:
-- 0.3 is 30% shorter along it, -0.3 stretched 30% longer, 0 its own shape.
function ModelSquash.Apply(rest: Rest, pivot: CFrame, axis: Vector3, amount: number)
	local localAxis = pivot:VectorToObjectSpace(axis).Unit
	local along = 1 - amount
	local across = 1 + amount / 2
	for _, entry in rest.Parts do
		local offset = entry.Offset
		local position = Stretch(offset.Position, localAxis, along, across)
		local size = Vector3.new(
			Stretch(offset.XVector, localAxis, along, across).Magnitude,
			Stretch(offset.YVector, localAxis, along, across).Magnitude,
			Stretch(offset.ZVector, localAxis, along, across).Magnitude
		)
		entry.Part.Size = entry.Size * size
		entry.Part.CFrame = pivot * CFrame.new(position) * offset.Rotation
	end
	-- Without a PrimaryPart the pivot is WorldPivot, which moving the parts by
	-- hand leaves behind.
	if not rest.Model.PrimaryPart then
		rest.Model.WorldPivot = pivot
	end
end

-- The squash `t` seconds after a hit of `amplitude`, springing `frequency`
-- times a second and dying away at `damping`: squashed at first, stretched as
-- it rebounds.
function ModelSquash.Spring(amplitude: number, t: number, frequency: number, damping: number): number
	return amplitude * math.exp(-damping * t) * math.cos(2 * math.pi * frequency * t)
end

return ModelSquash
