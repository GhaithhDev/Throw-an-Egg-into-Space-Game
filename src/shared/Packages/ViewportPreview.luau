--[[
	ViewportPreview

	Shows a copy of a model in a ViewportFrame, framed from a three-quarter
	view sized to the model: the new-item popup's picture (a treadmill level).
	Spin turns it in place.
]]

--//Services
local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")

local ViewportPreview = {}

-- Where the camera sits, in units of the model's longest side.
local CAMERA_OFFSET = Vector3.new(0.9, 0.7, 1.2)
local CAMERA_DISTANCE = 1.15
local FIELD_OF_VIEW = 40

-- A ViewportFrame draws a MeshPart whose mesh hasn't downloaded yet as
-- nothing, and doesn't redraw when it arrives - so a model never seen in the
-- world stayed blank. Loads the model's meshes, then re-parents it, which
-- makes the viewport draw it again.
local function RedrawWhenLoaded(model: Model, viewport: ViewportFrame)
	ContentProvider:PreloadAsync({ model })
	if model.Parent == viewport then
		model.Parent = nil
		model.Parent = viewport
	end
end

local function FrameCamera(model: Model, viewport: ViewportFrame)
	local center, size = model:GetBoundingBox()
	local longest = math.max(size.X, size.Y, size.Z)
	local camera = Instance.new("Camera")
	camera.FieldOfView = FIELD_OF_VIEW
	camera.CFrame = CFrame.lookAt(center.Position + CAMERA_OFFSET * longest * CAMERA_DISTANCE, center.Position)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
end

-- Puts a clone of `template` in `viewport` and points a camera at it.
function ViewportPreview.Show(viewport: ViewportFrame, template: Model): Model
	local model = template:Clone()
	model:PivotTo(CFrame.new())
	model.Parent = viewport
	task.spawn(RedrawWhenLoaded, model, viewport)
	FrameCamera(model, viewport)
	return model
end

-- Turns `model` about the vertical axis through its bounding-box centre, so it
-- spins in place under the camera FrameCamera set up, until the returned
-- function is called.
function ViewportPreview.Spin(model: Model, degreesPerSecond: number): () -> ()
	local center = CFrame.new(model:GetBoundingBox().Position)
	local pivotFromCenter = center:ToObjectSpace(model:GetPivot())
	local angle = 0
	local connection = RunService.RenderStepped:Connect(function(deltaTime)
		angle = (angle + math.rad(degreesPerSecond) * deltaTime) % (math.pi * 2)
		model:PivotTo(center * CFrame.Angles(0, angle, 0) * pivotFromCenter)
	end)
	return function()
		connection:Disconnect()
	end
end

return ViewportPreview
