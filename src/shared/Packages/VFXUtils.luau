--[[
	VFXUtils

	One-shot particle bursts from a prebuilt template: an Attachment of
	ParticleEmitters (Enabled off), each bursting its EmitCount attribute after
	its EmitDelay attribute (seconds) - the convention Shared.Assets.VFX.EggImpact
	and AnimalReveal are built to. Emitters with a Tint (or
	GroundTint) attribute take the burst's Tint colour.
]]

--//Packages
local PartUtils = require(script.Parent.PartUtils)

local DEFAULT_EMIT_COUNT = 10

local VFXUtils = {}

export type BurstOptions = {
	Scale: number?, -- multiplies every EmitCount
	Tint: Color3?, -- recolours the emitters with a Tint or GroundTint attribute
	Size: number?, -- multiplies every emitter's particle size and speed
}

local function NumberAttribute(instance: Instance, name: string, default: number): number
	local value = instance:GetAttribute(name)
	return if typeof(value) == "number" then value else default
end

-- An emitter meant to fire always fires at least once, however small the scale.
local function EmitCount(emitter: ParticleEmitter, scale: number): number
	local base = NumberAttribute(emitter, "EmitCount", DEFAULT_EMIT_COUNT)
	local count = math.round(base * scale)
	return if base >= 1 then math.max(count, 1) else count
end

local function ScaleSequence(sequence: NumberSequence, factor: number): NumberSequence
	local keypoints = {}
	for _, keypoint in sequence.Keypoints do
		table.insert(keypoints, NumberSequenceKeypoint.new(keypoint.Time, keypoint.Value * factor, keypoint.Envelope * factor))
	end
	return NumberSequence.new(keypoints)
end

-- Restyles `emitter` (a fresh copy) for this burst: its colour and size.
local function Style(emitter: ParticleEmitter, options: BurstOptions)
	if options.Tint and (emitter:GetAttribute("Tint") or emitter:GetAttribute("GroundTint")) then
		emitter.Color = ColorSequence.new(options.Tint)
	end
	local size = options.Size
	if size and size ~= 1 then
		emitter.Size = ScaleSequence(emitter.Size, size)
		emitter.Speed = NumberRange.new(emitter.Speed.Min * size, emitter.Speed.Max * size)
	end
end

-- Bursts `emitter` and returns how long until its last particle is gone.
local function Emit(emitter: ParticleEmitter, options: BurstOptions): number
	Style(emitter, options)
	local count = EmitCount(emitter, options.Scale or 1)
	local delay = math.max(NumberAttribute(emitter, "EmitDelay", 0), 0)
	if delay > 0 then
		task.delay(delay, function()
			if emitter.Parent then
				emitter:Emit(count)
			end
		end)
	else
		emitter:Emit(count)
	end
	return delay + emitter.Lifetime.Max
end

-- Bursts every emitter under `container` (restyling them for `options`) and
-- returns how long until the last particle is gone. For effects that stay in
-- the world on their own; Burst is the one-shot version.
function VFXUtils.Emit(container: Instance, options: BurstOptions?): number
	local lifetime = 0
	for _, emitter in container:GetDescendants() do
		if emitter:IsA("ParticleEmitter") then
			lifetime = math.max(lifetime, Emit(emitter, options or {}))
		end
	end
	return lifetime
end

-- Bursts a copy of `template` at `cframe`, its emitters firing along the
-- cframe's UpVector. The copy rides an invisible part that's removed once the
-- last particle is gone.
function VFXUtils.Burst(template: Attachment, cframe: CFrame, options: BurstOptions?)
	local host = PartUtils.createInvisiblePart()
	host.Name = template.Name
	host.CFrame = cframe
	local attachment = template:Clone()
	attachment.CFrame = CFrame.identity
	attachment.Parent = host
	task.delay(VFXUtils.Emit(attachment, options), host.Destroy, host)
end

return VFXUtils
