--[[
	EggGuardsService

	Spawns one guard per Workspace.Functional.EggGuardsSpawnPositions part and
	runs a simple 6-state behavior on top of PathfindingAgent:

	  Idle             -> arrived back at the spawn position; sleeping.
	  WakingUp         -> just spotted an intruder/dropped egg from Idle;
	                      stands still playing a one-shot wake-up animation
	                      before it actually starts moving.
	  Chasing          -> some alive player is carrying an egg from this
	                      guard's area, wherever they are on the map; chase
	                      the closest one, and drop the chase the instant they
	                      no longer carry one (the leash in moveChasingGuard).
	                      Everyone else is ignored.
	  RetrievingEgg    -> no intruder, but a dropped egg is currently sitting
	                      inside this guard's own territory (judged by live
	                      position against the same floor part, not the egg's
	                      origin Area attribute); walk to it and pick it up.
	  ReturningToSpawn -> nothing to chase or retrieve (or already carrying a
	                      retrieved egg home); walk back to the spawn position.
	  Frozen           -> the FreezeGuards dev product (FreezeAll below): held
	                      dead still under an ice crystal for FREEZE_DURATION,
	                      then handed back to whatever mode it was in. Not a
	                      decision think() can make - only FreezeAll enters it
	                      and only thawGuard leaves it.

	"Territory" is a real place, not a label: the workspace.Functional
	.SpawnEggFloors part named after the guard's Area attribute - that area's
	walkable ground - judged in XZ with a height cap
	(AreaEggsService.IsPositionInArea). It decides which dropped
	eggs a guard retrieves; chasing isn't bounded by it.

	Each mode has its own animation (state.animations, built per-guard at
	spawn as "<GuardName>Sleep"/"Wakeup"/"Run"/"Walk" - RetrievingEgg reuses
	the Walk clip); setMode swaps between them on every transition. A guard
	only passes through WakingUp coming from Idle - one already moving
	(ReturningToSpawn) that re-spots an intruder or a retrievable egg jumps
	straight to Chasing/RetrievingEgg since it's already awake.

	Catching an intruder force-drops every egg they're carrying, wherever
	they came from (CarryEggsService.ForceDropEggs), briefly stuns/knocks them
	back, and puts them on this guard's CATCH_COOLDOWN so they aren't
	re-acquired the frame they hit the ground. The chase ends when the target
	no longer carries one of this area's eggs - dropped, caught, or banked at
	the Bases border by ZoneTrackerService. Any egg (voluntarily dropped or
	force-dropped by a catch) that lands back inside the guard's own
	territory gets picked up on a later think() and carried home - restocked
	into the exact nest slot it originally came from via a "NestSlotIndex"
	attribute threaded through every carry/drop hop (see
	AreaEggsService.RestockNest).

	Chasing is the one mode that doesn't use PathfindingAgent at all: a guard
	entering it anchors its root and is driven straight at its target by
	stepChase, one shared Heartbeat loop over every Chasing guard, at that
	guard's own WalkSpeed. The aim point is predicted from a few frames of
	tracked target positions plus the player's ping, because the position the
	server reads for a client-owned character is always a little stale. The
	same per-frame loop runs the leash, so dropping or banking the egg ends a
	chase within one Heartbeat rather than one think.
	RetrievingEgg/ReturningToSpawn still steer through PathfindingAgent, so
	spawn/despawn/loop plumbing (shared with any future pathfinding NPC
	service) still lives there; everything below is egg-guard-specific.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local PathfindingAgent = require(script.Parent.PathfindingAgent)

--//Configs
local CarrySpeedConfig = require(ReplicatedStorage.Shared.Configs.CarrySpeedConfig)
local EggGuardsConfig = require(ReplicatedStorage.Shared.Configs.EggGuardsConfig)
local PainPointOffersConfig = require(ReplicatedStorage.Shared.Configs.PainPointOffersConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local ReplicatedTween = require(ReplicatedStorage.Shared.Modules.ReplicatedTween)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local MutationModels = require(ServerScriptService.Server.Templates.MutationModels)
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Services
local AnimationService = require(ServerScriptService.Server.Animation.AnimationService)
local AreaEggsService = require(ServerScriptService.Server.Eggs.AreaEggsService)
local CarryEggsService = require(ServerScriptService.Server.Eggs.CarryEggsService)
local KnockbackService = require(ServerScriptService.Server.Combat.KnockbackService)
local PainPointOffersService = require(ServerScriptService.Server.Monetization.PainPointOffersService)

local IceCrystalTemplate = ReplicatedStorage.Shared.Assets.IceCrystal -- Model whose PrimaryPart is the single crystal MeshPart

local EggGuardsService = {}

local eggGuardsFolder: Folder?

-- Where the freeze crystals live. Deliberately NOT eggGuardsFolder: the
-- client's GuardAlertController treats every Model child of that folder as a
-- guard to hang a highlight and "!" off.
local iceCrystalsFolder: Folder?

-- Every live guard, [Model] = state - the only enumeration of guards there
-- is (chasingGuards below only holds the ones mid-chase). PathfindingAgent
-- fills it in SpawnNPC (opts.registry) and clears it in DespawnNPC.
local guardStates: { [Model]: any } = {}

-- Ignores Y - a guard's root sits at a different height than a player's, so
-- raw Vector3 distance stays large even when they're standing right next to
-- each other.
local function horizontalDistance(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

------------------------------------------------------------------------
-- TERRITORY + CATCH COOLDOWN
------------------------------------------------------------------------

-- Is `position` inside this guard's territory (its area's SpawnEggFloors part).
local function isInGuardArea(state, position: Vector3): boolean
	return AreaEggsService.IsPositionInArea(position, state.area, 0, EggGuardsConfig.AREA_MAX_HEIGHT)
end

-- state.catchCooldowns: [rig Model] = os.clock() at which this guard may
-- target it again. Lives on the guard's state rather than service-wide, so it
-- dies with the guard and another area's guard is never affected. Pruned on
-- every read - an entry outlives its expiry by at most one think, and one
-- whose rig was destroyed (respawn/leave) goes on the first sweep after;
-- nothing to hook on PlayerRemoving because the keys are characters, not
-- players.
local function pruneCatchCooldowns(state, now: number)
	for rig, expiresAt in state.catchCooldowns do
		if now >= expiresAt or not rig.Parent then
			state.catchCooldowns[rig] = nil -- nil-ing the current key mid-traversal is fine in Luau
		end
	end
end

local function isOnCatchCooldown(state, rig: Model, now: number): boolean
	local expiresAt = state.catchCooldowns[rig]
	return expiresAt ~= nil and now < expiresAt
end

local function startCatchCooldown(state, rig: Model)
	state.catchCooldowns[rig] = os.clock() + EggGuardsConfig.CATCH_COOLDOWN
end

-- The one definition of "someone this guard should be after", shared by
-- think() (acquire / keep) and the per-frame leash in moveChasingGuard so the
-- two can never disagree about a target: alive, not just caught by this
-- guard, and carrying at least one egg from this guard's area. Dropping or
-- banking those eggs mid-chase fails the carry check, so the leash ends the
-- chase that same frame.
local function isValidTarget(state, root: BasePart, now: number): boolean
	local rig = root.Parent
	if not rig then
		return false
	end
	local humanoid = rig:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	if isOnCatchCooldown(state, rig, now) then
		return false
	end
	for _, egg in AreaEggsService.GetCarried(rig) do
		if egg:GetAttribute("Area") == state.area then
			return true
		end
	end
	return false
end

------------------------------------------------------------------------
-- CHASE REGISTRY + TARGET PREDICTION
------------------------------------------------------------------------

-- Every guard currently in Chasing, driven by stepChase once per frame.
-- Maintained inside setMode alone, so a guard can never be in the mode without
-- being in the set (or the other way round).
local chasingGuards: { [any]: boolean } = {}

-- [BasePart] = { positions: {Vector3}, times: {number}, head: number, count: number, velocity: Vector3 }
-- Keyed by the target part rather than by guard: three guards chasing the same
-- player read one shared velocity estimate, sampled once per frame.
local targetHistory: { [BasePart]: any } = {}

local function resetHistory(entry, position: Vector3, now: number)
	entry.positions = { position }
	entry.times = { now }
	entry.head = 1
	entry.count = 1
	entry.velocity = Vector3.zero
end

-- One sample per frame per tracked target. Velocity is measured across the
-- whole window instead of the last frame alone: a client-owned character
-- replicates unevenly, and a single jittery frame barely moves a window
-- average while it would swing a frame-to-frame delta wildly.
local function updateTargetHistory(part: BasePart, now: number)
	local entry = targetHistory[part]
	local position = part.Position

	if not entry then
		entry = {}
		targetHistory[part] = entry
		resetHistory(entry, position, now)
		return
	end

	-- A stalled frame or a respawn/teleport makes every speed derived across
	-- it garbage, so the window restarts from this sample rather than
	-- averaging through the gap.
	local lastTime = entry.times[entry.head]
	local lastPosition = entry.positions[entry.head]
	if
		now - lastTime > EggGuardsConfig.CHASE_MAX_SAMPLE_GAP
		or (position - lastPosition).Magnitude > EggGuardsConfig.CHASE_TELEPORT_DISTANCE
	then
		resetHistory(entry, position, now)
		return
	end

	local samples = EggGuardsConfig.CHASE_HISTORY_SAMPLES
	local head = entry.head % samples + 1
	entry.head = head
	entry.positions[head] = position
	entry.times[head] = now
	entry.count = math.min(entry.count + 1, samples)

	-- Oldest sample still in the window: index 1 while the ring is filling
	-- (samples land in order from 1), the next slot due to be overwritten once
	-- it's full.
	local oldest = if entry.count < samples then 1 else head % samples + 1
	local span = now - entry.times[oldest]
	if span <= 0 then
		entry.velocity = Vector3.zero
		return
	end

	-- Flat: guards chase along the ground, so vertical motion (a jump) would
	-- only ever aim the prediction into the floor or the sky.
	local delta = position - entry.positions[oldest]
	entry.velocity = Vector3.new(delta.X, 0, delta.Z) / span
end

-- Where the target is heading, not where it was: the measured window velocity
-- carried forward by the prediction time plus the player's ping, which is how
-- stale the position we just read already is. `player` is optional purely
-- defensively (a character mid-removal can briefly have no player) - with no
-- player there's no ping term.
local function getPredictedPosition(part: BasePart, player: Player?, fromPosition: Vector3): Vector3
	local entry = targetHistory[part]
	if not entry then
		return part.Position
	end

	local lead = EggGuardsConfig.CHASE_PREDICTION_TIME
	if player then
		lead += player:GetNetworkPing()
	end

	-- Two clamps, tighter one wins. CHASE_MAX_PREDICTION stops a sharp turn
	-- from flinging the aim point wide; the distance clamp stops it from
	-- crossing behind the guard. Players run at WalkSpeed 50 and up, so the
	-- raw offset is routinely 10+ studs - without this, a carrier closing in
	-- puts the aim point on the far side of the guard and it turns around and
	-- sprints away from someone standing right in front of it. Leaving
	-- CATCH_DISTANCE of room keeps the aim point ahead of the guard rather
	-- than exactly on it.
	local maxOffset = math.min(
		EggGuardsConfig.CHASE_MAX_PREDICTION,
		math.max(0, horizontalDistance(part.Position, fromPosition) - EggGuardsConfig.CATCH_DISTANCE)
	)

	local offset = entry.velocity * lead
	if offset.Magnitude > maxOffset then
		offset = offset.Unit * maxOffset
	end
	return part.Position + offset
end

-- Stops the outgoing mode's animation and resumes the incoming one, via the
-- per-mode animation names built once in state.animations at spawn time
-- (state.animations.Idle = "<GuardName>Sleep", etc.) - a plain lookup instead
-- of special-casing "moving vs idle" now that each of the 5 moving/idle modes
-- has its own animation. Frozen is the exception: it has no clip of its own
-- and instead holds the outgoing one mid-pose (see below). Idle also owns a
-- facing tween (see below), started/cancelled here alongside the animation
-- swap so both always agree on current mode.
local function setMode(state, newMode: string)
	if state.mode == newMode then return end

	local previousMode = state.mode
	local previousAnimation = state.animations[previousMode]
	local nextAnimation = state.animations[newMode]
	state.mode = newMode
	state.model:SetAttribute("Mode", newMode)

	if newMode == "Frozen" then
		-- Hold the outgoing clip where it is instead of stopping it - a frozen
		-- guard should look stopped dead mid-stride, not snapped back to its
		-- bind pose. Remembered so the thaw can un-pause it, along with the
		-- mode to hand back to.
		state.frozenAnimation = previousAnimation
		state.modeBeforeFreeze = previousMode
		if previousAnimation then
			AnimationService.AdjustSpeed(state.model, previousAnimation, 0)
		end
	else
		if previousMode == "Frozen" then
			-- Un-pause explicitly: the client's Resume is a bare track:Play(),
			-- which isn't guaranteed to reset a 0 speed on a track that's still
			-- technically playing. Then treat the held clip as the outgoing one
			-- so the generic swap below stops it or keeps it as appropriate.
			previousAnimation = state.frozenAnimation
			state.frozenAnimation = nil
			if previousAnimation then
				AnimationService.AdjustSpeed(state.model, previousAnimation, 1)
			end
		end
		if previousAnimation and previousAnimation ~= nextAnimation then
			AnimationService.Stop(state.model, previousAnimation)
		end
		if nextAnimation then
			AnimationService.Resume(state.model, nextAnimation)
		end
	end

	-- Leaving Idle (e.g. a new carrier shows up mid-tween) cancels any
	-- still-running facing tween instead of letting it keep steering the rig
	-- while it's supposed to be chasing/returning.
	if previousMode == "Idle" and state.facingTween then
		ReplicatedTween.Cancel(state.facingTween)
		state.facingTween = nil
	end

	-- Only Chasing is in the per-frame chase set - a frozen guard mustn't be
	-- stepped, leashed or allowed to catch.
	if newMode == "Chasing" then
		chasingGuards[state] = true
	elseif previousMode == "Chasing" then
		chasingGuards[state] = nil
	end

	-- Chasing and Frozen both own the root outright: anchored - placed by
	-- stepChase every frame for one, held dead still for the other - so the
	-- Humanoid and SimplePath have to be told to let go first (StopPath
	-- cancels both the path and the MoveTo it issues directly, either of which
	-- would keep fighting the anchor). Handing the root back on the way out of
	-- either is what keeps a guard from staying stuck mid-map. Judged on both
	-- sides at once so Chasing <-> Frozen keeps the anchor without a gap.
	local ownsRoot = newMode == "Chasing" or newMode == "Frozen"
	local ownedRoot = previousMode == "Chasing" or previousMode == "Frozen"
	if ownsRoot then
		PathfindingAgent.StopPath(state)
		--ModelUtils.AnchorModel(state.model)
		state.root.Anchored = true
	elseif ownedRoot then
		--ModelUtils.UnAnchorModel(state.model)
		state.root.Anchored = false
		state.lastPathTarget = nil -- path from wherever it actually stopped, not from a stale target
	end

	-- Turns the guard to match its spawn point's original facing instead of
	-- leaving it stuck facing whichever way it happened to be walking when
	-- it arrived. Only rotation is tweened - the goal CFrame shares the
	-- guard's current position, so TweenService only slerps the orientation.
	if newMode == "Idle" then
		local root = state.root
		local targetCFrame = CFrame.new(root.Position) * (state.spawnCFrame - state.spawnCFrame.Position)
		state.facingTween = ReplicatedTween.Tween(
			root,
			TweenInfo.new(EggGuardsConfig.RETURN_FACING_TWEEN_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
			{ CFrame = targetCFrame }
		)
	end
end

-- Every alive player carrying one of this guard's area's eggs, minus anyone
-- it caught within the last CATCH_COOLDOWN.
local function getIntrudersInArea(state): { { player: Player, root: BasePart } }
	local now = os.clock()
	pruneCatchCooldowns(state, now)

	local result = {}
	for _, plr in Players:GetPlayers() do
		local character = plr.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root then
			continue
		end
		if not isValidTarget(state, root, now) then
			continue
		end

		table.insert(result, { player = plr, root = root })
	end
	return result
end

-- Closest intruder - no detection range, this guard will chase a carrier of
-- its eggs from anywhere on the map.
local function getClosestIntruderRoot(state): BasePart?
	local bestRoot: BasePart? = nil
	local bestDist = math.huge

	for _, entry in getIntrudersInArea(state) do
		local dist = horizontalDistance(entry.root.Position, state.root.Position)
		if dist < bestDist then
			bestDist = dist
			bestRoot = entry.root
		end
	end

	return bestRoot
end

-- Closest dropped egg that's currently sitting inside this guard's own
-- territory (isInGuardArea - the floor part, no exit slack since an egg
-- doesn't move) AND originally belongs to this guard's area - both have to
-- hold: a Lake egg dropped in the Forest fails the position check (it's not
-- physically home), and a Forest egg that gets dropped in Lake territory
-- (e.g. a Lake carrier caught while hauling it through) fails the origin
-- check (its nest isn't this guard's to restock into) - either way it's left
-- alone for a player to pick up instead.
local function getClosestDroppedEggInArea(state): Model?
	local bestEgg: Model? = nil
	local bestDist = math.huge

	for egg in AreaEggsService.DroppedEggs do
		if not (egg.Parent and egg.PrimaryPart) then
			continue
		end
		if egg:GetAttribute("Area") ~= state.area then
			continue
		end
		if not isInGuardArea(state, egg.PrimaryPart.Position) then
			continue
		end

		local dist = horizontalDistance(egg.PrimaryPart.Position, state.root.Position)
		if dist < bestDist then
			bestDist = dist
			bestEgg = egg
		end
	end

	return bestEgg
end

-- Alert cue for the player a freshly-woken guard just locked onto, followed by
-- the chase-start cue only if that guard is still after them a second later.
local function playWakeUpCues(state, target: BasePart)
	local player = Players:GetPlayerFromCharacter(target.Parent)
	if not player then return end

	local playLocalSound = Net:RemoteEvent(RemoteConfig.Sounds.PlayLocalSound.Name)
	playLocalSound:FireClient(player, "Alert")

	task.delay(EggGuardsConfig.CHASE_START_SOUND_DELAY, function()
		if state.target == target and player.Parent and (state.mode == "Chasing" or state.mode == "WakingUp") then
			playLocalSound:FireClient(player, "ChaseStart")
		end
	end)
end

-- The guard's base chase speed (studs/s), before stepChase's distance bonus.
-- WalkSpeed still comes off the Humanoid even though the Humanoid isn't
-- moving anything: it's where each species' speed is authored (the Goose is
-- deliberately faster than the Chicken).
local function getChaseSpeed(state): number
	return (state.humanoid and state.humanoid.WalkSpeed or 16) * EggGuardsConfig.CHASE_SPEED_MULTIPLIER
end

-- Ragdolls/knocks the target back, force-drops whatever egg they're carrying,
-- puts them on this guard's catch cooldown and sends the guard straight home
-- - called once a Chasing guard gets within CATCH_DISTANCE. Only carriers are
-- ever chased, and the carrier drops every egg wherever it came from. A
-- foreign-area egg then just lies there for a player to pick
-- back up - getClosestDroppedEggInArea's origin check means this guard never
-- tries to restock it into a nest that isn't its own.
local function catchTarget(state, target: BasePart)
	local rig = target.Parent :: Model

	-- Read before the drop clears it: the eggs' slowdown is part of why they
	-- got caught, so the Speed offer below has to cover it. The slowest one is
	-- what was actually setting their speed (see TreadmillService).
	local carriedEgg = AreaEggsService.GetSlowestCarried(rig)
	local carryModifier = CarrySpeedConfig.GetModifier(carriedEgg and carriedEgg:GetAttribute("Area"))

	CarryEggsService.ForceDropEggs(rig)

	-- A character mid-removal can briefly have no player - only a real player
	-- has anyone to tell.
	local victim = Players:GetPlayerFromCharacter(rig)
	if victim then
		Notify.Send(victim, "error", "A guard caught you!")
		Net:RemoteEvent(RemoteConfig.UIEffects.FlashScreen.Name):FireClient(victim, "Red")
		PainPointOffersService.OfferSpeed(victim, getChaseSpeed(state), carryModifier, PainPointOffersConfig.CAUGHT_PROMPT_DELAY)
	end

	KnockbackService.RagdollAndKnockback(
		rig,
		state.root.Position,
		EggGuardsConfig.KNOCKBACK_FORCE,
		EggGuardsConfig.KNOCKBACK_UPWARD_FORCE,
		EggGuardsConfig.STUN_DURATION
	)

	-- Registered before the mode change so the very next think() already
	-- skips this rig - otherwise a guard could re-lock onto the victim it's
	-- still standing on top of.
	startCatchCooldown(state, rig)
	state.target = nil
	setMode(state, "ReturningToSpawn")
end

-- Picks a dropped egg off the ground and carries it above the guard's head,
-- exactly like a player carrying an egg (CarryEggsService.CarryEgg's
-- existing isNPC path) - called once a RetrievingEgg guard gets close enough.
local function pickUpEgg(state, egg: Model)
	AreaEggsService.DroppedEggs[egg] = nil
	if not CarryEggsService.CarryEgg(state.model, egg, true) then
		-- Refused (a malformed egg, or this guard somehow already has one).
		-- Put it back on the ground rather than leaving it owned by nobody,
		-- and let the guard pick a fresh target next think().
		AreaEggsService.DroppedEggs[egg] = true
		state.retrieveEgg = nil
		setMode(state, "ReturningToSpawn")
		return
	end
	state.carriedEgg = egg
	state.retrieveEgg = nil
	setMode(state, "ReturningToSpawn")
end

-- Hands a carried-home egg back to AreaEggsService to restock the exact nest
-- slot it originally came from - called once a carrying guard arrives home.
-- Uses the egg's own origin Area attribute (not state.area) to look up the
-- slot: a guard can end up retrieving an egg that started in a *different*
-- area's nest (e.g. a Forest carrier gets caught deep in Lake territory) -
-- NestSlotIndex is only meaningful within its origin area's slot array.
local function deliverEggHome(state)
	local egg = state.carriedEgg
	state.carriedEgg = nil
	if not egg then
		return
	end

	local eggName = egg:GetAttribute("EggName") or egg.Name
	local eggScale = egg:GetAttribute("EggScale") or 1
	local eggArea = egg:GetAttribute("Area") or state.area
	local nestSlotIndex = egg:GetAttribute("NestSlotIndex")
	local mutation = egg:GetAttribute("Mutation")

	-- A guard only ever hauls the one egg it is retrieving, so claiming the
	-- whole load is claiming just that one.
	CarryEggsService.ClaimCarriedEggs(state.model)
	egg:Destroy()

	AreaEggsService.RestockNest(eggArea, nestSlotIndex, eggName, eggScale, mutation)
end

------------------------------------------------------------------------
-- CHASE: drives every Chasing guard directly, once per frame
------------------------------------------------------------------------

-- Steps a single guard toward its predicted aim point. No Humanoid, no
-- pathfinding, no LOS: the guard walks the straight line, through geometry if
-- geometry is in the way.
local function moveChasingGuard(state, deltaTime: number)
	local model = state.model
	local root = state.root
	if not (model.Parent and root.Parent) then
		chasingGuards[state] = nil
		return
	end

	local target = state.target
	if not (target and target.Parent) then
		return -- target gone; hold still until the next think() re-decides the mode
	end

	-- The leash: the moment the target stops being valid - no longer carrying
	-- one of this area's eggs, dead - the guard drops it
	-- *this frame* instead of waiting up to THINK_INTERVAL_MAX for think():
	-- at chase speed that's several studs of "why is it still coming?" past
	-- the border. Through setMode, never chasingGuards[state] = nil directly,
	-- to keep the registry invariant; clearing the current key while
	-- stepChase iterates is fine and is exactly what catchTarget does below.
	if not isValidTarget(state, target, os.clock()) then
		state.target = nil
		setMode(state, "ReturningToSpawn")
		return
	end

	local position = model:GetPivot().Position

	-- Contact is judged on the target's real position - the prediction exists
	-- to steer toward, not to catch at.
	if
		horizontalDistance(target.Position, position)
		<= EggGuardsConfig.CATCH_DISTANCE + ModelUtils.GetModelLength(model) / 2
	then
		catchTarget(state, target)
		return
	end

	local aim = getPredictedPosition(target, Players:GetPlayerFromCharacter(target.Parent), position)
	local flat = Vector3.new(aim.X - position.X, 0, aim.Z - position.Z)
	local flatDistance = flat.Magnitude
	if flatDistance < 1e-3 then
		return
	end
	local direction = flat / flatDistance

	local speed = getChaseSpeed(state)

	local chaseMulti
	if flatDistance < EggGuardsConfig.NORMAL_SPEED_AT then
		chaseMulti = 1
	else
		chaseMulti = math.max(flatDistance / EggGuardsConfig.INCREASE_SPEED_EVERY,1)
	end

	speed += chaseMulti
	-- Clamped to the remaining distance: stepping past the aim point every
	-- frame is what would make a guard jitter back and forth on top of it.
	local step = math.min(speed * deltaTime, flatDistance)

	-- yPosition is only recorded RECORD_Y_AFTER seconds after spawn; a chase
	-- inside that window (someone already on the floor at server start) holds
	-- the current height until then.
	local newPosition = Vector3.new(
		position.X + direction.X * step,
		state.yPosition or position.Y,
		position.Z + direction.Z * step
	)

	local goalCFrame = CFrame.lookAt(newPosition, newPosition + direction)

	-- Capped turn rate, so a target cutting sideways makes the guard arc into
	-- the turn instead of snapping to face the new heading in one frame.
	local look = root.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude > 1e-3 then
		local angle = math.acos(math.clamp(flatLook.Unit:Dot(direction), -1, 1))
		local maxTurn = EggGuardsConfig.CHASE_TURN_SPEED * deltaTime
		if angle > maxTurn then
			local fromCFrame = CFrame.lookAt(newPosition, newPosition + flatLook.Unit)
			goalCFrame = fromCFrame:Lerp(goalCFrame, maxTurn / angle)
		end
	end

	model:PivotTo(goalCFrame)
end

-- One Heartbeat connection for the whole service (RenderStepped is client-only),
-- iterating a set that's empty whenever nobody's standing in a guarded area.
local function stepChase(deltaTime: number)
	if next(chasingGuards) == nil then
		-- Nobody's chasing, so nothing below would ever prune these - and each
		-- one holds a reference to a root part that may already be destroyed.
		if next(targetHistory) ~= nil then
			table.clear(targetHistory)
		end
		return
	end

	local now = os.clock()

	-- Sample every distinct target once before anyone moves, so guards sharing
	-- a target share one velocity estimate instead of each rebuilding it.
	local activeTargets: { [BasePart]: boolean } = {}
	for state in chasingGuards do
		local target = state.target
		if target and target.Parent and not activeTargets[target] then
			activeTargets[target] = true
			updateTargetHistory(target, now)
		end
	end
	for part in targetHistory do
		if not activeTargets[part] then
			targetHistory[part] = nil -- chase ended, or the character was removed
		end
	end

	for state in chasingGuards do
		local ok, err = pcall(moveChasingGuard, state, deltaTime)
		if not ok then
			warn("[EggGuardsService] chase error:", err)
		end
	end
end

------------------------------------------------------------------------
-- THINK: pick target + decide state
------------------------------------------------------------------------

local function think(state)
	-- FreezeAll owns the guard until thawGuard hands it back - no target
	-- acquisition, no egg spotting, no drifting home.
	if state.mode == "Frozen" then return end

	local root = state.root
	if not root or not root.Parent then return end
	-- Rebuilt every think so newly-joined players are excluded from LOS
	-- blocking, same as the crowd-exclude reasoning in PathfindingAgent.
	state._losParams = PathfindingAgent.BuildLosParams(state.model, { eggGuardsFolder })

	-- Holding the one-shot Wakeup animation - stand still until it's done,
	-- then fall through below to actually start chasing (or stand down, if
	-- the target vanished mid-wake-up).
	if state.mode == "WakingUp" and os.clock() < state.wakeUntil then
		return
	end

	-- A guard mid-delivery finishes the trip home before reacting to anything
	-- else - no dropping a carried egg to go chase someone, even an intruder
	-- walking right past it.
	if state.carriedEgg then
		if not state.carriedEgg.Parent then
			state.carriedEgg = nil -- taken or destroyed out from under us
		elseif horizontalDistance(root.Position, state.spawnPosition) <= EggGuardsConfig.ARRIVE_EPSILON then
			deliverEggHome(state)
			setMode(state, "Idle")
			return
		else
			setMode(state, "ReturningToSpawn")
			return
		end
	end

	local target = getClosestIntruderRoot(state)
	if target then
		state.target = target
		state.retrieveEgg = nil
		if state.mode == "Idle" then
			-- Only a freshly-idle guard needs the wake-up beat; one already
			-- moving (ReturningToSpawn) or mid-wake-up-timeout is already awake.
			setMode(state, "WakingUp")
			state.wakeUntil = os.clock() + EggGuardsConfig.WAKEUP_DURATION
			if state.humanoid then
				state.humanoid.Jump = true -- one hop, timed with the Wakeup animation
			end
			playWakeUpCues(state, target)
		else
			setMode(state, "Chasing")
		end
		return
	end
	state.target = nil

	local droppedEgg = getClosestDroppedEggInArea(state)
	if droppedEgg then
		state.retrieveEgg = droppedEgg
		if state.mode == "Idle" then
			setMode(state, "WakingUp")
			state.wakeUntil = os.clock() + EggGuardsConfig.WAKEUP_DURATION
			if state.humanoid then
				state.humanoid.Jump = true
			end
		else
			setMode(state, "RetrievingEgg")
		end
		return
	end
	state.retrieveEgg = nil

	local distanceFromSpawn = horizontalDistance(root.Position, state.spawnPosition)

	-- Hysteresis, not a single threshold: arriving uses the tight
	-- ARRIVE_EPSILON, but once Idle, only a drift past the wider
	-- LEAVE_SPAWN_DISTANCE sends it back out - otherwise a guard settling
	-- right at the edge of ARRIVE_EPSILON flips modes every think tick.
	if state.mode == "Idle" then
		if distanceFromSpawn > EggGuardsConfig.LEAVE_SPAWN_DISTANCE then
			setMode(state, "ReturningToSpawn")
		end
	elseif distanceFromSpawn <= EggGuardsConfig.ARRIVE_EPSILON then
		setMode(state, "Idle")
	else
		setMode(state, "ReturningToSpawn")
	end
end

------------------------------------------------------------------------
-- LOCOMOTE: move (runs more often than think)
------------------------------------------------------------------------

local function locomote(state)

	local root = state.root
	if not root or not root.Parent then return end
	local humanoid = state.humanoid
	if not humanoid or humanoid.Health <= 0 then return end

	-- Chasing steers itself every frame in stepChase, off this loop entirely;
	-- Frozen holds still (root anchored and path stopped on the way in).
	if state.mode == "Chasing" or state.mode == "Frozen" then
		return
	end

	if state.mode == "RetrievingEgg" then
		local egg = state.retrieveEgg
		if not (egg and egg.Parent and AreaEggsService.DroppedEggs[egg]) then
			state.retrieveEgg = nil -- gone (picked up by a player, or vanished) - next think() re-decides
			return
		end

		local eggPosition = egg.PrimaryPart.Position
		if horizontalDistance(eggPosition, root.Position) <= EggGuardsConfig.RETRIEVE_DISTANCE then
			pickUpEgg(state, egg)
			return
		end
		PathfindingAgent.MoveToward(state, eggPosition, { repathDistance = EggGuardsConfig.REPATH_DISTANCE })
	elseif state.mode == "ReturningToSpawn" then
		PathfindingAgent.MoveToward(state, state.spawnPosition, { repathDistance = EggGuardsConfig.REPATH_DISTANCE })
	else -- Idle or WakingUp: hold position (Idle's facing tween is handled in setMode, not here)
		PathfindingAgent.StopPath(state)
	end
end

------------------------------------------------------------------------
-- FREEZE: FreezeGuards dev product - every guard held under an ice crystal
------------------------------------------------------------------------

local frozenUntil = 0 -- os.clock() deadline of the current freeze; 0 = none
local freezeGeneration = 0 -- bumped per FreezeAll so a superseded thaw timer stands down
local frozenGuards: { [any]: boolean } = {} -- states frozen by FreezeAll, each owning a crystal

-- Wraps the guard in a clone of the IceCrystal mesh, popped out from its
-- centre. Sized per axis from the bounding box (see FREEZE_CRYSTAL_PADDING in
-- the config for why not a uniform scale). Server-side the rig is always in
-- its bind pose - animations only ever play on clients - so this is the
-- upright, standing box, oriented to the root's yaw: exactly the frame the
-- crystal should sit in. A sleeping guard is lying down inside it on the
-- client, which the padding comfortably covers.
local function spawnIceCrystal(state)
	local template = IceCrystalTemplate.PrimaryPart or IceCrystalTemplate:FindFirstChildWhichIsA("BasePart")
	if not template then
		warn("EggGuardsService: Shared.Assets.IceCrystal has no BasePart - guards freeze with no crystal")
		return
	end

	local boxCFrame, boxSize = state.model:GetBoundingBox()
	if boxSize.Magnitude <= 0 then
		-- Nothing to wrap: a guard whose area isn't built yet spawns over the
		-- void and loses every part to FallenPartsDestroyHeight, leaving an
		-- empty Model. It still freezes (harmless) but gets no crystal.
		return
	end
	local finalSize = (boxSize * EggGuardsConfig.FREEZE_CRYSTAL_PADDING):Max(EggGuardsConfig.FREEZE_CRYSTAL_MIN_SIZE)

	-- The asset is authored as a loose physical prop (unanchored, solid); here
	-- it's pure set dressing - a solid T-Rex-sized crystal would wall off half
	-- the area and swallow every raycast.
	local crystal = template:Clone()
	crystal.Name = "IceCrystal"
	crystal.Anchored = true
	crystal.CanCollide = false
	crystal.CanQuery = false
	crystal.CanTouch = false
	crystal.CFrame = boxCFrame
	crystal.Size = finalSize * EggGuardsConfig.FREEZE_CRYSTAL_POP_START_SCALE
	crystal.Parent = iceCrystalsFolder
	state.iceCrystal = crystal

	ReplicatedTween.Tween(
		crystal,
		TweenInfo.new(EggGuardsConfig.FREEZE_CRYSTAL_POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Size = finalSize }
	)
end

-- Fade-then-destroy, the same idiom as GrowingEggsService's hatch explode.
-- ReplicatedTween keeps one live tween per instance, so a melt landing while
-- the pop is still running simply takes over from it.
local function meltIceCrystal(state)
	local crystal = state.iceCrystal
	state.iceCrystal = nil
	if not (crystal and crystal.Parent) then
		return
	end

	local fadeTime = EggGuardsConfig.FREEZE_CRYSTAL_FADE_TIME
	ReplicatedTween.Tween(
		crystal,
		TweenInfo.new(fadeTime, Enum.EasingStyle.Linear, Enum.EasingDirection.Out),
		{ Transparency = 1 }
	)
	task.delay(fadeTime, function()
		if crystal.Parent then
			crystal:Destroy()
		end
	end)
end

-- Hands one guard back to its pre-freeze mode - an Idle guard goes straight
-- back to sleeping with no Walk blip - then re-decides on the spot rather
-- than waiting a think: 15 seconds is plenty for the intruder to have left,
-- the egg to have been taken, etc. The crystal always melts, even for a
-- guard that despawned mid-freeze and so no longer has a mode to restore.
local function thawGuard(state)
	frozenGuards[state] = nil
	meltIceCrystal(state)
	if not (state._alive and state.model.Parent) or state.mode ~= "Frozen" then
		return
	end
	setMode(state, state.modeBeforeFreeze or "ReturningToSpawn")
	pcall(think, state)
end

-- Freezes every live guard for `duration` seconds. A call landing mid-freeze
-- restarts the window from now (the guards are already frozen and keep
-- their crystals; only the deadline moves) - the generation counter is what
-- stops the earlier call's timer from thawing them early.
function EggGuardsService.FreezeAll(duration: number)
	freezeGeneration += 1
	local generation = freezeGeneration
	frozenUntil = os.clock() + duration

	for _, state in guardStates do
		if state.mode ~= "Frozen" and state._alive and state.model.Parent then
			setMode(state, "Frozen")
			frozenGuards[state] = true
			spawnIceCrystal(state)
		end
	end

	task.delay(duration, function()
		if generation ~= freezeGeneration then
			return -- a later purchase restarted the window; its own timer thaws
		end
		frozenUntil = 0
		for state in frozenGuards do -- nil-ing the current key mid-traversal is fine in Luau
			local ok, err = pcall(thawGuard, state)
			if not ok then
				warn("[EggGuardsService] thaw error:", err)
			end
		end
	end)
end

-- Seconds left on the current freeze (0 when none) - what FreezeGuardsService
-- mirrors into the workspace attribute the ActiveBoosts HUD row reads.
function EggGuardsService.GetFreezeRemaining(): number
	return math.max(0, frozenUntil - os.clock())
end

------------------------------------------------------------------------
-- SPAWN
------------------------------------------------------------------------

local function getAgentRadius(model: Model)
	return model:GetExtentsSize().X / 2
end

local function getAgentHeight(model: Model)
	return model:GetExtentsSize().Y
end

-- Stamped on the template rather than the spawned guard, so every clone
-- carries the measurements from its first replication. Measured here, on the
-- unposed template, because a live guard is first seen lying in its Sleep pose.
local function stampAlertMeasurements(template: Model)
	if template:GetAttribute(EggGuardsConfig.ALERT_BOUNDS_SIZE_ATTRIBUTE) ~= nil then
		return
	end
	local root = template.PrimaryPart
	if not root then
		return
	end
	local _, boundsSize = template:GetBoundingBox()
	template:SetAttribute(EggGuardsConfig.ALERT_ROOT_TO_TOP_ATTRIBUTE, ModelUtils.GetModelTop(template).Y - root.Position.Y)
	template:SetAttribute(EggGuardsConfig.ALERT_BOUNDS_SIZE_ATTRIBUTE, boundsSize)
end

local function spawnEggGuardAt(part: BasePart)
	local template = MutationModels.GetAnimal(part.Name)
	if not template then
		warn(`EggGuardsService: "{part.Name}" has no matching template under ServerStorage.ServerAssets.Animals - skipping`)
		return
	end
	stampAlertMeasurements(template)

	local area = part:GetAttribute("Area")
	if not area then
		warn(`EggGuardsService: "{part.Name}" has no Area attribute set - skipping`)
		return
	end

	local params = {
		AgentRadius = getAgentRadius(template),
		AgentHeight = getAgentHeight(template),
		AgentCanJump = true,
		AgentCanClimb = false,
		WaypointSpacing = 4,
	}

	local state = PathfindingAgent.SpawnNPC({
		template = template,
		name = part.Name,
		parent = eggGuardsFolder,
		spawnCFrame = part.CFrame,
		agentParams = params,
		registry = guardStates,
	})

	state.mode = "Idle"
	state.model:SetAttribute("Mode", "Idle")
	state.target = nil
	state.retrieveEgg = nil
	state.carriedEgg = nil
	state.catchCooldowns = {}
	state.spawnPosition = part.Position
	state.spawnCFrame = part.CFrame
	state.area = area

	-- Territory is the area's floor part; without one this guard can't tell
	-- which dropped eggs are home, so it never retrieves any. Spawned anyway -
	-- it starts working the moment the floor is authored, no code change needed.
	if not AreaEggsService.GetAreaFloor(area) then
		warn(`EggGuardsService: "{part.Name}" guards {area}, which has no workspace.Functional.SpawnEggFloors.{area} part - it will never retrieve eggs`)
	end

	task.delay(EggGuardsConfig.RECORD_Y_AFTER,function()
		if state and state.model then 
			state.yPosition = state.model:GetPivot().Position.Y
		end
	end)
	
	state.animations = {
		Idle = state.model.Name .. "Sleep",
		WakingUp = state.model.Name .. "Wakeup",
		Chasing = state.model.Name .. "Run",
		RetrievingEgg = state.model.Name .. "Walk",
		ReturningToSpawn = state.model.Name .. "Walk",
	}
	local thinkInterval = EggGuardsConfig.THINK_INTERVAL_MIN
		+ math.random() * (EggGuardsConfig.THINK_INTERVAL_MAX - EggGuardsConfig.THINK_INTERVAL_MIN)

	-- Warm up all 5 tracks once (forces them to load, and lets late joiners
	-- replay them correctly) then immediately silence them; explicitly resume
	-- Idle to match the starting state.mode - setMode only fires Play/Stop
	-- calls on an actual transition, so without this nothing would be
	-- playing at all until the first state change.
	local ANIMATION_LOOPED = { Idle = true, WakingUp = false, Chasing = true, RetrievingEgg = true, ReturningToSpawn = true }
	local ANIMATION_PRIORITY = {
		Idle = Enum.AnimationPriority.Idle,
		WakingUp = Enum.AnimationPriority.Action,
		Chasing = Enum.AnimationPriority.Movement,
		RetrievingEgg = Enum.AnimationPriority.Movement,
		ReturningToSpawn = Enum.AnimationPriority.Movement,
	}
	for mode, animationName in state.animations do
		AnimationService.Play(state.model, animationName, ANIMATION_LOOPED[mode], ANIMATION_PRIORITY[mode])
		AnimationService.Stop(state.model, animationName)
	end
	AnimationService.Resume(state.model, state.animations.Idle)

	pcall(think, state) -- set a correct initial state before the loop starts
	task.spawn(PathfindingAgent.RunLoop, state, think, locomote, thinkInterval, EggGuardsConfig.LOCOMOTION_STEP)
end

function EggGuardsService.Start()
	eggGuardsFolder = workspace.Functional.Spawns:FindFirstChild("EggGuards")
	if not eggGuardsFolder then
		eggGuardsFolder = Instance.new("Folder")
		eggGuardsFolder.Name = "EggGuards"
		eggGuardsFolder.Parent = workspace.Functional.Spawns
	end

	iceCrystalsFolder = workspace.Functional.Spawns:FindFirstChild("GuardIceCrystals")
	if not iceCrystalsFolder then
		iceCrystalsFolder = Instance.new("Folder")
		iceCrystalsFolder.Name = "GuardIceCrystals"
		iceCrystalsFolder.Parent = workspace.Functional.Spawns
	end

	local spawnPositions = workspace.Functional:FindFirstChild("EggGuardsSpawnPositions")
	if not spawnPositions then
		warn("EggGuardsService: workspace.Functional.EggGuardsSpawnPositions not found - no guards spawned")
		return
	end

	for _, part in spawnPositions:GetChildren() do
		if part:IsA("BasePart") then
			spawnEggGuardAt(part)
		end
	end

	RunService.Heartbeat:Connect(stepChase)

	workspace.Map.Areas.EggGuards:ClearAllChildren()
end

return EggGuardsService
