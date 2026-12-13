--!strict

local Refuge = require(script.Parent.Refuge)

--[[
	Shared spawn zones: enemies that stand in the world for everyone (not per player).
	CombatService spawns and respawns them; kill credit goes to every player who really took part
	in the fight (Shared/Contribution.lua), so one zone serves a whole group.

	Positions come from Config/Refuge.lua (the open ground outside the Refuge south gate).
	Moving a zone is a data change there.
]]

export type Zone = {
	enemyId: string,
	positions: { Vector3 },
}

local SpawnZones = {}

SpawnZones.defs = {
	-- Shadows that broke through the outer fence (quest 2, CHAPTER1_SCRIPT), outside the Refuge south gate.
	fence_breach = {
		enemyId = "shadow",
		positions = Refuge.ToWorldList(Refuge.zones.fenceBreach),
	},
	-- Defiled in a line (quest 3): a row along X, so a Beam fired along the row hits all of them.
	defiled_line = {
		enemyId = "defiled",
		positions = Refuge.ToWorldList(Refuge.zones.defiledLine),
	},
	-- Breachers crowded around the barrels (quest 4): tight cluster, one Explosion hits most of them.
	gate_barrels = {
		enemyId = "breacher",
		positions = Refuge.ToWorldList(Refuge.zones.gateBarrels),
	},
} :: { [string]: Zone }

return SpawnZones
