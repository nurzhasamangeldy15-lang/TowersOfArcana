--!strict

--[[
	Quest encounters (docs/QUEST_SYSTEM.md section 7). A boss fight outside the towers that starts when
	a player with the active quest steps on the trial pad. While the fight lasts the player gets a
	TRIAL spell in a slot (session only, never written to the profile).

	Positions are placeholders inside the training yard until the Shelter exists; moving an encounter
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
	trialSlot: string,
	trialSequence: { string },
}

local Encounters = {}

Encounters.defs = {
	-- Quest 5: the Fire Guardian (Cindermote) with a temporary Ward.
	fire_guardian = {
		id = "fire_guardian",
		questId = "fire_guardian",
		bossId = "cindermote",
		label = "Площадка испытания: Огненный страж",
		padPosition = Vector3.new(50, 0.3, -12),
		padRadius = 5,
		bossPosition = Vector3.new(74, 3.4, -12),
		leaveDistance = 60,
		trialSlot = "defense",
		trialSequence = { "mod_ward" },
	},
} :: { [string]: EncounterDef }

return Encounters
