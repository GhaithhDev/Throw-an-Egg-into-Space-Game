--[[
	CarryEggsService

	Everything that puts an egg in a rig's hands and takes it back out again.
	A rig carries up to EggCarryConfig.Capacity eggs at once, laid out by SlotCFrame in a grid in front of
	the carrier and re-packed whenever one is added or removed.

	The carried list lives on AreaEggsService.CarriedEggs, not here, to break a
	require cycle with TreadmillService - see the note over that table.

	Two invariants worth keeping in mind when editing:
	  * a rig carrying nothing is absent from CarriedEggs, never an empty list -
	    an empty table is truthy, and callers gate on the table itself;
	  * the lifecycle Trove (death / CharacterRemoving / Destroying) is per rig
	    and lives exactly as long as the carry does, so it is created with the
	    first egg and destroyed with the last.

	A press of the drop button sheds one egg, the newest. Everything
	involuntary - death, a guard catch, a bat hit, the night reset - drops the
	whole load.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local EggCarryConfig = require(ReplicatedStorage.Shared.Configs.EggCarryConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Animation
local AnimationService = require(ServerScriptService.Server.Animation.AnimationService)

--//Eggs Services
local AreaEggsService = require(ServerScriptService.Server.Eggs.AreaEggsService)
local SpawnsEggsService = require(ServerScriptService.Server.Eggs.SpawnsEggsService)
local TreadmillService = require(ServerScriptService.Server.Plot.TreadmillService)
local TutorialService = require(ServerScriptService.Server.Tutorial.TutorialService)

local SpawnedEggsFolder = workspace.Functional.Spawns.Eggs

-- [rig] = the Trove holding that rig's carry lifecycle connections (death,
-- CharacterRemoving, Destroying). One per rig rather than one per egg: all
-- three events end the whole carry at once, so there is nothing per-egg to
-- track. Created with the first egg, destroyed when the last one leaves.
local carryLifecycleTroves: { [Model]: any } = {}
local CarryEggsService = {}

-- An egg in hand scales its carrier's WalkSpeed by the area it came from
-- (CarrySpeedConfig), and TreadmillService owns that number - so every place
-- below that starts or ends a carry has to ask it to recompute, after
-- AreaEggsService.CarriedEggs has been updated (that's what it reads). NPC
-- rigs carry eggs too but have no player and no Speed stat, so they're skipped.
local function RefreshCarrySpeed(rig: Model)
	local player = Players:GetPlayerFromCharacter(rig)
	if player then
		TreadmillService.ApplySpeed(player)
	end
end

local function clearCarryTrove(rig: Model)
	if carryLifecycleTroves[rig] then
		carryLifecycleTroves[rig]:Destroy()
		carryLifecycleTroves[rig] = nil
	end
end

-- How many eggs this rig may hold - the same for players and NPC guards.
local function CarryCapacity(_rig: Model): number
	return EggCarryConfig.Capacity
end

-- Where the egg in slot `index` (1-based) of a load of `total` sits, relative to
-- the carrier's root. Slots fill left to right across the front, then start a
-- new row above - in front of the carrier (EggsConfig.CARRY_OFFSET already
-- points forward and up) and welded to the root rather than the torso, which is where a single egg has always ridden.
--
-- Each row is centred on the eggs actually in it, not on Columns, so a partial
-- row sits dead ahead rather than leaning left - in particular one egg still
-- rides exactly on CARRY_OFFSET, where it always has.
local function SlotCFrame(rootPart: BasePart, index: number, total: number): CFrame
	local columns = math.max(EggCarryConfig.Columns, 1)
	local i = index - 1
	local column = i % columns
	local row = i // columns

	-- How many eggs share this row - the last row is usually short.
	local inRow = math.min(total - row * columns, columns)

	local pitch = EggCarryConfig.Pitch
	local x = (column - (inRow - 1) / 2) * pitch.X
	local y = row * pitch.Y

	local rng = Random.new(index) -- seeded by slot, so a re-layout doesn't reshuffle
	local jitter = math.rad(EggCarryConfig.JitterDegrees)
	local tilt = CFrame.Angles(
		rng:NextNumber(-jitter, jitter),
		rng:NextNumber(-jitter, jitter),
		rng:NextNumber(-jitter, jitter)
	)

	return rootPart.CFrame * CFrame.new(EggsConfig.CARRY_OFFSET + Vector3.new(x, y, 0)) * tilt
end

-- Re-seats every carried egg into its slot. Called after any add or remove so
-- dropping the middle of a load closes the gap instead of leaving a hole.
-- The weld has to go and come back: a WeldConstraint freezes the relative
-- position it was created at, so moving a welded part does nothing.
local function LayoutCarriedEggs(rig: Model)
	local rootPart = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rootPart then
		return
	end

	local carried = AreaEggsService.GetCarried(rig)
	for index, egg in carried do
		local eggPart = egg.PrimaryPart
		if not eggPart then
			continue
		end

		local existingWeld = eggPart:FindFirstChild("CarryWeld")
		if existingWeld then
			existingWeld:Destroy()
		end

		egg:PivotTo(SlotCFrame(rootPart, index, #carried))

		local weld = Instance.new("WeldConstraint")
		weld.Name = "CarryWeld"
		weld.Part0 = rootPart
		weld.Part1 = eggPart
		weld.Parent = eggPart
	end
end

-- Removes the egg from the rig's carried list, keeping the "absent, never
-- empty" invariant. Returns false when it wasn't being carried by this rig.
local function RemoveFromCarried(rig: Model, egg: Model): boolean
	local carried = AreaEggsService.CarriedEggs[rig]
	if not carried then
		return false
	end

	local index = table.find(carried, egg)
	if not index then
		return false
	end

	table.remove(carried, index)
	if #carried == 0 then
		-- Last one off: back to "absent, never empty", and the carry is over,
		-- so the animation and the lifecycle connections go with it.
		AreaEggsService.CarriedEggs[rig] = nil
		AnimationService.Stop(rig, "Carry")
		clearCarryTrove(rig)
	end
	return true
end

local function GetRig(player: Player): Model?
	local rig = player.Character
	if not rig or not rig.Parent or not rig:FindFirstChild("Humanoid") or rig.Humanoid.Health <= 0 then
		return nil
	end
	return rig
end

local function GetGroundPosition(rig: Model): Vector3
	local rootPart = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rootPart then
		return rig:GetPivot().Position
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { rig }

	local result = workspace:Raycast(rootPart.Position, Vector3.new(0, -50, 0), params)
	if result then
		return result.Position
	end

	local bottomY = ModelUtils.GetModelBottom(rig)
	return Vector3.new(rootPart.Position.X, bottomY, rootPart.Position.Z)
end

-- single source of truth for "stop carrying one egg" - used for an explicit
-- drop request as well as death/CharacterRemoving/Destroying cleanup, so the
-- egg always ends up back on the ground exactly once no matter what triggered
-- it. Defaults to the most recently picked up egg, which is what the drop
-- button means. Returns the name of the egg it dropped, or nil when the rig
-- wasn't carrying that one (or anything), so callers that force a drop can tell
-- the cases apart without reading AreaEggsService.CarriedEggs themselves.
--
-- `spread` fans consecutive drops apart so a whole load doesn't land in one
-- pile on the same point.
local function DropEgg(rig: Model, egg: Model?, spread: number?): string?
	local carried = AreaEggsService.GetCarried(rig)
	egg = egg or carried[#carried]
	-- RemoveFromCarried tears down the animation and the lifecycle trove itself
	-- once this was the last egg.
	if not egg or not RemoveFromCarried(rig, egg) then
		return nil
	end

	-- Back to full speed before anything else - a guard catch force-drops and
	-- *then* ragdolls, so the stun has to snapshot the unburdened speed.
	RefreshCarrySpeed(rig)
	LayoutCarriedEggs(rig)

	local eggName = egg:GetAttribute("EggName") or egg.Name
	local eggScale = egg:GetAttribute("EggScale") or 1
	local eggArea = egg:GetAttribute("Area")
	local nestSlotIndex = egg:GetAttribute("NestSlotIndex")
	local mutation = egg:GetAttribute("Mutation")
	local dropPosition = GetGroundPosition(rig)

	egg:Destroy()

	local pivot = rig:GetPivot()
	local offset = pivot.LookVector * EggsConfig.DropOffset
	if spread and spread > 0 then
		-- Step sideways per egg so a multi-drop lays them out in a line rather
		-- than stacking them all on the same stud.
		offset += pivot.RightVector * (spread * EggsConfig.DropSpread)
	end
	local droppedEgg = SpawnsEggsService.SpawnEgg(eggName, eggScale, dropPosition + offset, false, eggArea, EggsConfig.BABY_SCALE_FRACTION, mutation)
	if droppedEgg then
		if nestSlotIndex then
			droppedEgg:SetAttribute("NestSlotIndex", nestSlotIndex)
		end
		AreaEggsService.DroppedEggs[droppedEgg] = true
	end

	return eggName
end

-- Puts everything the rig is holding back on the ground, fanned out. Used
-- wherever a carry ends involuntarily and completely - death, a guard catch, a
-- bat hit, the night reset. Hands back the dropped eggs' names, newest first.
local function DropAllEggs(rig: Model): { string }
	local dropped = {}
	-- Copied first: DropEgg mutates the carried list as it goes.
	local carried = table.clone(AreaEggsService.GetCarried(rig))
	for i = #carried, 1, -1 do
		local eggName = DropEgg(rig, carried[i], #dropped)
		if eggName then
			table.insert(dropped, eggName)
		end
	end
	return dropped
end

-- takes the rig off carrying duty and hands the egg models back to the caller
-- without respawning them on the ground - used when the eggs are being claimed
-- into a player's inventory (see ZoneTrackerService) rather than dropped.
-- Always a list, empty when the rig was carrying nothing.
function CarryEggsService.ClaimCarriedEggs(rig: Model): { Model }
	local claimed = table.clone(AreaEggsService.GetCarried(rig))
	if #claimed == 0 then
		return claimed
	end

	for _, egg in claimed do
		RemoveFromCarried(rig, egg)
	end
	RefreshCarrySpeed(rig)

	return claimed
end

-- forces everything the rig is currently carrying back onto the ground, exactly
-- like an explicit player drop request - used by EggGuardsService when a
-- guard catches its target. Hands back the dropped eggs' names (empty when the
-- rig was empty-handed) so a caller can tell the victim what they just lost.
function CarryEggsService.ForceDropEggs(rig: Model): { string }
	return DropAllEggs(rig)
end

-- Puts one more egg in the rig's hands. Returns false when it couldn't - the
-- rig is unusable, the egg is malformed, or its hands are already full.
-- ValidatePlayerCarryEgg checks capacity itself so it can explain the refusal;
-- the check here is what keeps NPC and admin callers honest.
function CarryEggsService.CarryEgg(rig: Model, egg: Model, isNPC: boolean?): boolean
	-- rig may be player character or any other rig
	local rootPart = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid: Humanoid? = rig:FindFirstChildWhichIsA("Humanoid")
	if not humanoid then
		warn(`Rig {rig.Name} doesn't have a humanoid, can't carry egg for it`)
		return false
	end
	local eggPart = egg.PrimaryPart
	if not eggPart then
		warn(`Egg {egg.Name} doesn't have a primary part therefore it can't be carried`)
		return false
	end
	if not rootPart or not eggPart then
		return false
	end

	-- Already on board (a double-fired prompt) - nothing to do, and re-adding
	-- would put the same model in the list twice.
	if table.find(AreaEggsService.GetCarried(rig), egg) then
		return false
	end

	if AreaEggsService.GetCarriedCount(rig) >= CarryCapacity(rig) then
		return false
	end

	local prompt = eggPart:FindFirstChild("CarryPrompt")
	if prompt then
		prompt:Destroy()
	end

	local secretHighlight = egg:FindFirstChild("SecretHighlight")
	if secretHighlight then
		secretHighlight:Destroy()
	end

	-- if the parent is a nest reparent it out of it
	local nest = egg.Parent
	if nest and nest:IsA("Model") then
		egg.Parent = SpawnedEggsFolder
	end

	for _, part in egg:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.Massless = true
			if part ~= egg.PrimaryPart then
				local weldToPrimary = part:FindFirstChildWhichIsA("WeldConstraint")
					or Instance.new("WeldConstraint", part)
				weldToPrimary.Part1 = part
				weldToPrimary.Part0 = egg.PrimaryPart
			end
		end
	end

	egg.Parent = rig

	local carried = AreaEggsService.CarriedEggs[rig]
	if not carried then
		carried = {}
		AreaEggsService.CarriedEggs[rig] = carried
		-- Only on the first egg: re-playing the looped carry animation on every
		-- pickup would restart it mid-stride.
		AnimationService.Play(rig, "Carry", true, Enum.AnimationPriority.Action)
	end
	table.insert(carried, egg)

	-- Seats this egg *and* re-packs the ones already on board, so the grid
	-- stays centred as it grows.
	LayoutCarriedEggs(rig)
	RefreshCarrySpeed(rig)

	-- Wired once per rig, with the first egg: all three events end the whole
	-- carry, so connecting them again for every egg would only fire the same
	-- drop-everything five times over.
	if not carryLifecycleTroves[rig] then
		local trove = Trove.new()
		carryLifecycleTroves[rig] = trove

		trove:Add(humanoid.Died:Connect(function()
			DropAllEggs(rig)
		end))
		if not isNPC then
			local player: Player? = Players:GetPlayerFromCharacter(rig)
			if player then
				trove:Add(player.CharacterRemoving:Connect(function()
					DropAllEggs(rig)
				end))
			end
		end
		trove:Add(rig.Destroying:Connect(function()
			DropAllEggs(rig)
		end))
	end

	return true
end

function CarryEggsService.ValidatePlayerCarryEgg(player: Player, egg: Model?)
	if not egg then
		return
	end

	local rig = GetRig(player)
	if not rig then
		return
	end

	local capacity = CarryCapacity(rig)
	if AreaEggsService.GetCarriedCount(rig) >= capacity then
		if capacity <= 1 then
			Notify.Send(player, "error", "You're already carrying an egg!")
		else
			Notify.Send(player, "error", `You can only carry {capacity} eggs!`)
		end
		return
	end

	local rootPart = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	local eggPart = egg.PrimaryPart
	if not rootPart or not eggPart then
		return
	end
	if (rootPart.Position - eggPart.Position).Magnitude > EggsConfig.CARRY_PROMPT_MAX_DISTANCE * 1.5 then
		warn(`Player {player.Name} is too far away from the egg, can't carry it `)
		return -- too far away (e.g. player moved right as the prompt fired)
	end

	-- The egg leaves its registry before the pickup and goes back if the pickup
	-- fails, so a refusal can't strand it as an egg nothing owns.
	if AreaEggsService.DroppedEggs[egg] then
		AreaEggsService.DroppedEggs[egg] = nil
		if CarryEggsService.CarryEgg(rig, egg) then
			TutorialService.CompleteSection(player, "Steal")
		else
			AreaEggsService.DroppedEggs[egg] = true
		end
		return
	end

	for _, placedEggs in AreaEggsService.EggsInNests do
		for _, placed in placedEggs do
			if placed.eggModel == egg then
				placed.eggModel = nil -- slot stays - the nest itself isn't going anywhere
				if CarryEggsService.CarryEgg(rig, egg) then
					TutorialService.CompleteSection(player, "Steal")
				else
					placed.eggModel = egg
				end
				return
			end
		end
	end

	-- not found in either table - someone else got to it first
	Notify.Send(player, "error", "Someone else grabbed that egg!")
end

-- One press drops one egg, the most recently picked up - so a player hauling a
-- full load can shed the slow one and keep the rest. Everything involuntary
-- (death, guards, bats, the night reset) still drops the lot.
local function ValidatePlayerDropEgg(player: Player)
	local rig = GetRig(player)
	if not rig then
		return
	end

	DropEgg(rig)
end

function CarryEggsService.Start(Services)
	Net:Connect(RemoteConfig.Eggs.DropEgg.Name, ValidatePlayerDropEgg)

	-- Both tables are keyed by rig, and CharacterRemoving normally clears them
	-- through DropAllEggs. This is the safety net for a character that goes
	-- away without it firing - a leaked Trove would otherwise hold the rig
	-- alive for the life of the server.
	Players.PlayerRemoving:Connect(function(player)
		local rig = player.Character
		if not rig then
			return
		end
		clearCarryTrove(rig)
		AreaEggsService.CarriedEggs[rig] = nil
	end)
end

return CarryEggsService
