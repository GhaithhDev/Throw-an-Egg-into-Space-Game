--[[
	SoundUtils

	PlayProximitySound creates a fresh, self-cleaning Part+Sound pair at a world
	position for every call (no caching/reuse) — so overlapping calls (e.g. two
	players triggering the same sound at once) layer as independent, overlapping
	playback instead of one shared instance retriggering and cutting the other off.

	FadeOut stops a playing Sound by fading its volume to nothing over a few
	seconds and destroying it: for a looped or long sound that belongs to an
	effect (a rumble while a pillar rises, waves while a ship crosses), which
	would otherwise play on after the effect is gone. A stopped looped Sound
	never fires Ended, so Stop alone would leave it behind.
]]

local TweenService = game:GetService("TweenService")

local SoundUtils = {}

-- Fades `sound` out over `seconds` (0 stops it at once) and destroys it.
-- Safe to call with nil, or again on a sound already fading.
function SoundUtils.FadeOut(sound: Sound?, seconds: number)
	if not sound or not sound.Parent or sound:GetAttribute("FadingOut") then
		return
	end
	sound:SetAttribute("FadingOut", true)
	if seconds <= 0 then
		sound:Destroy()
		return
	end
	TweenService:Create(sound, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Volume = 0 }):Play()
	task.delay(seconds, function()
		sound:Destroy()
	end)
end

function SoundUtils.PlayProximitySound(position: Vector3, soundId: string?, options: {
	RollOffMinDistance: number?,
	RollOffMaxDistance: number?,
	Volume: number?,
}?)
	if not soundId or soundId == "" then
		return
	end
	options = options or {}

	local part = Instance.new("Part")
	part.Name = "ProximitySound"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.CFrame = CFrame.new(position)
	part.Parent = workspace

	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = options.RollOffMinDistance or 10
	sound.RollOffMaxDistance = options.RollOffMaxDistance or 150
	sound.Volume = options.Volume or 0.5
	sound.Parent = part
	sound:Play()

	sound.Ended:Once(function()
		part:Destroy()
	end)
end

return SoundUtils
