--!strict
--[[
	HUDGate

	Takes single HUD elements off screen for a reason of their own without
	losing what each element's owner wants. A reason is a hold, by key (the
	starter pack's offer hides its tile once the offer is over). While any hold is up the
	element is hidden; when the last one lifts it comes back exactly as its
	owner last asked.

	Owners that show and hide an element (the starter pack tile, the Hide Gui
	icon...) do it through SetVisible, which records
	their wish and applies it unless a hold is up, and read it back through
	IsVisible (to pop an element in as it appears). An element nobody holds
	behaves as if Visible were set directly.

	A direct `Visible = true` from an owner that doesn't use SetVisible is
	still caught while the element is held: it's hidden again at once and the
	wish remembered. A direct hide can't be seen while it's already hidden, so
	any owner of an element that can be held goes through SetVisible.

	Whole-HUD hiding (Tab, panels, cutscenes) is HideHUDController's; this is
	only for single elements.
]]

local HUDGate = {}

type State = {
	Wanted: boolean, -- what the owner last asked for
	Holds: { [string]: true },
	Count: number,
	Watch: RBXScriptConnection?,
}

local states: { [GuiObject]: State } = setmetatable({}, { __mode = "k" }) :: any

local function stateOf(element: GuiObject): State
	local state = states[element]
	if not state then
		state = { Wanted = element.Visible, Holds = {}, Count = 0 }
		states[element] = state
	end
	return state
end

local function apply(element: GuiObject, state: State)
	local visible = state.Wanted and state.Count == 0
	if element.Visible ~= visible then
		element.Visible = visible
	end
end

-- Catches direct shows while held (see the header).
local function watch(element: GuiObject, state: State)
	if state.Count > 0 and not state.Watch then
		state.Watch = element:GetPropertyChangedSignal("Visible"):Connect(function()
			if element.Visible and state.Count > 0 then
				state.Wanted = true
				element.Visible = false
			end
		end)
	elseif state.Count == 0 and state.Watch then
		state.Watch:Disconnect()
		state.Watch = nil
	end
end

-- The owner's wish: shown at once unless a hold is up, else once it lifts.
function HUDGate.SetVisible(element: GuiObject, visible: boolean)
	local state = stateOf(element)
	state.Wanted = visible
	apply(element, state)
end

-- What the owner wants, whether or not a hold has it hidden now.
function HUDGate.IsVisible(element: GuiObject): boolean
	local state = states[element]
	return if state then state.Wanted else element.Visible
end

-- Hides `element` while `key` holds it (true), or lets that hold go (false).
-- Keyed, so asserting the same hold twice needs one release.
function HUDGate.Hold(key: string, element: GuiObject, held: boolean)
	local state = stateOf(element)
	if (state.Holds[key] ~= nil) == held then
		return
	end
	if held then
		if state.Count == 0 then
			-- Unheld, it shows what its owner wants, even after direct writes.
			state.Wanted = element.Visible
		end
		state.Holds[key] = true
		state.Count += 1
	else
		state.Holds[key] = nil
		state.Count -= 1
	end
	watch(element, state)
	apply(element, state)
end

return HUDGate
