--!strict
--[[
	MutationsConfig

	The mutations: Gold, Diamond and Rainbow. A nest egg can spawn mutated; the
	player steals it, hatches it, and gets the same mutation on the animal,
	which then earns and sells for the mutation's Multiplier times as much.

	Every egg and animal has a recoloured copy per mutation in
	ServerStorage.ServerAssets.Eggs.<Mutation> and
	ServerAssets.Animals.<Mutation>, built in Studio. MutationModels picks the copy,
	so code never reaches into those folders itself.

	Rainbow animal and egg copies carry Tags.RainbowAnimal / Tags.RainbowEgg
	and cycle their colours on the client (RainbowController);
	MutationsConfig.Rainbow drives that.
]]

local C = Color3.fromRGB

local MutationsConfig = {}

-- Every mutation, weakest first. Each name is also the name of its model
-- folder under ServerAssets.Eggs and ServerAssets.Animals.
MutationsConfig.ORDER = { "Gold", "Diamond", "Rainbow" }

export type Mutation = {
	DisplayName: string,
	-- The mutation's signature colour: the glow on a mutated egg lying in the
	-- world, and the name text.
	Color: Color3,
	-- Optional UIGradient in Shared.Assets.Gradients laid over the name text
	-- in place of Color, for a mutation one flat colour can't show.
	LabelGradient: string?,
	-- Optional fill see-through (0-1) for this mutation's egg glow, in place
	-- of EggHighlight.FillTransparency. 1 keeps only the outline, so a fill
	-- doesn't tint over the egg's own colours.
	HighlightFillTransparency: number?,
	-- Chance (0-1) that a freshly spawned nest egg comes out with this
	-- mutation. 0.05 = 5%. The chances add up, so keep their sum below 1.
	EggChance: number,
	-- How much more the hatched animal earns per second and sells for than a
	-- normal one of the same size (x2 = double). Its egg sells for this much
	-- more too.
	Multiplier: number,
}

MutationsConfig.Mutations = {
	Gold = {
		DisplayName = "Gold",
		Color = C(255, 190, 20),
		EggChance = 0.3,
		Multiplier = 2,
	},
	Diamond = {
		DisplayName = "Diamond",
		Color = C(85, 200, 255),
		EggChance = 0.2,
		Multiplier = 3,
	},
	Rainbow = {
		DisplayName = "Rainbow",
		Color = C(255, 255, 255),
		LabelGradient = "Rainbow",
		HighlightFillTransparency = 1,
		EggChance = 0.1,
		Multiplier = 5,
	},
} :: { [string]: Mutation }

-- The glow on a mutated egg lying in an area (nest or dropped), in its
-- mutation's Color, so it can be spotted from across the map. Eggs whose
-- rarity already has a highlight (EggsConfig.RARITY_HIGHLIGHT_COLORS) keep
-- that one instead.
MutationsConfig.EggHighlight = {
	-- How see-through the fill is, 0 (solid) to 1 (invisible).
	FillTransparency = 0.6,
	-- How see-through the outline is, 0 (solid) to 1 (invisible).
	OutlineTransparency = 0,
}

-- Attribute on each recoloured part of a Rainbow animal or egg: the
-- brightness (HSV value, 0-1) it keeps while its hue cycles. Parts without
-- it never change.
MutationsConfig.RAINBOW_VALUE_ATTRIBUTE = "RainbowValue"

-- Optional attribute on a Rainbow part: its starting hue (0-1). Parts that
-- have it turn round the colour wheel together from their own colours (a
-- Rainbow egg's painted shell pieces); parts without it ripple by height.
MutationsConfig.RAINBOW_HUE_ATTRIBUTE = "RainbowHue"

-- Optional attribute on a Rainbow part: the saturation (0-1) it keeps while
-- its hue cycles, so a pastel piece stays pastel. Without it a part uses
-- Rainbow.Saturation.
MutationsConfig.RAINBOW_SATURATION_ATTRIBUTE = "RainbowSaturation"

MutationsConfig.Rainbow = {
	-- Seconds for one part to go all the way round the colour wheel.
	CycleSeconds = 3,
	-- How colourful the parts are, 0 (grey) to 1 (fully saturated), for parts
	-- without their own RAINBOW_SATURATION_ATTRIBUTE.
	Saturation = 0.85,
	-- How much of the colour wheel spans the animal from feet to head, as a
	-- fraction of one full turn. Measured against the animal's own height, so
	-- a Kraken ripples the same as a Chicken.
	HueSpreadPerBody = 0.35,
	-- Colour updates per second. Lower is cheaper; 20 still looks smooth.
	UpdateRate = 20,
	-- Rainbow models farther than this from the camera (studs) stop cycling.
	MaxDistance = 250,
	-- Rainbow models off screen still cycle when closer than this (studs), so
	-- a big animal whose middle is just off screen doesn't freeze half in view.
	OffScreenRange = 30,
}

function MutationsConfig.IsMutation(mutation: any): boolean
	return typeof(mutation) == "string" and MutationsConfig.Mutations[mutation] ~= nil
end

-- `mutation` if it's a known mutation, else nil: what saved data and Tools
-- keep, so bad data never reaches a template lookup or a multiplier.
function MutationsConfig.Clean(mutation: any): string?
	return if MutationsConfig.IsMutation(mutation) then mutation else nil
end

-- The income and sell multiplier for `mutation`: 1 for a normal one or
-- anything that isn't a known mutation (old or tampered data).
function MutationsConfig.GetMultiplier(mutation: any): number
	return if MutationsConfig.IsMutation(mutation) then MutationsConfig.Mutations[mutation].Multiplier else 1
end

-- What an egg or animal is called with its mutation in front ("Gold
-- Chicken"), or just its name for a normal one.
function MutationsConfig.DisplayName(name: string, mutation: any): string
	if not MutationsConfig.IsMutation(mutation) then
		return name
	end
	return `{MutationsConfig.Mutations[mutation].DisplayName} {name}`
end

-- The rarer of two mutations (later in ORDER), either of which may be nil.
function MutationsConfig.Best(a: string?, b: string?): string?
	local function Rank(mutation: string?): number
		return if mutation then table.find(MutationsConfig.ORDER, mutation) or 0 else 0
	end
	return if Rank(b) > Rank(a) then b else a
end

-- The mutation a freshly spawned nest egg comes out with, or nil for a normal
-- one. One roll against the chances stacked rarest first, so each mutation
-- gets exactly its EggChance. Server only.
function MutationsConfig.RollEggMutation(rng: Random): string?
	local roll = rng:NextNumber()
	local stacked = 0
	for index = #MutationsConfig.ORDER, 1, -1 do
		local name = MutationsConfig.ORDER[index]
		stacked += MutationsConfig.Mutations[name].EggChance
		if roll < stacked then
			return name
		end
	end
	return nil
end

return MutationsConfig
