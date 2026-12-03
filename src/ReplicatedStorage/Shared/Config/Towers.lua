--!strict

local Types = require(script.Parent.Parent.Types)
type TowerDef = Types.TowerDef

local Towers: { [string]: TowerDef } = {
	cinder_ascent = {
		name = "The Cinder Ascent",
		element = "ember",
		floors = {
			{ id = "cinder_1", kind = "clear", enemies = { "ember_wisp" } },
			{ id = "cinder_2", kind = "clear", enemies = { "ash_brute" } },
			{ id = "cinder_3", kind = "clear", enemies = { "ember_wisp" } },
			{ id = "cinder_4", kind = "clear", enemies = { "ember_wisp", "ash_caster" } },
			{ id = "cinder_5", kind = "boss", boss = "cindermote" },
		},
	},
	drowned_stair = { name = "The Drowned Stair", element = "tide", floors = {} },
	granite_well = { name = "The Granite Well", element = "stone", floors = {} },
	wind_needle = { name = "The Wind Needle", element = "gale", floors = {} },
	arcane_crown = { name = "The Arcane Crown", element = "arcane", floors = {} },
}

return Towers
