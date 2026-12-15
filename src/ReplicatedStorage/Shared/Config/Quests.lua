--!strict

--[[
	Quest definitions (data only). Format: docs/QUEST_SYSTEM.md section 2.
	Objective kinds are handled by the quest engine; adding content never needs service changes.

	Rules for chapter 1 (levels 1-10, docs/TUTORIAL_DESIGN.md, PROJECT_CONTEXT 3.1):
	- Neutral magic only: no element and no Order module in objectives or rewards. Elements come
	  with the Order at level 10.
	- Basic Global modules are given for free by story quests, one problem at a time.
	- Names, numbers and giver ids are placeholders until NPCs exist (CHAPTER1_SCRIPT.md).

	Quests 0-9 exist. The rest of the chapter is added stage by stage.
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

	-- CHAPTER1_SCRIPT quest 2. Shadows broke through the outer fence; the hero helps cover the students.
	-- Objective: defeat shadows. They stand in a shared zone (Config/SpawnZones.lua) and everyone who really
	-- fought them gets credit (Shared/Contribution.lua). Reward: Split (neutral augment, per the script).
	too_many_shadows = {
		name = "Too Many Shadows",
		giver = "talia",
		kind = "main",
		requires = { quests = { "first_spark" } },
		objectives = {
			{ id = "kill_shadows", label = "Победить теней у изгороди", kind = "kill", targetId = "shadow", count = 8 },
		},
		rewards = {
			{ kind = "module", id = "mod_split" },
			{ kind = "xp", amount = 40 },
			{ kind = "flag", id = "too_many_shadows_done" },
		},
	},

	-- CHAPTER1_SCRIPT quest 3. The defiled march in a line to the gate: the lesson is Beam (hits a whole line).
	line = {
		name = "The Line",
		giver = "talia",
		kind = "main",
		requires = { quests = { "too_many_shadows" } },
		objectives = {
			{ id = "kill_defiled", label = "Остановить осквернённых, идущих строем", kind = "kill", targetId = "defiled", count = 5 },
		},
		rewards = {
			{ kind = "module", id = "mod_beam" },
			{ kind = "xp", amount = 60 },
			{ kind = "flag", id = "line_done" },
		},
	},

	-- CHAPTER1_SCRIPT quest 4. The gate holds on its last charge; raiders crowd at the barrels: the lesson is
	-- Explosion (area). Explosion no longer comes from Cinder Ascent floor 2 (author decision).
	cracked_gate = {
		name = "Cracked Gate",
		giver = "talia",
		kind = "main",
		requires = { quests = { "line" } },
		objectives = {
			{ id = "kill_breachers", label = "Разбить налётчиков у бочек", kind = "kill", targetId = "breacher", count = 6 },
		},
		rewards = {
			{ kind = "module", id = "mod_explosion" },
			{ kind = "xp", amount = 80 },
			{ kind = "flag", id = "cracked_gate_done" },
		},
	},

	-- CHAPTER1_SCRIPT quest 5. The Fire Guardian (Cindermote) broke out of a rift. Irven (the Archivist) lends a
	-- Ward only for the duration of the fight (trial spell, Config/Encounters.lua); the permanent Ward comes as the
	-- reward. Level 5 matches the defense slot level.
	fire_guardian = {
		name = "Fire Guardian",
		giver = "archivist",
		kind = "main",
		requires = { level = 5, quests = { "cracked_gate" } },
		objectives = {
			{
				id = "defeat_guardian",
				label = "Победить Огненного стража на площадке испытания",
				kind = "defeatBoss",
				targetId = "cindermote",
				count = 1,
			},
		},
		rewards = {
			{ kind = "module", id = "mod_ward" },
			{ kind = "xp", amount = 120 },
			{ kind = "flag", id = "fire_guardian_done" },
		},
	},

	-- CHAPTER1_SCRIPT quest 6. A burnt tower north of the Refuge carries a sigil nobody can explain. Irven sends the
	-- hero: walk the old stone road to the tower, talk to Miro who waits at the door, inspect the sigil inside.
	-- Sequential: the story goes in this order. Chain is the reward (no longer a vague "tower / progression" module).
	-- The hint at the High Mage is only in the dialogue, never spelled out (PROLOGUE_STORY).
	tower_traces = {
		name = "Tracks of the Ruined Tower",
		giver = "archivist",
		kind = "main",
		sequential = true,
		requires = { level = 6, quests = { "fire_guardian" } },
		objectives = {
			{ id = "reach_tower", label = "Дойти по каменной дороге до разрушенной башни на севере", kind = "reach", targetId = "ruined_tower", count = 1 },
			{ id = "talk_miro", label = "Поговорить с Миро у входа в башню", kind = "talk", targetId = "miro", count = 1 },
			{ id = "inspect_sigil", label = "Осмотреть знак на сигиле внутри башни", kind = "inspect", targetId = "tower_sigil", count = 1 },
		},
		rewards = {
			{ kind = "module", id = "mod_chain" },
			{ kind = "xp", amount = 100 },
			{ kind = "flag", id = "tower_traces_done" },
		},
	},

	-- CHAPTER1_SCRIPT quest 7. Irven sets a puzzle: one spell in which several modules work together.
	-- Objectives are hits on training dummies per module (a hit counts for every module of the cast spell), so the
	-- natural way to finish all three is one combined spell: Projectile (to carry it) + Split + Chain + Explosion.
	-- The engine does not force them into the same spell; the dialogue asks for it. No permanent module reward.
	combinations = {
		name = "Trial of Combinations",
		giver = "archivist",
		kind = "main",
		requires = { level = 8, quests = { "tower_traces" } },
		objectives = {
			{ id = "hit_split", label = "Попасть по манекенам заклинанием с Split", kind = "hitDummy", targetId = "mod_split", count = 3 },
			{ id = "hit_chain", label = "Попасть по манекенам заклинанием с Chain", kind = "hitDummy", targetId = "mod_chain", count = 3 },
			{ id = "hit_explosion", label = "Попасть по манекенам заклинанием с Explosion", kind = "hitDummy", targetId = "mod_explosion", count = 3 },
		},
		rewards = {
			{ kind = "xp", amount = 150 },
			{ kind = "arcana", amount = 50 },
			{ kind = "flag", id = "combinations_done" },
		},
	},

	-- CHAPTER1_SCRIPT quest 8. Envoys of the three first-release Orders (Red, White, Brown) stand on the plaza.
	-- The player talks to each. Nothing permanent is given (the script): only a little XP and a story flag.
	-- No Order is chosen here (that is quest 11) and no element or Order module appears: neutral magic rule.
	paths_of_magic = {
		name = "Paths of Magic",
		giver = "talia",
		kind = "main",
		requires = { quests = { "combinations" } },
		objectives = {
			{ id = "talk_kai", label = "Поговорить с Каем Эмбером (Красный Орден, восток площади)", kind = "talk", targetId = "kai_ember", count = 1 },
			{ id = "talk_laris", label = "Поговорить с Ларис Вейл (Белый Орден, запад площади)", kind = "talk", targetId = "laris_veil", count = 1 },
			{ id = "talk_orm", label = "Поговорить с Ормом Дольменом (Коричневый Орден, север площади)", kind = "talk", targetId = "orm_dolmen", count = 1 },
		},
		rewards = {
			{ kind = "xp", amount = 80 },
			{ kind = "flag", id = "paths_of_magic_done" },
		},
	},

	-- CHAPTER1_SCRIPT quest 9. Talia prepares the player for the trial: practise on every enemy type met so far
	-- (the trial boss can be beaten with any build) and reach level 10. The reward is the admission to the trial:
	-- the flag novice_trial_done, which quest 10 will require. No module, no element: neutral magic rule.
	-- Balance: 5 shadows + 3 defiled + 3 breachers give 40 + 36 + 36 = 112 XP, enough for level 9 -> 10 (100 XP per level).
	novice_trial = {
		name = "Trial of the Novice Mage",
		giver = "talia",
		kind = "main",
		requires = { level = 9, quests = { "paths_of_magic" } },
		objectives = {
			{ id = "kill_shadows", label = "Победить теней у изгороди", kind = "kill", targetId = "shadow", count = 5 },
			{ id = "kill_defiled", label = "Остановить осквернённых, идущих строем", kind = "kill", targetId = "defiled", count = 3 },
			{ id = "kill_breachers", label = "Разбить налётчиков у бочек", kind = "kill", targetId = "breacher", count = 3 },
			{ id = "reach_level_10", label = "Достичь 10 уровня", kind = "reachLevel", targetId = "level", count = 10 },
		},
		rewards = {
			{ kind = "xp", amount = 50 },
			{ kind = "flag", id = "novice_trial_done" },
		},
	},

	-- CHAPTER1_SCRIPT quest 10. "Нападение на Убежище": Demon Commander attacks the Refuge (working title).
	-- Defeating him grants the right to choose an Order through the three NPC envoys in quest 11.
	rift_commander = {
		name = "Assault on the Refuge",
		giver = "talia",
		kind = "main",
		requires = { level = 10, quests = { "novice_trial" } },
		objectives = {
			{ id = "defeat_commander", label = "Победить Демона-командира и защитить Убежище", kind = "defeatBoss", targetId = "rift_commander", count = 1 },
		},
		rewards = {
			{ kind = "xp", amount = 250 },
			{ kind = "arcana", amount = 100 },
			{ kind = "flag", id = "rift_commander_done" },
		},
	},

	-- CHAPTER1_SCRIPT quest 11. Choice happens directly through the three Order envoy NPCs on the plaza
	-- (kai_ember, laris_veil, orm_dolmen), NOT through a menu button. OrderService grants element + Order module.
	order_choice = {
		name = "The Choice",
		giver = "talia",
		kind = "main",
		requires = { level = 10, quests = { "rift_commander" } },
		objectives = {
			{ id = "choose_order", label = "Подойти к представителю Ордена на площади и выбрать путь", kind = "chooseOrder", targetId = "*", count = 1 },
		},
		rewards = {
			{ kind = "xp", amount = 300 },
			{ kind = "arcana", amount = 100 },
			{ kind = "flag", id = "order_choice_done" },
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
