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
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Controllers
local TrainingController = require(script.Parent.Parent.Plot.TrainingController)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)

--//CONSTS
local MOVE_AMOUNT = 6
local ANIMATION_DURATION = 3
local TRAINING_HEIGHT_OFFSET = .5 -- studs above the barbell model's top the popup starts at
local TRAINING_SIDE_SPREAD = 1 -- max sideways drift (along the barbell's right axis) per unit of rise

--//Cache
-- Resolved on first use, not at module scope: init.client.luau requires every
-- controller synchronously, so a wait out here stalls every controller queued
-- behind this one until the asset replicates.
local powerIncreaseGuiTemplate: Instance? = nil
local function PowerIncreaseGuiTemplate(): Instance
	if not powerIncreaseGuiTemplate then
		powerIncreaseGuiTemplate = InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets", "BillBoards", "PowerIncreaseGui" }, "PowerIncreaseOverHead")
	end
	return powerIncreaseGuiTemplate :: Instance
end
local localPlayer = Players.LocalPlayer
local random = Random.new()

local onTraining: BoolValue
local hidden = false -- SetHidden: no new popups while true

local PowerIncreaseOverHeadController = {}

-- Stops new "+X Power" popups while a full-screen panel (the Flappy Bird mini
-- game) is up; ones already floating just finish. Gains made meanwhile aren't
-- replayed afterwards.
function PowerIncreaseOverHeadController.SetHidden(value: boolean)
    hidden = value
end

-- While locked on the barbell the popup hangs off the barbell model rather
-- than the character: the curl moves the character's bounding box, and
-- drifting in the barbell's own axes keeps it from flying toward or away
-- from the camera. Anything else (UFO, rewards...) still pops over the head.
local function GetSpawnOriginAndDirection(): (Vector3?, Vector3)
    local training = onTraining.Value and TrainingController.GetTrainingModel()
    if training then
        local origin = ModelUtils.GetModelTop(training) + Vector3.yAxis * TRAINING_HEIGHT_OFFSET
        local sideways = training:GetPivot().RightVector * random:NextNumber(-TRAINING_SIDE_SPREAD, TRAINING_SIDE_SPREAD)
        return origin, (sideways + Vector3.yAxis).Unit
    end

    local character = localPlayer.Character
    if not character or not character.PrimaryPart then
        return nil, Vector3.yAxis
    end
    return ModelUtils.GetModelTop(character), Vector3.new(math.random(-1,1),1,math.random(-1,1)).Unit
end

local function RunPowerIncreaseAnimation(amount: number)
    local topPosition, movingDirection = GetSpawnOriginAndDirection()
    if not topPosition then
        return
    end

    local trove = Trove.new()

    local newPart = PartUtils.createInvisiblePart()
    trove:Add(newPart)
    newPart.Position = topPosition

    local newGui = PowerIncreaseGuiTemplate():Clone()
    trove:Add(newGui)
    newGui.PowerIncreaseAmount.Text = `+{NumberFormat.Format(amount)} Power`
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
    TweenService:Create(newGui.PowerIncreaseAmount, tweenInfo, {TextTransparency = 1}):Play()
    TweenService:Create(newGui.PowerIncreaseAmount.UIStroke, tweenInfo, {Transparency = 1}):Play()
    TweenService:Create(newGui.ImageLabel, tweenInfo, {ImageTransparency = 1}):Play()

    task.delay(ANIMATION_DURATION, function()
        trove:Destroy()
    end)
end

function PowerIncreaseOverHeadController.Start()
    local powerValue = PlayerDataClient.Await("Power") :: NumberValue
    onTraining = PlayerDataClient.Await(TrainingConfig.X2Boost.ON_TRAINING_VALUE) :: BoolValue

    -- Seeded before connecting so the initial data sync's value doesn't read as a gain.
    local lastPower = powerValue.Value

    powerValue:GetPropertyChangedSignal("Value"):Connect(function()
        local delta = powerValue.Value - lastPower
        lastPower = powerValue.Value
        if delta <= 0 or hidden then
            return
        end
        RunPowerIncreaseAnimation(delta)
    end)
end

return PowerIncreaseOverHeadController
