--[[
	EventsController

	Client mirror of EventsService. ReplicatedStorage.ActiveEvents holds one
	NumberValue per running event (name = event id, value = server-time it
	ends at), and that folder is the only thing this watches:

	  - each active event gets an icon in the shared HUD.ActiveEvents strip
	    (ActiveIconsBar) with Assets.EventIcons.<Id>, a ticking countdown and
	    a hover tooltip carrying the event's name;
	  - the event's own controller (<Id>EventController next to this one) is
	    driven through StartEvent(eventData) / UpdateEvent(secondsLeft) /
	    StopEvent(), the same lifecycle EventsService gives the server side.
	    Its eventData carries AlreadyRunning, true for an event that was on
	    before this client joined, so a start beat isn't replayed mid-event.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local EventsConfig = require(ReplicatedStorage.Shared.Configs.Events.EventsConfig)

--//Controllers
local ActiveIconsBar = require(script.Parent.Parent.UI.ActiveIconsBar)

-- Events sit before boosts in the shared strip.
local EVENT_LAYOUT_ORDER = 0

local EventsController = {}

type ActiveEvent = {
	Id: string,
	EndsAt: number,
	Config: any,
	Controller: any?,
	Connection: RBXScriptConnection,
}

local activeEvents: { [string]: ActiveEvent } = {}
local eventControllers: { [string]: any } = {}

local function GetEventController(id: string)
	local controller = eventControllers[id]
	if controller then
		return controller
	end
	local moduleScript = script.Parent:FindFirstChild(id .. "EventController")
	if not moduleScript then
		return nil
	end
	controller = require(moduleScript)
	eventControllers[id] = controller
	return controller
end

local function CallController(controller, methodName: string, ...)
	local method = controller and controller[methodName]
	if typeof(method) ~= "function" then
		return
	end
	local ok, err = pcall(method, ...)
	if not ok then
		warn(`EventsController: {methodName} failed - {err}`)
	end
end

function EventsController.Start()
	local activeEventsFolder = ReplicatedStorage:WaitForChild("ActiveEvents")
	local eventIcons = ReplicatedStorage.Shared.Assets:WaitForChild("EventIcons")

	local function ShowIcon(activeEvent: ActiveEvent)
		ActiveIconsBar.Set(`Event:{activeEvent.Id}`, {
			Icon = eventIcons:FindFirstChild(activeEvent.Id),
			HoverText = activeEvent.Config and activeEvent.Config.Name or activeEvent.Id,
			EndsAt = activeEvent.EndsAt,
			LayoutOrder = EVENT_LAYOUT_ORDER,
		})
	end

	-- alreadyRunning: the event was on when this client joined, so its
	-- controller should show the running state without the "it just started" beat.
	local function OnEventAdded(value: Instance, alreadyRunning: boolean?)
		if not value:IsA("NumberValue") or activeEvents[value.Name] then
			return
		end
		local id = value.Name
		local config = EventsConfig.Events[id]

		local activeEvent: ActiveEvent = {
			Id = id,
			EndsAt = value.Value,
			Config = config,
			Controller = GetEventController(id),
			Connection = value.Changed:Connect(function(newEndsAt)
				local current = activeEvents[id]
				if current then
					current.EndsAt = newEndsAt
					ShowIcon(current)
				end
			end),
		}
		activeEvents[id] = activeEvent
		ShowIcon(activeEvent)

		CallController(activeEvent.Controller, "StartEvent", {
			Id = id,
			EndsAt = activeEvent.EndsAt,
			Config = config,
			AlreadyRunning = alreadyRunning == true,
		})
	end

	local function OnEventRemoved(value: Instance)
		local activeEvent = activeEvents[value.Name]
		if not activeEvent then
			return
		end
		activeEvents[value.Name] = nil

		activeEvent.Connection:Disconnect()
		ActiveIconsBar.Remove(`Event:{activeEvent.Id}`)

		CallController(activeEvent.Controller, "StopEvent")
	end

	for _, value in activeEventsFolder:GetChildren() do
		OnEventAdded(value, true)
	end
	activeEventsFolder.ChildAdded:Connect(function(value)
		OnEventAdded(value, false)
	end)
	activeEventsFolder.ChildRemoved:Connect(OnEventRemoved)

	task.spawn(function()
		while true do
			local now = Workspace:GetServerTimeNow()
			for _, activeEvent in activeEvents do
				local secondsLeft = math.max(0, math.ceil(activeEvent.EndsAt - now))
				CallController(activeEvent.Controller, "UpdateEvent", secondsLeft)
			end
			task.wait(EventsConfig.SECONDS_BETWEEN_TICKS)
		end
	end)
end

return EventsController
