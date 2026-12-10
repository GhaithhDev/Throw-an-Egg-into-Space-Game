--[[
	TreadmillService

	Owns three things:
	  1. RequestTreadmillUpgrade: validates ownership + level cap + Cash cost,
	     increments PlayerData.TreadmillLevel (client reacts via the synced
	     NumberValue - no response remote needed). Also registers the next
	     level's cost with AffordabilityService, which fires the "You can now
	     upgrade your treadmill!" toast and drives the "!" over the sign.
	  2. Proximity lock: when a plot owner's character overlaps their current
	     TreadmillLevel model's own bounding box at the TreadmillCFrame
	     marker, they're teleported on top and held there (position
	     re-anchored every Heartbeat) until they jump, gaining
	     TreadmillConfig.Levels[TreadmillLevel].SpeedPerSecond into
	     PlayerData.Speed every SPEED_TICK_INTERVAL while locked.
	  3. WalkSpeed: independent of standing on a treadmill, every character's
	     Humanoid.WalkSpeed always reflects PlayerData.Speed via
	     WalkSpeedConfig.ComputeWalkSpeed, applied on CharacterAdded and
	     re-applied whenever Speed changes - scaled down while they're escaping
	     with an egg, by the egg's own area (CarrySpeedConfig). This service is
	     the only writer of a player's WalkSpeed, so anything that changes what
	     they're carrying calls ApplySpeed rather than touching the Humanoid.
	  4. x2 boost: RequestX2Boost (fired by X2TreadmillController's tap button)
	     doubles the per-tick gain for TreadmillConfig.X2Boost.DURATION and
	     speeds up the run animation to match. Lock state and boost state are
	     mirrored to the client as PlayerData.OnTreadmill / TreadmillX2Active
	     BoolValues - that's what shows/hides the button and the highlight.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")
local SpeedPassService = require(ServerScriptService.Server.Monetization.SpeedPassService)
local ServerBoostService = require(ServerScriptService.Server.Monetization.ServerBoostService)
-- Injected in Start() from Services (see IndexService/PacksService) rather than
-- require()d here - it's only read from TickSpeedGain, which can't run before
-- Start has assigned it.
local TrailsAndAurasService
local AdminService
local SpeedBoostService
local RebirthService
--//Configs
local CarrySpeedConfig = require(ReplicatedStorage.Shared.Configs.CarrySpeedConfig)
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TreadmillConfig = require(ReplicatedStorage.Shared.Configs.TreadmillConfig)
local WalkSpeedConfig = require(ReplicatedStorage.Shared.Configs.WalkSpeedConfig)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Services
local AffordabilityService = require(ServerScriptService.Server.Currency.AffordabilityService)
local AnimationService = require(ServerScriptService.Server.Animation.AnimationService)
-- The carried-egg registry, read straight off AreaEggsService rather than
-- through CarryEggsService: that one requires this service (to ask for a
-- WalkSpeed recompute the moment a carry starts or ends), so requiring it back
-- would close a cycle. AreaEggsService owns the table either way.
local AreaEggsService = require(ServerScriptService.Server.Eggs.AreaEggsService)
local CurrencyService = require(ServerScriptService.Server.Currency.CurrencyService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local KnockbackService = require(ServerScriptService.Server.Combat.KnockbackService)
local MountService = require(ServerScriptService.Server.Mount.MountService)
local PainPointOffersService = require(ServerScriptService.Server.Monetization.PainPointOffersService)
local PlotBaseSpawner = require(ServerScriptService.Server.Plot.PlotBaseSpawner)
local TutorialService = require(ServerScriptService.Server.Tutorial.TutorialService)

local plotSpawns = Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots")
local baseItemsSpawnCFrames = Workspace:WaitForChild("Functional"):WaitForChild("BaseItemsSpawnCFrames")
local treadmillTemplates = ReplicatedStorage.Shared.Assets.BaseModels.Treadmills

local TreadmillService = {}

local lockedPlayers: { [Player]: { anchorCFrame: CFrame } } = {}
local cooldownUntil: { [Player]: number } = {}

local X2Boost = TreadmillConfig.X2Boost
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

local function GetTreadmillMarker(player: Player): BasePart?
	local plotFolder = GetOwnedPlotFolder(player)
	local plotNumber = plotFolder and PlotBaseSpawner.GetPlotNumber(plotFolder)
	local markers = plotNumber and baseItemsSpawnCFrames:FindFirstChild(plotNumber)
	return markers and (markers:FindFirstChild("TreadmillCFrame") :: BasePart?)
end

-- The proximity trigger zone is the treadmill model's own footprint, not a
-- fixed radius - read straight off the ReplicatedStorage template so it
-- automatically matches whatever level the player is currently on.
local function GetTreadmillBoundingSize(level: number): Vector3?
	local template = treadmillTemplates:FindFirstChild(tostring(level))
	if not template then
		return nil
	end
	local _, size = template:GetBoundingBox()
	return size
end

------------------------------------------------------------------------
-- WalkSpeed
------------------------------------------------------------------------

-- How much the eggs they're escaping with slow them, by the area the harshest
-- one came from (CarrySpeedConfig). 1 for empty hands, and for an egg whose
-- area has no entry configured.
--
-- Deliberately the slowest egg rather than the product of all of them: the
-- carry-capacity upgrade is bought to haul more per run, and stacking 0.6 five
-- times would leave a full load unable to outrun any guard. WalkSpeedConfig's
-- curve is tuned around escaping an area's guard while carrying its egg, and
-- that stays true whether you hold one or five.
local function GetCarrySpeedModifier(character: Model): number
	local egg = AreaEggsService.GetSlowestCarried(character)
	if not egg then
		return 1
	end
	return CarrySpeedConfig.GetModifier(egg:GetAttribute("Area"))
end

local function ApplyWalkSpeed(player: Player)
	if lockedPlayers[player] then
		return -- the lock loop owns WalkSpeed (forced to 0) while locked
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end

	-- An admin's Me-tab speed (AdminSelfCommands) replaces the whole figure.
	local walkSpeed = player:GetAttribute("AdminWalkSpeed")
		or WalkSpeedConfig.ComputeWalkSpeed(DataManager.Get(player, "Speed") or 1) * GetCarrySpeedModifier(character)

	-- A stun owns the Humanoid's WalkSpeed until it hands back the snapshot it
	-- took on the first hit, so writing it here would be undone on restore -
	-- and undone to the speed from *before* the egg changed hands, leaving
	-- someone who picked up or lost an egg mid-ragdoll on the wrong speed.
	-- Correcting the snapshot is what actually sticks.
	if KnockbackService.IsStunned(character) then
		KnockbackService.UpdateStunnedWalkSpeed(character, walkSpeed)
		return
	end

	humanoid.WalkSpeed = walkSpeed
end

function TreadmillService.ApplySpeed(player: Player)
	ApplyWalkSpeed(player)
end

local function SetupPlayer(player: Player)
	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end

	-- Create both BoolValues up front so X2TreadmillController's WaitForChild
	-- resolves before the player can possibly lock on.
	DataManager.SyncToClient(player, X2Boost.ON_TREADMILL_VALUE, false)
	DataManager.SyncToClient(player, X2Boost.X2_ACTIVE_VALUE, false)

	local function OnCharacterAdded(character: Model)
		-- A lock belongs to the character that was standing on the treadmill.
		-- Dying while locked leaves it behind, and CheckProximity skips anyone
		-- already in lockedPlayers - so without this the new character can
		-- never lock on again, and never runs.
		lockedPlayers[player] = nil
		TreadmillService.ClearX2Boost(player)
		DataManager.SyncToClient(player, X2Boost.ON_TREADMILL_VALUE, false)

		local humanoid = character:WaitForChild("Humanoid") :: Humanoid
		ApplyWalkSpeed(player)

		-- Warm up the run-in-place track once per spawn (loads it and caches
		-- it on every client, same idiom EggGuardsService uses for its own
		-- mode animations) so LockPlayer's later Resume has no load hitch.
		AnimationService.Play(character, TreadmillConfig.PLAYER_RUN_ANIMATION_NAME, true, Enum.AnimationPriority.Action)
		AnimationService.Stop(character, TreadmillConfig.PLAYER_RUN_ANIMATION_NAME)

		humanoid.StateChanged:Connect(function(_, newState)
			if newState == Enum.HumanoidStateType.Jumping and lockedPlayers[player] then
				TreadmillService.ReleaseLock(player)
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

local function GetRunAnimationSpeed(player: Player): number
	local level = DataManager.Get(player, "TreadmillLevel") or 1
	local levelConfig = TreadmillConfig.Levels[level]
	return (levelConfig and levelConfig.AnimationSpeed) or 1
end

function TreadmillService.GetX2Multiplier(player: Player): number
	local until_ = x2BoostUntil[player]
	return (until_ and os.clock() < until_) and X2Boost.MULTIPLIER or 1
end

-- Shared tail of EndX2Boost/ClearX2Boost: forget the boost, open the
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

-- Natural expiry: the player is (normally) still locked, so the run cycle
-- drops back to the level's own speed.
local function EndX2Boost(player: Player)
	if not StopX2Boost(player) then
		return
	end
	local character = player.Character
	if character and lockedPlayers[player] then
		AnimationService.AdjustSpeed(character, TreadmillConfig.PLAYER_RUN_ANIMATION_NAME, GetRunAnimationSpeed(player))
	end
end

-- Release / respawn / leave: the track is being stopped (or is gone) anyway,
-- so only the bookkeeping matters.
function TreadmillService.ClearX2Boost(player: Player)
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
	AnimationService.AdjustSpeed(
		character,
		TreadmillConfig.PLAYER_RUN_ANIMATION_NAME,
		GetRunAnimationSpeed(player) * X2Boost.MULTIPLIER
	)

	task.delay(X2Boost.DURATION, function()
		if x2BoostToken[player] == token then
			EndX2Boost(player)
		end
	end)
end

------------------------------------------------------------------------
-- Lock / release
------------------------------------------------------------------------

function TreadmillService.IsLocked(player: Player): boolean
	return lockedPlayers[player] ~= nil
end

function TreadmillService.ReleaseLock(player: Player)
	local lock = lockedPlayers[player]
	if not lock then
		return
	end
	lockedPlayers[player] = nil
	cooldownUntil[player] = os.clock() + TreadmillConfig.RELEASE_COOLDOWN
	TreadmillService.ClearX2Boost(player)
	DataManager.SyncToClient(player, X2Boost.ON_TREADMILL_VALUE, false)
	ApplyWalkSpeed(player)

	local character = player.Character
	if character then
		local root = character.PrimaryPart
		if root then
			root:SetNetworkOwner(player)
		end
		AnimationService.Stop(character, TreadmillConfig.PLAYER_RUN_ANIMATION_NAME)
	end
end

local function LockPlayer(player: Player, marker: BasePart)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local rootPart = character and (character:FindFirstChild("HumanoidRootPart") :: BasePart?)
	if not humanoid or not rootPart or humanoid.Health <= 0 then
		return
	end

	MountService.Dismount(player)
	rootPart:SetNetworkOwner()
	humanoid.WalkSpeed = 0
	rootPart.AssemblyLinearVelocity = Vector3.zero
	rootPart.AssemblyAngularVelocity = Vector3.zero
	local anchorCFrame = marker.CFrame * CFrame.new(0, TreadmillConfig.STAND_HEIGHT_OFFSET, 0) * CFrame.Angles(0, math.rad(180), 0)
	character:PivotTo(anchorCFrame)
	lockedPlayers[player] = { anchorCFrame = anchorCFrame }
	DataManager.SyncToClient(player, X2Boost.ON_TREADMILL_VALUE, true)
	TutorialService.CompleteSection(player, "Treadmill")

	AnimationService.Resume(character, TreadmillConfig.PLAYER_RUN_ANIMATION_NAME, 0, 1, GetRunAnimationSpeed(player))
end

------------------------------------------------------------------------
-- Loops
------------------------------------------------------------------------

local proximityOverlapParams = OverlapParams.new()
proximityOverlapParams.FilterType = Enum.RaycastFilterType.Include

local function CheckProximity()
	for _, player in Players:GetPlayers() do
		if lockedPlayers[player] then
			continue
		end
		if (cooldownUntil[player] or 0) > os.clock() then
			continue
		end
		

		local character = player.Character
		local marker = character and GetTreadmillMarker(player)
		if not character or not marker then
			continue
		end

		local level = DataManager.Get(player, "TreadmillLevel") or 1
		local boundingSize = GetTreadmillBoundingSize(level)
		if not boundingSize then
			continue
		end

		proximityOverlapParams.FilterDescendantsInstances = { character }
		local overlappingParts = Workspace:GetPartBoundsInBox(marker.CFrame, boundingSize, proximityOverlapParams)
		if #overlappingParts > 0 then
			LockPlayer(player, marker)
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
			lockedPlayers[player] = nil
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

-- Speed/s the player's treadmill gives with its permanent multipliers only
-- (level, Speed Pass, trail, aura, rebirths) - what progress-scaled rewards and Speed
-- packs are sized from (PlayerProgress). The timed boosts TickSpeedGain adds
-- on top are left out so a reward doesn't swing with a 10-minute boost.
function TreadmillService.GetBaseSpeedPerSecond(player: Player): number
	local level = DataManager.Get(player, "TreadmillLevel") or 1
	local levelConfig = TreadmillConfig.Levels[level]
	if not levelConfig then
		return 0
	end
	return levelConfig.SpeedPerSecond
		* SpeedPassService.GetMultiplierForPlayer(player)
		* TrailsAndAurasService.GetSpeedMultiplier(player)
		* RebirthService.GetSpeedMultiplier(player)
end

local function TickSpeedGain()
	for player in lockedPlayers do
		local amount = TreadmillService.GetBaseSpeedPerSecond(player)
			* SpeedBoostService.GetMultiplierForPlayer(player)
			* ServerBoostService.GetMultiplier()
			* AdminService.GetXpMultiplier()
			* TreadmillService.GetX2Multiplier(player)
		if amount > 0 then
			DataManager.Add(player, "Speed", amount)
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

	local currentLevel = DataManager.Get(player, "TreadmillLevel") or 1
	if currentLevel >= TreadmillConfig.MAX_LEVEL then
		return
	end

	local nextLevel = currentLevel + 1
	local levelConfig = TreadmillConfig.Levels[nextLevel]
	if not levelConfig or not levelConfig.UpgradeCost then
		return
	end

	if not CurrencyService.TrySpend(player, BigNumber.New(levelConfig.UpgradeCost)) then
		Notify.Send(player, "error", "Not Enough Money")
		PainPointOffersService.OfferCash(player, levelConfig.UpgradeCost)
		return
	end
	
	Notify.Send(player, "success", "Successfully upgraded your treadmill!")
	DataManager.Set(player, "TreadmillLevel", nextLevel)
	AffordabilityService.Refresh(player, "TreadmillUpgrade")
end

-- The next level and its cost, for the "Treadmill Upgrade!" cue - none at
-- MAX_LEVEL so the "!" goes away for good.
local function GetNextUpgrade(player: Player): { AffordabilityService.Candidate }
	local currentLevel = DataManager.Get(player, "TreadmillLevel") or 1
	local nextLevel = currentLevel + 1
	local levelConfig = TreadmillConfig.Levels[nextLevel]
	if currentLevel >= TreadmillConfig.MAX_LEVEL or not (levelConfig and levelConfig.UpgradeCost) then
		return {}
	end
	return { { Id = tostring(nextLevel), Cost = levelConfig.UpgradeCost } }
end

function TreadmillService.Start(Services)

	SpeedPassService = Services.SpeedPassService
	ServerBoostService = Services.ServerBoostService
	TrailsAndAurasService = Services.TrailsAndAurasService
	AdminService = Services.AdminService
	SpeedBoostService = Services.SpeedBoostService
	RebirthService = Services.RebirthService


	for _, player in Players:GetPlayers() do
		task.spawn(SetupPlayer, player)
	end
	Players.PlayerAdded:Connect(SetupPlayer)
	Players.PlayerRemoving:Connect(function(player)
		lockedPlayers[player] = nil
		cooldownUntil[player] = nil
		x2BoostUntil[player] = nil
		x2NextAllowedAt[player] = nil
		x2BoostToken[player] = nil
	end)

	Net:Connect(RemoteConfig.Treadmill.RequestUpgrade.Name, OnRequestUpgrade)
	Net:Connect(RemoteConfig.Treadmill.RequestX2Boost.Name, OnRequestX2Boost)
	AffordabilityService.Register("TreadmillUpgrade", GetNextUpgrade)

	RunService.Heartbeat:Connect(Update)
	task.spawn(function()
		while true do
			task.wait(TreadmillConfig.SPEED_TICK_INTERVAL)
			TickSpeedGain()
		end
	end)
end

return TreadmillService
