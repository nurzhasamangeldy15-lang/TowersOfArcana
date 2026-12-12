--!strict

--[[
	Quest definitions (data only). Format: docs/QUEST_SYSTEM.md section 2.
	Objective kinds are handled by the quest engine; adding content never needs service changes.

	Rules for chapter 1 (levels 1-10, docs/TUTORIAL_DESIGN.md, PROJECT_CONTEXT 3.1):
	- Neutral magic only: no element and no Order module in objectives or rewards. Elements come
	  with the Order at level 10.
	- Basic Global modules are given for free by story quests, one problem at a time.
	- Names, numbers and giver ids are placeholders until NPCs exist (CHAPTER1_SCRIPT.md).

	Quests 0 ("The Awakened"), 2-4 (Split, Beam, Explosion) wait for NPC dialogue (talk) and the
	Shelter shadow enemies, which do not exist in code yet. They are added when those exist.
]]

local Types = require(script.Parent.Parent.Types)
type QuestDef = Types.QuestDef

local Quests: { [string]: QuestDef } = {
	-- CHAPTER1_SCRIPT quest 1. Captain Talia leads the hero to the training yard.
	-- Teaches the core loop in its smallest form: put a module in the staff, hit a training dummy with it.
	first_spark = {
		name = "First Spark",
		giver = "talia",
		kind = "main",
		objectives = {
			{ id = "build_spell", kind = "saveSpell", targetId = "mod_projectile", count = 1 },
			-- A cast counts only if it hits a training dummy in the yard (the quest is about the yard).
			{ id = "hit_dummy", kind = "hitDummy", targetId = "mod_projectile", count = 3 },
		},
		rewards = {
			{ kind = "xp", amount = 50 },
			{ kind = "flag", id = "first_spark_done" },
		},
	},
}

return Quests
