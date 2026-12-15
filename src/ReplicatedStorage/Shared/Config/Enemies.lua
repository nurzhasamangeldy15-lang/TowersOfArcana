--!strict

local Types = require(script.Parent.Parent.Types)
type EnemyDef = Types.EnemyDef

local Enemies: { [string]: EnemyDef } = {
	ember_wisp = {
		name = "Ember Wisp",
		element = "ember",
		boss = false,
		maxHealth = 60,
		damage = 8,
		xpReward = 10,
	},
	ash_crawler = {
		name = "Ash Crawler",
		element = "ember",
		boss = false,
		maxHealth = 120,
		damage = 15,
		xpReward = 20,
	},
	fire_imp = {
		name = "Fire Imp",
		element = "ember",
		boss = false,
		maxHealth = 200,
		damage = 25,
		xpReward = 30,
	},
	-- Weak demon from the rifts (CHAPTER1_SCRIPT quest 2). Stands in a shared spawn zone (Config/SpawnZones.lua).
	shadow = {
		name = "Shadow",
		element = "neutral",
		boss = false,
		maxHealth = 70,
		damage = 5,
		attackInterval = 2,
		xpReward = 8,
		respawnSeconds = 8,
	},
	-- Defiled ones march in a line to the gate (CHAPTER1_SCRIPT quest 3, teaches Beam).
	defiled = {
		name = "Defiled",
		element = "neutral",
		boss = false,
		maxHealth = 110,
		damage = 8,
		attackInterval = 2,
		xpReward = 12,
		respawnSeconds = 10,
	},
	-- Raiders crowd around the barrels at the cracked gate (quest 4, teaches Explosion).
	breacher = {
		name = "Breacher",
		element = "neutral",
		boss = false,
		maxHealth = 90,
		damage = 6,
		attackInterval = 2,
		xpReward = 12,
		respawnSeconds = 10,
	},
	ash_brute = { name = "Ash Brute", element = "ember", boss = false },
	ash_caster = { name = "Ash Caster", element = "ember", boss = false },
	cindermote = {
		name = "Cindermote",
		element = "ember",
		boss = true,
		maxHealth = 1500,
		damage = 40,
		attackInterval = 1.5,
		phase2Threshold = 0.5,
		phase2Damage = 60,
		phase2AttackInterval = 0.85,
		xpReward = 150,
	},
	hollow_pyre = { name = "Hollow Pyre", element = "ember", boss = true },
	-- Quest 10 boss (CHAPTER1_SCRIPT): Rift Commander at level 10, beaten with any neutral build before choosing an Order.
	rift_commander = {
		name = "Командир разлома",
		element = "neutral",
		boss = true,
		maxHealth = 2200,
		damage = 55,
		attackInterval = 1.4,
		phase2Threshold = 0.5,
		phase2Damage = 80,
		phase2AttackInterval = 0.85,
		xpReward = 250,
	},
	training_dummy = {
		name = "Training Dummy",
		element = "neutral",
		boss = false,
		kind = "dummy",
		maxHealth = 400,
		damage = 0,
		xpReward = 0,
		countsForProgress = false,
	},
}

return Enemies
