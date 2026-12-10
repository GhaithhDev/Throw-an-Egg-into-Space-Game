--[[
	HatchShowcaseController

	Renders the hatch showcase (see AnimalsService.luau's PlayHatchShowcase /
	StartShowcaseFlight) entirely client-side, from attributes the server
	stamps on the showcase animal's root part:
	  ShowcaseOwner           UserId of the player the animal flies to
	  ShowcaseSpinStartTime   server time the spin began
	  ShowcaseFlightStartTime server time the flight began (set once the spin is done)
	  ShowcaseTarget          fallback target, for a client the owner hasn't streamed to

	Both phases are evaluated every frame from Workspace:GetServerTimeNow(), so
	a model that streams in late simply joins mid-spin instead of losing time,
	and the spin can turn as far as it likes. The flight is a quadratic bezier
	from where the spin ended to the owner's current position, re-aimed every
	frame so it lands on them even if they move mid-flight. Only the root part
	is driven; the rest of the rig follows through its own Motor6D joints.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)

local HatchShowcaseController = {}

type Showcase = {
	baseCFrame: CFrame, -- where the server placed it, before any spin
	spinStartTime: number,
	ownerId: number,
}

local activeShowcases: { [BasePart]: Showcase } = {}

local function SpinCFrame(showcase: Showcase, elapsed: number): CFrame
	local angle = AnimalsConfig.SHOWCASE_SPIN_SPEED * math.clamp(elapsed, 0, AnimalsConfig.SHOWCASE_SPIN_TIME)
	return showcase.baseCFrame * CFrame.Angles(0, math.rad(angle), 0)
end

-- The owner's live landing point, else the server's snapshot from the flight's
-- start, else wherever the flight started.
local function FlightTarget(part: BasePart, showcase: Showcase, fallback: CFrame): Vector3
	local owner = Players:GetPlayerByUserId(showcase.ownerId)
	local character = owner and owner.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if rootPart then
		return (rootPart.CFrame * CFrame.new(AnimalsConfig.SHOWCASE_TARGET_OFFSET)).Position
	end
	local snapshot = part:GetAttribute("ShowcaseTarget")
	return if typeof(snapshot) == "CFrame" then snapshot.Position else fallback.Position
end

local function Track(part: BasePart)
	if activeShowcases[part] then
		return
	end
	local spinStartTime = part:GetAttribute("ShowcaseSpinStartTime")
	local ownerId = part:GetAttribute("ShowcaseOwner")
	if typeof(spinStartTime) ~= "number" or typeof(ownerId) ~= "number" then
		return
	end
	activeShowcases[part] = {
		-- The server never moves the part once it's placed, so whenever this
		-- client first sees it, its CFrame is still the unspun spawn point.
		baseCFrame = part.CFrame,
		spinStartTime = spinStartTime,
		ownerId = ownerId,
	}
end

local function OnDescendantAdded(descendant: Instance)
	if descendant:IsA("BasePart") and descendant:GetAttribute("ShowcaseSpinStartTime") then
		Track(descendant)
	end
end

local function Step()
	local now = Workspace:GetServerTimeNow()

	for part, showcase in activeShowcases do
		if not part.Parent then
			activeShowcases[part] = nil
			continue
		end

		local spunCFrame = SpinCFrame(showcase, now - showcase.spinStartTime)
		local flightStartTime = part:GetAttribute("ShowcaseFlightStartTime")
		if typeof(flightStartTime) ~= "number" or now < flightStartTime then
			part.CFrame = spunCFrame
			continue
		end

		local t = math.clamp((now - flightStartTime) / AnimalsConfig.SHOWCASE_FLIGHT_TIME, 0, 1)
		local startPosition = spunCFrame.Position
		local targetPosition = FlightTarget(part, showcase, spunCFrame)
		local peakPosition = (startPosition + targetPosition) / 2 + Vector3.new(0, AnimalsConfig.SHOWCASE_ARC_PEAK_HEIGHT, 0)

		-- Real quadratic bezier: B(t) = (1-t)^2 P0 + 2(1-t)t P1 + t^2 P2.
		local oneMinusT = 1 - t
		local position = startPosition * (oneMinusT * oneMinusT)
			+ peakPosition * (2 * oneMinusT * t)
			+ targetPosition * (t * t)
		part.CFrame = CFrame.new(position) * spunCFrame.Rotation

		if t >= 1 then
			activeShowcases[part] = nil
		end
	end
end

function HatchShowcaseController.Start()
	local plotsFolder = Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots")

	for _, descendant in plotsFolder:GetDescendants() do
		OnDescendantAdded(descendant)
	end
	plotsFolder.DescendantAdded:Connect(OnDescendantAdded)

	RunService.Heartbeat:Connect(Step)
end

return HatchShowcaseController
