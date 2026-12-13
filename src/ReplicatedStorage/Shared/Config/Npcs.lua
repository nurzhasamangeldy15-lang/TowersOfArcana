--!strict

--[[
	Interactive NPCs (docs/CHAPTER1_SCRIPT.md). Placeholder positions inside Cinder Sanctum until the
	neutral Shelter exists. Quests reference NPCs by these ids (giver, turnInTo, "talk" objectives).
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
		position = Vector3.new(38, 0, 4),
		lookAt = Vector3.new(0, 0, -10),
		anchor = nil,
		robeColor = Color3.fromRGB(70, 82, 104),
		accentColor = Color3.fromRGB(168, 196, 232),
	},
	archivist = {
		id = "archivist",
		name = "Архивариус",
		title = "Хранитель знаний",
		position = Vector3.new(30, 0, -10),
		lookAt = Vector3.new(0, 0, -10),
		anchor = { "SanctumLocations", "ArchivistPlaceholder", "PlaceholderBody" },
		robeColor = Color3.fromRGB(110, 78, 42),
		accentColor = Color3.fromRGB(232, 194, 124),
	},
} :: { [string]: NpcDef }

return Npcs
