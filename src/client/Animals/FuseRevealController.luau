--[[
	FuseRevealController

	The 3D payoff after a fuse, played locally once the server has rolled: the
	three pets pop in above the fuse station, spiral into the middle until a
	flash, and the fused pet bursts out of it, spinning while the roll ticks above it.
	Once the roll and weight have been shown the fused pet arcs into the camera,
	landing as FuseService hands over its Tool.

	The stage is out in front of the fuse machine, on the side the player is
	standing, with the camera looking back at the machine. The player stands
	where the reveal plays out, so their own character is hidden for it.

	Every model here is a local clone, so nobody else sees the reveal and none
	of it is real game state. The models are borrowed through TemplateLoans
	before the player is hidden; one that can't be fetched is left out.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local FuseConfig = require(ReplicatedStorage.Shared.Configs.FuseConfig)
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local ConfettiController = require(script.Parent.Parent.Confetti.ConfettiController)
local FlashScreen = require(script.Parent.Parent.UIEffects.FlashScreen)
local HideHUDController = require(script.Parent.Parent.UI.HideHUDController)
local PopupController = require(script.Parent.Parent.UI.PopupController)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local TemplateLoans = require(script.Parent.Parent.Templates.TemplateLoans)

local localPlayer = Players.LocalPlayer

local HUD_HOLD = "FuseReveal"
local HIDE_CHARACTER_STEP = "FuseRevealHideCharacter"
local FONT = Font.new("rbxasset://fonts/families/DenkOne.json", Enum.FontWeight.Bold)
local GAIN_COLOR = Color3.fromRGB(85, 255, 0)
local LOSS_COLOR = Color3.fromRGB(255, 70, 70)

-- One of the pets put in.
export type FusedPet = { Name: string, Mutation: string? }
export type FuseResult = { AnimalName: string, WeightKg: number, Roll: number, Mutation: string? }

type Prop = { Model: Model, FullScale: number }

local FuseRevealController = {}

local function PlaySfx(name: string)
	SoundController.PlayLocalSound(SoundService.SFX:FindFirstChild(name))
end

local function FormatRoll(roll: number): string
	local percent = math.round(roll * 100)
	return if percent >= 0 then `+{percent}%` else `{percent}%`
end

local function EaseOutBack(alpha: number): number
	local c1 = 1.70158
	local c3 = c1 + 1
	return 1 + c3 * (alpha - 1) ^ 3 + c1 * (alpha - 1) ^ 2
end

-- Calls step(alpha) every frame for `duration` seconds, alpha running 0 to 1,
-- and returns once it has been called with 1.
local function Animate(duration: number, step: (alpha: number) -> ())
	local startedAt = os.clock()
	while true do
		local alpha = math.min((os.clock() - startedAt) / duration, 1)
		step(alpha)
		if alpha >= 1 then
			return
		end
		RunService.RenderStepped:Wait()
	end
end

-- An anchored, inert clone sized so its longest side is `size` studs. Pet
-- templates are NPC rigs, so their Humanoid goes too - anchored parts have no
-- use for it.
local function CreateProp(template: Instance?, size: number, parent: Instance): Prop?
	if not (template and template:IsA("Model")) then
		return nil
	end

	local model = template:Clone()
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
		elseif descendant:IsA("Humanoid") or descendant:IsA("BaseScript") or descendant:IsA("ProximityPrompt") then
			descendant:Destroy()
		end
	end

	local _, extents = model:GetBoundingBox()
	local longest = math.max(extents.X, extents.Y, extents.Z)
	if longest <= 0 then
		model:Destroy()
		return nil
	end

	local fullScale = model:GetScale() * size / longest
	model:ScaleTo(fullScale * 0.05)
	model.Parent = parent
	return { Model = model, FullScale = fullScale }
end

local function SetPropScale(prop: Prop, fraction: number)
	prop.Model:ScaleTo(math.max(prop.FullScale * fraction, prop.FullScale * 0.05))
end

local function AddGlow(model: Model): Highlight
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.OutlineColor = Color3.new(1, 1, 1)
	highlight.FillTransparency = 1
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = model
	return highlight
end

local function CreateRollBoard(adornee: BasePart): (BillboardGui, TextLabel, TextLabel)
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromScale(12, 4.5)
	board.StudsOffsetWorldSpace = Vector3.new(0, FuseConfig.REVEAL_RESULT_SIZE * 0.85, 0)
	board.AlwaysOnTop = true
	board.LightInfluence = 0
	board.Adornee = adornee
	board.Enabled = false

	local function Label(name: string, position: number, height: number): TextLabel
		local label = Instance.new("TextLabel")
		label.Name = name
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromScale(0.5, position)
		label.Size = UDim2.fromScale(1, height)
		label.FontFace = FONT
		label.TextScaled = true
		label.TextColor3 = Color3.new(1, 1, 1)
		label.Text = ""
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 3
		stroke.Parent = label
		label.Parent = board
		return label
	end

	local rollLabel = Label("Roll", 0.33, 0.62)
	local rewardLabel = Label("Reward", 0.82, 0.34)
	board.Parent = adornee
	return board, rollLabel, rewardLabel
end

local function SetControlsEnabled(enabled: boolean)
	local playerScripts = localPlayer:FindFirstChild("PlayerScripts")
	local playerModule = playerScripts and playerScripts:FindFirstChild("PlayerModule")
	if not playerModule then
		return
	end
	pcall(function()
		local controls = (require :: any)(playerModule):GetControls()
		if enabled then
			controls:Enable()
		else
			controls:Disable()
		end
	end)
end

-- Applied every frame after the camera has run: the camera's own transparency
-- pass would otherwise put the character back whenever it updates.
local function SetCharacterHidden(hidden: boolean)
	local character = localPlayer.Character
	if not character then
		return
	end
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") or descendant:IsA("Decal") then
			descendant.LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
end

local function PlayScene(folder: Folder, petTemplates: { Model }, resultTemplate: Model?, result: FuseResult)
	local character = localPlayer.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local camera = Workspace.CurrentCamera
	if not (rootPart and camera) then
		task.wait(FuseConfig.REVEAL_DURATION)
		return
	end

	local openFrames = Workspace:FindFirstChild("Functional") and Workspace.Functional:FindFirstChild("OpenFrames")
	local zone = openFrames and openFrames:FindFirstChild(FuseConfig.STATION_NAME)

	local look = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
	local forward = if look.Magnitude > 0.01 then look.Unit else rootPart.CFrame.LookVector

	local center
	if zone and zone:IsA("BasePart") then
		-- The machine sits on the station, so the stage goes out in front of it on
		-- whichever side the player is standing, and the camera looks back at the
		-- machine so it frames the reveal.
		local toPlayer = (rootPart.Position - zone.Position) * Vector3.new(1, 0, 1)
		local outward = if toPlayer.Magnitude > 0.5 then toPlayer.Unit else -forward
		forward = -outward
		center = zone.Position
			- Vector3.new(0, zone.Size.Y / 2, 0)
			+ outward * FuseConfig.REVEAL_STAGE_DISTANCE
			+ Vector3.new(0, FuseConfig.REVEAL_STAGE_HEIGHT, 0)
	else
		center = rootPart.Position + Vector3.new(0, FuseConfig.REVEAL_STAGE_HEIGHT - 3, 0)
	end

	camera.CameraType = Enum.CameraType.Scriptable
	local cameraPosition = center
		- forward * FuseConfig.REVEAL_CAMERA_DISTANCE
		+ Vector3.new(0, FuseConfig.REVEAL_CAMERA_HEIGHT, 0)
	TweenService:Create(
		camera,
		TweenInfo.new(FuseConfig.REVEAL_CAMERA_TWEEN_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ CFrame = CFrame.lookAt(cameraPosition, center) }
	):Play()

	-- Holds the light the orbit builds up and the billboard over the new pet.
	local stage = Instance.new("Part")
	stage.Name = "Stage"
	stage.Anchored = true
	stage.CanCollide = false
	stage.CanQuery = false
	stage.CanTouch = false
	stage.Transparency = 1
	stage.Size = Vector3.one
	stage.Position = center
	stage.Parent = folder

	local light = Instance.new("PointLight")
	light.Color = Color3.new(1, 1, 1)
	light.Brightness = 0
	light.Range = 0
	light.Parent = stage

	local pets: { Prop } = {}
	local glows: { Highlight } = {}
	for _, template in petTemplates do
		local prop = CreateProp(template, FuseConfig.REVEAL_PET_SIZE, folder)
		if prop then
			table.insert(pets, prop)
			table.insert(glows, AddGlow(prop.Model))
		end
	end

	local function PlacePets(radius: number, angle: number, bob: number)
		for index, prop in pets do
			local theta = angle + (index - 1) * (2 * math.pi / #pets)
			local position = center + Vector3.new(math.cos(theta) * radius, bob, math.sin(theta) * radius)
			prop.Model:PivotTo(CFrame.lookAt(position, Vector3.new(center.X, position.Y, center.Z)))
		end
	end

	PlaySfx("PopupOpen")
	Animate(FuseConfig.REVEAL_GATHER_TIME, function(alpha)
		for _, prop in pets do
			SetPropScale(prop, EaseOutBack(alpha))
		end
		PlacePets(FuseConfig.REVEAL_ORBIT_RADIUS, 0, 0)
	end)

	-- Squared, so the spin and the pull inward both speed up toward the flash.
	local nextTick = 0
	Animate(FuseConfig.REVEAL_ORBIT_TIME, function(alpha)
		local eased = alpha * alpha
		local radius = FuseConfig.REVEAL_ORBIT_RADIUS * (1 - eased) + 0.3
		PlacePets(radius, eased * FuseConfig.REVEAL_ORBIT_TURNS * 2 * math.pi, math.sin(alpha * math.pi) * 2)
		for index, prop in pets do
			SetPropScale(prop, 1 - 0.6 * eased)
			glows[index].FillTransparency = 1 - eased
		end
		light.Brightness = 6 * eased
		light.Range = 4 + 16 * eased

		if alpha >= nextTick then
			nextTick += 0.12 * (1 - alpha) + 0.03
			PlaySfx("Click")
		end
	end)

	for _, prop in pets do
		prop.Model:Destroy()
	end
	task.spawn(FlashScreen.Flash, "Burst")
	PlaySfx("sparkles")

	local fused = CreateProp(resultTemplate, FuseConfig.REVEAL_RESULT_SIZE, folder)
	local fusedGlow = fused and AddGlow(fused.Model)
	if fusedGlow then
		fusedGlow.FillTransparency = 0
		TweenService:Create(fusedGlow, TweenInfo.new(0.8), { FillTransparency = 1 }):Play()
	end
	TweenService:Create(light, TweenInfo.new(1), { Brightness = 1.5, Range = 10 }):Play()

	local spin = 0
	local function PlaceFused(position: Vector3, deltaTime: number)
		if not fused then
			return
		end
		spin += math.rad(FuseConfig.REVEAL_RESULT_SPIN_SPEED) * deltaTime
		fused.Model:PivotTo(CFrame.new(position) * CFrame.Angles(0, spin, 0))
	end

	local board, rollLabel, rewardLabel = CreateRollBoard(stage)
	board.Enabled = true
	rewardLabel.Text = "Fusing..."

	local rng = Random.new()
	local lastFrame = os.clock()
	local nextRollTick = 0
	Animate(FuseConfig.REVEAL_ROLL_TIME, function(alpha)
		local now = os.clock()
		if fused then
			SetPropScale(fused, EaseOutBack(math.min(alpha * 4, 1)))
		end
		PlaceFused(center, now - lastFrame)
		lastFrame = now

		if alpha >= nextRollTick and alpha < 1 then
			nextRollTick += FuseConfig.REVEAL_ROLL_TICK / FuseConfig.REVEAL_ROLL_TIME
			rollLabel.Text = FormatRoll(rng:NextNumber(FuseConfig.ROLL_MIN, FuseConfig.ROLL_MAX))
			PlaySfx("Click")
		end
	end)

	local isGain = result.Roll >= 0
	rollLabel.Text = FormatRoll(result.Roll)
	rollLabel.TextColor3 = if isGain then GAIN_COLOR else LOSS_COLOR
	rewardLabel.Text = `{NumberFormat.Format(result.WeightKg)} Kg {MutationsConfig.DisplayName(result.AnimalName, result.Mutation)}!`
	PlaySfx(if isGain then "Success" else "Error")
	if result.Roll >= FuseConfig.REVEAL_CONFETTI_ROLL then
		ConfettiController.Play()
	end

	Animate(FuseConfig.REVEAL_HOLD_TIME, function()
		local now = os.clock()
		PlaceFused(center, now - lastFrame)
		lastFrame = now
	end)

	board.Enabled = false
	local target = camera.CFrame.Position + camera.CFrame.LookVector * 2 - Vector3.new(0, 1, 0)
	local peak = (center + target) / 2 + Vector3.new(0, FuseConfig.REVEAL_RESULT_SIZE, 0)
	Animate(FuseConfig.REVEAL_FLY_TIME, function(alpha)
		local now = os.clock()
		local position = center:Lerp(peak, alpha):Lerp(peak:Lerp(target, alpha), alpha)
		if fused then
			SetPropScale(fused, 1 - 0.8 * alpha)
		end
		PlaceFused(position, (now - lastFrame) * 3)
		lastFrame = now
	end)
	PlaySfx("PopupClose")
end

-- Yields until the reveal has finished and the camera, controls and HUD are back.
function FuseRevealController.Play(fusedPets: { FusedPet }, result: FuseResult)
	-- Fetched while the player can still move and see the HUD, so a slow round
	-- trip never leaves them frozen and invisible.
	TemplateLoans.Prefetch("Animal", result.AnimalName, result.Mutation)
	local petTemplates = {}
	for _, pet in fusedPets do
		local template = TemplateLoans.Get("Animal", pet.Name, pet.Mutation)
		if template then
			table.insert(petTemplates, template)
		end
	end
	local resultTemplate = TemplateLoans.Get("Animal", result.AnimalName, result.Mutation)

	local camera = Workspace.CurrentCamera
	local previousCameraType = camera.CameraType

	local folder = Instance.new("Folder")
	folder.Name = "FuseReveal"
	folder.Parent = Workspace

	HideHUDController.SetHold(HUD_HOLD, true)
	PopupController.SetBlocked(HUD_HOLD, true)
	SetControlsEnabled(false)
	RunService:BindToRenderStep(HIDE_CHARACTER_STEP, Enum.RenderPriority.Camera.Value + 1, function()
		SetCharacterHidden(true)
	end)

	local ok, err = pcall(PlayScene, folder, petTemplates, resultTemplate, result)
	if not ok then
		warn(`FuseRevealController: {err}`)
	end

	RunService:UnbindFromRenderStep(HIDE_CHARACTER_STEP)
	SetCharacterHidden(false)
	folder:Destroy()
	camera.CameraType = previousCameraType
	SetControlsEnabled(true)
	HideHUDController.SetHold(HUD_HOLD, false)
	PopupController.SetBlocked(HUD_HOLD, false)
end

return FuseRevealController
