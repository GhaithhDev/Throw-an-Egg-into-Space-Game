local RunService = game:GetService("RunService")

local AdminConfig = {}

-- Only the UserIds in Whitelist may run admin commands. Off in Studio so any
-- test account can use the panel; always on in a live server, where the
-- commands can ban, reset data and shut servers down.
AdminConfig.WHITELIST_ACTIVE = not RunService:IsStudio()
AdminConfig.Whitelist = {
	4176117504,
}

-- The panel has no topbar icon (its ToggleButton ObjectValue is deliberately
-- unset), so this key is the only way to open it.
AdminConfig.OPEN_KEYBIND = Enum.KeyCode.P

------------------------------------------------------------------
-- Me tab (the admin's own character)
------------------------------------------------------------------

-- Speed and Jump rows: the most an admin can set, so a typo can't fling them
-- off the map. Speed is studs per second (Humanoid.WalkSpeed); Jump is studs
-- (Humanoid.JumpHeight - the place uses JumpHeight, not JumpPower). A blank
-- box puts the normal value back.
AdminConfig.MAX_WALK_SPEED = 500
AdminConfig.MAX_JUMP_HEIGHT = 300

-- Fly (client Admin/AdminFly, ported from the FlyingSystem repo).
AdminConfig.FLY_SPEED = 90 -- studs per second, flying level
AdminConfig.FLY_FAST_SPEED = 300 -- studs per second while holding FLY_FAST_KEY
AdminConfig.FLY_VERTICAL_SPEED = 70 -- studs per second up or down
AdminConfig.FLY_ACCEL_RATE = 8 -- how fast it speeds up to the target speed (higher = snappier), per second
AdminConfig.FLY_DECEL_RATE = 6 -- how fast it slows down once keys are let go, per second
AdminConfig.FLY_BANK_ANGLE = 20 -- degrees the body rolls into a sideways move
AdminConfig.FLY_PITCH_ANGLE = 15 -- degrees the body tips when climbing or diving
AdminConfig.FLY_TILT_SMOOTHING = 8 -- how fast the roll and tip follow the motion, per second
AdminConfig.FLY_TURN_RESPONSIVENESS = 15 -- how hard the body turns to face the camera (AlignOrientation.Responsiveness, 5-200)
AdminConfig.FLY_ASCEND_KEY = Enum.KeyCode.Space
AdminConfig.FLY_DESCEND_KEY = Enum.KeyCode.LeftControl
AdminConfig.FLY_FAST_KEY = Enum.KeyCode.LeftShift

-- Freecam (client Admin/AdminFreecam). WASD moves, Q/E go down/up, hold
-- right mouse to look around.
AdminConfig.FREECAM_SPEED = 60 -- studs per second
AdminConfig.FREECAM_FAST_SPEED = 250 -- studs per second while holding FREECAM_FAST_KEY
AdminConfig.FREECAM_FAST_KEY = Enum.KeyCode.LeftShift
AdminConfig.FREECAM_LOOK_SENSITIVITY = 0.3 -- degrees turned per pixel of mouse movement
AdminConfig.FREECAM_STREAM_INTERVAL = 1 -- seconds between asking the server to stream in what the camera sees

-- Teleport to Area: lands on whatever of the area's decorations is under the
-- middle of its floor, found by a ray cast down to the floor from this fraction
-- of AreasConfig.AREA_HEIGHT above it (under 1, so it starts below the next
-- area's layer).
AdminConfig.AREA_TELEPORT_RAY_SPAN = 0.9

------------------------------------------------------------------
-- Mod tab
------------------------------------------------------------------

-- Go To / Bring stand the two players this many studs apart.
AdminConfig.MEET_DISTANCE = 5
-- Spectate waits up to this many seconds for the watched player's character
-- to stream in before showing "(not loaded)".
AdminConfig.SPECTATE_CHARACTER_WAIT = 5
AdminConfig.SPECTATE_POLL_INTERVAL = 0.1 -- seconds between checks while it waits
-- Button text on the Me tab's toggle rows.
AdminConfig.TOGGLE_ON_TEXT = "ON"
AdminConfig.TOGGLE_OFF_TEXT = "OFF"
-- Inspect lists this many owned passes by name, then counts the rest.
AdminConfig.INSPECT_MAX_LISTED_PASSES = 8
-- The Inspect / Server Info card pops in from this scale to full size over
-- INFO_CARD_POP_TIME seconds (Back Out).
AdminConfig.INFO_CARD_POP_FROM_SCALE = 0.85
AdminConfig.INFO_CARD_POP_TIME = 0.2

-- Kick / Ban reasons are shown to the player, so they're text-filtered and
-- capped at this many characters.
AdminConfig.MAX_REASON_LENGTH = 200
AdminConfig.DEFAULT_KICK_REASON = "You were kicked by an admin."
AdminConfig.DEFAULT_BAN_REASON = "You were banned by an admin."
-- Longest timed ban, in days. A blank days box is a permanent ban.
AdminConfig.MAX_BAN_DAYS = 3650

------------------------------------------------------------------
-- Player / Server tabs
------------------------------------------------------------------

-- Shown on the kick screen after Reset Data (the wipe only lands cleanly
-- on a fresh join).
AdminConfig.RESET_KICK_MESSAGE = "Your data was reset by an admin. Please rejoin."
-- Save keys Reset Data keeps: what the player bought with Robux (gamepasses,
-- trails, auras, unspent offline boosts) and the receipt list that stops a purchase paying twice.
-- Nothing re-checks these against Roblox, so wiping them would lose them for good.
AdminConfig.RESET_KEEP_KEYS = { "OwnedPasses", "ProcessedPurchaseIds", "OfflineBoostCredits" }
-- Largest scale Grant Animal accepts.
AdminConfig.MAX_GRANT_SCALE = 100
-- The Grant Animal picker lists every animal once per mutation too, as
-- "<name><this><mutation>" ids ("Chicken|Gold"), so a mutated one is picked from
-- the same list.
AdminConfig.MUTATION_ID_SEPARATOR = "|"
-- Announcements go through MessagingService (1 KB cap) and show on one line,
-- so they're kept to this many characters.
AdminConfig.MAX_ANNOUNCEMENT_LENGTH = 200
-- Seconds between refreshes of the Power Boost's HUD countdown attributes.
AdminConfig.POWER_BOOST_SYNC_INTERVAL = 1
-- Kick screen for Shutdown when the message box is left blank.
AdminConfig.DEFAULT_SHUTDOWN_MESSAGE = "The game is restarting for an update. Please rejoin!"

function AdminConfig.IsWhitelisted(player)
	return table.find(AdminConfig.Whitelist, player.UserId) ~= nil
end

local SUFFIXES = {
	K = 1e3,
	M = 1e6,
	B = 1e9,
	T = 1e12,
}

-- Accepts "1B" / "500M" / "10k" / "2.5M" / plain digits, so admins can type
-- amounts the way BigNumber.Format already displays them instead of counting
-- zeroes. Returns nil for anything unparseable. Shared rather than
-- client-side so the server re-parses the raw text itself and never has to
-- trust a number the client did the maths on.
function AdminConfig.ParseAmount(text: string): number?
	if typeof(text) ~= "string" then
		return nil
	end

	local trimmed = text:gsub("[%s,]", ""):upper()
	if trimmed == "" then
		return nil
	end

	local numberPart, suffix = trimmed:match("^(-?%d*%.?%d+)([KMBT]?)$")
	if not numberPart then
		return nil
	end

	local value = tonumber(numberPart)
	if not value then
		return nil
	end

	return value * (SUFFIXES[suffix] or 1)
end

-- tonumber for panel boxes, minus the values that would poison saved data:
-- tonumber accepts "nan" and "inf", which pass every < / > check.
function AdminConfig.ParseNumber(raw: unknown): number?
	local value = tonumber(raw)
	if value == nil or value ~= value or math.abs(value) == math.huge then
		return nil
	end
	return value
end

-- A picker id for `name` with `mutation` (nil for the normal one).
function AdminConfig.MutatedId(name: string, mutation: string?): string
	return if mutation then `{name}{AdminConfig.MUTATION_ID_SEPARATOR}{mutation}` else name
end

-- The name and mutation in a picker id from MutatedId. The mutation is the
-- raw text after the separator; the caller checks it's a real mutation.
function AdminConfig.SplitMutatedId(id: unknown): (string?, string?)
	if typeof(id) ~= "string" then
		return nil, nil
	end
	local at = string.find(id, AdminConfig.MUTATION_ID_SEPARATOR, 1, true)
	if not at then
		return id, nil
	end
	return string.sub(id, 1, at - 1), string.sub(id, at + #AdminConfig.MUTATION_ID_SEPARATOR)
end

return AdminConfig
