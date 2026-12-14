--!strict

local Refuge = require(script.Parent.Refuge)

--[[
	Interactive NPCs (docs/CHAPTER1_SCRIPT.md). Positions come from Config/Refuge.lua (the neutral Refuge settlement). Quests reference NPCs by these ids (giver, turnInTo, "talk" objectives).
	anchor: path under workspace.CinderSanctum to an existing placeholder part to attach the prompt to.
]]

export type NpcDef = {
	id: string,
	name: string,
	title: string,
	position: Vector3,
	lookAt: Vector3,
	anchor: { string }?,
	robeColor: Color3,
	accentColor: Color3,
}

local Npcs = {}

Npcs.interactDistance = 10 -- ProximityPrompt range (studs)
Npcs.serverMaxDistance = 16 -- server tolerance for latency, used by every NPC check

Npcs.defs = {
	talia = {
		id = "talia",
		name = "Талья",
		title = "Капитан обороны",
		position = Refuge.NpcPosition("talia"),
		lookAt = Refuge.NpcLookAt("talia"),
		anchor = nil,
		robeColor = Color3.fromRGB(70, 82, 104),
		accentColor = Color3.fromRGB(168, 196, 232),
	},
	archivist = {
		id = "archivist",
		name = "Архивариус",
		title = "Хранитель знаний",
		position = Refuge.NpcPosition("archivist"),
		lookAt = Refuge.NpcLookAt("archivist"),
		anchor = nil, -- stands in the Arcane Archive of the Refuge (the Sanctum placeholder is left untouched)
		robeColor = Color3.fromRGB(110, 78, 42),
		accentColor = Color3.fromRGB(232, 194, 124),
	},
	-- Story NPC at the ruined tower (quest 6). Stays at his post: a companion system is a later stage.
	miro = {
		id = "miro",
		name = "Миро",
		title = "Ученик Убежища",
		position = Refuge.NpcPosition("miro"),
		lookAt = Refuge.NpcLookAt("miro"),
		anchor = nil,
		robeColor = Color3.fromRGB(88, 104, 84),
		accentColor = Color3.fromRGB(214, 198, 122),
	},
} :: { [string]: NpcDef }

return Npcs
