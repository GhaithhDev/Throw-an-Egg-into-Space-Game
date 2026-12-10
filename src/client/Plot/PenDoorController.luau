--[[
	PenDoorController

	Swings every base's pen door (Tags.PenDoor) open when any character walks
	up to it, and shut again once everyone has moved away. Each door is two
	leaves, Left and Right, each a Model whose pivot sits on its hinge, so
	opening is just rotating that pivot around its up axis. Both leaves swing
	away from whoever triggered the open, so the door never swings into them.

	Purely client-side: the doors don't collide, so this is cosmetic, and
	every client runs the same check over every character, so all players
	see the same door open for the same person.
]]

--//Services
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local PenDoorConfig = require(ReplicatedStorage.Shared.Configs.PenDoorConfig)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)

--//Packages
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)

local LEAF_NAMES = { "Left", "Right" }

type Leaf = {
	model: Model,
	closedPivot: CFrame,
	-- Direction the leaf's free end moves in for a positive rotation about
	-- its hinge, so the open angle's sign can be picked to swing it away.
	positiveSwing: Vector3,
	tween: RBXScriptConnection?,
}

type Door = {
	center: Vector3,
	-- Horizontal, perpendicular to the door's plane: which side of the door
	-- a character is on is the sign of their offset along it.
	normal: Vector3,
	leaves: { Leaf },
	isOpen: boolean,
}

local PenDoorController = {}

local doors: { [Model]: Door } = {}

local function SwingLeaf(leaf: Leaf, target: CFrame, duration: number, easingStyle: Enum.EasingStyle)
	if leaf.tween then
		leaf.tween:Disconnect()
	end
	leaf.tween = ModelUtils.TweenPivot(leaf.model, target, duration, easingStyle, Enum.EasingDirection.Out)
end

local function OpenAwayFrom(door: Door, position: Vector3)
	door.isOpen = true
	local side = if (position - door.center):Dot(door.normal) >= 0 then 1 else -1
	local away = door.normal * -side
	for _, leaf in door.leaves do
		local sign = if leaf.positiveSwing:Dot(away) >= 0 then 1 else -1
		local target = leaf.closedPivot * CFrame.Angles(0, math.rad(PenDoorConfig.OPEN_ANGLE) * sign, 0)
		SwingLeaf(leaf, target, PenDoorConfig.OPEN_DURATION, PenDoorConfig.OPEN_EASING_STYLE)
	end
end

local function Close(door: Door)
	door.isOpen = false
	for _, leaf in door.leaves do
		SwingLeaf(leaf, leaf.closedPivot, PenDoorConfig.CLOSE_DURATION, PenDoorConfig.CLOSE_EASING_STYLE)
	end
end

local function AddDoor(instance: Instance)
	if not instance:IsA("Model") or doors[instance] or not instance:IsDescendantOf(Workspace) then
		return
	end

	local leaves: { Leaf } = {}
	for _, name in LEAF_NAMES do
		local leafModel = instance:FindFirstChild(name)
		if not leafModel or not leafModel:IsA("Model") then
			warn(`PenDoorController: '{instance:GetFullName()}' has no '{name}' leaf Model`)
			return
		end
		local closedPivot = leafModel:GetPivot()
		local toFreeEnd = leafModel:GetBoundingBox().Position - closedPivot.Position
		local alongLeaf = Vector3.new(toFreeEnd.X, 0, toFreeEnd.Z).Unit
		table.insert(leaves, {
			model = leafModel,
			closedPivot = closedPivot,
			positiveSwing = closedPivot.UpVector:Cross(alongLeaf),
			tween = nil,
		})
	end

	doors[instance] = {
		center = instance:GetBoundingBox().Position,
		normal = leaves[1].positiveSwing,
		leaves = leaves,
		isOpen = false,
	}
end

local function RemoveDoor(instance: Instance)
	local door = doors[instance :: Model]
	if not door then
		return
	end
	doors[instance :: Model] = nil
	for _, leaf in door.leaves do
		if leaf.tween then
			leaf.tween:Disconnect()
		end
	end
end

local function GetCharacterPositions(): { Vector3 }
	local positions = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local rootPart = character and character:FindFirstChild("HumanoidRootPart")
		if rootPart and rootPart:IsA("BasePart") then
			table.insert(positions, rootPart.Position)
		end
	end
	return positions
end

local function UpdateDoors()
	local positions = GetCharacterPositions()
	for _, door in doors do
		local nearestPosition: Vector3? = nil
		local nearestDistance = math.huge
		for _, position in positions do
			local distance = (position - door.center).Magnitude
			if distance < nearestDistance then
				nearestDistance = distance
				nearestPosition = position
			end
		end

		if not door.isOpen and nearestPosition and nearestDistance <= PenDoorConfig.OPEN_DISTANCE then
			OpenAwayFrom(door, nearestPosition)
		elseif door.isOpen and nearestDistance > PenDoorConfig.CLOSE_DISTANCE then
			Close(door)
		end
	end
end

function PenDoorController.Start()
	for _, instance in CollectionService:GetTagged(Tags.PenDoor) do
		AddDoor(instance)
	end
	CollectionService:GetInstanceAddedSignal(Tags.PenDoor):Connect(AddDoor)
	CollectionService:GetInstanceRemovedSignal(Tags.PenDoor):Connect(RemoveDoor)

	local sinceLastCheck = 0
	RunService.Heartbeat:Connect(function(deltaTime: number)
		sinceLastCheck += deltaTime
		if sinceLastCheck < PenDoorConfig.CHECK_INTERVAL then
			return
		end
		sinceLastCheck = 0
		UpdateDoors()
	end)
end

return PenDoorController
