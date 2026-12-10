--[[
	CameraIconRain

	Icons rain through 3D space just in front of the camera: coin cards at
	different depths tumble as they fall, near ones big and quick, far ones
	small and slow, so it reads as a shower around the player rather than a
	flat overlay. Each icon lives in camera space and is placed every frame
	after the camera moves, so the rain always fills the view while the
	player turns, zooms or runs.

	Play(name) starts a preset from CameraIconRainConfig; Stop(name) stops
	new icons and lets the ones already falling finish. Icons are pooled
	(clones of the CameraIconRainConfig.TEMPLATE_PATH part under
	ReplicatedStorage.Shared.Assets), kept in a client-only Workspace folder,
	and moved together with one BulkMoveTo per frame.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local CameraIconRainConfig = require(ReplicatedStorage.Shared.Configs.CameraIconRainConfig)

--//Packages
local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)

local CameraIconRain = {}

local RENDER_STEP_NAME = "CameraIconRain"
-- Icon cards are this thin, in studs.
local CARD_THICKNESS = 0.05

type Settings = typeof(CameraIconRainConfig.Defaults)

type Icon = {
	part: BasePart,
	depth: number,
	x: number, -- -1..1 across the view's width at that depth
	sway: number, -- sideways drift over the whole fall, same units as x
	size: number,
	fallTime: number,
	age: number,
	axis: Vector3,
	spin: number, -- radians per second
	angle: number,
}

type Rain = {
	settings: Settings,
	icons: { Icon },
	spawning: boolean,
	nextSpawnAt: number,
}

local rains: { [string]: Rain } = {}
local pool: { BasePart } = {}
local folder: Folder? = nil
local bound = false
-- Reused every frame for the one BulkMoveTo.
local frameParts: { BasePart } = {}
local frameCFrames: { CFrame } = {}

local rng = Random.new()

------------------------------------------------------------------
-- Settings and pool
------------------------------------------------------------------

local function ResolveSettings(name: string): Settings?
	local preset = CameraIconRainConfig.Presets[name]
	if not preset then
		warn(`CameraIconRain: no preset "{name}" in CameraIconRainConfig.Presets`)
		return nil
	end
	local settings = table.clone(CameraIconRainConfig.Defaults)
	for key, value in preset do
		(settings :: any)[key] = value
	end
	return settings
end

-- Under Workspace rather than the camera: made by this LocalScript it's
-- local to the player either way, and it can't be destroyed with the icons
-- in it if CurrentCamera is ever replaced.
local function GetFolder(): Folder
	if not folder or folder.Parent ~= Workspace then
		local created = Instance.new("Folder") -- a plain container, not a visual
		created.Name = RENDER_STEP_NAME
		created.Parent = Workspace
		folder = created
	end
	return folder :: Folder
end

local function TakePart(): BasePart?
	local part = table.remove(pool)
	if part then
		return part
	end
	local template = InstanceUtils.FindPath(ReplicatedStorage.Shared.Assets, CameraIconRainConfig.TEMPLATE_PATH)
	if not (template and template:IsA("BasePart")) then
		warn(`CameraIconRain: missing template Assets.{table.concat(CameraIconRainConfig.TEMPLATE_PATH, ".")}`)
		return nil
	end
	return template:Clone()
end

local function ReturnPart(part: BasePart)
	part.Parent = nil
	table.insert(pool, part)
end

local function Dress(part: BasePart, settings: Settings, size: number)
	part.Size = Vector3.new(size, size, CARD_THICKNESS)
	local image = settings.Images[rng:NextInteger(1, #settings.Images)]
	for _, face in { "Front", "Back" } do
		local gui = part:FindFirstChild(face)
		local label = gui and gui:FindFirstChild("Image")
		if gui and gui:IsA("SurfaceGui") then
			gui.Brightness = settings.Brightness
		end
		if label and label:IsA("ImageLabel") then
			label.Image = image
			label.ImageTransparency = settings.Transparency
		end
	end
end

------------------------------------------------------------------
-- Icons
------------------------------------------------------------------

-- `progress` > 0 starts the icon part-way down its fall (the prewarm).
local function SpawnIcon(rain: Rain, progress: number)
	local part = TakePart()
	if not part then
		return
	end
	local settings = rain.settings
	local size = settings.Size * (1 + rng:NextNumber(-1, 1) * settings.SizeJitter)
	local fallTime = rng:NextNumber(settings.FallTimeMin, settings.FallTimeMax)
	Dress(part, settings, size)
	part.Parent = GetFolder()

	table.insert(rain.icons, {
		part = part,
		depth = rng:NextNumber(settings.DepthMin, settings.DepthMax),
		x = rng:NextNumber(-1, 1),
		sway = rng:NextNumber(-1, 1) * settings.Sway * 2,
		size = size,
		fallTime = fallTime,
		age = fallTime * progress,
		axis = rng:NextUnitVector(),
		spin = math.rad(rng:NextNumber(settings.SpinMin, settings.SpinMax)),
		angle = rng:NextNumber(0, math.pi * 2),
	})
end

-- Where the icon sits this frame, in the camera's space: it starts just above
-- the top of the view at its depth and ends just below the bottom.
local function IconOffset(icon: Icon, halfHeightPerStud: number, aspect: number): CFrame
	local halfHeight = halfHeightPerStud * icon.depth
	local halfWidth = halfHeight * aspect
	local progress = icon.age / icon.fallTime
	local top = halfHeight + icon.size
	local y = top - (top * 2) * progress
	local x = (icon.x + icon.sway * progress) * halfWidth
	return CFrame.new(x, y, -icon.depth) * CFrame.fromAxisAngle(icon.axis, icon.angle)
end

------------------------------------------------------------------
-- Frame step
------------------------------------------------------------------

local function StepRain(rain: Rain, dt: number, now: number)
	if rain.spawning and now >= rain.nextSpawnAt then
		rain.nextSpawnAt = now + rain.settings.Interval
		SpawnIcon(rain, 0)
	end

	for index = #rain.icons, 1, -1 do
		local icon = rain.icons[index]
		icon.age += dt
		icon.angle += icon.spin * dt
		if icon.age >= icon.fallTime then
			ReturnPart(icon.part)
			table.remove(rain.icons, index)
		end
	end
end

local function Step(dt: number)
	local camera = Workspace.CurrentCamera
	local viewport = camera.ViewportSize
	local aspect = viewport.X / math.max(viewport.Y, 1)
	local halfHeightPerStud = math.tan(math.rad(camera.FieldOfView) / 2)
	local now = os.clock()

	table.clear(frameParts)
	table.clear(frameCFrames)
	local parts, cframes = frameParts, frameCFrames
	for name, rain in rains do
		StepRain(rain, dt, now)
		for _, icon in rain.icons do
			table.insert(parts, icon.part)
			table.insert(cframes, camera.CFrame * IconOffset(icon, halfHeightPerStud, aspect))
		end
		if not rain.spawning and #rain.icons == 0 then
			rains[name] = nil
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end

	if next(rains) == nil then
		RunService:UnbindFromRenderStep(RENDER_STEP_NAME)
		bound = false
	end
end

local function EnsureBound()
	if bound then
		return
	end
	bound = true
	-- After the camera updates and after CameraShakeController's shake (Camera
	-- + 1), so the icons never lag a frame behind the view or jitter against a
	-- shake.
	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 2, Step)
end

------------------------------------------------------------------
-- API
------------------------------------------------------------------

-- Starts preset `name`, or keeps it going if it's already raining. `prewarm`
-- fills the view with icons already mid-fall instead of starting from the top
-- (for a player who joins while it's on).
function CameraIconRain.Play(name: string, prewarm: boolean?)
	local rain = rains[name]
	if rain then
		rain.spawning = true
		return
	end
	local settings = ResolveSettings(name)
	if not settings then
		return
	end

	rain = { settings = settings, icons = {}, spawning = true, nextSpawnAt = os.clock() }
	rains[name] = rain
	if prewarm then
		for _ = 1, settings.Prewarm do
			SpawnIcon(rain, rng:NextNumber())
		end
	end
	EnsureBound()
end

-- Stops new icons; the ones in the air finish their fall. `immediate` clears
-- them at once instead.
function CameraIconRain.Stop(name: string, immediate: boolean?)
	local rain = rains[name]
	if not rain then
		return
	end
	rain.spawning = false
	if immediate then
		for _, icon in rain.icons do
			ReturnPart(icon.part)
		end
		table.clear(rain.icons)
	end
end

return CameraIconRain
