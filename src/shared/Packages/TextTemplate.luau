--!strict
--[[
	TextTemplate

	Fills config texts that name their blanks in braces: Fill("{area} unlocked!",
	{ area = "Wet Lands" }) gives "Wet Lands unlocked!". A blank with no value
	is left as written, so a typo in a config text shows instead of vanishing.
]]

local TextTemplate = {}

function TextTemplate.Fill(template: string, values: { [string]: any }): string
	-- A function replacement, so a value is never read as a gsub pattern
	-- (a "%" in a player's name stays a "%").
	return (string.gsub(template, "{(%w+)}", function(key: string): string?
		local value = values[key]
		return if value ~= nil then tostring(value) else nil
	end))
end

return TextTemplate
