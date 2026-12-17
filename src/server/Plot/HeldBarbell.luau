--!strict
--[[
	HeldBarbell

	The barbell in a training player's hands, seen by everyone: a copy of their
	level's (Shared.Assets.BaseModels.<MODELS_FOLDER>.<level>.<BARBELL_NAME>,
	pivot at the middle of the bar, the bar along its X axis) welded to their
	right hand so the bar lies across both palms. The curl animation moves the
	arms together, so the one weld is enough. TrainingService holds and drops it.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

local HELD_NAME = "HeldBarbell"
local SHOULDER_ATTACHMENT = "RightShoulderRigAttachment"

local HeldBarbell = {}

local function Template(level: number): Model?
	local stations = ReplicatedStorage.Shared.Assets.BaseModels:FindFirstChild(TrainingConfig.MODELS_FOLDER)
	local station = stations and stations:FindFirstChild(tostring(level))
	local barbell = station and station:FindFirstChild(TrainingConfig.BARBELL_NAME)
	return if barbell and barbell:IsA("Model") then barbell else nil
end

-- From the right palm to the middle of the bar: as far in as the right arm
-- hangs out from the middle of the chest. Read off the rig's attachments, which
-- are there whether its joints are Motor6Ds or AnimationConstraints. Zero on a
-- rig without them (R6).
local function PalmToMiddle(character: Model): number
	local torso = character:FindFirstChild("UpperTorso")
	local arm = character:FindFirstChild("RightUpperArm")
	local onTorso = torso and torso:FindFirstChild(SHOULDER_ATTACHMENT)
	local onArm = arm and arm:FindFirstChild(SHOULDER_ATTACHMENT)
	if onTorso and onTorso:IsA("Attachment") and onArm and onArm:IsA("Attachment") then
		return onTorso.Position.X - onArm.Position.X
	end
	return 0
end

-- The hand, and where the bar sits in it.
local function Grip(character: Model): (BasePart?, CFrame)
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not (hand and hand:IsA("BasePart")) then
		return nil, CFrame.identity
	end
	local attachment = hand:FindFirstChild("RightGripAttachment")
	local palm = if attachment and attachment:IsA("Attachment") then attachment.Position else Vector3.yAxis * -hand.Size.Y / 2
	return hand, CFrame.new(palm - Vector3.xAxis * PalmToMiddle(character))
end

local function WeldTo(barbell: Model, hand: BasePart)
	for _, part in barbell:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = hand
			weld.Part1 = part
			weld.Parent = part
		end
	end
end

-- Puts `level`'s barbell in the player's hands, replacing any they hold.
function HeldBarbell.Hold(player: Player, level: number)
	HeldBarbell.Drop(player)
	local character = player.Character
	local template = Template(level)
	if not template then
		warn(`[HeldBarbell] no barbell for level {level}`)
		return
	end
	local hand, grip = nil, CFrame.identity
	if character then
		hand, grip = Grip(character)
	end
	if not hand then
		return
	end
	local barbell = template:Clone()
	barbell.Name = HELD_NAME
	barbell:PivotTo(hand.CFrame * grip)
	WeldTo(barbell, hand)
	barbell.Parent = character
end

function HeldBarbell.Drop(player: Player)
	local held = player.Character and player.Character:FindFirstChild(HELD_NAME)
	if held then
		held:Destroy()
	end
end

return HeldBarbell
