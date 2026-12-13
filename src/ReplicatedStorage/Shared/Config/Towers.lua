--!strict

local Types = require(script.Parent.Parent.Types)
type TowerDef = Types.TowerDef

local Towers: { [string]: TowerDef } = {
	cinder_ascent = {
		name = "The Cinder Ascent",
		element = "ember",
		floors = {
			{
				id = "cinder_1",
				kind = "clear",
				enemies = { "ember_wisp", "ember_wisp" },
				rewards = { arcana = 25, shards = 2, xp = 20 },
			},
			{
				id = "cinder_2",
				kind = "clear",
				enemies = { "ember_wisp", "ember_wisp", "ash_crawler" },
				rewards = { arcana = 40, shards = 3, xp = 30 }, -- Explosion now comes from quest 4 (author decision)
			},
			{
				id = "cinder_3",
				kind = "clear",
				enemies = { "fire_imp" },
				rewards = { arcana = 60, shards = 5, xp = 50 },
			},
			{
				id = "cinder_4",
				kind = "boss",
				boss = "cindermote",
				rewards = { arcana = 120, shards = 10, xp = 100 }, -- Ward now comes from quest 5 (author decision)
			},
		},
	},
	drowned_stair = { name = "The Drowned Stair", element = "tide", floors = {} },
	granite_well = { name = "The Granite Well", element = "stone", floors = {} },
	wind_needle = { name = "The Wind Needle", element = "gale", floors = {} },
	arcane_crown = { name = "The Arcane Crown", element = "arcane", floors = {} },
}

return Towers
