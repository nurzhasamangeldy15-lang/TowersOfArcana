--!strict

local Types = require(script.Parent.Parent.Types)
type QuestDef = Types.QuestDef

local Quests: { [string]: QuestDef } = {
	the_gate_is_open = {
		name = "The Gate Is Open",
		giver = "conclave",
		kind = "main",
		objectives = {
			{ kind = "equip", targetId = "cinder_spark", count = 1 },
			{ kind = "floor", targetId = "cinder_1", count = 1 },
		},
	},
}

return Quests
