--!strict

--[[
	Objects a player can inspect ("inspect" quest objectives, ProximityPrompt "Осмотреть").
	Positions come from Config/Refuge.lua. The server checks the object, the distance and the active quest;
	the client never reports an inspection. Progress lives in the player's quest record, so the state of an
	object is individual: one player inspecting it changes nothing for anybody else.
]]

local Refuge = require(script.Parent.Refuge)

export type InspectableDef = {
	id: string,
	name: string, -- ObjectText of the prompt
	actionText: string,
	position: Vector3, -- world position (centre of the object on the ground)
}

local Inspectables = {}

Inspectables.interactDistance = 10 -- ProximityPrompt range (studs)
Inspectables.serverMaxDistance = 16 -- server tolerance for latency

Inspectables.defs = {
	tower_sigil = {
		id = "tower_sigil",
		name = "Знак на сигиле",
		actionText = "Осмотреть",
		position = Refuge.RuinedTowerSigilPosition(),
	},
} :: { [string]: InspectableDef }

return Inspectables
