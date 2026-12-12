--!strict

--[[
	Quest definitions (data only). Format: docs/QUEST_SYSTEM.md section 2.
	Objective kinds are handled by the quest engine; adding content never needs service changes.
]]

local Types = require(script.Parent.Parent.Types)
type QuestDef = Types.QuestDef

local Quests: { [string]: QuestDef } = {
	the_gate_is_open = {
		name = "The Gate Is Open",
		giver = "conclave",
		kind = "main",
		objectives = {
			{ id = "equip_spark", kind = "equip", targetId = "cinder_spark", count = 1 },
			{ id = "clear_floor_1", kind = "floor", targetId = "cinder_1", count = 1 },
		},
	},
}

return Quests
