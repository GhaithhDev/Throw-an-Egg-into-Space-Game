local GoldenHourEventConfig = require(script.Parent.GoldenHourEventConfig)

local EventsConfig = {}

-- Keyed by event id. The id is also the name used for every asset folder
-- (Assets.EventModels.<id>, Assets.EventSkies.<id>, Assets.EventIcons.<id>,
-- Assets.EventEnvironments.<id>) and for the module names EventsService /
-- EventsController resolve: <id>Event (server) and <id>EventController (client).
EventsConfig.Events = {
	UFO = {
		Name = "UFO Event",
		Description = "UFOs abduct players and give Power!",
		DefaultDuration = 3 * 60, -- seconds
	},
	GoldenHour = {
		Name = "Golden Hour",
		Description = `Pets earn x{GoldenHourEventConfig.MONEY_MULTIPLIER} Cash!`,
		DefaultDuration = 3 * 60, -- seconds
	},
}

EventsConfig.SECONDS_BETWEEN_TICKS = 1

-- A random event from Events spawns on its own this often, measured from one
-- natural spawn to the next. Events whose DefaultDuration is longer are left
-- out of the natural rotation (EventsService warns) - admin can still start them.
EventsConfig.SECONDS_BETWEEN_NATURAL_EVENTS = 10 * 60

-- Seconds-before-spawn marks that send every player a "count" toast naming
-- the upcoming natural event, descending.
EventsConfig.NATURAL_EVENT_WARNING_MARKS = { 60, 30, 5, 4, 3, 2, 1 }

return EventsConfig
