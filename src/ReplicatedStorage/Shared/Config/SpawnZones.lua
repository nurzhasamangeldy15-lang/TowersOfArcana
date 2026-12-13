--!strict

--[[
	Shared spawn zones: enemies that stand in the world for everyone (not per player).
	CombatService spawns and respawns them; kill credit goes to every player who really took part
	in the fight (Shared/Contribution.lua), so one zone serves a whole group.

	Placeholder: until the Shelter exists the shadows stand at the east edge of the training yard
	(the only open ground with known geometry). Moving a zone is a data change here.
]]

export type Zone = {
	enemyId: string,
	positions: { Vector3 },
}

local SpawnZones = {}

SpawnZones.defs = {
	-- Shadows that broke through the outer fence (quest 2, CHAPTER1_SCRIPT).
	fence_breach = {
		enemyId = "shadow",
		positions = {
			Vector3.new(85, 2.4, -26),
			Vector3.new(85, 2.4, -18),
			Vector3.new(85, 2.4, -10),
			Vector3.new(85, 2.4, -2),
			Vector3.new(85, 2.4, 6),
		},
	},
	-- Defiled in a line (quest 3): a row along X, so a Beam fired along the row hits all of them.
	defiled_line = {
		enemyId = "defiled",
		positions = {
			Vector3.new(62, 2.4, 6),
			Vector3.new(68, 2.4, 6),
			Vector3.new(74, 2.4, 6),
			Vector3.new(80, 2.4, 6),
			Vector3.new(86, 2.4, 6),
		},
	},
	-- Breachers crowded around the barrels (quest 4): tight cluster, one Explosion hits most of them.
	gate_barrels = {
		enemyId = "breacher",
		positions = {
			Vector3.new(56, 2.4, -26),
			Vector3.new(59, 2.4, -26),
			Vector3.new(56, 2.4, -23),
			Vector3.new(59, 2.4, -23),
			Vector3.new(57.5, 2.4, -24.5),
			Vector3.new(61, 2.4, -24.5),
		},
	},
} :: { [string]: Zone }

return SpawnZones
