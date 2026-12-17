--[[
	UIRef

	One way to reach into PlayerGui, replacing the
	`playerGui:WaitForChild("HUD"):WaitForChild("SpeedBackground"):WaitForChild("SpeedAmount")`
	chains that ~40 controllers spelled out at boot.

	Main and HUD are hand-built in Studio and are not in the Rojo project, so they
	replicate with everything else the client is pulling down at join and are
	regularly among the last things to arrive - HUD alone is a couple of hundred
	descendants. Waiting on them with WaitForChild meant either parking a Start
	forever (and printing the engine's context-free "Infinite yield possible") or
	giving up on a timeout and disabling a feature that was only ever a second away.
	Await does neither: it waits as long as it takes and says what it is waiting on.

	PlayerGui is resolved lazily inside each call, never at module scope - a wait up
	here would stall init.client.luau's synchronous Init loop and every controller
	queued behind it, which is exactly the failure this module exists to remove.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)

local LocalPlayer = Players.LocalPlayer

local UIRef = {}

-- PlayerGui itself, for the controllers that parent a ScreenGui they built at
-- runtime (PowerCollect, confetti, the highlight overlay) rather than reaching
-- into an authored one.
function UIRef.PlayerGui(): Instance
	return InstanceUtils.AwaitPath(LocalPlayer, { "PlayerGui" }, "UIRef")
end

-- Resolves a path under PlayerGui, yielding until every segment exists:
-- UIRef.Await({ "HUD", "Stats", "Power", "Amount" }).
function UIRef.Await(path: { string }): Instance
	return InstanceUtils.AwaitPath(UIRef.PlayerGui(), path, "UIRef")
end

-- Non-blocking form, for Init and anywhere else a yield would hold something up.
function UIRef.OnReady(path: { string }, callback: (resolved: Instance) -> ())
	task.spawn(function()
		callback(UIRef.Await(path))
	end)
end

function UIRef.Main(): ScreenGui
	return UIRef.Await({ "Main" }) :: ScreenGui
end

function UIRef.HUD(): ScreenGui
	return UIRef.Await({ "HUD" }) :: ScreenGui
end

return UIRef
