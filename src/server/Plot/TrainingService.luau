--[[
	TrainingService

	Owns four things:
	  1. RequestTrainingUpgrade: validates ownership + level cap + Cash cost,
	     increments PlayerData.TrainingLevel (client reacts via the synced
	     NumberValue - no response remote needed). Also registers the next
	     level's cost with AffordabilityService, which fires the "You can now
	     upgrade your barbell!" toast and drives the "!" over the sign.
	  2. Proximity lock: when a plot owner's root comes within
	     TrainingConfig.TRIGGER_RADIUS of their TrainingCFrame marker (the
	     dashed ring the client draws round the rack), their screen closes
	     behind a circle transition (TrainingConfig.TRANSITION) and, once it's
	     covered, they're stood in front of it facing it
	     (TrainingConfig.STAND_OFFSET), empty-handed but for the rack's barbell
	     (HeldBarbell), and held there (position re-anchored every Heartbeat)
	     until they jump or press Leave (RequestLeave) - both step off behind
	     the same transition - or take out a tool (at once),
	     gaining TrainingConfig.Levels[TrainingLevel].PowerPerSecond into
	     PlayerData.Power every POWER_TICK_INTERVAL while locked. Power is
	     how high they can throw the egg (ThrowConfig.GetHeight). The curl
	     itself is the client's (TrainingCurlController plays the animation,
	     which replicates).
	  3. WalkSpeed: every character walks at the constant
	     WalkSpeedConfig.WALK_SPEED (or an admin's AdminWalkSpeed), applied on
	     CharacterAdded and re-applied after a barbell lock
	     (ApplyWalkSpeed, also called by the admin Me tab). This is the only
	     server writer of a player's WalkSpeed.
	  4. x2 boost: RequestX2Boost (fired by X2TrainingController's tap button)
	     doubles the per-tick gain for TrainingConfig.X2Boost.DURATION (the
	     client doubles its curling speed to match). Lock state and boost state are
	     mirrored to the client as PlayerData.OnTraining / TrainingX2Active
	     BoolValues - that's what shows/hides the button and the highlight.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)
local PowerPassService = require(ServerScriptService.Server.Monetization.PowerPassService)
local ServerBoostService = require(ServerScriptService.Server.Monetization.ServerBoostService)
-- Injected in Start() from Services (see IndexService/PacksService) rather than
-- require()d here - it's only read from TickPowerGain, which can't run before
-- Start has assigned it.
local TrailsAndAurasService
local AdminService
local PowerBoostService
local RebirthService
--//Configs
local BoostPassesConfig = require(ReplicatedStorage.Shared.Configs.BoostPassesConfig)
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)
local WalkSpeedConfig = require(ReplicatedStorage.Shared.Configs.WalkSpeedConfig)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Services
local AffordabilityService = require(ServerScriptService.Server.Currency.AffordabilityService)
local CurrencyService = require(ServerScriptService.Server.Currency.CurrencyService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local HeldBarbell = require(ServerScriptService.Server.Plot.HeldBarbell)
local MountService = require(ServerScriptService.Server.Mount.MountService)
local PainPointOffersService = require(ServerScriptService.Server.Monetization.PainPointOffersService)
local PlotBaseSpawner = require(ServerScriptService.Server.Plot.PlotBaseSpawner)
local TutorialService = require(ServerScriptService.Server.Tutorial.TutorialService)

local plotSpawns = Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots")
local baseItemsSpawnCFrames = Workspace:WaitForChild("Functional"):WaitForChild("BaseItemsSpawnCFrames")

local ThrowService -- injected in Start (it takes TrainingService itself)

local TrainingService = {}

-- toolWatch: taking out a tool (the hotbar) steps off, hands being full.
type Lock = { anchorCFrame: CFrame, toolWatch: RBXScriptConnection }

local lockedPlayers: { [Player]: Lock } = {}
-- Players whose screen is closing before they step on or off the barbell, so
-- the proximity check and a spammed Leave or jump don't start another.
local transitioning: { [Player]: true } = {}
local cooldownUntil: { [Player]: number } = {}

local X2Boost = TrainingConfig.X2Boost
local x2BoostUntil: { [Player]: number } = {} -- os.clock() the running boost expires at
local x2NextAllowedAt: { [Player]: number } = {} -- earliest os.clock() a new boost may start
-- Bumped on every start/clear so a task.delay from an earlier boost can't end
-- a later one (jump off + re-lock + re-press inside one DURATION).
local x2BoostToken: { [Player]: number } = {}

-- Same "scan plotSpawns for my Owner attribute" idiom PlotAssignment.ReleasePlot
-- uses - no getter is exported from PlotAssignment to reuse directly.
local function GetOwnedPlotFolder(player: Player): Instance?
	for _, plotFolder in plotSpawns:GetChildren() do
		if plotFolder:GetAttribute(PlotConfig.OWNER_ATTRIBUTE) == player.UserId then
			return plotFolder
		end
	end
	return nil
end

local function GetTrainingMarker(player: Player): BasePart?
	local plotFolder = GetOwnedPlotFolder(player)
	local plotNumber = plotFolder and PlotBaseSpawner.GetPlotNumber(plotFolder)
	local markers = plotNumber and baseItemsSpawnCFrames:FindFirstChild(plotNumber)
	return markers and (markers:FindFirstChild("TrainingCFrame") :: BasePart?)
end

------------------------------------------------------------------------
-- WalkSpeed
------------------------------------------------------------------------

function TrainingService.ApplyWalkSpeed(player: Player)
	if lockedPlayers[player] then
		return -- the lock loop owns WalkSpeed (forced to 0) while locked
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end

	-- An admin's Me-tab speed (AdminSelfCommands) replaces the constant.
	humanoid.WalkSpeed = player:GetAttribute("AdminWalkSpeed") or WalkSpeedConfig.WALK_SPEED
end

local function SetupPlayer(player: Player)
	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end

	-- Create both BoolValues up front so X2TrainingController's WaitForChild
	-- resolves before the player can possibly lock on.
	DataManager.SyncToClient(player, X2Boost.ON_TRAINING_VALUE, false)
	DataManager.SyncToClient(player, X2Boost.X2_ACTIVE_VALUE, false)

	local function OnCharacterAdded(character: Model)
		-- A lock belongs to the character that was standing on the barbell.
		-- Dying while locked leaves it behind, and CheckProximity skips anyone
		-- already in lockedPlayers - so without this the new character can
		-- never lock on again. Released properly, so the tutorial's Leave step
		-- counts it too.
		TrainingService.ReleaseLock(player)
		TrainingService.ClearX2Boost(player)
		DataManager.SyncToClient(player, X2Boost.ON_TRAINING_VALUE, false)

		local humanoid = character:WaitForChild("Humanoid") :: Humanoid
		TrainingService.ApplyWalkSpeed(player)

		humanoid.StateChanged:Connect(function(_, newState)
			if newState == Enum.HumanoidStateType.Jumping and lockedPlayers[player] then
				TrainingService.Leave(player)
			end
		end)
	end

	if player.Character then
		OnCharacterAdded(player.Character)
	end
	player.CharacterAdded:Connect(OnCharacterAdded)
end

------------------------------------------------------------------------
-- x2 boost
------------------------------------------------------------------------

function TrainingService.GetX2Multiplier(player: Player): number
	local until_ = x2BoostUntil[player]
	return (until_ and os.clock() < until_) and X2Boost.MULTIPLIER or 1
end

-- Forget the boost, open the
-- reappear window and tell the client. Returns false if nothing was running.
local function StopX2Boost(player: Player): boolean
	if not x2BoostUntil[player] then
		return false
	end
	x2BoostUntil[player] = nil
	x2BoostToken[player] = (x2BoostToken[player] or 0) + 1
	x2NextAllowedAt[player] = os.clock() + X2Boost.REAPPEAR_DELAY - X2Boost.SERVER_COOLDOWN_TOLERANCE
	DataManager.SyncToClient(player, X2Boost.X2_ACTIVE_VALUE, false)
	return true
end

-- Natural expiry, or release / respawn / leave.
function TrainingService.ClearX2Boost(player: Player)
	StopX2Boost(player)
end

local function OnRequestX2Boost(player: Player)
	local character = player.Character
	if not character or not lockedPlayers[player] then
		return
	end
	if x2BoostUntil[player] then
		return -- already boosted; the button is hidden client-side, so this is a race or spam
	end
	if os.clock() < (x2NextAllowedAt[player] or 0) then
		return -- inside the reappear window the client is meant to be waiting out
	end

	local token = (x2BoostToken[player] or 0) + 1
	x2BoostToken[player] = token
	x2BoostUntil[player] = os.clock() + X2Boost.DURATION
	DataManager.SyncToClient(player, X2Boost.X2_ACTIVE_VALUE, true)

	task.delay(X2Boost.DURATION, function()
		if x2BoostToken[player] == token then
			TrainingService.ClearX2Boost(player)
		end
	end)
end

------------------------------------------------------------------------
-- Lock / release
------------------------------------------------------------------------

function TrainingService.IsLocked(player: Player): boolean
	return lockedPlayers[player] ~= nil
end

-- Whether `player`'s screen is closing to step on or off the barbell; a throw
-- started now would be covered by the circle (ThrowService refuses it).
function TrainingService.IsTransitioning(player: Player): boolean
	return transitioning[player] == true
end

function TrainingService.ReleaseLock(player: Player)
	local lock = lockedPlayers[player]
	if not lock then
		return
	end
	lockedPlayers[player] = nil
	lock.toolWatch:Disconnect()
	HeldBarbell.Drop(player)
	cooldownUntil[player] = os.clock() + TrainingConfig.RELEASE_COOLDOWN
	TrainingService.ClearX2Boost(player)
	DataManager.SyncToClient(player, X2Boost.ON_TRAINING_VALUE, false)
	TrainingService.ApplyWalkSpeed(player)

	local character = player.Character
	local root = character and character.PrimaryPart
	if root then
		root:SetNetworkOwner(player)
	end
	TutorialService.CompleteSection(player, "Leave")
end

-- Where a training player stands: STAND_OFFSET from the rack's marker,
-- facing it (flat), so they curl at the rack.
local function GetStandCFrame(marker: BasePart): CFrame
	local position = marker.CFrame:PointToWorldSpace(TrainingConfig.STAND_OFFSET)
	local target = Vector3.new(marker.Position.X, position.Y, marker.Position.Z)
	if (target - position).Magnitude < 1e-3 then
		return CFrame.new(position) * marker.CFrame.Rotation
	end
	return CFrame.lookAt(position, target)
end

-- Closes `player`'s screen behind the circle transition and runs `covered`
-- once it's black (the server's wait stands in for the client's grow; the
-- hold leaves room for the change to replicate before it opens again).
local function BehindTransition(player: Player, covered: () -> ())
	local transition = TrainingConfig.TRANSITION
	transitioning[player] = true
	Net:RemoteEvent(RemoteConfig.UIEffects.CircleTransition.Name):FireClient(player, transition.TIME, transition.HOLD)
	task.delay(transition.TIME, function()
		transitioning[player] = nil
		if player.Parent == Players then
			covered()
		end
	end)
end

-- Steps `player` off the barbell behind the transition (Leave, a jump). A
-- lock that's already gone or been replaced by the time it's covered is left alone.
function TrainingService.Leave(player: Player)
	local lock = lockedPlayers[player]
	if not lock or transitioning[player] then
		return
	end
	BehindTransition(player, function()
		if lockedPlayers[player] == lock then
			TrainingService.ReleaseLock(player)
		end
	end)
end

local function LockPlayer(player: Player, marker: BasePart)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local rootPart = character and (character:FindFirstChild("HumanoidRootPart") :: BasePart?)
	if not humanoid or not rootPart or humanoid.Health <= 0 then
		return
	end

	MountService.Dismount(player)
	humanoid:UnequipTools()
	rootPart:SetNetworkOwner()
	humanoid.WalkSpeed = 0
	rootPart.AssemblyLinearVelocity = Vector3.zero
	rootPart.AssemblyAngularVelocity = Vector3.zero
	local anchorCFrame = GetStandCFrame(marker)
	character:PivotTo(anchorCFrame)
	lockedPlayers[player] = {
		anchorCFrame = anchorCFrame,
		toolWatch = character.ChildAdded:Connect(function(child)
			if child:IsA("Tool") then
				TrainingService.ReleaseLock(player)
			end
		end),
	}
	HeldBarbell.Hold(player, DataManager.Get(player, "TrainingLevel") or 1)
	DataManager.SyncToClient(player, X2Boost.ON_TRAINING_VALUE, true)
	TutorialService.CompleteSection(player, "Train")
end

-- Puts `player` on the barbell behind the transition. Whatever changed while
-- the screen closed (died, respawned, started a throw, lost the plot) is
-- rechecked once it's covered.
local function EnterTraining(player: Player)
	local character = player.Character
	BehindTransition(player, function()
		if player.Character ~= character or lockedPlayers[player] or ThrowService.IsMidThrow(player) then
			return
		end
		local marker = GetTrainingMarker(player)
		if marker then
			LockPlayer(player, marker)
		end
	end)
end

------------------------------------------------------------------------
-- Loops
------------------------------------------------------------------------

local function CheckProximity()
	for _, player in Players:GetPlayers() do
		if lockedPlayers[player] or transitioning[player] then
			continue
		end
		if (cooldownUntil[player] or 0) > os.clock() or ThrowService.IsMidThrow(player) then
			continue
		end

		local character = player.Character
		local marker = character and GetTrainingMarker(player)
		if not character or not marker then
			continue
		end

		local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if rootPart and TrainingConfig.IsInTriggerRange(marker.Position, rootPart.Position) then
			EnterTraining(player)
		end
	end
end

-- Corrects horizontal drift back toward the anchor every frame - one shared
-- loop over a tracked set, not per-player connections, matching
-- CurrencyService.Tick's shape. Deliberately leaves Y alone (and never
-- touches AssemblyLinearVelocity): pinning the full CFrame every Heartbeat
-- fights the Humanoid's own ground/jump detection, since re-placing them at a
-- fixed height every frame reads as "always landing" and a real jump's
-- upward velocity gets erased before Jumping ever has a chance to fire -
-- leaving Y free lets gravity and jumping work exactly as normal.
local function HoldLockedPlayers()
	for player, lock in lockedPlayers do
		local character = player.Character
		local rootPart = character and (character:FindFirstChild("HumanoidRootPart") :: BasePart?)
		if not rootPart then
			TrainingService.ReleaseLock(player)
			continue
		end

		local position = rootPart.Position
		local horizontalOffset = Vector3.new(position.X - lock.anchorCFrame.Position.X, 0, position.Z - lock.anchorCFrame.Position.Z)
		if horizontalOffset.Magnitude > 0.05 then
			character:PivotTo(lock.anchorCFrame)
		end
	end
end


local function Update(deltaTime: number)
	HoldLockedPlayers()

	CheckProximity()
end

-- Power/s the player's barbell gives with its permanent multipliers only
-- (level, 2x Power pass, Power Pass, trail, aura, rebirths) - what progress-scaled rewards and Power
-- packs are sized from (PlayerProgress). The timed boosts TickPowerGain adds
-- on top are left out so a reward doesn't swing with a 10-minute boost.
function TrainingService.GetBasePowerPerSecond(player: Player): number
	local level = DataManager.Get(player, "TrainingLevel") or 1
	local levelConfig = TrainingConfig.Levels[level]
	if not levelConfig then
		return 0
	end
	local power2x = BoostPassesConfig.Power2x
	local passMultiplier = if MonetizationService.OwnsPass(player, "Boosts", power2x.PassId) then power2x.Multiplier else 1
	return levelConfig.PowerPerSecond
		* passMultiplier
		* PowerPassService.GetMultiplierForPlayer(player)
		* TrailsAndAurasService.GetPowerMultiplier(player)
		* RebirthService.GetPowerMultiplier(player)
end

local function TickPowerGain()
	for player in lockedPlayers do
		local amount = TrainingService.GetBasePowerPerSecond(player)
			* PowerBoostService.GetMultiplierForPlayer(player)
			* ServerBoostService.GetMultiplier()
			* AdminService.GetXpMultiplier()
			* TrainingService.GetX2Multiplier(player)
		if amount > 0 then
			DataManager.Add(player, "Power", amount)
		end
	end
end

------------------------------------------------------------------------
-- Upgrade remote
------------------------------------------------------------------------

local function OnRequestUpgrade(player: Player)
	local plotFolder = GetOwnedPlotFolder(player)
	if not plotFolder then
		return
	end

	local currentLevel = DataManager.Get(player, "TrainingLevel") or 1
	if currentLevel >= TrainingConfig.MAX_LEVEL then
		return
	end

	local nextLevel = currentLevel + 1
	local levelConfig = TrainingConfig.Levels[nextLevel]
	if not levelConfig or not levelConfig.UpgradeCost then
		return
	end

	if not CurrencyService.TrySpend(player, BigNumber.New(levelConfig.UpgradeCost)) then
		Notify.Send(player, "error", "Not Enough Money")
		PainPointOffersService.OfferCash(player, levelConfig.UpgradeCost)
		return
	end
	
	Notify.Send(player, "success", "Successfully upgraded your barbell!")
	DataManager.Set(player, "TrainingLevel", nextLevel)
	if lockedPlayers[player] then
		HeldBarbell.Hold(player, nextLevel)
	end
	AffordabilityService.Refresh(player, "TrainingUpgrade")
end

-- The next level and its cost, for the "Barbell Upgrade!" cue - none at
-- MAX_LEVEL so the "!" goes away for good.
local function GetNextUpgrade(player: Player): { AffordabilityService.Candidate }
	local currentLevel = DataManager.Get(player, "TrainingLevel") or 1
	local nextLevel = currentLevel + 1
	local levelConfig = TrainingConfig.Levels[nextLevel]
	if currentLevel >= TrainingConfig.MAX_LEVEL or not (levelConfig and levelConfig.UpgradeCost) then
		return {}
	end
	return { { Id = tostring(nextLevel), Cost = levelConfig.UpgradeCost } }
end

function TrainingService.Start(Services)

	PowerPassService = Services.PowerPassService
	ServerBoostService = Services.ServerBoostService
	TrailsAndAurasService = Services.TrailsAndAurasService
	AdminService = Services.AdminService
	PowerBoostService = Services.PowerBoostService
	RebirthService = Services.RebirthService
	ThrowService = Services.ThrowService


	for _, player in Players:GetPlayers() do
		task.spawn(SetupPlayer, player)
	end
	Players.PlayerAdded:Connect(SetupPlayer)
	Players.PlayerRemoving:Connect(function(player)
		local lock = lockedPlayers[player]
		if lock then
			lock.toolWatch:Disconnect()
			lockedPlayers[player] = nil
		end
		cooldownUntil[player] = nil
		transitioning[player] = nil
		x2BoostUntil[player] = nil
		x2NextAllowedAt[player] = nil
		x2BoostToken[player] = nil
	end)

	Net:Connect(RemoteConfig.Training.RequestUpgrade.Name, OnRequestUpgrade)
	Net:Connect(RemoteConfig.Training.RequestX2Boost.Name, OnRequestX2Boost)
	Net:Connect(RemoteConfig.Training.RequestLeave.Name, TrainingService.Leave)
	AffordabilityService.Register("TrainingUpgrade", GetNextUpgrade)

	RunService.Heartbeat:Connect(Update)
	task.spawn(function()
		while true do
			task.wait(TrainingConfig.POWER_TICK_INTERVAL)
			TickPowerGain()
		end
	end)
end

return TrainingService
