--[[
	EventsService

	Owns every running event: which ones are active, when each ends, and the
	environment/lighting each one brings with it. The gameplay of an event
	lives in its own module next to this one (<Id>Event.luau, e.g. UFOEvent),
	which this service drives through StartEvent(eventData) /
	UpdateEvent(secondsLeft) / StopEvent(). Those modules are still picked up
	by the bootstrap like any other service, so their .Start(Services) stays a
	one-time setup hook and never starts the event itself.

	Per event this service:
	  - creates Workspace.Functional.ActiveEvents.<Id> (the module parents
	    everything it spawns there, and any Assets.EventEnvironments.<Id>
	    children are cloned into it) - destroying that folder is the cleanup;
	  - swaps Lighting's Sky/Atmosphere for Assets.EventSkies.<Id>'s, keeping
	    the originals detached so they can be put back when nothing active
	    needs a custom sky any more;
	  - publishes a NumberValue ReplicatedStorage.ActiveEvents.<Id> holding
	    the server-time the event ends at, which is all EventsController
	    needs to mirror it client-side.

	A random event spawns naturally every
	EventsConfig.SECONDS_BETWEEN_NATURAL_EVENTS (events that last longer than
	that are warned about and left out of the rotation), and the admin panel's
	SpawnEvent row (AdminService) can start one at any time. The countdown to
	the next natural spawn is written to
	Workspace.Functional.CountdownPart.SurfaceGui.Frame.EventSpawnTimer.
]]

--//Services
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local EventsConfig = require(ReplicatedStorage.Shared.Configs.Events.EventsConfig)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Packages
local TimeFormat = require(ReplicatedStorage.Shared.Packages.TimeFormat)

local Assets = ReplicatedStorage.Shared.Assets

local SPAWN_AMOUNT_BEFORE_YIELD = 50

local EventsService = {}

export type EventData = {
	Id: string,
	EndsAt: number,
	Folder: Folder,
	Config: { Name: string, Description: string, DefaultDuration: number },
}

local activeEvents: { [string]: EventData } = {}
local eventModules: { [string]: any } = {}

local activeEventsFolder: Folder
local workspaceEventsFolder: Folder

local originalSky: Sky? = nil
local originalAtmosphere: Atmosphere? = nil
local activeLightingId: string? = nil

local naturalEventIds: { string } = {}
local nextNaturalEventAt = 0
local nextNaturalEventId: string? = nil
local spawnTimerLabel: TextLabel? = nil

local function GetEventModule(id: string)
	local module = eventModules[id]
	if module then
		return module
	end
	local moduleScript = script.Parent:FindFirstChild(id .. "Event")
	if not moduleScript then
		warn(`EventsService: no module named {id}Event next to EventsService`)
		return nil
	end
	module = require(moduleScript)
	eventModules[id] = module
	return module
end

local function SpawnEnvironment(id: string, folder: Folder)
	local environments = Assets:FindFirstChild("EventEnvironments")
	local environment = environments and environments:FindFirstChild(id)
	if not environment then
		return
	end

	local spawned = 0
	for _, child in environment:GetChildren() do
		child:Clone().Parent = folder
		spawned += 1
		if spawned % SPAWN_AMOUNT_BEFORE_YIELD == 0 then
			task.wait()
		end
	end
end

------------------------------------------------------------------------
-- Lighting
------------------------------------------------------------------------

local function GetEventSkyFolder(id: string): Instance?
	local skies = Assets:FindFirstChild("EventSkies")
	return skies and skies:FindFirstChild(id)
end

local function ClearEventLighting()
	for _, child in Lighting:GetChildren() do
		if child:GetAttribute("EventLighting") then
			child:Destroy()
		end
	end
end

local function RestoreOriginalLighting()
	ClearEventLighting()
	if originalSky then
		originalSky.Parent = Lighting
		originalSky = nil
	end
	if originalAtmosphere then
		originalAtmosphere.Parent = Lighting
		originalAtmosphere = nil
	end
	activeLightingId = nil
end

-- Detached rather than destroyed so restoring puts back exactly what the
-- place had, whatever it was.
local function DetachOriginal(className: string): Instance?
	local original = Lighting:FindFirstChildOfClass(className)
	if original then
		original.Parent = nil
	end
	return original
end

local function ApplyEventLighting(id: string)
	local skyFolder = GetEventSkyFolder(id)
	if not skyFolder then
		return
	end

	-- From the place's own lighting every time, and only what this event
	-- brings is swapped out: switching from an event with a Sky and an
	-- Atmosphere to one with just a Sky (Golden Hour ending under a UFO) must
	-- give the place's Atmosphere back, not leave none.
	RestoreOriginalLighting()
	if skyFolder:FindFirstChildOfClass("Sky") then
		originalSky = DetachOriginal("Sky") :: Sky?
	end
	if skyFolder:FindFirstChildOfClass("Atmosphere") then
		originalAtmosphere = DetachOriginal("Atmosphere") :: Atmosphere?
	end

	for _, child in skyFolder:GetChildren() do
		if child:IsA("Sky") or child:IsA("Atmosphere") then
			local clone = child:Clone()
			clone:SetAttribute("EventLighting", true)
			clone.Parent = Lighting
		end
	end
	activeLightingId = id
end

-- After an event ends, whichever remaining active event has a sky keeps the
-- custom lighting; otherwise the place's own comes back.
local function ResolveLighting()
	if activeLightingId and activeEvents[activeLightingId] then
		return
	end
	for id in activeEvents do
		if GetEventSkyFolder(id) then
			ApplyEventLighting(id)
			return
		end
	end
	RestoreOriginalLighting()
end

------------------------------------------------------------------------
-- Start / stop
------------------------------------------------------------------------

function EventsService.IsEventActive(id: string): boolean
	return activeEvents[id] ~= nil
end

function EventsService.GetActiveEvents(): { [string]: EventData }
	return activeEvents
end

-- Starting an already-running event only pushes its end time out, so an
-- admin re-spawning it never stacks a second copy on top.
function EventsService.StartEvent(id: string, durationSeconds: number?): boolean
	local config = EventsConfig.Events[id]
	if not config then
		warn(`EventsService: unknown event "{tostring(id)}"`)
		return false
	end

	local duration = durationSeconds or config.DefaultDuration
	local endsAt = Workspace:GetServerTimeNow() + duration

	local existing = activeEvents[id]
	if existing then
		existing.EndsAt = endsAt
		local sharedValue = activeEventsFolder:FindFirstChild(id) :: NumberValue?
		if sharedValue then
			sharedValue.Value = endsAt
		end
		return true
	end

	local module = GetEventModule(id)
	if not module then
		return false
	end

	local folder = Instance.new("Folder")
	folder.Name = id
	folder.Parent = workspaceEventsFolder

	local eventData: EventData = {
		Id = id,
		EndsAt = endsAt,
		Folder = folder,
		Config = config,
	}
	activeEvents[id] = eventData

	SpawnEnvironment(id, folder)
	ApplyEventLighting(id)

	local sharedValue = Instance.new("NumberValue")
	sharedValue.Name = id
	sharedValue.Value = endsAt
	sharedValue.Parent = activeEventsFolder

	local ok, err = pcall(module.StartEvent, eventData)
	if not ok then
		warn(`EventsService: {id}Event.StartEvent failed - {err}`)
	end

	-- The description says what the event does, so one toast is the whole announcement.
	Notify.All("info", `{config.Name} has started! {config.Description}`)
	return true
end

function EventsService.StopEvent(id: string)
	local eventData = activeEvents[id]
	if not eventData then
		return
	end
	activeEvents[id] = nil

	local module = GetEventModule(id)
	if module then
		local ok, err = pcall(module.StopEvent)
		if not ok then
			warn(`EventsService: {id}Event.StopEvent failed - {err}`)
		end
	end

	eventData.Folder:Destroy()
	local sharedValue = activeEventsFolder:FindFirstChild(id)
	if sharedValue then
		sharedValue:Destroy()
	end

	ResolveLighting()
	Notify.All("info", `{eventData.Config.Name} has ended!`)
end

------------------------------------------------------------------------
-- Natural spawns
------------------------------------------------------------------------

-- Only events shorter than the interval rotate naturally, so whichever one
-- the last slot started has always ended by the next - picking doesn't need
-- to skip active events, which keeps a single-event config working.
local function BuildNaturalEventPool()
	local interval = EventsConfig.SECONDS_BETWEEN_NATURAL_EVENTS
	for id, config in EventsConfig.Events do
		if config.DefaultDuration > interval then
			warn(
				`EventsService: {id} lasts {config.DefaultDuration}s, longer than SECONDS_BETWEEN_NATURAL_EVENTS ({interval}s) - it won't spawn naturally`
			)
			continue
		end
		table.insert(naturalEventIds, id)
	end
end

local function PickNaturalEventId(): string?
	if #naturalEventIds == 0 then
		return nil
	end
	return naturalEventIds[math.random(#naturalEventIds)]
end

-- Warns every player at each NATURAL_EVENT_WARNING_MARKS mark before spawnAt.
-- Each wait is computed from the absolute deadline so task.wait's overshoot
-- can't drift the marks, and a mark already behind us is dropped rather than
-- fired late. Stops if the schedule has moved on to another slot.
local function WarnBeforeNaturalEvent(spawnAt: number, id: string)
	local eventName = EventsConfig.Events[id].Name
	for _, mark in EventsConfig.NATURAL_EVENT_WARNING_MARKS do
		local secondsUntilMark = (spawnAt - mark) - Workspace:GetServerTimeNow()
		if secondsUntilMark <= 0 then
			continue
		end
		task.wait(secondsUntilMark)
		if nextNaturalEventAt ~= spawnAt then
			return
		end

		Notify.All("count", `{eventName} spawns in {TimeFormat.FormatDuration(mark)}!`)
	end
end

-- The event is picked when its slot is scheduled, not when it spawns, so the
-- warnings can name it.
local function ScheduleNaturalEvent(spawnAt: number)
	nextNaturalEventAt = spawnAt
	-- Replicated for the HUD's SessionTime countdown.
	activeEventsFolder:SetAttribute("NextNaturalEventAt", spawnAt)
	nextNaturalEventId = PickNaturalEventId()
	if nextNaturalEventId then
		task.spawn(WarnBeforeNaturalEvent, spawnAt, nextNaturalEventId)
	end
end

local function TickNaturalSpawn(now: number)
	if now < nextNaturalEventAt then
		return
	end

	local id = nextNaturalEventId
	local spawnAt = nextNaturalEventAt
	while spawnAt <= now do
		spawnAt += EventsConfig.SECONDS_BETWEEN_NATURAL_EVENTS
	end
	ScheduleNaturalEvent(spawnAt)

	if id then
		EventsService.StartEvent(id)
	end
end

-- The sign is built in Studio, so it may not exist (or not yet) - look it up
-- until found and skip quietly otherwise.
local function GetSpawnTimerLabel(): TextLabel?
	if spawnTimerLabel and spawnTimerLabel.Parent then
		return spawnTimerLabel
	end
	local functional = Workspace:FindFirstChild("Functional")
	local countdownPart = functional and functional:FindFirstChild("CountdownPart")
	local surfaceGui = countdownPart and countdownPart:FindFirstChild("SurfaceGui")
	local frame = surfaceGui and surfaceGui:FindFirstChild("Frame")
	spawnTimerLabel = frame and frame:FindFirstChild("EventSpawnTimer") :: TextLabel?
	return spawnTimerLabel
end

local function UpdateSpawnTimerLabel(now: number)
	local label = GetSpawnTimerLabel()
	if label then
		label.Text = `Event Spawns in {TimeFormat.FormatClock(nextNaturalEventAt - now)}s`
	end
end

local function Tick()
	local now = Workspace:GetServerTimeNow()
	TickNaturalSpawn(now)
	UpdateSpawnTimerLabel(now)

	for id, eventData in activeEvents do
		local secondsLeft = eventData.EndsAt - now
		if secondsLeft <= 0 then
			EventsService.StopEvent(id)
			continue
		end

		local module = GetEventModule(id)
		if module and module.UpdateEvent then
			local ok, err = pcall(module.UpdateEvent, secondsLeft)
			if not ok then
				warn(`EventsService: {id}Event.UpdateEvent failed - {err}`)
			end
		end
	end
end

function EventsService.Start()
	activeEventsFolder = Instance.new("Folder")
	activeEventsFolder.Name = "ActiveEvents"
	activeEventsFolder.Parent = ReplicatedStorage

	workspaceEventsFolder = Instance.new("Folder")
	workspaceEventsFolder.Name = "ActiveEvents"
	workspaceEventsFolder.Parent = Workspace:WaitForChild("Functional")

	BuildNaturalEventPool()
	ScheduleNaturalEvent(Workspace:GetServerTimeNow() + EventsConfig.SECONDS_BETWEEN_NATURAL_EVENTS)

	task.spawn(function()
		while true do
			task.wait(EventsConfig.SECONDS_BETWEEN_TICKS)
			Tick()
		end
	end)
end

return EventsService
