--[[
	AnimationController

	The only place in the codebase allowed to call Animator:LoadAnimation.
	Other client Controllers call AnimationController.Play(...) directly (no
	remote round-trip needed, already client-side); server Services go through
	AnimationService, which just relays the request here over a remote — both
	paths converge on this same Play function, so there's one source of truth
	for how animations actually get played.
]]

--//Services
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Packages
local AnimationIds = require(ReplicatedStorage.Shared.Packages.AnimationIds)
local Net = require(ReplicatedStorage.Shared.Packages.Net)

local AnimationController = {}
local loadedTracks = {} -- [Animator] = { [animationName] = AnimationTrack }
local markerRegistrations = {} -- [animationName] = { {markerName, callback}, ... }

-- Waits (bounded) rather than giving up instantly - a just-spawned NPC's
-- Humanoid/Animator can still be mid-replication when the very first
-- Play/Resume remote for it arrives, especially right after PathfindingAgent
-- parents a freshly cloned model.
--
-- A rig with no Humanoid (a ridden mount) carries an AnimationController instead.
local function getAnimator(character: Model?): Animator?
	if not character then return nil end
	local controller = character:FindFirstChildOfClass("Humanoid")
		or character:FindFirstChildOfClass("AnimationController")
		or character:WaitForChild("Humanoid", 5)
	if not controller then return nil end
	return controller:FindFirstChildOfClass("Animator") or controller:WaitForChild("Animator", 5)
end

-- Registers a callback fired whenever ANY character's track for animationName crosses
-- markerName. Runs on every client independently (including bystanders watching someone
-- else's animation) since it's wired at track-creation time, not per-Play-call — see getTrack.
function AnimationController.OnMarkerReached(animationName: string, markerName: string, callback: (character: Model, ...any) -> ())
	local registrations = markerRegistrations[animationName]
	if not registrations then
		registrations = {}
		markerRegistrations[animationName] = registrations
	end
	table.insert(registrations, { markerName = markerName, callback = callback })
end

-- Lazily creates an animator's track cache, wired to self-clean when the
-- animator is destroyed (otherwise every destroyed NPC's loaded tracks would
-- leak forever, given how often this codebase destroys zombies/customers).
local function getCache(animator: Animator)
	local cache = loadedTracks[animator]
	if not cache then
		cache = {}
		loadedTracks[animator] = cache
		animator.Destroying:Connect(function()
			loadedTracks[animator] = nil
		end)
	end
	return cache
end

local function getTrack(animator: Animator, animationName: string): AnimationTrack?
	local cache = getCache(animator)

	local track = cache[animationName]
	if track then
		return track
	end

	-- Also a Studio-only "kfs:" animation not published yet (AnimationIds).
	local animationId = AnimationIds.Resolve(animationName)
	if not animationId then
		if not AnimationIds.IsUnpublished(animationName) then
			warn("AnimationController: no animation configured for", animationName)
		end
		return nil
	end

	local animation = Instance.new("Animation")
	animation.AnimationId = animationId
	track = animator:LoadAnimation(animation)
	cache[animationName] = track

	local registrations = markerRegistrations[animationName]
	if registrations then
		local humanoid = animator.Parent :: Humanoid?
		local character = humanoid and humanoid.Parent
		for _, registration in registrations do
			track:GetMarkerReachedSignal(registration.markerName):Connect(function(...)
				registration.callback(character, ...)
			end)
		end
	end

	return track
end

function AnimationController.Play(
	character: Model?,
	animationName: string,
	looped: boolean?,
	priority: Enum.AnimationPriority?,
	fadeTime: number?,
	weight: number?,
	speed: number?
): AnimationTrack?
	-- character can arrive nil over a remote if the Instance itself hadn't
	-- replicated to this client yet at the moment the server fired it.
	local animator = getAnimator(character)
	if not animator then
		return nil
	end

	local track = getTrack(animator, animationName)
	if track then
		track.Looped = looped or false
		if priority then
			track.Priority = priority
		end
		track:Play(fadeTime, weight, speed)
	end
	return track
end

local function getCachedTrack(character: Model?, animationName: string): AnimationTrack?
	local animator = getAnimator(character)
	return animator and loadedTracks[animator] and loadedTracks[animator][animationName]
end

function AnimationController.Stop(character: Model?, animationName: string, fadeTime: number?)
	local track = getCachedTrack(character, animationName)
	if track then
		track:Stop(fadeTime)
	end
end

-- Continues an already-loaded track from wherever it left off (AnimationTrack
-- retains TimePosition across Stop/Play) — assumes Play was already called on
-- this (character, animationName) pair at least once; warns otherwise.
function AnimationController.Resume(character: Model?, animationName: string, fadeTime: number?, weight: number?, speed: number?)
	local track = getCachedTrack(character, animationName)
	if not track then
		warn("AnimationController: cannot resume", animationName, "- never loaded for", character and character.Name or "<nil character>")
		return
	end
	track:Play(fadeTime, weight, speed)
end

-- Changes speed in place on an already-loaded track - keeps TimePosition, so a
-- looping run cycle doesn't hitch the way a re-Play would.
function AnimationController.AdjustSpeed(character: Model?, animationName: string, speed: number)
	local track = getCachedTrack(character, animationName)
	if not track then
		warn("AnimationController: cannot adjust speed of", animationName, "- never loaded for", character and character.Name or "<nil character>")
		return
	end
	track:AdjustSpeed(speed)
end

-- Played on player characters on demand, with nothing else loading them first -
-- downloaded up front so the first play isn't held back by the asset fetch.
local PRELOADED_ANIMATIONS = {
	"RiderSitR15",
	"RiderSitR6",
	ThrowConfig.HOLD_ANIMATION,
	ThrowConfig.THROW_ANIMATION,
	TrainingConfig.CURL_ANIMATION,
}

local function PreloadAnimations()
	local animations = {}
	for _, animationName in PRELOADED_ANIMATIONS do
		local id = AnimationIds.Resolve(animationName)
		if id then
			local animation = Instance.new("Animation")
			animation.AnimationId = id
			table.insert(animations, animation)
		end
	end
	ContentProvider:PreloadAsync(animations)
end

function AnimationController.Start()
	task.spawn(PreloadAnimations)

	Net:Connect(RemoteConfig.Animations.PlayAnimation.Name, function(character, animationName, looped, priority)
		AnimationController.Play(character, animationName, looped, priority)
	end)
	Net:Connect(RemoteConfig.Animations.StopAnimation.Name, function(character, animationName, fadeTime)
		AnimationController.Stop(character, animationName, fadeTime)
	end)
	Net:Connect(RemoteConfig.Animations.ResumeAnimation.Name, function(character, animationName, fadeTime, weight, speed)
		AnimationController.Resume(character, animationName, fadeTime, weight, speed)
	end)
	Net:Connect(RemoteConfig.Animations.AdjustAnimationSpeed.Name, function(character, animationName, speed)
		AnimationController.AdjustSpeed(character, animationName, speed)
	end)
end

return AnimationController
