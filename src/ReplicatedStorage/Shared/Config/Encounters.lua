--!strict

local Refuge = require(script.Parent.Refuge)

--[[
	Quest encounters (docs/QUEST_SYSTEM.md section 7). A boss fight outside the towers that starts when
	a player with the active quest steps on the trial pad. While the fight lasts the player gets a
	TRIAL spell in a slot (session only, never written to the profile).

	Positions are in the training courtyard of the Refuge (Config/Refuge.lua); moving an encounter
	is a data change here. The enemy AI does not walk, so the pad stays out of the boss attack range.
]]

export type EncounterDef = {
	id: string,
	questId: string,
	bossId: string,
	label: string,
	padPosition: Vector3,
	padRadius: number,
	bossPosition: Vector3,
	leaveDistance: number, -- farther than this from the boss spawn: the fight is abandoned
	trialSlot: string?,
	trialSequence: { string }?,
}

local Encounters = {}

Encounters.defs = {
	-- Quest 5: the Fire Guardian (Cindermote) with a temporary Ward.
	fire_guardian = {
		id = "fire_guardian",
		questId = "fire_guardian",
		bossId = "cindermote",
		label = "Площадка испытания: Огненный страж",
		padPosition = Refuge.ToWorld(Vector3.new(44, 0.3, 74)),
		padRadius = 5,
		bossPosition = Refuge.ToWorld(Vector3.new(92, 3.4, 74)),
		leaveDistance = 60,
		trialSlot = "defense",
		trialSequence = { "mod_ward" },
	},
	-- Quest 10: Rift Commander near the northern approach (no trial spell; player fights with their own build).
	rift_commander = {
		id = "rift_commander",
		questId = "rift_commander",
		bossId = "rift_commander",
		label = "Площадка испытания: Командир разлома",
		padPosition = Refuge.ToWorld(Vector3.new(18, 0.3, -210)),
		padRadius = 5,
		bossPosition = Refuge.ToWorld(Vector3.new(18, 3.4, -255)),
		leaveDistance = 65,
		trialSlot = nil,
		trialSequence = nil,
	},
} :: { [string]: EncounterDef }

return Encounters
