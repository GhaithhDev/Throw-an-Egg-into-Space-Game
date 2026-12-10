--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Pacakges
local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local PartUtils = require(ReplicatedStorage.Shared.Packages.PartUtils)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Configs
local TreadmillConfig = require(ReplicatedStorage.Shared.Configs.TreadmillConfig)

--//Controllers
local TreadmillController = require(script.Parent.Parent.Plot.TreadmillController)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)

--//CONSTS
local MOVE_AMOUNT = 6
local ANIMATION_DURATION = 3
local TREADMILL_HEIGHT_OFFSET = .5 -- studs above the treadmill model's top the popup starts at
local TREADMILL_SIDE_SPREAD = 1 -- max sideways drift (along the treadmill's right axis) per unit of rise

--//Cache
-- Resolved on first use, not at module scope: init.client.luau requires every
-- controller synchronously, so a wait out here stalls every controller queued
-- behind this one until the asset replicates.
local speedIncreaseGuiTemplate: Instance? = nil
local function SpeedIncreaseGuiTemplate(): Instance
	if not speedIncreaseGuiTemplate then
		speedIncreaseGuiTemplate = InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets", "BillBoards", "SpeedIncreaseGui" }, "SpeedIncreaseOverHead")
	end
	return speedIncreaseGuiTemplate :: Instance
end
local localPlayer = Players.LocalPlayer
local random = Random.new()

local onTreadmill: BoolValue
local hidden = false -- SetHidden: no new popups while true

local SpeedIncreaseOverHeadController = {}

-- Stops new "+X Speed" popups while a full-screen panel (the Flappy Bird mini
-- game) is up; ones already floating just finish. Gains made meanwhile aren't
-- replayed afterwards.
function SpeedIncreaseOverHeadController.SetHidden(value: boolean)
    hidden = value
end

-- While locked on the treadmill the popup hangs off the treadmill model rather
-- than the character: the run cycle bobs the character's bounding box, and
-- drifting in the treadmill's own axes keeps it from flying toward or away
-- from the camera. Anything else (UFO, rewards...) still pops over the head.
local function GetSpawnOriginAndDirection(): (Vector3?, Vector3)
    local treadmill = onTreadmill.Value and TreadmillController.GetTreadmillModel()
    if treadmill then
        local origin = ModelUtils.GetModelTop(treadmill) + Vector3.yAxis * TREADMILL_HEIGHT_OFFSET
        local sideways = treadmill:GetPivot().RightVector * random:NextNumber(-TREADMILL_SIDE_SPREAD, TREADMILL_SIDE_SPREAD)
        return origin, (sideways + Vector3.yAxis).Unit
    end

    local character = localPlayer.Character
    if not character or not character.PrimaryPart then
        return nil, Vector3.yAxis
    end
    return ModelUtils.GetModelTop(character), Vector3.new(math.random(-1,1),1,math.random(-1,1)).Unit
end

local function RunSpeedIncreaseAnimation(amount: number)
    local topPosition, movingDirection = GetSpawnOriginAndDirection()
    if not topPosition then
        return
    end

    local trove = Trove.new()

    local newPart = PartUtils.createInvisiblePart()
    trove:Add(newPart)
    newPart.Position = topPosition

    local newGui = SpeedIncreaseGuiTemplate():Clone()
    trove:Add(newGui)
    newGui.SpeedIncreaseAmount.Text = `+{NumberFormat.Format(amount)} Speed`
    newGui.Adornee = newPart
    newGui.Parent = newPart

    local tweenInfo = TweenInfo.new(ANIMATION_DURATION, Enum.EasingStyle.Linear, Enum.EasingDirection.In)

    --movingAnimation
    TweenService:Create(
        newPart,
        tweenInfo,
        {Position = topPosition + movingDirection * MOVE_AMOUNT * ANIMATION_DURATION}
    ):Play()

    --fadingAnimation
    TweenService:Create(newGui.SpeedIncreaseAmount, tweenInfo, {TextTransparency = 1}):Play()
    TweenService:Create(newGui.SpeedIncreaseAmount.UIStroke, tweenInfo, {Transparency = 1}):Play()
    TweenService:Create(newGui.ImageLabel, tweenInfo, {ImageTransparency = 1}):Play()

    task.delay(ANIMATION_DURATION, function()
        trove:Destroy()
    end)
end

function SpeedIncreaseOverHeadController.Start()
    local speedValue = PlayerDataClient.Await("Speed") :: NumberValue
    onTreadmill = PlayerDataClient.Await(TreadmillConfig.X2Boost.ON_TREADMILL_VALUE) :: BoolValue

    -- Seeded before connecting so the initial data sync's value doesn't read as a gain.
    local lastSpeed = speedValue.Value

    speedValue:GetPropertyChangedSignal("Value"):Connect(function()
        local delta = speedValue.Value - lastSpeed
        lastSpeed = speedValue.Value
        if delta <= 0 or hidden then
            return
        end
        RunSpeedIncreaseAnimation(delta)
    end)
end

return SpeedIncreaseOverHeadController
