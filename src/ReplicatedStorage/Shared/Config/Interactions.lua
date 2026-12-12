--!strict

--[[
	Interaction rules (V2-5). Data only: add a row here to add a combo, no combat code needed.
	element:   element of the incoming hit ("ember", "gale", "stone", ...)
	targetHas: status the target has at the moment of impact ("burning" or "staggered")
	kind:      "damageMultiplier" (uses value) or "spreadBurn" (uses radius and maxTargets)
	A brand new kind needs a small handler in CombatService.applyDamageToTarget.
]]

export type InteractionRule = {
	id: string,
	name: string,
	element: string,
	targetHas: string,
	kind: string,
	value: number?,
	radius: number?,
	maxTargets: number?,
}

local Interactions: { InteractionRule } = {
	{
		id = "gale_fans_fire",
		name = "Fanned Flames",
		element = "gale",
		targetHas = "burning",
		kind = "spreadBurn",
		radius = 12,
		maxTargets = 3,
	},
	{
		id = "ember_on_staggered",
		name = "Scorching Strike",
		element = "ember",
		targetHas = "staggered",
		kind = "damageMultiplier",
		value = 1.25,
	},
}

return Interactions
