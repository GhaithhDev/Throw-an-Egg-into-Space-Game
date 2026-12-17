--[[
	ActiveIconsBar

	The HUD.ActiveEvents icon strip, shared by everything that shows a timed
	icon there - EventsController (running events) and ActiveBoostsController
	(timed boosts). Each owner only says what to show:

	  ActiveIconsBar.Set(key, { Icon, HoverText, EndsAt, LayoutOrder })
	  ActiveIconsBar.Remove(key)

	and this module does the rest: clones the container's Template, drops the
	icon in, wires the HoverFrame tooltip and ticks every button's countdown label
	from its EndsAt (server time).

	Keys are namespaced by the caller ("Event:UFO", "Boost:PowerBoost"). Calls
	made before HUD has replicated are kept and built once Start finds it, so
	no caller ever has to wait on the UI. A button whose countdown reaches zero
	shows 00:00 until its owner removes it.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Packages
local TimeFormat = require(ReplicatedStorage.Shared.Packages.TimeFormat)
local UIRef = require(script.Parent.UIRef)

local TICK_INTERVAL = 1

local ActiveIconsBar = {}

export type IconInfo = {
	Icon: Instance?,
	HoverText: string,
	EndsAt: number,
	LayoutOrder: number?,
}

type Entry = {
	Info: IconInfo,
	Button: ImageButton?,
	HoverLabel: TextLabel?,
	IconSource: Instance?, -- the Info.Icon IconClone was cloned from
	IconClone: Instance?,
}

local entries: { [string]: Entry } = {}

-- Set in Start once HUD has replicated; nil until then.
local container: Instance? = nil
local template: ImageButton? = nil

local function RenderCountdown(entry: Entry, now: number)
	local button = entry.Button
	local label = button and button:FindFirstChild("Textlabel")
	if label and label:IsA("TextLabel") then
		label.Text = TimeFormat.FormatClock(math.ceil(entry.Info.EndsAt - now))
	end
end

-- Pushes entry.Info onto its button: tooltip text, layout order, and the icon
-- (swapped only when the caller passed a different one).
local function ApplyInfo(entry: Entry)
	local button = entry.Button
	if not button then
		return
	end
	local info = entry.Info

	button.LayoutOrder = info.LayoutOrder or 0
	if entry.HoverLabel then
		entry.HoverLabel.Text = info.HoverText
	end

	if entry.IconSource ~= info.Icon then
		if entry.IconClone then
			entry.IconClone:Destroy()
			entry.IconClone = nil
		end
		if info.Icon then
			local icon = info.Icon:Clone()
			icon.Parent = button
			entry.IconClone = icon
		end
		entry.IconSource = info.Icon
	end

	RenderCountdown(entry, Workspace:GetServerTimeNow())
end

local function BuildButton(key: string, entry: Entry)
	if not (container and template) or entry.Button then
		return
	end

	local button = template:Clone()
	button.Name = key
	button.Visible = true

	local hoverFrame = button:FindFirstChild("HoverFrame")
	if hoverFrame and hoverFrame:IsA("GuiObject") then
		hoverFrame.Visible = false
		local hoverLabel = hoverFrame:FindFirstChild("Textlabel")
		if hoverLabel and hoverLabel:IsA("TextLabel") then
			entry.HoverLabel = hoverLabel
		end
		button.MouseEnter:Connect(function()
			hoverFrame.Visible = true
		end)
		button.MouseLeave:Connect(function()
			hoverFrame.Visible = false
		end)
	end

	entry.Button = button
	ApplyInfo(entry)
	button.Parent = container
end

-- Shows the icon for `key`, or updates it in place if it's already showing.
function ActiveIconsBar.Set(key: string, info: IconInfo)
	local entry = entries[key]
	if entry then
		entry.Info = info
		ApplyInfo(entry)
		return
	end

	entry = { Info = info }
	entries[key] = entry
	BuildButton(key, entry)
end

function ActiveIconsBar.Remove(key: string)
	local entry = entries[key]
	if not entry then
		return
	end
	entries[key] = nil
	if entry.Button then
		entry.Button:Destroy()
	end
end

function ActiveIconsBar.Start()
	local hud = UIRef.HUD()
	local foundContainer = hud:WaitForChild("ActiveEvents")
	local foundTemplate = foundContainer:WaitForChild("Template") :: ImageButton

	-- Anything else laid out in Studio is a mockup of what this builds.
	for _, child in foundContainer:GetChildren() do
		if child:IsA("ImageButton") and child ~= foundTemplate then
			child:Destroy()
		end
	end

	container = foundContainer
	template = foundTemplate

	-- Build whatever was Set while HUD was still replicating.
	for key, entry in entries do
		BuildButton(key, entry)
	end

	task.spawn(function()
		while true do
			local now = Workspace:GetServerTimeNow()
			for _, entry in entries do
				RenderCountdown(entry, now)
			end
			task.wait(TICK_INTERVAL)
		end
	end)
end

return ActiveIconsBar
