-- Camera Shake Presets
-- Stephen Leitnick
-- February 26, 2018
-- Chop / mining presets (ported from the "mining system" place for the tree axe)

--[[

	One-off shakes (use with CameraShaker:Shake):
	CameraShakePresets.PickaxeHit     -- a normal swing landing on something solid
	CameraShakePresets.HardHit        -- a heavy swing, or a tough target
	CameraShakePresets.CriticalHit    -- a lucky/critical hit
	CameraShakePresets.RockBreak      -- something crumbling apart
	CameraShakePresets.BoulderBreak   -- a big boulder or ore vein breaking
	CameraShakePresets.Dynamite       -- a dynamite / TNT blast nearby
	CameraShakePresets.ThrowPress     -- the throw's timing bar press, a light knock
	CameraShakePresets.FoodLand       -- the thrown food hitting the ground, a soft thump
	CameraShakePresets.LevelUp        -- a level-up, a quick light pulse
	CameraShakePresets.CaveIn         -- the ceiling collapsing

	Long-running shakes (use with CameraShaker:ShakeSustain, stop with StopSustained):
	CameraShakePresets.CaveRumble     -- a low rumble deep in the mine
	CameraShakePresets.DrillVibration -- holding a running drill

	CameraShakeInstance.new(magnitude, roughness, fadeInTime, fadeOutTime)
	RotationInfluence is in degrees and PositionInfluence in studs, per point of magnitude.
	Kept on the gentle side: small, quick and soft.

--]]



local CameraShakeInstance = require(script.Parent.CameraShakeInstance)

local CameraShakePresets = {
	PickaxeHit = function()
		local c = CameraShakeInstance.new(1.6, 16, 0, 0.25)
		c.PositionInfluence = Vector3.new(0.05, 0.05, 0.05)
		c.RotationInfluence = Vector3.new(1, 1, 0.5)
		return c
	end;

	HardHit = function()
		local c = CameraShakeInstance.new(3, 14, 0, 0.35)
		c.PositionInfluence = Vector3.new(0.08, 0.08, 0.08)
		c.RotationInfluence = Vector3.new(1, 1, 0.6)
		return c
	end;

	CriticalHit = function()
		local c = CameraShakeInstance.new(4.5, 18, 0, 0.45)
		c.PositionInfluence = Vector3.new(0.1, 0.1, 0.1)
		c.RotationInfluence = Vector3.new(1, 1, 0.8)
		return c
	end;

	RockBreak = function()
		local c = CameraShakeInstance.new(4, 10, 0, 0.55)
		c.PositionInfluence = Vector3.new(0.12, 0.12, 0.12)
		c.RotationInfluence = Vector3.new(1, 1, 0.5)
		return c
	end;

	BoulderBreak = function()
		local c = CameraShakeInstance.new(8, 8, 0, 1)
		c.PositionInfluence = Vector3.new(0.25, 0.25, 0.25)
		c.RotationInfluence = Vector3.new(1, 1, 0.6)
		return c
	end;

	Dynamite = function()
		local c = CameraShakeInstance.new(10, 14, 0, 1.3)
		c.PositionInfluence = Vector3.new(0.35, 0.35, 0.35)
		c.RotationInfluence = Vector3.new(1, 1, 1)
		return c
	end;

	CaveIn = function()
		local c = CameraShakeInstance.new(7, 6, 0.4, 3)
		c.PositionInfluence = Vector3.new(0.3, 0.3, 0.3)
		c.RotationInfluence = Vector3.new(1, 1, 0.8)
		return c
	end;

	CaveRumble = function()
		local c = CameraShakeInstance.new(1.2, 3, 2, 2)
		c.PositionInfluence = Vector3.new(0.05, 0.05, 0.05)
		c.RotationInfluence = Vector3.new(1, 1, 0.4)
		return c
	end;

	DrillVibration = function()
		local c = CameraShakeInstance.new(0.8, 40, 0.1, 0.3)
		c.PositionInfluence = Vector3.new(0.03, 0.03, 0.03)
		c.RotationInfluence = Vector3.new(0.6, 0.6, 0.2)
		return c
	end;

	ThrowPress = function()
		local c = CameraShakeInstance.new(1.2, 18, 0, 0.25)
		c.PositionInfluence = Vector3.new(0.04, 0.04, 0.04)
		c.RotationInfluence = Vector3.new(0.8, 0.8, 0.4)
		return c
	end;

	-- A level-up (client UI/LevelUp): a quick, light pulse.
	LevelUp = function()
		local c = CameraShakeInstance.new(1, 14, 0, 0.3)
		c.PositionInfluence = Vector3.new(0.03, 0.05, 0.03)
		c.RotationInfluence = Vector3.new(0.6, 0.6, 0.3)
		return c
	end;

	FoodLand = function()
		local c = CameraShakeInstance.new(1.8, 14, 0, 0.35)
		c.PositionInfluence = Vector3.new(0.06, 0.1, 0.06)
		c.RotationInfluence = Vector3.new(1, 0.6, 0.6)
		return c
	end;

	-- A footfall of the animal walking up to the food (the camera is its eyes):
	-- a short downward thump.
	AnimalStep = function()
		local c = CameraShakeInstance.new(1.2, 9, 0, 0.3)
		c.PositionInfluence = Vector3.new(0.02, 0.1, 0.02)
		c.RotationInfluence = Vector3.new(0.6, 0.2, 0.3)
		return c
	end;

	-- The won animal's name landing on the reveal.
	AnimalReveal = function()
		local c = CameraShakeInstance.new(2, 11, 0, 0.5)
		c.PositionInfluence = Vector3.new(0.06, 0.06, 0.06)
		c.RotationInfluence = Vector3.new(0.8, 0.8, 0.5)
		return c
	end;
}


return setmetatable({}, {
	__index = function(t, i)
		local f = CameraShakePresets[i]
		if (type(f) == "function") then
			return f()
		end
		error("No preset found with index \"" .. i .. "\"")
	end;
})
