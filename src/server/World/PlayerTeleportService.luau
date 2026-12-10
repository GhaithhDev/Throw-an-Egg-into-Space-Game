--[[
	PlayerTeleportService

	Moves a player's character home: onto their own base (the plot's
	PlotSpawnLocations part, which is what PlotBaseSpawner pivots the base
	model to), or the world SpawnLocation while the base isn't built.
	PlotStart uses it to start players who finished the tutorial at their
	base, and ZoneTrackerService to rescue someone who fell off the map.

	A treadmill lock re-pins its player every Heartbeat and would beat a plain
	PivotTo, so it's released first.

	Landing: the spot's facing is flattened to yaw (a pitched character CFrame
	tips the humanoid), and the character is stood on whatever collidable floor
	a raycast finds under it, skipping rigs already standing there.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local TeleportConfig = require(ReplicatedStorage.Shared.Configs.TeleportConfig)

--//Services
local PlotAssignment = require(ServerScriptService.Server.Plot.PlotAssignment)
local PlotBaseSpawner = require(ServerScriptService.Server.Plot.PlotBaseSpawner)
local TreadmillService = require(ServerScriptService.Server.Plot.TreadmillService)

local PlayerTeleportService = {}

local function GetRig(player: Player): (Model?, Humanoid?, BasePart?)
	local rig = player.Character
	if not rig or not rig.Parent then
		return nil
	end
	local humanoid = rig:FindFirstChildWhichIsA("Humanoid")
	local rootPart = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not rootPart then
		return nil
	end
	return rig, humanoid, rootPart
end

-- The player's own base, nil until they have a plot and it's built.
local function GetBaseCFrame(player: Player): CFrame?
	local plotFolder = PlotAssignment.GetOwnedPlotFolder(player)
	local plotNumber = plotFolder and PlotBaseSpawner.GetPlotNumber(plotFolder)
	local spawnLocation = plotNumber and PlotBaseSpawner.GetSpawnLocation(plotNumber)
	return spawnLocation and spawnLocation.CFrame
end

-- The Y of the first collidable, non-rig surface under `position`, or nil.
local function FindFloorY(position: Vector3, rig: Model): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local excluded: { Instance } = { rig }

	local origin = position + Vector3.new(0, TeleportConfig.FLOOR_RAY_UP, 0)
	local direction = Vector3.new(0, -TeleportConfig.FLOOR_RAY_DOWN, 0)

	for _ = 1, TeleportConfig.FLOOR_RAY_MAX_RIG_SKIPS + 1 do
		params.FilterDescendantsInstances = excluded
		local result = Workspace:Raycast(origin, direction, params)
		if not result then
			return nil
		end

		-- Whoever is standing on the spot isn't the floor: step past their
		-- whole model and cast again.
		local hitModel = result.Instance:FindFirstAncestorWhichIsA("Model")
		if hitModel and hitModel:FindFirstChildWhichIsA("Humanoid") then
			table.insert(excluded, hitModel)
			continue
		end

		return result.Position.Y
	end
	return nil
end

local function LandingCFrame(target: CFrame, rig: Model, humanoid: Humanoid, rootPart: BasePart): CFrame
	local look = target.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 1e-3 then
		look = rig:GetPivot().LookVector * Vector3.new(1, 0, 1)
	end
	if look.Magnitude < 1e-3 then
		look = Vector3.zAxis
	end

	local floorY = FindFloorY(target.Position, rig) or target.Position.Y
	local standHeight = humanoid.HipHeight + rootPart.Size.Y / 2
	local position = Vector3.new(target.Position.X, floorY + standHeight, target.Position.Z)
	return CFrame.lookAt(position, position + look.Unit)
end

-- Streams `target` in for the player, then stands their character on the
-- floor under it, facing its yaw. Yields. Returns false if there's no live
-- character to move.
function PlayerTeleportService.TeleportToCFrame(player: Player, target: CFrame): boolean
	local rig, humanoid, rootPart = GetRig(player)
	if not (rig and humanoid and rootPart) then
		return false
	end

	TreadmillService.ReleaseLock(player)

	-- StreamingEnabled: the ground there may not be on the player's client yet,
	-- and the client simulates its own character, so it would fall through.
	pcall(player.RequestStreamAroundAsync, player, target.Position)
	if not rig.Parent then
		return false
	end

	rootPart.AssemblyLinearVelocity = Vector3.zero
	rootPart.AssemblyAngularVelocity = Vector3.zero
	rig:PivotTo(LandingCFrame(target, rig, humanoid, rootPart))
	return true
end

-- Sends the player home to their own base, or to the world SpawnLocation if
-- the base isn't ready.
function PlayerTeleportService.TeleportToBase(player: Player): boolean
	local spawnLocation = Workspace:FindFirstChildWhichIsA("SpawnLocation")
	local destination = GetBaseCFrame(player) or (spawnLocation and spawnLocation.CFrame)
	if not destination then
		return false
	end
	return PlayerTeleportService.TeleportToCFrame(player, destination)
end

return PlayerTeleportService
