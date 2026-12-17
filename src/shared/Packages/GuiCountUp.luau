--!strict
--[[
	GuiCountUp

	Counts a TextLabel up from 0 to a number, quick then settling (Quad Out),
	the way the throw reveal's income and the Ring Rush results show what was
	earned. Yields until it lands, or stops early once `keepGoing` says no
	(the sequence it belongs to ended).
]]

--//Services
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local GuiCountUp = {}

function GuiCountUp.Run(
	label: TextLabel,
	target: number,
	duration: number,
	format: (value: number) -> string,
	keepGoing: (() -> boolean)?
)
	local startedAt = os.clock()
	while not keepGoing or keepGoing() do
		local progress = if duration > 0 then math.min((os.clock() - startedAt) / duration, 1) else 1
		local alpha = TweenService:GetValue(progress, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		label.Text = format(if progress < 1 then math.floor(target * alpha) else target)
		if progress >= 1 then
			return
		end
		RunService.Heartbeat:Wait()
	end
end

return GuiCountUp
