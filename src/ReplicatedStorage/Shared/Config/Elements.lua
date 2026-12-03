--!strict

local Types = require(script.Parent.Parent.Types)
type ElementDef = Types.ElementDef

local Elements: { [string]: ElementDef } = {
	ember = { name = "Ember", towerId = "cinder_ascent" },
	tide = { name = "Tide", towerId = "drowned_stair" },
	stone = { name = "Stone", towerId = "granite_well" },
	gale = { name = "Gale", towerId = "wind_needle" },
	arcane = { name = "Arcane", towerId = "arcane_crown" },
}

return Elements
