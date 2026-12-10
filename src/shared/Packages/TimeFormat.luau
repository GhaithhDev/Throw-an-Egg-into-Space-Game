local TimeFormat = {}

local UNITS = {
	{ seconds = 3600, singular = "hour" },
	{ seconds = 60, singular = "min" },
	{ seconds = 1, singular = "sec" },
}

local function Pluralize(count: number, singular: string): string
	return `{count} {singular}{if count == 1 then "" else "s"}`
end

-- Formats a whole number of seconds as a human-readable duration, e.g.
-- 90 -> "1 min 30 secs", 149 -> "2 mins 29 secs", 8 -> "8 secs",
-- 3661 -> "1 hour 1 min 1 sec". Zero-valued units are omitted, except
-- seconds is always kept when every other unit is also zero (0 -> "0 secs").
-- Negative input is treated as zero rather than wrapping (-1 would otherwise
-- come out as "59 mins 59 secs").
function TimeFormat.FormatDuration(totalSeconds: number): string
	local remaining = math.max(0, math.floor(totalSeconds))
	local parts = {}

	for _, unit in UNITS do
		local count = remaining // unit.seconds
		remaining %= unit.seconds
		if count > 0 then
			table.insert(parts, Pluralize(count, unit.singular))
		end
	end

	if #parts == 0 then
		return Pluralize(0, "sec")
	end

	return table.concat(parts, " ")
end

-- Formats a number of seconds as a countdown clock, e.g. 350 -> "05:50",
-- 3661 -> "1:01:01". Floors fractions and treats negative input as zero.
function TimeFormat.FormatClock(totalSeconds: number): string
	local remaining = math.max(0, math.floor(totalSeconds))
	local hours = remaining // 3600
	local minutes = (remaining % 3600) // 60
	local seconds = remaining % 60
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, minutes, seconds)
	end
	return string.format("%02d:%02d", minutes, seconds)
end

-- Formats a number of seconds as a fixed-width clock that always shows the
-- hours, e.g. 350 -> "00:05:50", 86399 -> "23:59:59". Floors fractions and
-- treats negative input as zero.
function TimeFormat.FormatClockLong(totalSeconds: number): string
	local remaining = math.max(0, math.floor(totalSeconds))
	return string.format("%02d:%02d:%02d", remaining // 3600, (remaining % 3600) // 60, remaining % 60)
end

-- Formats seconds left as a short countdown, rounding up so it reads 0:00
-- only at the very end, e.g. 275.2 -> "4:36", 8 -> "0:08", 3661 -> "1:01:01".
-- Negative input is treated as zero.
function TimeFormat.FormatCountdown(totalSeconds: number): string
	local remaining = math.max(0, math.ceil(totalSeconds))
	local hours = remaining // 3600
	local minutes = (remaining % 3600) // 60
	local seconds = remaining % 60
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, minutes, seconds)
	end
	return string.format("%d:%02d", minutes, seconds)
end

return TimeFormat
