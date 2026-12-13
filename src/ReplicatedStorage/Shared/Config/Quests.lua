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
	-- CHAPTER1_SCRIPT quest 0. The hero wakes up in the Shelter and Captain Talia hands over the starter staff.
	-- The only objective is the conversation itself (counted when the quest is accepted at Talia).
	-- Reward: Projectile (already a starter module, so granting it is a harmless no-op) and a story flag.
	awakened = {
		name = "The Awakened",
		giver = "talia",
		kind = "main",
		objectives = {
			{ id = "talk_talia", label = "Поговорить с Тальей", kind = "talk", targetId = "talia", count = 1 },
		},
		rewards = {
			{ kind = "module", id = "mod_projectile" },
			{ kind = "flag", id = "awakened_done" },
		},
	},

	-- CHAPTER1_SCRIPT quest 1. The Archivist explains that spells are built from components.
	-- Giver changed from Talia to the Archivist (author's scenario: Talia sends the hero to the Archivist).
	-- Teaches the core loop in its smallest form: put a module in the staff, hit a training dummy with it.
	first_spark = {
		name = "First Spark",
		giver = "archivist",
		kind = "main",
		requires = { quests = { "awakened" } },
		objectives = {
			{ id = "build_spell", label = "Собрать и сохранить заклинание с Projectile", kind = "saveSpell", targetId = "mod_projectile", count = 1 },
			-- A cast counts only if it hits a training dummy in the yard (the quest is about the yard).
			{ id = "hit_dummy", label = "Попасть по манекену заклинанием с Projectile", kind = "hitDummy", targetId = "mod_projectile", count = 3 },
		},
		rewards = {
			{ kind = "xp", amount = 50 },
			{ kind = "flag", id = "first_spark_done" },
		},
	},

	-- Test side quest [добавлено, можно переписать или удалить]: lets the tracker, the 3-side-quest limit and
	-- abandoning be tried in the game. Any spell counts, one-time reward.
	yard_drill = {
		name = "Yard Drill",
		giver = "talia",
		kind = "side",
		requires = { quests = { "awakened" } },
		objectives = {
			{ id = "dummy_hits", label = "Попасть по манекенам любым заклинанием", kind = "hitDummy", targetId = "*", count = 10 },
		},
		rewards = {
			{ kind = "arcana", amount = 25 },
		},
	},
}

return Quests
