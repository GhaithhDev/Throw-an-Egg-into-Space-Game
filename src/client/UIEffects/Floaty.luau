--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local FloatyConfig = require(ReplicatedStorage.Shared.Configs.UIEffects.Floaty)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)

--//Packages
local TagBinder = require(script.Parent.TagBinder)

-- Bobs tagged elements around their base position. Elements laid out by a
-- UIListLayout/UIGridLayout ignore Position, so tag a child wrapper instead.
--
-- A controller that tweens a Floaty element's Position itself (HUDSlideController)
-- pauses it with Hold/Release rather than by removing the tag: tag signals are
-- deferred, so after a RemoveTag the element still sits off its base by the
-- current bob, and reading Position there as "home" bakes the bob in. Done on
-- every HUD slide, that walked the button further off its spot each time.
local Floaty = {}

type State = {
	basePosition: UDim2,
	baseRotation: number,
	lastWrittenPosition: UDim2,
	lastWrittenRotation: number,
	phase: number,
	amplitudeX: number,
	amplitudeY: number,
	period: number,
	rotationAmplitude: number,
	held: boolean,
}

local active: { [GuiObject]: State } = {}

local function setup(ui: GuiObject)
	local function setting(key: string)
		return TagBinder.Setting(ui, "Floaty", FloatyConfig, key)
	end

	active[ui] = {
		basePosition = ui.Position,
		baseRotation = ui.Rotation,
		lastWrittenPosition = ui.Position,
		lastWrittenRotation = ui.Rotation,
		phase = math.random() * math.pi * 2,
		amplitudeX = setting("AmplitudeX"),
		amplitudeY = setting("AmplitudeY"),
		period = setting("Period"),
		rotationAmplitude = setting("RotationAmplitude"),
		held = false,
	}
end

local function cleanup(ui: GuiObject)
	local state = active[ui]
	active[ui] = nil
	if state and ui.Parent then
		ui.Position = state.basePosition
		ui.Rotation = state.baseRotation
	end
end

local function step()
	local now = os.clock()

	for ui, state in active do
		if state.held then
			continue
		end
		-- another controller moved it: follow the new base rather than fighting it
		if ui.Position ~= state.lastWrittenPosition then
			state.basePosition = ui.Position
		end
		if ui.Rotation ~= state.lastWrittenRotation then
			state.baseRotation = ui.Rotation
		end

		local t = now * math.pi * 2 / state.period + state.phase
		local offsetX = math.sin(t) * state.amplitudeX
		local offsetY = math.sin(t * 1.3) * state.amplitudeY

		local position = state.basePosition + UDim2.fromOffset(offsetX, offsetY)
		ui.Position = position
		state.lastWrittenPosition = position

		if state.rotationAmplitude ~= 0 then
			local rotation = state.baseRotation + math.sin(t * 0.7) * state.rotationAmplitude
			ui.Rotation = rotation
			state.lastWrittenRotation = rotation
		end
	end
end

-- Stops bobbing ui and puts it back on its base right away, so the caller can
-- read Position as the element's true resting spot. No-op if ui isn't floating.
function Floaty.Hold(ui: GuiObject)
	local state = active[ui]
	if not state or state.held then
		return
	end
	state.held = true
	-- The same follow rule as step: a write since the last Heartbeat (another
	-- controller's) is the new base, not something to overwrite.
	if ui.Position ~= state.lastWrittenPosition then
		state.basePosition = ui.Position
	end
	ui.Position = state.basePosition
	-- Rotation is only ours to put back when we bob it; otherwise it belongs to
	-- whoever else tilts the element (Wiggle).
	if state.rotationAmplitude ~= 0 then
		if ui.Rotation ~= state.lastWrittenRotation then
			state.baseRotation = ui.Rotation
		end
		ui.Rotation = state.baseRotation
	end
end

-- Resumes bobbing around wherever ui sits now: whoever moved it while held
-- decides where it rests.
function Floaty.Release(ui: GuiObject)
	local state = active[ui]
	if not state or not state.held then
		return
	end
	state.held = false
	state.basePosition = ui.Position
	state.baseRotation = ui.Rotation
	state.lastWrittenPosition = ui.Position
	state.lastWrittenRotation = ui.Rotation
end

function Floaty.Start()
	TagBinder.Bind(Tags.Floaty, setup, cleanup)
	RunService.Heartbeat:Connect(step)
end

return Floaty
