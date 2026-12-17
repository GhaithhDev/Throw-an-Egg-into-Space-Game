--[[
	UFOEvent

	Gameplay half of the UFO event, driven by EventsService (StartEvent /
	UpdateEvent / StopEvent). While active, MaxConcurrentUFOs ships drift
	around Workspace.Functional.EventAreas.UFO's footprint; a character
	touching a ship's beam is claimed, lifted (client-side, see
	UFOEventController), rewarded with RewardSeconds of their base Power/s
	(UFOEventConfig.GetPowerReward) and lowered back down, after which that
	ship despawns and a replacement appears.

	Every UFO is parented to the event folder EventsService hands over, so the
	folder being destroyed on stop is what removes them - StopEvent here only
	disconnects and clears bookkeeping. Sky/timer/HUD are EventsService's.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local UFOEventConfig = require(ReplicatedStorage.Shared.Configs.Events.UFOEventConfig)

--//Modules
local ClaimShowcase = require(ReplicatedStorage.Shared.Modules.ClaimShowcase)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

-- Injected in Start() from Services, the way TrainingService takes its own.
local DataManager
local ThrowService
local TrainingService

local Assets = ReplicatedStorage.Shared.Assets
local UFO_TEMPLATE = Assets.EventModels.UFO

local BEAM_FLASH_INFO = TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
local BEAM_MIN_TRANSPARENCY = 0.55
local BEAM_MAX_TRANSPARENCY = 0.9

local UFOEvent = {}

type ClaimedRef = { claimed: boolean }
type UFOEntry = {
	Model: Model,
	Connection: RBXScriptConnection,
	ClaimedRef: ClaimedRef,
}

local eventActive = false
local eventFolder: Folder? = nil
local areaPart: BasePart? = nil
local activeUFOs: { UFOEntry } = {}

local lastAbductionTime: { [Player]: number } = {}
-- The cooldown alone can't block a second ship claiming the same player
-- mid-sequence (the sequence outlasts it), so this does.
local abductingPlayers: { [Player]: boolean } = {}

local function GetRewardVfxTemplate(): Instance?
	local vfxFolder = Assets:FindFirstChild("EventVFX")
	return vfxFolder and vfxFolder:FindFirstChild("UFO")
end

local function PlayRewardVfx(position: Vector3)
	local template = GetRewardVfxTemplate()
	if not template then
		return
	end

	local vfx = template:Clone()
	if vfx:IsA("BasePart") then
		vfx.CFrame = CFrame.new(position)
	elseif vfx:IsA("Model") then
		vfx:PivotTo(CFrame.new(position))
	end
	vfx.Parent = Workspace

	-- Emit() isn't replicated as a property, so give the instance a beat to
	-- reach clients before bursting.
	task.wait(0.1)
	for _, particle in vfx:GetDescendants() do
		if particle:IsA("ParticleEmitter") then
			particle:Emit(particle:GetAttribute("EmitCount") or 10)
		end
	end

	task.delay(2, function()
		vfx:Destroy()
	end)
end

local function StartBeamFlash(beam: BasePart)
	beam.Transparency = BEAM_MIN_TRANSPARENCY
	TweenService:Create(beam, BEAM_FLASH_INFO, { Transparency = BEAM_MAX_TRANSPARENCY }):Play()
end

------------------------------------------------------------------------
-- Positions
------------------------------------------------------------------------

local function GetRandomAreaPosition(): Vector3
	local part = areaPart :: BasePart
	local halfSize = part.Size / 2
	return Vector3.new(
		part.Position.X + math.random() * part.Size.X - halfSize.X,
		part.Position.Y,
		part.Position.Z + math.random() * part.Size.Z - halfSize.Z
	)
end

local function GetRandomSpawnPosition(): Vector3
	for _ = 1, 10 do
		local candidate = GetRandomAreaPosition()
		local tooClose = false
		for _, entry in activeUFOs do
			if (entry.Model:GetPivot().Position - candidate).Magnitude < UFOEventConfig.MinSpawnSeparation then
				tooClose = true
				break
			end
		end
		if not tooClose then
			return candidate
		end
	end
	-- Crowded area: spawn anyway rather than leave the pool short.
	return GetRandomAreaPosition()
end

-- Drifts an unclaimed UFO between random points at a constant speed until
-- it's claimed, the event stops, or it's destroyed - so the ship holds still
-- for the whole abduction once someone's inside the beam.
local function WanderUFO(ufo: Model, claimedRef: ClaimedRef)
	task.spawn(function()
		while eventActive and ufo.Parent and not claimedRef.claimed do
			local currentPos = ufo:GetPivot().Position
			local targetPos = GetRandomAreaPosition()
			local duration = math.max((targetPos - currentPos).Magnitude / UFOEventConfig.WanderSpeed, 0.1)
			local startTime = os.clock()

			while eventActive and ufo.Parent and not claimedRef.claimed do
				local alpha = math.clamp((os.clock() - startTime) / duration, 0, 1)
				ufo:PivotTo(CFrame.new(currentPos:Lerp(targetPos, alpha)))
				if alpha >= 1 then
					break
				end
				RunService.Heartbeat:Wait()
			end
		end
	end)
end

------------------------------------------------------------------------
-- Spawn / abduct
------------------------------------------------------------------------

local SpawnUFO

local function RemoveUFO(ufo: Model)
	for i, entry in activeUFOs do
		if entry.Model == ufo then
			entry.Connection:Disconnect()
			table.remove(activeUFOs, i)
			break
		end
	end
	ufo:Destroy()
end

local function GrantReward(player: Player, reward: number)
	if not player.Parent then
		return
	end
	DataManager.Add(player, "Power", reward)
	ClaimShowcase.Power(player, reward)
	Notify.Send(player, "success", `Abducted! +{NumberFormat.Format(reward)} Power`)
end

local function OnBeamTouched(ufo: Model, hit: BasePart, claimedRef: ClaimedRef)
	if claimedRef.claimed then
		return
	end

	local character = hit.Parent
	local player = character and Players:GetPlayerFromCharacter(character)
	-- Mid-throw the player is held still for their own cutscene.
	if not player or abductingPlayers[player] or ThrowService.IsMidThrow(player) then
		return
	end

	local lastUse = lastAbductionTime[player]
	if lastUse and os.clock() - lastUse < UFOEventConfig.CooldownSeconds then
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	local suckedPosition = ufo:FindFirstChild("PlayerSuckedPosition") :: BasePart?
	if not suckedPosition then
		warn("UFOEvent: UFO is missing PlayerSuckedPosition - skipping abduction")
		return
	end
	local suckedWorldPosition = suckedPosition.Position

	claimedRef.claimed = true
	abductingPlayers[player] = true

	local reward = UFOEventConfig.GetPowerReward(TrainingService.GetBasePowerPerSecond(player))

	Net:RemoteEvent(RemoteConfig.Events.AbductionStarted.Name):FireClient(player, suckedWorldPosition)

	-- Reward lands the moment the character reaches the top of the beam, so
	-- the Power popup and VFX play while they're held inside the ship.
	task.delay(UFOEventConfig.CharacterMovingUpDuration, function()
		if not player.Parent then
			return
		end
		GrantReward(player, reward)
		PlayRewardVfx(suckedWorldPosition)
	end)

	-- The ship stays (claimed, so unusable by anyone else) for the whole
	-- sequence and only despawns once the player is back on the ground.
	task.delay(UFOEventConfig.TotalSequenceDuration, function()
		RemoveUFO(ufo)
		if eventActive then
			SpawnUFO()
		end

		abductingPlayers[player] = nil
		-- Cooldown counts from landing, not from the touch, so there's always
		-- a full CooldownSeconds of protection right after coming down.
		lastAbductionTime[player] = os.clock()
	end)
end

SpawnUFO = function()
	if not eventFolder or not areaPart then
		return
	end

	local ufo = UFO_TEMPLATE:Clone()
	ufo:PivotTo(CFrame.new(GetRandomSpawnPosition()))
	ufo.Parent = eventFolder

	local beam = ufo:FindFirstChild("Parts")
		and ufo.Parts:FindFirstChild("Model")
		and ufo.Parts.Model:FindFirstChild("Beam") :: BasePart?
	if not beam then
		warn("UFOEvent: UFO template is missing Parts.Model.Beam - skipping UFO")
		ufo:Destroy()
		return
	end

	StartBeamFlash(beam)

	local claimedRef: ClaimedRef = { claimed = false }
	local connection = beam.Touched:Connect(function(hit)
		OnBeamTouched(ufo, hit, claimedRef)
	end)
	WanderUFO(ufo, claimedRef)

	table.insert(activeUFOs, { Model = ufo, Connection = connection, ClaimedRef = claimedRef })
end

------------------------------------------------------------------------
-- EventsService lifecycle
------------------------------------------------------------------------

function UFOEvent.StartEvent(eventData)
	if eventActive then
		return
	end

	local eventAreas = Workspace.Functional:FindFirstChild("EventAreas")
	areaPart = eventAreas and eventAreas:FindFirstChild(UFOEventConfig.AREA_PART_NAME) :: BasePart?
	if not areaPart then
		warn(`UFOEvent: Workspace.Functional.EventAreas.{UFOEventConfig.AREA_PART_NAME} is missing - no UFOs will spawn`)
		return
	end

	eventActive = true
	eventFolder = eventData.Folder

	for _ = 1, UFOEventConfig.MaxConcurrentUFOs do
		SpawnUFO()
	end
end

function UFOEvent.UpdateEvent(_secondsLeft: number) end

-- In-flight abductions are left to finish: the client already holds its
-- target position, and the pending reward doesn't need the ship to exist.
function UFOEvent.StopEvent()
	if not eventActive then
		return
	end
	eventActive = false

	for _, entry in activeUFOs do
		entry.Connection:Disconnect()
	end
	table.clear(activeUFOs)
	eventFolder = nil
	areaPart = nil
end

function UFOEvent.Start(Services)
	DataManager = Services.Manager
	ThrowService = Services.ThrowService
	TrainingService = Services.TrainingService

	Players.PlayerRemoving:Connect(function(player)
		lastAbductionTime[player] = nil
		abductingPlayers[player] = nil
	end)
end

return UFOEvent
