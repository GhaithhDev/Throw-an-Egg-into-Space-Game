--This service spawns a cluster of eggs at every workspace.Functional.EggsAreas part and
--keeps track of what eggs are spawned in each area and their states

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local SpawnsEggsService = require(ServerScriptService.Server.Eggs.SpawnsEggsService)

--//Configs
local CarrySpeedConfig = require(ReplicatedStorage.Shared.Configs.CarrySpeedConfig)
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Vector3Utils = require(ReplicatedStorage.Shared.Packages.Vector3Utils)

--//Cache
local AreaEggsService = {}
-- [areaName] = { { eggModel = Model?, nestModel = Model, position = Vector3, radius = number }, ... }
-- One permanent slot per nest - eggModel is nil while the slot is empty (egg
-- carried away). Slots are never removed once created (see Place/RestockNest)
-- so a slot's index into this array is a stable id an egg can carry forward
-- as its "NestSlotIndex" attribute across carry/drop/re-spawn.
AreaEggsService.EggsInNests = {}
-- [rig] = { Model, ... } in pickup order, for the rig carrying them (player
-- character or NPC). A rig carrying nothing is *absent*, never an empty list:
-- an empty table is truthy, and several call sites gate on
-- `if CarriedEggs[rig] then`. CarryEggsService owns every write; readers should
-- go through the accessors below.
--
-- It lives here rather than in CarryEggsService to break a require cycle -
-- TreadmillService reads it to recompute carry speed, and CarryEggsService
-- requires TreadmillService.
AreaEggsService.CarriedEggs = {}
AreaEggsService.DroppedEggs = {}

-- The eggs a rig is carrying, oldest first. Always a list, empty when none -
-- callers that need "is it carrying anything" should use GetCarriedCount.
function AreaEggsService.GetCarried(rig: Model): { Model }
	return AreaEggsService.CarriedEggs[rig] or {}
end

function AreaEggsService.GetCarriedCount(rig: Model): number
	local carried = AreaEggsService.CarriedEggs[rig]
	return if carried then #carried else 0
end

-- The carried egg from the harshest area, by CarrySpeedConfig's modifier - the
-- one that sets the carrier's walk speed, since the penalties don't stack.
function AreaEggsService.GetSlowestCarried(rig: Model): Model?
	local slowest: Model?, slowestModifier: number?
	for _, egg in AreaEggsService.GetCarried(rig) do
		local modifier = CarrySpeedConfig.GetModifier(egg:GetAttribute("Area"))
		if not slowestModifier or modifier < slowestModifier then
			slowest, slowestModifier = egg, modifier
		end
	end
	return slowest
end

type PlacedEgg = { eggModel: Model?, nestModel: Model, position: Vector3, radius: number }

local AreaEndAtFolder: Folder

-- [areaName] = its workspace.Functional.SpawnEggFloors part. Filled lazily by
-- GetAreaFloor rather than in Start: services start in no particular order
-- (init.server.luau task.spawns each Start), and EggGuardsService runs its
-- first think() the moment a guard spawns, which can land before this
-- service's Start. Hits are re-validated against floor.Parent so a floor
-- replaced in Studio doesn't leave a dead reference behind.
local areaFloors: { [string]: BasePart } = {}

-- Eggs spawned since the last yield - SpawnEggsInAllAreas resets it, Place
-- bumps it and yields a frame every NEST_RESET_BATCH_SIZE so a full reset's
-- clone/replication cost is spread instead of landing in one frame.
local spawnedSinceYield = 0

-- Spawn announcements (SecretEggSpawned) waiting for FlushSpawnAnnouncements -
-- held back so a night reset's Secrets and Eternal all announce together at
-- the start of the morning rather than mid-night behind the barrier.
local pendingAnnouncements: { { eggName: string, area: string } } = {}

-- Rolls each fresh nest egg's mutation (MutationsConfig.RollEggMutation).
local mutationRng = Random.new()

-- Clusters EggsInEachArea nests around an EggsAreas marker part: the first two
-- touch at the marker, every later one touches a random already-placed nest.
-- MinX/MaxX (NumberValue children) bound the cluster along X.
local function SpawnEggsInArea(area: BasePart)
    local placedEggs: { PlacedEgg } = {}
    AreaEggsService.EggsInNests[area.Name] = placedEggs

    if EggsConfig.EggsInEachArea <= 0 then
        return
    end

    local minX = (area:FindFirstChild("MinX") :: NumberValue).Value
    local maxX = (area:FindFirstChild("MaxX") :: NumberValue).Value
    local groundY = area.Position.Y

    local function IsFree(position: Vector3, radius: number): boolean
        for _, placed in placedEggs do
            local minDistance = radius + placed.radius + EggsConfig.EGG_PLACEMENT_PADDING
            local distance = (Vector2.new(position.X, position.Z) - Vector2.new(placed.position.X, placed.position.Z)).Magnitude
            if distance < minDistance then
                return false
            end
        end
        return true
    end

    local function Place(position: Vector3, eggName: string, eggScale: number, radius: number)
        local mutation = MutationsConfig.RollEggMutation(mutationRng)
        local eggModel = SpawnsEggsService.SpawnEgg(eggName, eggScale, position, true, area.Name, EggsConfig.BABY_SCALE_FRACTION, mutation)
        if eggModel then
            -- SpawnEgg(addNest = true) reparents eggModel into a nest Model
            -- before returning - grab that as the slot's permanent nest.
            local nestModel = eggModel.Parent :: Model
            table.insert(placedEggs, { eggModel = eggModel, nestModel = nestModel, position = position, radius = radius })
            eggModel:SetAttribute("NestSlotIndex", #placedEggs)

            -- Only fresh rolls announce - RestockNest re-spawns an egg that was
            -- already announced when it first landed in the nest.
            if EggsConfig.Eggs[eggName].Rarity == "Secret" then
                table.insert(pendingAnnouncements, { eggName = eggName, area = area.Name })
            end

            spawnedSinceYield += 1
            if spawnedSinceYield >= EggsConfig.NEST_RESET_BATCH_SIZE then
                spawnedSinceYield = 0
                task.wait()
            end
        end
    end

    -- Slot 1's radius is picked before spawning either seed egg, so the pair can be
    -- built symmetrically around area.Position (see slot 2 below).
    local firstName, firstScale = EggsConfig.GetRandomEgg(area.Name)
    local firstRadius = SpawnsEggsService.GetEggFootprintRadius(firstName, firstScale, EggsConfig.BABY_SCALE_FRACTION)
    if not firstRadius then
        return
    end
    firstRadius *= EggsConfig.NEST_SCALE_MULTIPLIER

    if EggsConfig.EggsInEachArea == 1 then
        Place(Vector3.new(math.clamp(area.Position.X, minX, maxX), groundY, area.Position.Z), firstName, firstScale, firstRadius)
        return
    end

    local secondName, secondScale = EggsConfig.GetRandomEgg(area.Name)
    local secondRadius = SpawnsEggsService.GetEggFootprintRadius(secondName, secondScale, EggsConfig.BABY_SCALE_FRACTION)
    if not secondRadius then
        return
    end
    secondRadius *= EggsConfig.NEST_SCALE_MULTIPLIER

    -- Split the pair along X (the area's bounded axis) so they touch each other
    -- exactly at area.Position:
    -- (spot1 + directionToCenter1 * radius1 + spot2 + directionToCenter2 * radius2) / 2
    --   == area.Position, with directionToCenter1 = +X and directionToCenter2 = -X.
    local touchGap = EggsConfig.EGG_PLACEMENT_PADDING
    local unclampedFirstX = area.Position.X - firstRadius - touchGap / 2
    local unclampedSecondX = area.Position.X + secondRadius + touchGap / 2

    -- Clamping each side independently could pull them closer than touchGap allows
    -- (e.g. if area.Position sits right at MinX/MaxX instead of centered between them).
    -- Shift the whole pair together instead, so their separation - and the no-overlap
    -- guarantee - is preserved even if that means the seam isn't exactly on area.Position.
    local shift = 0
    if unclampedFirstX < minX then
        shift = minX - unclampedFirstX
    elseif unclampedSecondX > maxX then
        shift = maxX - unclampedSecondX
    end

    local firstPosition = Vector3.new(unclampedFirstX + shift, groundY, area.Position.Z)
    local secondPosition = Vector3.new(unclampedSecondX + shift, groundY, area.Position.Z)

    Place(firstPosition, firstName, firstScale, firstRadius)
    Place(secondPosition, secondName, secondScale, secondRadius)

    -- Every egg after the seed pair just touches a random already-placed egg: pick an
    -- anchor, pick a random angle around it, and sit right up against it. Retry with a
    -- different anchor/angle if that spot bumps into some other already-placed egg.
    for _ = 3, EggsConfig.EggsInEachArea do
        local eggName, eggScale = EggsConfig.GetRandomEgg(area.Name)
        local eggRadius = SpawnsEggsService.GetEggFootprintRadius(eggName, eggScale, EggsConfig.BABY_SCALE_FRACTION)
        if not eggRadius then
            continue
        end
        local nestRadius = eggRadius * EggsConfig.NEST_SCALE_MULTIPLIER

        local placed = false
        for i = 1, EggsConfig.EGG_PLACEMENT_MAX_ATTEMPTS do
            local anchor = placedEggs[math.random(1, #placedEggs)]
            local angle = math.random() * math.pi * 2
            local distance = anchor.radius + nestRadius + touchGap
            local candidate = Vector3.new(
                math.clamp(anchor.position.X + math.cos(angle) * distance, minX, maxX),
                groundY,
                anchor.position.Z + math.sin(angle) * distance
            )
            if IsFree(candidate, nestRadius) or i == EggsConfig.EGG_PLACEMENT_MAX_ATTEMPTS then
                if i == EggsConfig.EGG_PLACEMENT_MAX_ATTEMPTS then
                    warn(`AreaEggsService: An egg in {area} will overlap with another egg, couldn't find a better spot after {EggsConfig.EGG_PLACEMENT_MAX_ATTEMPTS} attempts`)
                end
                Place(candidate, eggName, eggScale, nestRadius)
                placed = true
                break
            end
        end

        if not placed then
            warn(`AreaEggsService: couldn't find a free spot for a {eggName} in {area.Name} after {EggsConfig.EGG_PLACEMENT_MAX_ATTEMPTS} attempts - skipped`)
        end
    end
end

local function ClearEggsInAllAreas()
    local destroyed = 0
    for _, placedEggs in AreaEggsService.EggsInNests do
        for _, placed in placedEggs do
            placed.nestModel:Destroy() -- cascades to the egg too, if occupied
            destroyed += 1
            if destroyed >= EggsConfig.NEST_RESET_BATCH_SIZE then
                destroyed = 0
                task.wait()
            end
        end
    end
    table.clear(AreaEggsService.EggsInNests)
end

-- One marker part per area under workspace.Functional.EggsAreas, named after
-- the area - areas without one simply get no eggs.
local function SpawnEggsInAllAreas()
    ClearEggsInAllAreas()
    spawnedSinceYield = 0
    for _, area in workspace.Functional.EggsAreas:GetChildren() do
        if not area:IsA("BasePart") then
            continue
        end
        if not EggsConfig.EggsPerArea[area.Name] then
            warn(`AreaEggsService: {area:GetFullName()} has no EggsConfig.EggsPerArea pool - skipped`)
            continue
        end
        SpawnEggsInArea(area)
    end
end

-- Which area (by name) a ground position currently falls in, judged purely by
-- Z against workspace.Functional.AreaEndAt's per-area boundary Parts - walks
-- EggsConfig.AreaOrder (closest-to-spawn first) and returns the first area
-- whose boundary the position is still short of. Independent of any egg's
-- own "Area" attribute (that tracks origin, not current location).
function AreaEggsService.GetAreaAtPosition(position: Vector3): string?
    if not AreaEndAtFolder then
        return nil -- called before Start (see areaFloors for the start-order story)
    end
    for _, areaName in EggsConfig.AreaOrder do
        local boundary = AreaEndAtFolder:FindFirstChild(areaName)
        if boundary and position.Z > boundary.Position.Z then
            return areaName
        end
    end
    return nil
end

-- The SpawnEggFloors part named after `area` - the walkable ground of that area,
-- which is what "in the area" means for IsPositionInArea.
-- nil for an area with no floor part yet (LavaLands/OceanDepths/AncientLands).
function AreaEggsService.GetAreaFloor(area: string): BasePart?
    local cached = areaFloors[area]
    if cached and cached.Parent then
        return cached
    end

    local floorsFolder = workspace.Functional:FindFirstChild("SpawnEggFloors")
    local floor = floorsFolder and floorsFolder:FindFirstChild(area)
    if not (floor and floor:IsA("BasePart")) then
        areaFloors[area] = nil
        return nil
    end

    areaFloors[area] = floor
    return floor
end

-- Whether a world position is standing on `area`'s floor: over it in XZ (with
-- `padding` studs of slack past the edge) and no more than `maxHeight` studs
-- above its top surface. Y is otherwise ignored - players jump, stand on
-- nests, and the floors never overlap in XZ - and there's no lower bound
-- either, since dropping off a terrace edge means leaving the XZ box anyway.
-- Both tests run in the floor's own axes so a rotated floor still works.
-- Always false for an area with no floor part.
function AreaEggsService.IsPositionInArea(position: Vector3, area: string, padding: number?, maxHeight: number?): boolean
    local floor = AreaEggsService.GetAreaFloor(area)
    if not floor then
        return false
    end
    if not Vector3Utils.isInsideBoxXZ(position, floor, padding) then
        return false
    end
    if maxHeight then
        local localY = floor.CFrame:PointToObjectSpace(position).Y
        if localY > floor.Size.Y / 2 + maxHeight then
            return false
        end
    end
    return true
end

-- Places a fresh egg back into the nest slot it originally came from (see
-- the NestSlotIndex attribute threaded through CarryEggsService's carry/drop
-- handling). No-ops if the slot can't be found - a rare edge case, not worth
-- a fallback that could reintroduce a retrieval loop. The egg keeps its
-- mutation: a guard bringing back a stolen Gold egg puts a Gold egg back.
function AreaEggsService.RestockNest(area: string, nestSlotIndex: number?, eggName: string, eggScale: number, mutation: string?)
    local slots = AreaEggsService.EggsInNests[area]
    local slot = slots and nestSlotIndex and slots[nestSlotIndex]
    if not (slot and slot.nestModel and slot.nestModel.Parent) then
        return
    end

    local eggModel = SpawnsEggsService.SpawnEgg(eggName, eggScale, slot.position, false, area, EggsConfig.BABY_SCALE_FRACTION, mutation)
    if not eggModel then
        return
    end

    eggModel.Parent = slot.nestModel
    eggModel:SetAttribute("NestSlotIndex", nestSlotIndex)
    slot.eggModel = eggModel
end

-- Swaps whatever egg sits in a random occupied nest of `area` for eggName,
-- nest and all - the new egg gets a nest sized for itself. Returns false if
-- the area has no occupied nest.
local function PlaceInRandomNest(area: string, eggName: string, eggScale: number): boolean
    local candidates = {}
    for slotIndex, slot in AreaEggsService.EggsInNests[area] or {} do
        if slot.eggModel and slot.eggModel.Parent then
            table.insert(candidates, slotIndex)
        end
    end
    if #candidates == 0 then
        warn(`AreaEggsService: no occupied nest in {area} to put {eggName} in`)
        return false
    end

    local slotIndex = candidates[math.random(#candidates)]
    local slot = AreaEggsService.EggsInNests[area][slotIndex]
    local mutation = MutationsConfig.RollEggMutation(mutationRng)
    local eggModel = SpawnsEggsService.SpawnEgg(eggName, eggScale, slot.position, true, area, EggsConfig.BABY_SCALE_FRACTION, mutation)
    if not eggModel then
        return false
    end

    slot.nestModel:Destroy() -- takes the egg it held with it
    slot.nestModel = eggModel.Parent :: Model
    slot.eggModel = eggModel
    eggModel:SetAttribute("NestSlotIndex", slotIndex)
    return true
end

-- Clears every nest on the map (destroying whatever egg each one currently
-- holds, if any - an unstolen Eternal included) and repopulates all of them
-- fresh - the "as if the server just started" reset NestResetService runs on
-- its periodic night event.
--
-- eternalEggName (an Eternal night) places that Eternal into a random nest of
-- its area and queues its announcement. Announcements go out on
-- FlushSpawnAnnouncements, which NestResetService calls when morning starts.
function AreaEggsService.ResetAllNests(eternalEggName: string?)
    SpawnEggsInAllAreas()

    if eternalEggName then
        local area
        for _, eternal in EggsConfig.GetEternalEggs() do
            if eternal.Name == eternalEggName then
                area = eternal.Area
                break
            end
        end
        if not area then
            warn(`AreaEggsService: {eternalEggName} isn't an Eternal egg in any EggsPerArea pool`)
        elseif PlaceInRandomNest(area, eternalEggName, EggsConfig.RollGlobalScalePercent()) then
            table.insert(pendingAnnouncements, { eggName = eternalEggName, area = area })
        end
    end
end

-- Sends every queued spawn announcement to all players.
function AreaEggsService.FlushSpawnAnnouncements()
    local announcements = pendingAnnouncements
    pendingAnnouncements = {}
    local remote = Net:RemoteEvent(RemoteConfig.Notifications.SecretEggSpawned.Name)
    for _, announcement in announcements do
        remote:FireAllClients(announcement.eggName, announcement.area)
    end
end

-- Destroys every egg currently lying dropped in the wild (voluntarily dropped
-- or force-dropped by a guard catch) - these sit outside any nest Model, so
-- ResetAllNests/ClearEggsInAllAreas never touches them on its own.
function AreaEggsService.ClearDroppedEggs()
    for eggModel in AreaEggsService.DroppedEggs do
        eggModel:Destroy()
    end
    table.clear(AreaEggsService.DroppedEggs)
end

function AreaEggsService.Start(Services)
    SpawnsEggsService = Services.SpawnsEggsService
    AreaEndAtFolder = workspace.Functional.AreaEndAt
    SpawnEggsInAllAreas()
    AreaEggsService.FlushSpawnAnnouncements()
end

return AreaEggsService