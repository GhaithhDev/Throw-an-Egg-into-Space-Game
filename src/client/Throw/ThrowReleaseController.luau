--!strict
--[[
	ThrowReleaseController

	Throw: the section the bar stopped on goes to the server (Throw.Request),
	which rolls the whole result, while the throw animation plays. The egg leaves
	the hand at the animation's Release marker. Ported from Throw Food.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Controllers
local AnimationController = require(script.Parent.Parent.Animation.AnimationController)

--//Modules
local ThrowCamera = require(script.Parent.ThrowCamera)
local ThrowSounds = require(script.Parent.ThrowSounds)
local ThrowState = require(script.Parent.ThrowState)

local ThrowReleaseController = {}

-- Sends the request without waiting on it; the returned function yields for the
-- answer (nil if the server refused, or the throw ended first).
local function RequestResult(section: number): () -> ThrowConfig.Result?
	local result: ThrowConfig.Result? = nil
	local answered = false
	task.spawn(function()
		local ok, value = pcall(Net.Invoke, Net, RemoteConfig.Throw.Request.Name, section)
		result = if ok then value else nil
		answered = true
	end)
	return function()
		while not answered and ThrowState.Is("Throwing") do
			task.wait()
		end
		return result
	end
end

-- Holds until the animation's Release marker or RELEASE_FALLBACK_TIME, whichever
-- comes first.
local function WaitForRelease(track: AnimationTrack?)
	local released = false
	local connection: RBXScriptConnection? = nil
	if track then
		connection = track:GetMarkerReachedSignal(ThrowConfig.RELEASE_MARKER):Connect(function()
			released = true
		end)
	end
	local deadline = os.clock() + ThrowConfig.RELEASE_FALLBACK_TIME
	while not released and os.clock() < deadline do
		task.wait()
	end
	if connection then
		connection:Disconnect()
	end
end

-- Throws for `section`. Returns the server's result once the egg is leaving the
-- hand, or nil if the server refused the throw.
function ThrowReleaseController.Play(character: Model, section: number): ThrowConfig.Result?
	local awaitResult = RequestResult(section)
	local track = AnimationController.Play(character, ThrowConfig.THROW_ANIMATION, false, Enum.AnimationPriority.Action4)
	WaitForRelease(track)
	local result = awaitResult()
	if result and ThrowState.Is("Throwing") then
		ThrowSounds.Play(ThrowConfig.RELEASE_SOUND)
		ThrowCamera.Punch(ThrowConfig.RELEASE_FOV_PUNCH)
	end
	return result
end

return ThrowReleaseController
