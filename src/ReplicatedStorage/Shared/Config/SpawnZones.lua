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
} :: { [string]: Zone }

return SpawnZones
