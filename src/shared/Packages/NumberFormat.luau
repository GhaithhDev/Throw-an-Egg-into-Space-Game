local NumberFormat = {}

local SUFFIXES = {
	{ 1e27, "Oc" },
	{ 1e24, "Sp" },
	{ 1e21, "Sx" },
	{ 1e18, "Qi" },
	{ 1e15, "Qa" },
	{ 1e12, "T" },
	{ 1e9, "B" },
	{ 1e6, "M" },
	{ 1e3, "K" },
}

local SUFFIX_MAP = {
	K = 1e3,
	M = 1e6,
	B = 1e9,
	T = 1e12,
	Qa = 1e15,
	Qi = 1e18,
	Sx = 1e21,
	Sp = 1e24,
	Oc = 1e27,
}

-- ParseNumber accepts "10k" as readily as "10K".
local SUFFIX_MAP_LOWER = {}
for suffix, multiplier in SUFFIX_MAP do
	SUFFIX_MAP_LOWER[suffix:lower()] = multiplier
end

function NumberFormat.Format(value: number): string
	if value < 1000 then
		return tostring(math.floor(value))
	end

	for _, entry in SUFFIXES do
		local threshold, suffix = entry[1], entry[2]
		if value >= threshold then
			local scaled = value / threshold
			if scaled >= 1000 then
				return string.format("%.3e", value)
			end
			if scaled < 10 then
				local truncated = math.floor(scaled * 10) / 10
				return (string.format("%.1f", truncated):gsub("%.0$", "")) .. suffix
			end
			return tostring(math.floor(scaled)) .. suffix
		end
	end

	return tostring(math.floor(value))
end

-- Every digit, grouped in threes ("1,555,245,555") - the style the Shop's pack
-- tiles and the Power offer popup are authored in, where the whole point is how
-- big the number looks. Format's "1.5B" is the one to use anywhere space is
-- tight instead.
function NumberFormat.WithCommas(value: number): string
	local text = tostring(math.floor(value))
	local grouped, replacements = text, 1
	while replacements > 0 do
		grouped, replacements = grouped:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
	end
	return grouped
end

-- Formats a small decimal value (e.g. a multiplier like 1.2, 1.8, 20) with up
-- to 2 decimal places, trimming trailing zeros - unlike Format, this doesn't
-- floor/abbreviate, so 1.2 stays "1.2" instead of being truncated to "1".
function NumberFormat.FormatDecimal(value: number): string
	local rounded = math.floor(value * 100 + 0.5) / 100
	return (string.format("%.2f", rounded):gsub("0+$", ""):gsub("%.$", ""))
end

function NumberFormat.ParseNumber(value: number | string | nil): number
	if value == nil then return 0 end
	if typeof(value) == "number" then return value end
	if typeof(value) ~= "string" then return 0 end

	-- Strip spaces and commas ("1 000 000" or "1,000,000")
	local cleaned = value:gsub("[ ,]", "")
	if cleaned == "" then return 0 end

	-- Check for suffix (e.g. "1K", "2.5M")
	local num, suffix = cleaned:match("^(-?[%d%.]+)([a-zA-Z]*)$")
	if not num then return 0 end

	local result = tonumber(num)
	if not result then return 0 end

	if suffix and suffix ~= "" then
		local multiplier = SUFFIX_MAP_LOWER[suffix:lower()]
		if not multiplier then return 0 end
		result = result * multiplier
	end

	return math.floor(result)
end

return NumberFormat
