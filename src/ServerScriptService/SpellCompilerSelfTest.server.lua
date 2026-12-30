--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if not RunService:IsStudio() then
	return
end

local Modules = require(ReplicatedStorage.Shared.Config.Modules)
local Mastery = require(ReplicatedStorage.Shared.Config.Mastery)
local Statuses = require(ReplicatedStorage.Shared.Config.Statuses)
local CastLimits = require(ReplicatedStorage.Shared.Config.CastLimits)
local ModuleTiers = require(ReplicatedStorage.Shared.Config.ModuleTiers)
local ModuleDefinition = require(ReplicatedStorage.Shared.ModuleDefinition)
local ModuleRegistry = require(ReplicatedStorage.Shared.ModuleRegistry)
local CharacterData = require(ReplicatedStorage.Shared.CharacterData)
local SpellCompiler = require(ReplicatedStorage.Shared.SpellCompiler)
local SpellCompilerV2 = require(ReplicatedStorage.Shared.SpellCompilerV2)
local SpellTreeDescribe = require(ReplicatedStorage.Shared.SpellTreeDescribe)
local WardPayload = require(ReplicatedStorage.Shared.WardPayload)
local QuestEngine = require(ReplicatedStorage.Shared.QuestEngine)
local QuestEventMap = require(ReplicatedStorage.Shared.QuestEventMap)
local Npcs = require(ReplicatedStorage.Shared.Config.Npcs)
local StaffRules = require(ReplicatedStorage.Shared.StaffRules)
local StaffOwnership = require(ReplicatedStorage.Shared.StaffOwnership)
local StaffLooks = require(ReplicatedStorage.Shared.Config.StaffLooks)
local StaffData = require(ReplicatedStorage.Shared.StaffData)
local Refuge = require(ReplicatedStorage.Shared.Config.Refuge)
local Areas = require(ReplicatedStorage.Shared.Config.Areas)
local Inspectables = require(ReplicatedStorage.Shared.Config.Inspectables)
local Contribution = require(ReplicatedStorage.Shared.Contribution)
local SpawnZones = require(ReplicatedStorage.Shared.Config.SpawnZones)
local QuestTracker = require(ReplicatedStorage.Shared.QuestTracker)
local Dialogues = require(ReplicatedStorage.Shared.Config.Dialogues)
local Quests = require(ReplicatedStorage.Shared.Config.Quests)
local Towers = require(ReplicatedStorage.Shared.Config.Towers)
local Types = require(ReplicatedStorage.Shared.Types)
local InteractionRules = require(ReplicatedStorage.Shared.InteractionRules)
local Interactions = require(ReplicatedStorage.Shared.Config.Interactions)
local Features = require(ReplicatedStorage.Shared.Config.Features)
local Enemies = require(ReplicatedStorage.Shared.Config.Enemies)
local TrainingYard = require(ReplicatedStorage.Shared.Config.TrainingYard)
local Encounters = require(ReplicatedStorage.Shared.Config.Encounters)
local EncounterRules = require(ReplicatedStorage.Shared.EncounterRules)
local PlayerDataService = require(script.Parent.Services.PlayerDataService)
local ModuleService = require(script.Parent.Services.ModuleService)
local CombatService = require(script.Parent.Services.CombatService)

local passed = 0
local failed = 0

local function check(name: string, condition: boolean, detail: string?)
	if condition then
		passed += 1
	else
		failed += 1
		warn("[SpellCompilerSelfTest] FAIL:", name, detail or "")
	end
end

-- 1. Projectile + Ember = Cinder Spark
do
	local res = SpellCompiler.Compile({
		delivery = "mod_projectile",
		element = "elem_ember",
		augments = {},
	})
	local s = res.spell
	check("cinder_spark_ok", res.ok and s ~= nil)
	if s then
		check("cinder_spark_name", s.displayName == "Cinder Spark", s.displayName)
		check(
			"cinder_spark_stats",
			s.damage == 14 and s.focusCost == 0 and s.cooldown == 0.5 and s.range == 45 and s.projectileSpeed == 135
		)
		check("cinder_spark_targeting", s.targeting == "single" and s.targetCount == 1 and s.aoeRadius == 0)
	end
end

-- 2. Projectile + Ember + Explosion = Fire Burst
do
	local res = SpellCompiler.Compile({
		delivery = "mod_projectile",
		element = "elem_ember",
		augments = { "mod_explosion" },
	})
	local s = res.spell
	check("fire_burst_ok", res.ok and s ~= nil)
	if s then
		check("fire_burst_name", s.displayName == "Fire Burst", s.displayName)
		check("fire_burst_targeting", s.targeting == "area" and s.aoeRadius == 18)
		check("fire_burst_stats", s.damage == 31 and s.focusCost == 20 and s.cooldown == 2.0)
	end
end

-- 3. Projectile + Ember + Split = Ember Volley
do
	local res = SpellCompiler.Compile({
		delivery = "mod_projectile",
		element = "elem_ember",
		augments = { "mod_split" },
	})
	local s = res.spell
	check("ember_volley_ok", res.ok and s ~= nil)
	if s then
		check("ember_volley_name", s.displayName == "Ember Volley", s.displayName)
		check("ember_volley_targeting", s.targeting == "multi" and s.targetCount == 3)
		check("ember_volley_stats", s.damage == 12 and s.focusCost == 15 and s.cooldown == 1.0)
	end
end

-- 4. Order-independent multi-augment compilation
do
	local a = SpellCompiler.Compile({
		delivery = "mod_projectile",
		element = "elem_ember",
		augments = { "mod_split", "mod_explosion" },
	})
	local b = SpellCompiler.Compile({
		delivery = "mod_projectile",
		element = "elem_ember",
		augments = { "mod_explosion", "mod_split" },
	})
	check(
		"multi_augment_order_invariant",
		a.ok
			and b.ok
			and a.spell ~= nil
			and b.spell ~= nil
			and a.spell.recipeKey == b.spell.recipeKey
			and a.spell.displayName == "Meteor Volley"
			and a.spell.targeting == "multi_area"
	)
end

-- 5. Ward + Ember = Kiln Ward
do
	local res = SpellCompiler.Compile({
		delivery = "mod_ward",
		element = "elem_ember",
		augments = {},
	})
	local s = res.spell
	check("ward_ok", res.ok and s ~= nil)
	if s then
		check("ward_name", s.displayName == "Kiln Ward", s.displayName)
		check("ward_stats", s.targeting == "self" and s.shield == 50 and s.duration == 6 and s.focusCost == 25)
	end
end

-- 5b. Expanded components: mod_beam, elem_wind, mod_chain (Balance Pass V1)
do
	local emberBeam = SpellCompiler.Compile({
		delivery = "mod_beam",
		element = "elem_ember",
		augments = {},
	}, { playerLevel = 1 })
	check("ember_beam_ok", emberBeam.ok and emberBeam.spell ~= nil)
	if emberBeam.spell then
		check("ember_beam_name", emberBeam.spell.displayName == "Ember Beam", emberBeam.spell.displayName)
		check(
			"ember_beam_stats",
			emberBeam.spell.targeting == "line"
				and emberBeam.spell.deliveryMode == "line"
				and emberBeam.spell.damage == 48
				and emberBeam.spell.focusCost == 22
				and emberBeam.spell.cooldown == 1.2
				and emberBeam.spell.range == 55
		)
	end

	local galeShot = SpellCompiler.Compile({
		delivery = "mod_projectile",
		element = "elem_wind",
		augments = {},
	}, { playerLevel = 12 })
	check("gale_shot_ok", galeShot.ok and galeShot.spell ~= nil)
	if galeShot.spell then
		check("gale_shot_name", galeShot.spell.displayName == "Gale Shot", galeShot.spell.displayName)
		check(
			"gale_shot_stats",
			galeShot.spell.targeting == "single"
				and galeShot.spell.element == "gale"
				and galeShot.spell.damage == 10
				and galeShot.spell.cooldown == 0.4
				and galeShot.spell.range == 60
				and galeShot.spell.projectileSpeed == 196
		)
	end

	local galeLockedLow = SpellCompiler.Compile({
		delivery = "mod_projectile",
		element = "elem_wind",
		augments = {},
	}, { playerLevel = 5 })
	check("gale_locked_before_lv12", not galeLockedLow.ok and galeLockedLow.error == "locked_element")

	local stormArc = SpellCompiler.Compile({
		delivery = "mod_beam",
		element = "elem_wind",
		augments = { "mod_chain" },
	}, { playerLevel = 12 })
	check("storm_arc_ok", stormArc.ok and stormArc.spell ~= nil)
	if stormArc.spell then
		check("storm_arc_name", stormArc.spell.displayName == "Storm Arc", stormArc.spell.displayName)
		check(
			"storm_arc_stats",
			stormArc.spell.targeting == "line_chain"
				and stormArc.spell.deliveryMode == "line"
				and stormArc.spell.chainCount == 3
				and stormArc.spell.chainRange == 32
				and stormArc.spell.range == 75
				and stormArc.spell.damage == 39
				and stormArc.spell.focusCost == 35
				and stormArc.spell.cooldown == 1.44
				and stormArc.spell.chainFalloff ~= nil
				and stormArc.spell.chainFalloff[1] == 1.0
				and stormArc.spell.chainFalloff[2] == 0.7
				and stormArc.spell.chainFalloff[3] == 0.5
				and stormArc.spell.chainFalloff[4] == 0.3
		)
	end

	local zephyrWard = SpellCompiler.Compile({
		delivery = "mod_ward",
		element = "elem_wind",
		augments = {},
	}, { playerLevel = 12 })
	check("zephyr_ward_ok", zephyrWard.ok and zephyrWard.spell ~= nil)
	if zephyrWard.spell then
		check("zephyr_ward_name", zephyrWard.spell.displayName == "Zephyr Ward", zephyrWard.spell.displayName)
		check("zephyr_ward_stats", zephyrWard.spell.targeting == "self" and zephyrWard.spell.cooldown == 9.6 and zephyrWard.spell.shield == 50)
	end

	local badWardChain = SpellCompiler.Compile({
		delivery = "mod_ward",
		element = "elem_wind",
		augments = { "mod_chain" },
	}, { playerLevel = 12 })
	check("reject_ward_chain", not badWardChain.ok and badWardChain.error == "incompatible_component")
end

-- 6. Validation guards
do
	local badWardAug = SpellCompiler.Compile({
		delivery = "mod_ward",
		element = "elem_ember",
		augments = { "mod_explosion" },
	})
	check("reject_ward_augment", not badWardAug.ok and badWardAug.error == "incompatible_component")

	local dupAug = SpellCompiler.Compile({
		delivery = "mod_projectile",
		element = "elem_ember",
		augments = { "mod_explosion", "mod_explosion" },
	})
	check("reject_duplicate_augment", not dupAug.ok and dupAug.error == "duplicate_augment")

	local wrongRole = SpellCompiler.Compile({
		delivery = "elem_ember",
		element = "elem_ember",
		augments = {},
	})
	check("reject_wrong_role", not wrongRole.ok and wrongRole.error == "invalid_delivery")

	local overCap = SpellCompiler.Compile({
		delivery = "mod_projectile",
		element = "elem_ember",
		augments = { "mod_explosion", "mod_split" },
	}, { playerLevel = 1 })
	check("reject_augment_over_level_cap", not overCap.ok and overCap.error == "too_many_augments")
end

-- 7. Legacy modules preserved
check(
	"legacy_modules_preserved",
	Modules.cinder_spark ~= nil and Modules.ash_lance ~= nil and Modules.kiln_ward ~= nil
)

-- 8. Profile v2 -> v5 SpellRecipe + Mastery + Modules Spellbook migration
do
	local defaultProfile = PlayerDataService.CreateDefaultProfile()
	check(
		"default_profile_has_spells_mastery_and_modules",
		defaultProfile.schemaVersion == 8
			and typeof(defaultProfile.spells) == "table"
			and typeof(defaultProfile.mastery) == "table"
			and typeof(defaultProfile.modules) == "table"
			and defaultProfile.modules.deliveries.projectile == true
			and defaultProfile.modules.deliveries.beam == false
			and defaultProfile.modules.deliveries.ward == false
			and defaultProfile.modules.elements.ember == false
			and defaultProfile.modules.elements.wind == false
			and defaultProfile.modules.elements.stone == false
			and defaultProfile.modules.augments.split == false
			and defaultProfile.modules.augments.explosion == false
			and defaultProfile.modules.augments.chain == false
			and defaultProfile.mastery.projectile ~= nil
			and defaultProfile.mastery.wind ~= nil
	)

	local legacyV2 = PlayerDataService.CreateDefaultProfile()
	legacyV2.schemaVersion = 2
	legacyV2.level = 5
	legacyV2.xp = 45
	legacyV2.arcana = 240
	legacyV2.shards.ember = 18
	legacyV2.towers = { cinder_ascent = { bestFloor = 4, clears = { cinder_4 = 1 }, pity = 0 } }
	legacyV2.unlockedModules = {
		cinder_spark = true,
		ash_lance = true,
		kiln_ward = true,
	}
	legacyV2.loadout = {
		core = "cinder_spark",
		offense = "ash_lance",
		defense = "kiln_ward",
	}
	legacyV2.modules = nil :: any
	legacyV2.spells = nil :: any
	legacyV2.mastery = nil :: any

	local migrated = PlayerDataService.ReconcileProfile(legacyV2)
	check("v2_migrated_not_nil", migrated ~= nil)
	if migrated then
		check("v2_preserves_progression", migrated.level == 5 and migrated.xp == 45 and migrated.arcana == 240)
		check("v2_preserves_legacy_unlocks", migrated.unlockedModules.cinder_spark and migrated.unlockedModules.ash_lance and migrated.unlockedModules.kiln_ward)
		check(
			"v2_grants_mapped_components",
			migrated.unlockedModules.mod_projectile
				and migrated.unlockedModules.elem_ember
				and migrated.unlockedModules.mod_explosion
				and migrated.unlockedModules.mod_ward
				and migrated.modules.deliveries.projectile == true
				and migrated.modules.deliveries.ward == true
				and migrated.modules.elements.ember == true
				and migrated.modules.augments.explosion == true
		)
		check("v2_preserves_loadout", migrated.loadout.core == "cinder_spark" and migrated.loadout.offense == "ash_lance" and migrated.loadout.defense == "kiln_ward")
		check(
			"v2_migrates_primary_recipe",
			migrated.spells.primary ~= nil
				and migrated.spells.primary.delivery == "mod_projectile"
				and migrated.spells.primary.element == "elem_ember"
				and migrated.spells.primary.augments ~= nil
				and migrated.spells.primary.augments[1] == "mod_explosion"
		)
		check(
			"v2_migrates_defense_recipe",
			migrated.spells.defense ~= nil
				and migrated.spells.defense.delivery == "mod_ward"
				and migrated.spells.defense.element == "elem_ember"
		)
		check(
			"v2_initializes_mastery_book",
			migrated.mastery ~= nil
				and migrated.mastery.projectile.rank == 0
				and migrated.mastery.beam.rank == 0
				and migrated.mastery.ward.rank == 0
				and migrated.mastery.ember.rank == 0
				and migrated.mastery.wind.rank == 0
		)
	end
end

-- 9. Mastery rank bonuses integrate cleanly into SpellCompiler
do
	local masteryBook = Mastery.CreateDefaultBook()
	masteryBook.projectile = { xp = 1500, rank = 3 }
	masteryBook.ember = { xp = 1500, rank = 3 }
	masteryBook.ward = { xp = 500, rank = 2 }
	masteryBook.wind = { xp = 1500, rank = 3 }

	local emberProj = SpellCompiler.Compile({
		delivery = "mod_projectile",
		element = "elem_ember",
		augments = {},
	}, { playerLevel = 12, mastery = masteryBook })
	check("mastery_proj_ember_ok", emberProj.ok and emberProj.spell ~= nil)
	if emberProj.spell then
		check(
			"mastery_proj_ember_bonuses",
			emberProj.spell.damage == 21 and emberProj.spell.range == 55 and emberProj.spell.focusCost == 0
		)
	end

	local rankWard = SpellCompiler.Compile({
		delivery = "mod_ward",
		element = "elem_ember",
		augments = {},
	}, { playerLevel = 12, mastery = masteryBook })
	check("mastery_ward_ok", rankWard.ok and rankWard.spell ~= nil)
	if rankWard.spell then
		check(
			"mastery_ward_bonuses",
			rankWard.spell.shield == 66 and rankWard.spell.duration == 8 and rankWard.spell.wardRadius == 9
		)
	end

	local windArc = SpellCompiler.Compile({
		delivery = "mod_beam",
		element = "elem_wind",
		augments = { "mod_chain" },
	}, { playerLevel = 12, mastery = masteryBook })
	check("mastery_wind_arc_ok", windArc.ok and windArc.spell ~= nil)
	if windArc.spell then
		check("mastery_wind_bonuses", windArc.spell.range == 90 and windArc.spell.chainRange == 42)
	end
end

-- 10. Stone Element (elem_stone) compilation & named recipes
do
	local lockedStone = SpellCompiler.Compile({
		delivery = "mod_projectile",
		element = "elem_stone",
		augments = {},
	}, { playerLevel = 7 })
	check("stone_locked_before_lv8", not lockedStone.ok and lockedStone.error == "locked_element")

	local boulderShot = SpellCompiler.Compile({
		delivery = "mod_projectile",
		element = "elem_stone",
		augments = {},
	}, { playerLevel = 8 })
	check("boulder_shot_ok", boulderShot.ok and boulderShot.spell ~= nil)
	if boulderShot.spell then
		check("boulder_shot_name", boulderShot.spell.displayName == "Boulder Shot", boulderShot.spell.displayName)
		check(
			"boulder_shot_stats",
			boulderShot.spell.element == "stone"
				and boulderShot.spell.damage == 17
				and boulderShot.spell.focusCost == 6
				and boulderShot.spell.cooldown == 0.63
				and boulderShot.spell.range == 35
				and boulderShot.spell.projectileSpeed == 88
		)
	end

	local seismicRay = SpellCompiler.Compile({
		delivery = "mod_beam",
		element = "elem_stone",
		augments = {},
	}, { playerLevel = 8 })
	check("seismic_ray_ok", seismicRay.ok and seismicRay.spell ~= nil)
	if seismicRay.spell then
		check("seismic_ray_name", seismicRay.spell.displayName == "Seismic Ray", seismicRay.spell.displayName)
		check(
			"seismic_ray_stats",
			seismicRay.spell.damage == 58
				and seismicRay.spell.focusCost == 28
				and seismicRay.spell.cooldown == 1.5
				and seismicRay.spell.range == 45
		)
	end

	local bastionWard = SpellCompiler.Compile({
		delivery = "mod_ward",
		element = "elem_stone",
		augments = {},
	}, { playerLevel = 8 })
	check("bastion_ward_ok", bastionWard.ok and bastionWard.spell ~= nil)
	if bastionWard.spell then
		check("bastion_ward_name", bastionWard.spell.displayName == "Bastion Ward", bastionWard.spell.displayName)
		check(
			"bastion_ward_stats",
			bastionWard.spell.shield == 70
				and bastionWard.spell.duration == 8
				and bastionWard.spell.focusCost == 31
				and bastionWard.spell.cooldown == 15.0
		)
	end

	local shatterVolley = SpellCompiler.Compile({
		delivery = "mod_projectile",
		element = "elem_stone",
		augments = { "mod_split" },
	}, { playerLevel = 8 })
	check("shatter_volley_ok", shatterVolley.ok and shatterVolley.spell ~= nil)
	if shatterVolley.spell then
		check("shatter_volley_name", shatterVolley.spell.displayName == "Shatter Volley", shatterVolley.spell.displayName)
		check(
			"shatter_volley_stats",
			shatterVolley.spell.damage == 14 and shatterVolley.spell.targetCount == 3 and shatterVolley.spell.focusCost == 21
		)
	end

	local tremorArc = SpellCompiler.Compile({
		delivery = "mod_projectile",
		element = "elem_stone",
		augments = { "mod_chain" },
	}, { playerLevel = 8 })
	check("tremor_arc_ok", tremorArc.ok and tremorArc.spell ~= nil)
	if tremorArc.spell then
		check("tremor_arc_name", tremorArc.spell.displayName == "Tremor Arc", tremorArc.spell.displayName)
		check(
			"tremor_arc_stats",
			tremorArc.spell.damage == 26 and tremorArc.spell.chainCount == 3 and tremorArc.spell.chainRange == 16
		)
	end

	local quakeBurst = SpellCompiler.Compile({
		delivery = "mod_projectile",
		element = "elem_stone",
		augments = { "mod_explosion" },
	}, { playerLevel = 8 })
	check("quake_burst_ok", quakeBurst.ok and quakeBurst.spell ~= nil)
	if quakeBurst.spell then
		check("quake_burst_name", quakeBurst.spell.displayName == "Quake Burst", quakeBurst.spell.displayName)
		check(
			"quake_burst_stats",
			quakeBurst.spell.damage == 38
				and math.abs(quakeBurst.spell.aoeRadius - 18 * Statuses.quakeRadiusMultiplier) < 1e-6
				and quakeBurst.spell.staggerDuration == Statuses.quakeStaggerSeconds
				and quakeBurst.spell.cooldown == 2.5
		)
	end
end

-- 11. ModuleRegistry, Spellbook counts & ignoreProgression override
do
	local defaultProfile = PlayerDataService.CreateDefaultProfile()
	local ownedUnlocked, totalModules = ModuleRegistry.CountUnlocked(defaultProfile, true)
	check("module_registry_total_9", totalModules == 12)
	check("module_registry_default_owned_2", ownedUnlocked == 1)
	check("module_registry_starter_projectile", ModuleRegistry.IsUnlockedInProfile(defaultProfile, "projectile", true))
	check("module_registry_starter_ember", not ModuleRegistry.IsUnlockedInProfile(defaultProfile, "ember", true))
	check("module_registry_locked_beam", not ModuleRegistry.IsUnlockedInProfile(defaultProfile, "beam", true))
	check("module_registry_locked_wind", not ModuleRegistry.IsUnlockedInProfile(defaultProfile, "wind", true))

	if ModuleRegistry.IsDevUnlockAll() then
		local devUnlocked, _ = ModuleRegistry.CountUnlocked(defaultProfile, false)
		check("module_registry_dev_override_all", devUnlocked == totalModules)
	end

	local devBypassCompile = SpellCompiler.Compile({
		delivery = "mod_beam",
		element = "elem_wind",
		augments = { "mod_explosion", "mod_split", "mod_chain" },
	}, { playerLevel = 1, ignoreProgression = true })
	check("compiler_ignore_progression_ok", devBypassCompile.ok and devBypassCompile.spell ~= nil)
end

-- 12. ModuleTiers & ModuleRegistry metadata + GetDisplayHint
do
	check(
		"module_tiers_helpers",
		ModuleTiers.IsValidTier("common")
			and ModuleTiers.IsValidTier("rare")
			and ModuleTiers.IsValidTier("secret")
			and not ModuleTiers.IsValidTier("unknown_tier")
			and ModuleTiers.GetTier("common") ~= nil
			and ModuleTiers.GetTier("unknown_tier") == nil
	)
	check(
		"module_source_types_helpers",
		ModuleTiers.IsValidSourceType("starter")
			and ModuleTiers.IsValidSourceType("level")
			and ModuleTiers.IsValidSourceType("ascent")
			and ModuleTiers.IsValidSourceType("boss")
			and ModuleTiers.IsValidSourceType("secret")
			and ModuleTiers.IsValidSourceType("unassigned")
			and not ModuleTiers.IsValidSourceType("unknown_source")
			and ModuleTiers.GetSourceType("boss") ~= nil
			and ModuleTiers.GetSourceType("unknown_source") == nil
	)

	local allModules = ModuleRegistry.GetAll()
	check("registry_metadata_count_9", #allModules == 12)

	local allValidMeta = true
	local globalOrderNil = true
	local orderIdPopulated = true
	local allCommonHintsFull = true
	for _, def in allModules do
		if not ModuleTiers.IsValidTier(def.tier) or not ModuleTiers.IsValidSourceType(def.sourceType) then
			allValidMeta = false
		end
		if def.accessGroup == "global" and def.orderId ~= nil then
			globalOrderNil = false
		end
		if def.accessGroup == "order" and (typeof(def.orderId) ~= "string" or def.orderId == "") then
			orderIdPopulated = false
		end
		if def.tier == "common" and ModuleRegistry.GetDisplayHint(def) ~= def.requirementText then
			allCommonHintsFull = false
		end
	end

	check("registry_all_tiers_and_sources_valid", allValidMeta)
	check("registry_global_order_id_nil", globalOrderNil)
	check("registry_order_modules_have_order_id", orderIdPopulated)
	check("registry_common_display_hint_full", allCommonHintsFull)

	-- Synthetic definitions (test-only; never registered in ModuleRegistry)
	local rareMock = ModuleDefinition.Define({
		id = "mock_rare",
		moduleId = "mod_mock_rare",
		kind = "augment",
		bucket = "augments",
		accessGroup = "special",
		tier = "rare",
		sourceType = "boss",
		name = "Mock Rare",
		description = "Synthetic rare test definition.",
		requirementText = "Secret Exact Boss Condition",
		order = 99,
	})
	check(
		"display_hint_rare_source_only",
		ModuleRegistry.GetDisplayHint(rareMock) == ModuleTiers.SourceTypes.boss.displayName
	)

	local secretMock = ModuleDefinition.Define({
		id = "mock_secret",
		moduleId = "mod_mock_secret",
		kind = "augment",
		bucket = "augments",
		accessGroup = "special",
		tier = "secret",
		sourceType = "secret",
		name = "Mock Secret",
		description = "Synthetic secret test definition.",
		requirementText = "Hidden Secret Trigger",
		order = 100,
	})
	check("display_hint_secret_nil", ModuleRegistry.GetDisplayHint(secretMock) == nil)

	local unknownTierMock = ModuleDefinition.Define({
		id = "mock_unknown_tier",
		moduleId = "mod_mock_unknown",
		kind = "augment",
		bucket = "augments",
		accessGroup = "global",
		tier = "mythic_unregistered",
		sourceType = "ascent",
		name = "Mock Unknown Tier",
		description = "Synthetic unknown tier test definition.",
		requirementText = "Should Remain Hidden",
		order = 101,
	})
	check("display_hint_unknown_tier_nil", ModuleRegistry.GetDisplayHint(unknownTierMock) == nil)
end

-- 13. SpellCompiler optional delivery / optional element (Spell System v2-2a)
do
	local onlyExplosion = SpellCompiler.Compile({
		augments = { "mod_explosion" },
	})
	check("v2_only_explosion_ok", onlyExplosion.ok and onlyExplosion.spell ~= nil)
	if onlyExplosion.spell then
		check(
			"v2_only_explosion_stats",
			onlyExplosion.spell.delivery == ""
				and onlyExplosion.spell.deliveryMode == "self"
				and onlyExplosion.spell.targeting == "self"
				and onlyExplosion.spell.element == "neutral"
				and onlyExplosion.spell.elementModule == ""
				and onlyExplosion.spell.damage == 14
				and onlyExplosion.spell.aoeRadius == 18
				and onlyExplosion.spell.recipeKey == "mod_explosion"
		)
	end

	local onlySplit = SpellCompiler.Compile({
		augments = { "mod_split" },
	})
	check("v2_only_split_ok", onlySplit.ok and onlySplit.spell ~= nil)
	if onlySplit.spell then
		check(
			"v2_only_split_stats",
			onlySplit.spell.deliveryMode == "self"
				and onlySplit.spell.targeting == "self"
				and onlySplit.spell.element == "neutral"
				and onlySplit.spell.targetCount == 2
				and onlySplit.spell.recipeKey == "mod_split"
		)
	end

	local onlyChain = SpellCompiler.Compile({
		augments = { "mod_chain" },
	})
	check("v2_only_chain_ok", onlyChain.ok and onlyChain.spell ~= nil)
	if onlyChain.spell then
		check(
			"v2_only_chain_stats",
			onlyChain.spell.deliveryMode == "self"
				and onlyChain.spell.targeting == "self"
				and onlyChain.spell.element == "neutral"
				and onlyChain.spell.chainCount == 3
				and onlyChain.spell.damage == 6
				and onlyChain.spell.recipeKey == "mod_chain"
		)
	end

	local onlyEmber = SpellCompiler.Compile({
		element = "elem_ember",
	})
	check("v2_only_ember_ok", onlyEmber.ok and onlyEmber.spell ~= nil)
	if onlyEmber.spell then
		check(
			"v2_only_ember_stats",
			onlyEmber.spell.deliveryMode == "self"
				and onlyEmber.spell.targeting == "self"
				and onlyEmber.spell.element == "ember"
				and onlyEmber.spell.elementModule == "elem_ember"
				and onlyEmber.spell.damage == 0
				and onlyEmber.spell.recipeKey == "elem_ember"
		)
	end

	local onlyWind = SpellCompiler.Compile({
		element = "elem_wind",
	}, { playerLevel = 12 })
	check("v2_only_wind_ok", onlyWind.ok and onlyWind.spell ~= nil)
	if onlyWind.spell then
		check(
			"v2_only_wind_stats",
			onlyWind.spell.deliveryMode == "self"
				and onlyWind.spell.targeting == "self"
				and onlyWind.spell.element == "gale"
				and onlyWind.spell.elementModule == "elem_wind"
				and onlyWind.spell.recipeKey == "elem_wind"
		)
	end

	local explosionEmber = SpellCompiler.Compile({
		element = "elem_ember",
		augments = { "mod_explosion" },
	})
	check("v2_explosion_ember_no_delivery_ok", explosionEmber.ok and explosionEmber.spell ~= nil)
	if explosionEmber.spell then
		check(
			"v2_explosion_ember_stats",
			explosionEmber.spell.deliveryMode == "self"
				and explosionEmber.spell.targeting == "self"
				and explosionEmber.spell.element == "ember"
				and explosionEmber.spell.damage == 17
				and explosionEmber.spell.aoeRadius == 18
				and explosionEmber.spell.recipeKey == "elem_ember+mod_explosion"
		)
	end

	local projectileNeutral = SpellCompiler.Compile({
		delivery = "mod_projectile",
	}, { playerLevel = 1 })
	check("v2_projectile_no_element_ok", projectileNeutral.ok and projectileNeutral.spell ~= nil)
	if projectileNeutral.spell then
		check(
			"v2_projectile_no_element_stats",
			projectileNeutral.spell.delivery == "mod_projectile"
				and projectileNeutral.spell.deliveryMode == "single"
				and projectileNeutral.spell.targeting == "single"
				and projectileNeutral.spell.element == "neutral"
				and projectileNeutral.spell.elementModule == ""
				and projectileNeutral.spell.damage == 12
				and projectileNeutral.spell.recipeKey == "mod_projectile"
		)
	end

	local emptyRecipeNil = SpellCompiler.Compile({})
	local emptyRecipeBlank = SpellCompiler.Compile({ delivery = "", element = "", augments = {} })
	check("v2_reject_empty_recipe", not emptyRecipeNil.ok and emptyRecipeNil.error == "invalid_recipe")
	check("v2_reject_blank_recipe", not emptyRecipeBlank.ok and emptyRecipeBlank.error == "invalid_recipe")

	local badSelectedDelivery = SpellCompiler.Compile({ delivery = "mod_nonexistent" })
	local badSelectedElement = SpellCompiler.Compile({ element = "elem_nonexistent" })
	check("v2_reject_bad_selected_delivery", not badSelectedDelivery.ok and badSelectedDelivery.error == "invalid_delivery")
	check("v2_reject_bad_selected_element", not badSelectedElement.ok and badSelectedElement.error == "invalid_element")

	local mockAugId = "__test_requires_targeted_aug"
	Modules[mockAugId] = {
		name = "Targeted Test Aug",
		element = "ember",
		slot = "offense",
		rarity = "common",
		focusCost = 5,
		cooldown = 0.5,
		effect = { kind = "projectile", element = "ember", damage = 5 },
		component = {
			kind = "augment",
			requiresTargetedDelivery = true,
			damageBonus = 5,
		},
	}
	local mockSelfBlocked = SpellCompiler.Compile({
		augments = { mockAugId },
	})
	local mockTargetedAllowed = SpellCompiler.Compile({
		delivery = "mod_projectile",
		augments = { mockAugId },
	})
	Modules[mockAugId] = nil
	check(
		"v2_mock_requires_targeted_self_incompatible",
		not mockSelfBlocked.ok and mockSelfBlocked.error == "incompatible_component"
	)
	check("v2_mock_requires_targeted_with_projectile_ok", mockTargetedAllowed.ok and mockTargetedAllowed.spell ~= nil)
end

-- 14. Bare cast compilation (V2-2b) and slot targeting removal regression
do
	local bareExplosion = SpellCompiler.Compile({
		augments = { "mod_explosion" },
	})
	check("bare_only_explosion_ok", bareExplosion.ok and bareExplosion.spell ~= nil and bareExplosion.spell.bare ~= nil)
	if bareExplosion.spell and bareExplosion.spell.bare then
		local b = bareExplosion.spell.bare
		check(
			"bare_only_explosion_fields",
			b.hasEffect == true
				and b.hitsCaster == true
				and b.radius == 22
				and b.offset == 4
				and b.damage == 20
				and b.chain == false
		)
	end

	local bareEmber = SpellCompiler.Compile({
		element = "elem_ember",
	})
	check("bare_only_ember_ok", bareEmber.ok and bareEmber.spell ~= nil and bareEmber.spell.bare ~= nil)
	if bareEmber.spell and bareEmber.spell.bare then
		local b = bareEmber.spell.bare
		check(
			"bare_only_ember_fields",
			b.hasEffect == true and b.radius == 4 and b.hitsCaster == true and b.damage == 7 and b.chain == false
		)
	end

	local bareChain = SpellCompiler.Compile({
		augments = { "mod_chain" },
	})
	check("bare_only_chain_ok", bareChain.ok and bareChain.spell ~= nil and bareChain.spell.bare ~= nil)
	if bareChain.spell and bareChain.spell.bare then
		local b = bareChain.spell.bare
		check(
			"bare_only_chain_fields",
			b.hasEffect == true
				and b.chain == true
				and b.hitsCaster == false
				and b.damage == 12
				and bareChain.spell.chainCount == 3
				and (bareChain.spell.chainCount + 1) == 4
				and bareChain.spell.element == "neutral"
				and bareChain.spell.aoeRadius == 0
		)
	end

	local bareChainEmber = SpellCompiler.Compile({
		element = "elem_ember",
		augments = { "mod_chain" },
	})
	check("bare_chain_ember_ok", bareChainEmber.ok and bareChainEmber.spell ~= nil and bareChainEmber.spell.bare ~= nil)
	if bareChainEmber.spell and bareChainEmber.spell.bare then
		local b = bareChainEmber.spell.bare
		check(
			"bare_chain_ember_fields",
			b.hasEffect == true
				and b.chain == true
				and b.hitsCaster == true
				and b.radius == 4
				and b.damage == 14
				and bareChainEmber.spell.element == "ember"
				and bareChainEmber.spell.chainCount == 3
		)
	end

	local bareSplit = SpellCompiler.Compile({
		augments = { "mod_split" },
	})
	check("bare_only_split_ok", bareSplit.ok and bareSplit.spell ~= nil and bareSplit.spell.bare ~= nil)
	if bareSplit.spell and bareSplit.spell.bare then
		local b = bareSplit.spell.bare
		check("bare_only_split_has_no_effect", b.hasEffect == false and b.hitsCaster == false and b.damage == 0)
	end

	local bareExplosionEmber = SpellCompiler.Compile({
		element = "elem_ember",
		augments = { "mod_explosion" },
	})
	check("bare_explosion_ember_ok", bareExplosionEmber.ok and bareExplosionEmber.spell ~= nil and bareExplosionEmber.spell.bare ~= nil)
	if bareExplosionEmber.spell and bareExplosionEmber.spell.bare then
		local b = bareExplosionEmber.spell.bare
		check(
			"bare_explosion_ember_fields",
			b.hasEffect == true and b.hitsCaster == true and b.radius == 22 and b.damage == 24
		)
	end

	local bareChainExplosion = SpellCompiler.Compile({
		augments = { "mod_chain", "mod_explosion" },
	}, { maxAugments = 3 })
	check("bare_chain_explosion_ok", bareChainExplosion.ok and bareChainExplosion.spell ~= nil and bareChainExplosion.spell.bare ~= nil)
	if bareChainExplosion.spell and bareChainExplosion.spell.bare then
		local b = bareChainExplosion.spell.bare
		check(
			"bare_chain_explosion_fields",
			b.hasEffect == true and b.chain == true and b.hitsCaster == true and b.radius == 22 and b.damage == 26
		)
	end

	local withDelivery = SpellCompiler.Compile({
		delivery = "mod_projectile",
		element = "elem_ember",
	})
	check("bare_nil_when_delivery_present", withDelivery.ok and withDelivery.spell ~= nil and withDelivery.spell.bare == nil)

	-- Regression: any valid spell passes validation in both primary and defense slots
	local slotFlexProfile = PlayerDataService.CreateDefaultProfile()
	slotFlexProfile.level = 12
	slotFlexProfile.unlockedModules.mod_ward = true
	slotFlexProfile.unlockedModules.mod_projectile = true
	slotFlexProfile.unlockedModules.mod_explosion = true
	slotFlexProfile.unlockedModules.elem_ember = true
	slotFlexProfile.modules.deliveries.ward = true
	slotFlexProfile.modules.augments.explosion = true
	slotFlexProfile.spells = {
		primary = {
			delivery = "mod_ward",
			element = "elem_ember",
			augments = {},
		},
		defense = {
			delivery = "mod_projectile",
			element = "elem_ember",
			augments = { "mod_explosion" },
		},
	}

	local reconciledFlex = PlayerDataService.ReconcileProfile(slotFlexProfile)
	check(
		"slot_restriction_removed_ward_in_primary_and_proj_in_defense",
		reconciledFlex ~= nil
			and reconciledFlex.spells.primary ~= nil
			and reconciledFlex.spells.primary.delivery == "mod_ward"
			and reconciledFlex.spells.defense ~= nil
			and reconciledFlex.spells.defense.delivery == "mod_projectile"
	)

	local bareSlotProfile = PlayerDataService.CreateDefaultProfile()
	bareSlotProfile.level = 5
	bareSlotProfile.unlockedModules.mod_explosion = true
	bareSlotProfile.unlockedModules.elem_ember = true
	bareSlotProfile.modules.augments.explosion = true
	bareSlotProfile.modules.elements.ember = true
	bareSlotProfile.spells = {
		primary = {
			augments = { "mod_explosion" },
		},
		defense = {
			element = "elem_ember",
			augments = {},
		},
	}
	local reconciledBare = PlayerDataService.ReconcileProfile(bareSlotProfile)
	check(
		"slot_bare_recipes_valid_in_primary_and_defense",
		reconciledBare ~= nil
			and reconciledBare.spells.primary ~= nil
			and reconciledBare.spells.primary.delivery == nil
			and reconciledBare.spells.primary.augments ~= nil
			and reconciledBare.spells.primary.augments[1] == "mod_explosion"
			and reconciledBare.spells.defense ~= nil
			and reconciledBare.spells.defense.element == "elem_ember"
	)
end

-- 15. Config/Statuses and igniteChance across Ember mastery ranks + non-Ember elements
do
	check(
		"statuses_config_burn_and_recoil_present",
		Statuses.burn ~= nil
			and Statuses.burn.duration > 0
			and Statuses.burn.tickInterval > 0
			and Statuses.burn.tickDamage > 0
			and Statuses.burn.selfIgniteChanceWhileMoving > 0
			and Statuses.burn.movingSpeedThreshold > 0
			and Statuses.burn.baseIgniteChance > 0
			and Statuses.burn.igniteChancePerMasteryRank > 0
			and Statuses.windRecoilSpeed > 0
			and Statuses.windRecoilLift > 0
	)

	local function closeEnough(a: number?, b: number): boolean
		return a ~= nil and math.abs(a - b) < 1e-6
	end

	for _, rank in { 0, 1, 2, 3 } do
		local book = Mastery.CreateDefaultBook()
		book.ember = { xp = 0, rank = rank }
		local expected = Statuses.burn.baseIgniteChance
			+ Statuses.burn.igniteChancePerMasteryRank * math.max(0, rank - 1)

		local emberRes = SpellCompiler.Compile({
			delivery = "mod_projectile",
			element = "elem_ember",
		}, { playerLevel = 1, mastery = book })
		check(
			"ignite_chance_ember_rank_" .. tostring(rank),
			emberRes.ok and emberRes.spell ~= nil and closeEnough(emberRes.spell.igniteChance, expected)
		)
	end

	local windRes = SpellCompiler.Compile({
		delivery = "mod_projectile",
		element = "elem_wind",
	}, { playerLevel = 12 })
	check("ignite_chance_wind_nil", windRes.ok and windRes.spell ~= nil and windRes.spell.igniteChance == nil)

	local stoneRes = SpellCompiler.Compile({
		delivery = "mod_projectile",
		element = "elem_stone",
	}, { playerLevel = 8 })
	check("ignite_chance_stone_nil", stoneRes.ok and stoneRes.spell ~= nil and stoneRes.spell.igniteChance == nil)

	local neutralRes = SpellCompiler.Compile({
		delivery = "mod_projectile",
	}, { playerLevel = 1 })
	check("ignite_chance_neutral_nil", neutralRes.ok and neutralRes.spell ~= nil and neutralRes.spell.igniteChance == nil)
end

-- 16. Stone bare throw, Stone + Explosion Earthquake, and Stone + Chain (V2-2d)
do
	check(
		"statuses_stone_and_quake_fields",
		Statuses.windRecoilSpeed > 0
			and Statuses.windRecoilLift > 0
			and Statuses.stoneThrowRange > 0
			and Statuses.stoneThrowHalfAngleDegrees > 0
			and Statuses.quakeRadiusMultiplier > 1
			and Statuses.quakeStaggerSeconds > 0
	)

	local function closeEnough(a: number?, b: number): boolean
		return a ~= nil and math.abs(a - b) < 1e-6
	end

	local bareStone = SpellCompiler.Compile({
		element = "elem_stone",
	}, { playerLevel = 8 })
	check("bare_stone_only_ok", bareStone.ok and bareStone.spell ~= nil and bareStone.spell.bare ~= nil)
	if bareStone.spell and bareStone.spell.bare then
		local b = bareStone.spell.bare
		check(
			"bare_stone_only_throw_fields",
			b.hasEffect == true
				and b.hitsCaster == false
				and b.mode == "throw"
				and b.chain == false
				and b.damage == 9
				and bareStone.spell.staggerDuration == nil
		)
	end

	local bareStoneExplosion = SpellCompiler.Compile({
		element = "elem_stone",
		augments = { "mod_explosion" },
	}, { playerLevel = 8 })
	check(
		"bare_stone_explosion_ok",
		bareStoneExplosion.ok and bareStoneExplosion.spell ~= nil and bareStoneExplosion.spell.bare ~= nil
	)
	if bareStoneExplosion.spell and bareStoneExplosion.spell.bare then
		local s = bareStoneExplosion.spell
		local b = bareStoneExplosion.spell.bare
		local expectedAoe = 18 * Statuses.quakeRadiusMultiplier
		local expectedBareRadius = 4 + expectedAoe
		check(
			"bare_stone_explosion_quake_fields",
			b.hasEffect == true
				and b.hitsCaster == true
				and b.mode == "burst"
				and b.damage == 29
				and closeEnough(s.aoeRadius, expectedAoe)
				and closeEnough(b.radius, expectedBareRadius)
				and closeEnough(s.staggerDuration, Statuses.quakeStaggerSeconds)
		)
	end

	local bareStoneChain = SpellCompiler.Compile({
		element = "elem_stone",
		augments = { "mod_chain" },
	}, { playerLevel = 8 })
	check(
		"bare_stone_chain_ok",
		bareStoneChain.ok and bareStoneChain.spell ~= nil and bareStoneChain.spell.bare ~= nil
	)
	if bareStoneChain.spell and bareStoneChain.spell.bare then
		local b = bareStoneChain.spell.bare
		check(
			"bare_stone_chain_fields",
			b.hasEffect == true
				and b.mode == "throw"
				and b.chain == true
				and b.hitsCaster == false
				and b.damage == 17
				and bareStoneChain.spell.staggerDuration == nil
		)
	end

	local targetedStoneOnly = SpellCompiler.Compile({
		delivery = "mod_projectile",
		element = "elem_stone",
	}, { playerLevel = 8 })
	check(
		"targeted_stone_uses_default_stagger",
		targetedStoneOnly.ok and targetedStoneOnly.spell ~= nil and targetedStoneOnly.spell.staggerDuration == nil
	)

	local beamQuake = SpellCompiler.Compile({
		delivery = "mod_beam",
		element = "elem_stone",
		augments = { "mod_explosion" },
	}, { playerLevel = 8 })
	check(
		"beam_stone_explosion_quake_fields",
		beamQuake.ok
			and beamQuake.spell ~= nil
			and closeEnough(beamQuake.spell.aoeRadius, 18 * Statuses.quakeRadiusMultiplier)
			and closeEnough(beamQuake.spell.staggerDuration, Statuses.quakeStaggerSeconds)
	)
end

-- 14. ModuleRegistry.IsUsableInProfile (Owned vs Usable checks)
do
	local starterProfile = PlayerDataService.CreateDefaultProfile()
	check("usable_starter_projectile_true", ModuleRegistry.IsUsableInProfile(starterProfile, "projectile", true))
	check("usable_unowned_beam_false", not ModuleRegistry.IsUsableInProfile(starterProfile, "beam", true))

	local windOwnedProfile = PlayerDataService.CreateDefaultProfile()
	windOwnedProfile.level = 1
	windOwnedProfile.modules.elements.wind = true
	windOwnedProfile.unlockedModules.elem_wind = true
	check("usable_owned_wind_lv1_false", not ModuleRegistry.IsUsableInProfile(windOwnedProfile, "wind", true))

	windOwnedProfile.level = 12
	windOwnedProfile.orderId = "white"
	check("usable_owned_wind_lv12_true", ModuleRegistry.IsUsableInProfile(windOwnedProfile, "wind", true))

	if ModuleRegistry.IsDevUnlockAll() then
		windOwnedProfile.level = 1
		check("usable_dev_override_wind_lv1_true", ModuleRegistry.IsUsableInProfile(windOwnedProfile, "wind", false))
	end
end

-- 15. CharacterData accessors return exact underlying tables and nil on nil profile
do
	local defaultProfile = PlayerDataService.CreateDefaultProfile()
	check(
		"character_data_get_modules_book_rawequal",
		rawequal(CharacterData.GetModulesBook(defaultProfile) :: any, defaultProfile.modules :: any)
	)
	check(
		"character_data_get_unlocked_modules_rawequal",
		rawequal(CharacterData.GetUnlockedModules(defaultProfile) :: any, defaultProfile.unlockedModules :: any)
	)
	check(
		"character_data_get_mastery_book_rawequal",
		rawequal(CharacterData.GetMasteryBook(defaultProfile) :: any, defaultProfile.mastery :: any)
	)
	check(
		"character_data_get_loadout_rawequal",
		rawequal(CharacterData.GetLoadout(defaultProfile) :: any, defaultProfile.loadout :: any)
	)
	check(
		"character_data_get_spells_rawequal",
		rawequal(CharacterData.GetSpells(defaultProfile) :: any, defaultProfile.spells :: any)
	)

	check("character_data_get_modules_book_nil", CharacterData.GetModulesBook(nil) == nil)
	check("character_data_get_unlocked_modules_nil", CharacterData.GetUnlockedModules(nil) == nil)
	check("character_data_get_mastery_book_nil", CharacterData.GetMasteryBook(nil) == nil)
	check("character_data_get_loadout_nil", CharacterData.GetLoadout(nil) == nil)
	check("character_data_get_spells_nil", CharacterData.GetSpells(nil) == nil)
end

-- 17. SpellCompilerV2 (V2-2e): equivalence, grammar examples, limits, repeats, warnings
do
	local function bareEqual(a: any, b: any): boolean
		if a == nil and b == nil then
			return true
		end
		if a == nil or b == nil then
			return false
		end
		return a.hasEffect == b.hasEffect
			and a.mode == b.mode
			and a.offset == b.offset
			and math.abs(a.radius - b.radius) < 1e-6
			and a.damage == b.damage
			and a.hitsCaster == b.hitsCaster
			and a.chain == b.chain
	end

	-- a) Full equivalence across all (delivery?) x (element?) x (subsets of 3 augments)
	local deliveryChoices = { "", "mod_projectile", "mod_beam", "mod_ward" }
	local elementChoices = { "", "elem_ember", "elem_stone", "elem_wind" }
	local augmentPool = { "mod_explosion", "mod_split", "mod_chain" }

	local equivalenceAllMatched = true
	local equivalenceMismatchDetail = ""
	for _, del in deliveryChoices do
		for _, elem in elementChoices do
			for mask = 0, 7 do
				local augs: { string } = {}
				for bit = 0, 2 do
					if bit32.band(mask, bit32.lshift(1, bit)) ~= 0 then
						table.insert(augs, augmentPool[bit + 1])
					end
				end
				local legacyRecipe = {
					delivery = if del ~= "" then del else nil,
					element = if elem ~= "" then elem else nil,
					augments = augs,
				}
				local oldRes = SpellCompiler.Compile(legacyRecipe, {
					playerLevel = 12,
					maxAugments = 3,
				})
				local seq = SpellCompilerV2.FromLegacyRecipe(legacyRecipe)
				local v2Res = SpellCompilerV2.Compile(seq, {
					playerLevel = 12,
					maxAugments = 3,
					capacity = 10,
				})

				if oldRes.ok ~= v2Res.ok then
					equivalenceAllMatched = false
					equivalenceMismatchDetail = string.format(
						"ok mismatch for %s+%s: old=%s(%s) v2=%s(%s)",
						del,
						elem,
						tostring(oldRes.ok),
						tostring(oldRes.error),
						tostring(v2Res.ok),
						tostring(v2Res.error)
					)
					break
				end

				if oldRes.ok and oldRes.spell and v2Res.root then
					local o = oldRes.spell
					local n = v2Res.root.stats
					local statsMatch = n.damage == o.damage
						and n.focusCost == o.focusCost
						and math.abs(n.cooldown - o.cooldown) < 1e-6
						and n.range == o.range
						and math.abs(n.aoeRadius - o.aoeRadius) < 1e-6
						and n.chainCount == o.chainCount
						and n.targetCount == o.targetCount
						and n.shield == o.shield
						and bareEqual(n.bare, o.bare)
						and v2Res.focusCost == o.focusCost
						and v2Res.cooldown ~= nil
						and math.abs(v2Res.cooldown - o.cooldown) < 1e-6
					if not statsMatch then
						equivalenceAllMatched = false
						equivalenceMismatchDetail = string.format("stats mismatch for %s+%s", del, elem)
						break
					end
				elseif not oldRes.ok and oldRes.error ~= v2Res.error then
					equivalenceAllMatched = false
					equivalenceMismatchDetail = string.format(
						"error mismatch for %s+%s: old=%s v2=%s",
						del,
						elem,
						tostring(oldRes.error),
						tostring(v2Res.error)
					)
					break
				end
			end
			if not equivalenceAllMatched then
				break
			end
		end
		if not equivalenceAllMatched then
			break
		end
	end
	check("v2_legacy_equivalence_all_combinations", equivalenceAllMatched, equivalenceMismatchDetail)

	-- b) Grammar examples from COMPILER_V2_SPEC section 3
	local function hasWarning(list: { string }?, code: string): boolean
		if not list then
			return false
		end
		for _, w in list do
			if w == code then
				return true
			end
		end
		return false
	end

	local exBareExplosion = SpellCompilerV2.Compile({ "mod_explosion" })
	check(
		"v2_grammar_bare_explosion",
		exBareExplosion.ok
			and exBareExplosion.root ~= nil
			and exBareExplosion.root.carrier == nil
			and exBareExplosion.root.payload == nil
			and hasWarning(exBareExplosion.warnings :: any, "hits_caster")
	)

	local exEmberProj = SpellCompilerV2.Compile({ "elem_ember", "mod_projectile" })
	check(
		"v2_grammar_ember_projectile",
		exEmberProj.ok
			and exEmberProj.root ~= nil
			and exEmberProj.root.carrier == "mod_projectile"
			and exEmberProj.root.element[1] == "elem_ember"
			and exEmberProj.root.payload == nil
			and exEmberProj.root.stats.displayName == "Cinder Spark"
	)

	local exProjExplosion = SpellCompilerV2.Compile({ "mod_projectile", "mod_explosion" })
	check(
		"v2_grammar_projectile_payload_explosion",
		exProjExplosion.ok
			and exProjExplosion.root ~= nil
			and exProjExplosion.root.carrier == "mod_projectile"
			and exProjExplosion.root.payload ~= nil
			and exProjExplosion.root.payload.carrier == nil
			and exProjExplosion.root.payload.augments[1] == "mod_explosion"
			and exProjExplosion.focusCost == 20
			and exProjExplosion.cooldown ~= nil
			and math.abs(exProjExplosion.cooldown - (1.5 + CastLimits.payloadCooldownStep)) < 1e-6
	)

	local exExplosionProj = SpellCompilerV2.Compile({ "mod_explosion", "mod_projectile" })
	check(
		"v2_grammar_explosion_projectile",
		exExplosionProj.ok
			and exExplosionProj.root ~= nil
			and exExplosionProj.root.carrier == "mod_projectile"
			and exExplosionProj.root.augments[1] == "mod_explosion"
			and exExplosionProj.root.payload == nil
	)

	local exWardChainEmber = SpellCompilerV2.Compile({ "mod_ward", "mod_chain", "elem_ember" })
	check(
		"v2_grammar_ward_chain_ember",
		exWardChainEmber.ok
			and exWardChainEmber.root ~= nil
			and exWardChainEmber.root.carrier == "mod_ward"
			and exWardChainEmber.root.payload ~= nil
			and exWardChainEmber.root.payload.carrier == nil
			and exWardChainEmber.root.payload.element[1] == "elem_ember"
			and exWardChainEmber.root.payload.augments[1] == "mod_chain"
	)

	local exProjWard = SpellCompilerV2.Compile({ "mod_projectile", "mod_ward" })
	check(
		"v2_grammar_projectile_ward",
		exProjWard.ok
			and exProjWard.root ~= nil
			and exProjWard.root.carrier == "mod_projectile"
			and exProjWard.root.payload ~= nil
			and exProjWard.root.payload.carrier == "mod_ward"
	)

	local exSplitProjExpl = SpellCompilerV2.Compile({ "mod_split", "mod_projectile", "mod_explosion" })
	check(
		"v2_grammar_split_projectile_explosion",
		exSplitProjExpl.ok
			and exSplitProjExpl.root ~= nil
			and exSplitProjExpl.root.carrier == "mod_projectile"
			and exSplitProjExpl.root.stats.targetCount == 3
			and exSplitProjExpl.root.payload ~= nil
			and exSplitProjExpl.root.payload.carrier == nil
			and exSplitProjExpl.root.payload.augments[1] == "mod_explosion"
	)

	local exThreeCarriers = SpellCompilerV2.Compile({ "mod_projectile", "mod_projectile", "mod_beam" })
	check(
		"v2_grammar_three_carriers_ok",
		exThreeCarriers.ok
			and exThreeCarriers.root ~= nil
			and exThreeCarriers.root.carrier == "mod_projectile"
			and exThreeCarriers.root.payload ~= nil
			and exThreeCarriers.root.payload.carrier == "mod_projectile"
			and exThreeCarriers.root.payload.payload ~= nil
			and exThreeCarriers.root.payload.payload.carrier == "mod_beam"
	)

	local exTooDeep = SpellCompilerV2.Compile(
		{ "mod_projectile", "mod_projectile", "mod_projectile", "mod_projectile", "mod_explosion" },
		{ capacity = 10 }
	)
	check("v2_limit_too_deep", not exTooDeep.ok and exTooDeep.error == "too_deep", tostring(exTooDeep.error))

	-- c) Limits & validation
	local exOverCap = SpellCompilerV2.Compile({
		"elem_ember",
		"mod_explosion",
		"mod_split",
		"mod_chain",
		"mod_projectile",
	})
	check("v2_limit_over_capacity", not exOverCap.ok and exOverCap.error == "over_capacity")

	local exTooManyShots = SpellCompilerV2.Compile(
		{ "mod_split", "mod_projectile", "mod_split", "mod_projectile", "mod_beam" },
		{ capacity = 5 }
	)
	check("v2_limit_too_many_shots", not exTooManyShots.ok and exTooManyShots.error == "too_many_shots")

	local exTooManyChains = SpellCompilerV2.Compile(
		{ "mod_chain", "mod_projectile", "mod_chain", "mod_projectile", "mod_chain" },
		{ capacity = 5 }
	)
	check("v2_limit_too_many_chains", not exTooManyChains.ok and exTooManyChains.error == "too_many_chains")

	local exEmpty = SpellCompilerV2.Compile({})
	check("v2_reject_empty_sequence", not exEmpty.ok and exEmpty.error == "invalid_recipe")

	local exUnknown = SpellCompilerV2.Compile({ "mod_does_not_exist" })
	check("v2_reject_unknown_module", not exUnknown.ok and exUnknown.error == "invalid_recipe")

	-- d) Repeats, multi-element tags, and no_effect warning
	local exDoubleExplosion = SpellCompilerV2.Compile({ "mod_explosion", "mod_explosion", "mod_projectile" })
	check(
		"v2_duplicate_explosion_weights",
		exDoubleExplosion.ok
			and exDoubleExplosion.root ~= nil
			and math.abs((exDoubleExplosion.root.augmentWeights.mod_explosion or 0) - 1.5) < 1e-6
			and exDoubleExplosion.root.stats.aoeRadius == 18
	)

	local exSplitWarn = SpellCompilerV2.Compile({ "mod_split" })
	check(
		"v2_warning_no_effect_only_split",
		exSplitWarn.ok and hasWarning(exSplitWarn.warnings :: any, "no_effect")
	)

	local exMultiElement = SpellCompilerV2.Compile({ "elem_ember", "elem_stone", "mod_projectile" }, { playerLevel = 12 })
	check(
		"v2_multi_element_tags",
		exMultiElement.ok
			and exMultiElement.root ~= nil
			and #exMultiElement.root.element == 2
			and exMultiElement.root.element[1] == "elem_ember"
			and exMultiElement.root.element[2] == "elem_stone"
			and exMultiElement.root.stats.element == "ember"
	)
end

-- Step V2-1: Schema v6 migration, grandfathering, and SetSpellSequence validation
do
	local function seqEquals(a: { string }?, b: { string }?): boolean
		if a == nil or b == nil or #a ~= #b then
			return false
		end
		for i = 1, #a do
			if a[i] ~= b[i] then
				return false
			end
		end
		return true
	end

	local baseV5 = PlayerDataService.CreateDefaultProfile()
	baseV5.schemaVersion = 5
	baseV5.level = 12
	baseV5.unlockedModules.mod_explosion = true
	baseV5.unlockedModules.mod_ward = true
	baseV5.unlockedModules.elem_ember = true
	baseV5.unlockedModules.elem_stone = true
	baseV5.mastery.ember = { xp = 250, rank = 1 }
	baseV5.spells = {
		primary = {
			delivery = "mod_projectile",
			element = "elem_ember",
			augments = { "mod_explosion" },
		},
		defense = {
			delivery = "mod_ward",
			element = "elem_ember",
			augments = {},
		},
	}

	local migrated = PlayerDataService.ReconcileProfile(baseV5)
	check("v2_1_v5_migrated_not_nil", migrated ~= nil)
	if migrated then
		check("v2_1_schema_v7", migrated.schemaVersion == 8)
		check("v2_1_v5_preserves_modules", migrated.unlockedModules.mod_explosion == true and migrated.unlockedModules.elem_stone == true)
		check("v2_1_v5_preserves_mastery", migrated.mastery.ember.xp == 250 and migrated.mastery.ember.rank == 1)
		check(
			"v2_1_v5_primary_sequence",
			migrated.spells.primary ~= nil
				and seqEquals(migrated.spells.primary.sequence, { "elem_ember", "mod_explosion", "mod_projectile" })
				and migrated.spells.primary.delivery == "mod_projectile"
				and migrated.spells.primary.element == "elem_ember"
		)
		check(
			"v2_1_v5_defense_sequence",
			migrated.spells.defense ~= nil
				and seqEquals(migrated.spells.defense.sequence, { "elem_ember", "mod_ward" })
				and migrated.spells.defense.delivery == "mod_ward"
		)
	end

	-- Grandfathering: over-capacity sequence (> interimCapacity) is preserved on load, not deleted
	local overCapSave = PlayerDataService.CreateDefaultProfile()
	overCapSave.schemaVersion = 6
	overCapSave.level = 12
	overCapSave.unlockedModules.elem_ember = true
	overCapSave.spells = {
		primary = {
			delivery = "mod_projectile",
			element = "elem_ember",
			augments = { "mod_explosion" },
			sequence = { "elem_ember", "mod_explosion", "mod_split", "mod_chain", "mod_explosion", "mod_projectile" },
		},
	}
	local grandfathered = PlayerDataService.ReconcileProfile(overCapSave)
	check(
		"v2_1_grandfather_over_capacity",
		grandfathered ~= nil
			and grandfathered.spells.primary ~= nil
			and grandfathered.spells.primary.sequence ~= nil
			and #grandfathered.spells.primary.sequence == 6
	)

	-- Unparseable recipe is dropped as before
	local badRecipeSave = PlayerDataService.CreateDefaultProfile()
	badRecipeSave.schemaVersion = 5
	badRecipeSave.spells = {
		primary = {
			delivery = "mod_unknown_invalid",
			element = "elem_ember",
			augments = {},
		},
	}
	local cleaned = PlayerDataService.ReconcileProfile(badRecipeSave)
	check("v2_1_unparseable_dropped", cleaned ~= nil and cleaned.spells.primary == nil)

	-- ModuleService.ValidateAndBuildSequenceRecipe checks (matching SetSpellSequence path)
	local testProfile = PlayerDataService.CreateDefaultProfile()
	testProfile.level = 12
	testProfile.unlockedModules.mod_explosion = true
	testProfile.unlockedModules.mod_split = true
	testProfile.unlockedModules.elem_ember = true

	local allowUnlocked = function(id: string): boolean
		return testProfile.unlockedModules[id] == true
	end
	local allowUsable = function(_id: string): boolean
		return true
	end

	local okRecipe, okErr = ModuleService.ValidateAndBuildSequenceRecipe(
		testProfile,
		"primary",
		{ "elem_ember", "mod_explosion", "mod_projectile" },
		allowUnlocked,
		allowUsable
	)
	check(
		"v2_1_set_sequence_ok",
		okRecipe ~= nil
			and okErr == nil
			and okRecipe.delivery == "mod_projectile"
			and okRecipe.element == "elem_ember"
			and okRecipe.augments ~= nil
			and okRecipe.augments[1] == "mod_explosion"
			and seqEquals(okRecipe.sequence, { "elem_ember", "mod_explosion", "mod_projectile" })
	)

	local legacySeq = SpellCompilerV2.FromLegacyRecipe({
		delivery = "mod_projectile",
		element = "elem_ember",
		augments = { "mod_explosion" },
	})
	local legacyBuilt, legacyErr = ModuleService.ValidateAndBuildSequenceRecipe(
		testProfile,
		"primary",
		legacySeq,
		allowUnlocked,
		allowUsable
	)
	check(
		"v2_1_legacy_set_recipe_same_sequence",
		legacyBuilt ~= nil and legacyErr == nil and okRecipe ~= nil and seqEquals(legacyBuilt.sequence, okRecipe.sequence)
	)

	local badModRes, badModErr = ModuleService.ValidateAndBuildSequenceRecipe(
		testProfile,
		"primary",
		{ "mod_does_not_exist" },
		allowUnlocked,
		allowUsable
	)
	check("v2_1_set_sequence_unknown_id", badModRes == nil and badModErr == "bad_module", tostring(badModErr))

	local lockedRes, lockedErr = ModuleService.ValidateAndBuildSequenceRecipe(
		testProfile,
		"primary",
		{ "mod_chain", "mod_projectile" },
		allowUnlocked,
		allowUsable
	)
	check("v2_1_set_sequence_unowned", lockedRes == nil and lockedErr == "not_unlocked", tostring(lockedErr))

	local overCapSeq: { string } = {}
	for i = 1, CastLimits.interimCapacity + 1 do
		table.insert(overCapSeq, if i == CastLimits.interimCapacity + 1 then "mod_projectile" else "mod_explosion")
	end
	local overCapRes, overCapErr = ModuleService.ValidateAndBuildSequenceRecipe(
		testProfile,
		"primary",
		overCapSeq,
		allowUnlocked,
		allowUsable
	)
	check("v2_1_set_sequence_over_capacity", overCapRes == nil and overCapErr == "over_capacity", tostring(overCapErr))

	local emptyRes, emptyErr = ModuleService.ValidateAndBuildSequenceRecipe(
		testProfile,
		"primary",
		{},
		allowUnlocked,
		allowUsable
	)
	check("v2_1_set_sequence_empty", emptyRes == nil and emptyErr == "invalid_recipe", tostring(emptyErr))
end

-- Step V2-6a: SpellTreeDescribe
do
	check("tree_describe_nil", SpellTreeDescribe.Describe(nil) == "")

	local resWardChainEmber = SpellCompilerV2.Compile({ "mod_ward", "mod_chain", "elem_ember" })
	local descWard = if resWardChainEmber.ok then SpellTreeDescribe.Describe(resWardChainEmber.root) else ""
	check(
		"tree_describe_ward_chain_ember",
		string.find(descWard, "Ward", 1, true) ~= nil
			and string.find(descWard, "при ударе:", 1, true) ~= nil
			and string.find(descWard, "Chain", 1, true) ~= nil
			and string.find(descWard, "Ember", 1, true) ~= nil
			and string.find(descWard, "у щита", 1, true) ~= nil,
		descWard
	)

	local resProjExpl = SpellCompilerV2.Compile({ "mod_projectile", "mod_explosion" })
	local descProjExpl = if resProjExpl.ok then SpellTreeDescribe.Describe(resProjExpl.root) else ""
	check(
		"tree_describe_projectile_explosion",
		string.find(descProjExpl, "Projectile", 1, true) ~= nil
			and string.find(descProjExpl, "при ударе:", 1, true) ~= nil
			and string.find(descProjExpl, "Explosion", 1, true) ~= nil
			and string.find(descProjExpl, "у цели", 1, true) ~= nil,
		descProjExpl
	)

	local resExpl = SpellCompilerV2.Compile({ "mod_explosion" })
	local descExpl = if resExpl.ok then SpellTreeDescribe.Describe(resExpl.root) else ""
	check(
		"tree_describe_bare_explosion",
		string.find(descExpl, "Explosion", 1, true) ~= nil
			and string.find(descExpl, "взрыв-всплеск", 1, true) ~= nil
			and string.find(descExpl, "->", 1, true) == nil,
		descExpl
	)

	local resSplitProj = SpellCompilerV2.Compile({ "mod_split", "mod_projectile" })
	local descSplitProj = if resSplitProj.ok then SpellTreeDescribe.Describe(resSplitProj.root) else ""
	check("tree_describe_split_projectile", descSplitProj == "Split + Projectile", descSplitProj)

	local resSplitBare = SpellCompilerV2.Compile({ "mod_split" })
	local descSplitBare = if resSplitBare.ok then SpellTreeDescribe.Describe(resSplitBare.root) else ""
	check(
		"tree_describe_bare_split_no_effect",
		string.find(descSplitBare, "Split", 1, true) ~= nil
			and string.find(descSplitBare, "без эффекта", 1, true) ~= nil,
		descSplitBare
	)
end

-- V2-4a. Ward payload rules (pure logic; combat itself is checked manually in Studio)
do
	local enemy: WardPayload.SourceInfo = { kind = "enemy", alive = true }
	local deadEnemy: WardPayload.SourceInfo = { kind = "enemy", alive = false }
	local dummy: WardPayload.SourceInfo = { kind = "dummy", alive = true }

	check("ward_payload_enemy_triggers", WardPayload.ShouldTrigger(true, enemy, 10, 0))
	check("ward_payload_no_payload", not WardPayload.ShouldTrigger(false, enemy, 10, 0))
	check("ward_payload_self_damage_never", not WardPayload.ShouldTrigger(true, nil, 10, 0))
	check("ward_payload_dummy_never", not WardPayload.ShouldTrigger(true, dummy, 10, 0))
	check("ward_payload_dead_enemy_never", not WardPayload.ShouldTrigger(true, deadEnemy, 10, 0))

	local nextAt = WardPayload.NextAllowedAt(10)
	check("ward_payload_interval_value", math.abs((nextAt - 10) - CastLimits.wardTriggerCooldown) < 1e-6)
	check("ward_payload_cooldown_blocks", not WardPayload.ShouldTrigger(true, enemy, 10.3, nextAt))
	check("ward_payload_cooldown_expires", WardPayload.ShouldTrigger(true, enemy, nextAt + 0.01, nextAt))

	local wardChainEmber = SpellCompilerV2.Compile({ "mod_ward", "mod_chain", "elem_ember" })
	check("ward_chain_ember_compiles", wardChainEmber.ok and wardChainEmber.root ~= nil)
	if wardChainEmber.root then
		check("ward_chain_ember_can_execute", WardPayload.CanExecute(wardChainEmber.root))
		check("ward_chain_ember_fully_executed", WardPayload.IsFullyExecuted(wardChainEmber.root))
	end

	local wardExplosion = SpellCompilerV2.Compile({ "mod_ward", "mod_explosion" })
	if wardExplosion.root then
		check("ward_explosion_can_execute", WardPayload.CanExecute(wardExplosion.root))
	end

	local wardProjectile = SpellCompilerV2.Compile({ "mod_ward", "mod_projectile" })
	if wardProjectile.root then
		check("ward_projectile_not_executed_yet", not WardPayload.CanExecute(wardProjectile.root))
		check("ward_projectile_shows_soon_label", not WardPayload.IsFullyExecuted(wardProjectile.root))
	end

	local bareWard = SpellCompilerV2.Compile({ "mod_ward" })
	if bareWard.root then
		check("ward_alone_has_no_payload", not WardPayload.CanExecute(bareWard.root))
		check("ward_alone_fully_executed", WardPayload.IsFullyExecuted(bareWard.root))
	end

	-- V2-4b: Projectile and Beam payloads execute on hit
	local projectileExplosion = SpellCompilerV2.Compile({ "mod_projectile", "mod_explosion" })
	check("projectile_explosion_compiles", projectileExplosion.ok and projectileExplosion.root ~= nil)
	if projectileExplosion.root then
		check("projectile_explosion_can_execute", WardPayload.CanExecute(projectileExplosion.root))
		check("projectile_explosion_fully_executed", WardPayload.IsFullyExecuted(projectileExplosion.root))
	end

	local splitProjectileExplosion = SpellCompilerV2.Compile({ "mod_split", "mod_projectile", "mod_explosion" })
	if splitProjectileExplosion.root then
		check("split_projectile_explosion_can_execute", WardPayload.CanExecute(splitProjectileExplosion.root))
		check(
			"split_projectile_explosion_three_targets",
			splitProjectileExplosion.root.stats.targetCount == 3,
			tostring(splitProjectileExplosion.root.stats.targetCount)
		)
	end

	local projectileEmber = SpellCompilerV2.Compile({ "mod_projectile", "elem_ember" })
	if projectileEmber.root then
		check("projectile_then_ember_can_execute", WardPayload.CanExecute(projectileEmber.root))
	end

	local beamChain = SpellCompilerV2.Compile({ "mod_beam", "mod_chain" })
	if beamChain.root then
		check("beam_chain_can_execute", WardPayload.CanExecute(beamChain.root))
	end

	-- A payload that has its own carrier is not executed yet (nested payloads come later)
	local projectileProjectile = SpellCompilerV2.Compile({ "mod_projectile", "mod_projectile" })
	if projectileProjectile.root then
		check("projectile_projectile_not_executed", not WardPayload.CanExecute(projectileProjectile.root))
		check("projectile_projectile_shows_soon_label", not WardPayload.IsFullyExecuted(projectileProjectile.root))
	end

	local plainProjectile = SpellCompilerV2.Compile({ "elem_ember", "mod_projectile" })
	if plainProjectile.root then
		check("plain_projectile_fully_executed", WardPayload.IsFullyExecuted(plainProjectile.root))
	end

	check("features_ward_enabled", Features.PayloadExecutes("mod_ward"))
	check("features_projectile_enabled", Features.PayloadExecutes("mod_projectile"))
	check("features_beam_enabled", Features.PayloadExecutes("mod_beam"))
	check("features_bare_always_executes", Features.PayloadExecutes(nil))
end

-- V2-5. Interaction rules (pure lookup; combat effects are checked manually in Studio)
do
	local function ids(found: { InteractionRules.Rule }): string
		local out: { string } = {}
		for _, rule in found do
			table.insert(out, rule.id)
		end
		return table.concat(out, ",")
	end

	local galeOnBurning = InteractionRules.Find("gale", { burning = true, staggered = false })
	check("interaction_gale_on_burning", ids(galeOnBurning) == "gale_fans_fire", ids(galeOnBurning))
	check("interaction_gale_on_cold_none", #InteractionRules.Find("gale", { burning = false, staggered = false }) == 0)
	check("interaction_stone_on_burning_none", #InteractionRules.Find("stone", { burning = true, staggered = false }) == 0)
	check("interaction_nil_element_none", #InteractionRules.Find(nil, { burning = true, staggered = true }) == 0)

	local emberOnStaggered = InteractionRules.Find("ember", { burning = false, staggered = true })
	check("interaction_ember_on_staggered", ids(emberOnStaggered) == "ember_on_staggered", ids(emberOnStaggered))
	check(
		"interaction_ember_multiplier_125",
		math.abs(InteractionRules.DamageMultiplier(emberOnStaggered) - 1.25) < 1e-6
	)
	check("interaction_multiplier_default_one", InteractionRules.DamageMultiplier({}) == 1)
	check(
		"interaction_spread_has_no_multiplier",
		InteractionRules.DamageMultiplier(galeOnBurning) == 1
	)

	-- Data-driven: a custom rule list works without any code change
	local custom: { InteractionRules.Rule } = {
		{ id = "t_double", name = "Test", element = "stone", targetHas = "burning", kind = "damageMultiplier", value = 2 },
	}
	local customFound = InteractionRules.Find("stone", { burning = true }, custom)
	check("interaction_custom_rule_found", #customFound == 1)
	check("interaction_custom_multiplier", InteractionRules.DamageMultiplier(customFound) == 2)

	-- Sanity of the shipped rule table
	local seen: { [string]: boolean } = {}
	local allValid = true
	for _, rule in Interactions do
		if seen[rule.id] or not InteractionRules.KNOWN_KINDS[rule.kind] then
			allValid = false
		end
		seen[rule.id] = true
		if rule.kind == "damageMultiplier" and (rule.value == nil or rule.value <= 0) then
			allValid = false
		end
		if rule.kind == "spreadBurn" and (rule.radius == nil or rule.radius <= 0 or rule.maxTargets == nil) then
			allValid = false
		end
	end
	check("interaction_rules_table_valid", allValid)
end

-- V2-7. Training Yard (safe zone bounds, dummy definition, cast zone check)
do
	local yardPoint = TrainingYard.floorCenter + Vector3.new(0, 3, 0)
	local hallPoint = Vector3.new(0, 3.5, 24)
	local yardBoundary = Vector3.new(TrainingYard.boundsMin.X, 3, -10)
	local hallBoundary = Vector3.new(TrainingYard.boundsMin.X - 0.1, 3, -10)

	check("training_yard_not_safe_zone", not CombatService:IsInSafeZone(yardPoint))
	check("sanctum_hall_is_safe_zone", CombatService:IsInSafeZone(hallPoint))
	check("training_yard_boundary_not_safe_zone", not CombatService:IsInSafeZone(yardBoundary))
	check("sanctum_hall_boundary_is_safe_zone", CombatService:IsInSafeZone(hallBoundary))

	local dummyDef = Enemies.training_dummy
	check("training_dummy_defined", dummyDef ~= nil)
	if dummyDef then
		check("training_dummy_max_health_400", dummyDef.maxHealth == 400)
		check("training_dummy_damage_zero", dummyDef.damage == 0)
		check("training_dummy_xp_zero", dummyDef.xpReward == 0)
		check("training_dummy_counts_for_progress_false", dummyDef.countsForProgress == false)
		check("training_dummy_kind_dummy", dummyDef.kind == "dummy")
	end
	check("normal_enemy_counts_for_progress", Enemies.ember_wisp ~= nil and Enemies.ember_wisp.countsForProgress ~= false)

	local yardCast = CombatService:CanCastAt(yardPoint)
	local hallCast = CombatService:CanCastAt(hallPoint)
	check("training_yard_can_cast_ok", yardCast.ok == true and yardCast.error ~= "safe_zone")
	check("sanctum_hall_cast_blocked_safe_zone", (not hallCast.ok) and hallCast.error == "safe_zone")
end

-- V2-4c. Explosion reaches the caster
do
	local AreaSelfHit = require(ReplicatedStorage.Shared.AreaSelfHit)
	local me = Vector3.new(0, 0, 0)
	check("area_self_inside", AreaSelfHit.Reaches(me, { Vector3.new(3, 0, 0) }, 6) == true)
	check("area_self_boundary", AreaSelfHit.Reaches(me, { Vector3.new(6, 0, 0) }, 6) == true)
	check("area_self_outside", AreaSelfHit.Reaches(me, { Vector3.new(20, 0, 0) }, 6) == false)
	check("area_self_no_epicenters", AreaSelfHit.Reaches(me, {}, 6) == false)
	check("area_self_zero_radius", AreaSelfHit.Reaches(me, { Vector3.new(0, 0, 0) }, 0) == false)
	check("area_self_any_epicenter", AreaSelfHit.Reaches(me, { Vector3.new(30, 0, 0), Vector3.new(2, 0, 0) }, 6) == true)
end

-- V2-8 S1. Staff data (capacity lookup)
do
	local StaffData = require(ReplicatedStorage.Shared.StaffData)
	local Staves = require(ReplicatedStorage.Shared.Config.Staves)
	check("staff_primary_capacity_is_4", StaffData.CapacityForSlot("primary") == 4)
	check("staff_defense_capacity_is_4", StaffData.CapacityForSlot("defense") == 4)
	check("staff_unknown_slot_falls_back", StaffData.CapacityForSlot("nope") == StaffData.CapacityForSlot("primary"))
	check("staff_nil_slot_falls_back", StaffData.GetDefForSlot(nil).id == Staves.fallbackId)
	check("staff_unknown_def_falls_back", StaffData.GetDef("missing").id == Staves.fallbackId)
	check("staff_order_capacity_8", StaffData.GetDef("order_staff").capacity == 8)
	check("staff_effective_keeps_long_sequence", StaffData.EffectiveCapacity("primary", 9) == 9)
	check("staff_effective_uses_capacity_when_short", StaffData.EffectiveCapacity("primary", 1) == StaffData.CapacityForSlot("primary"))
	local defsValid = true
	for _, def in Staves.defs do
		if def.capacity < 1 or def.cooldownMultiplier <= 0 or def.focusCostMultiplier <= 0 or def.elementBonus <= 0 then
			defsValid = false
		end
	end
	check("staff_defs_valid", defsValid)
	local slotsPointToDefs = true
	for _, defId in Staves.slotDefaults do
		if Staves.defs[defId] == nil then
			slotsPointToDefs = false
		end
	end
	check("staff_slot_defaults_exist", slotsPointToDefs)
end

-- Quests stage 1. Data format, validator, rules, areas
do
	local QuestValidator = require(ReplicatedStorage.Shared.QuestValidator)
	local QuestRules = require(ReplicatedStorage.Shared.QuestRules)
	local QuestLimits = require(ReplicatedStorage.Shared.Config.QuestLimits)
	local Areas = require(ReplicatedStorage.Shared.Config.Areas)
	local RealQuests = require(ReplicatedStorage.Shared.Config.Quests)

	local function goodQuest(): any
		return {
			name = "Test",
			giver = "npc",
			kind = "side",
			objectives = { { id = "a", kind = "kill", targetId = "shadow", count = 3 } },
			rewards = { { kind = "xp", amount = 10 }, { kind = "module", id = "mod_split" } },
		}
	end
	local function errorsFor(mutate: (any) -> ()): number
		local quest = goodQuest()
		mutate(quest)
		return #QuestValidator.Validate({ q = quest })
	end

	check("quests_real_config_valid", #QuestValidator.Validate(RealQuests) == 0)
	check("quests_good_quest_valid", errorsFor(function(_q) end) == 0)
	check("quests_missing_name", errorsFor(function(q) q.name = nil end) > 0)
	check("quests_missing_giver", errorsFor(function(q) q.giver = "" end) > 0)
	check("quests_bad_kind", errorsFor(function(q) q.kind = "weekly" end) > 0)
	check("quests_daily_reserved", errorsFor(function(q) q.kind = "daily" end) > 0)
	check("quests_repeatable_rejected", errorsFor(function(q) q.repeatable = "daily" end) > 0)
	check("quests_no_objectives", errorsFor(function(q) q.objectives = {} end) > 0)
	check("quests_unknown_objective_kind", errorsFor(function(q) q.objectives[1].kind = "dance" end) > 0)
	check("quests_objective_needs_id", errorsFor(function(q) q.objectives[1].id = nil end) > 0)
	check("quests_objective_count_zero", errorsFor(function(q) q.objectives[1].count = 0 end) > 0)
	check("quests_objective_count_fraction", errorsFor(function(q) q.objectives[1].count = 1.5 end) > 0)
	check("quests_duplicate_objective_id", errorsFor(function(q)
		table.insert(q.objectives, { id = "a", kind = "talk", targetId = "npc", count = 1 })
	end) > 0)
	check("quests_unknown_reward_kind", errorsFor(function(q) q.rewards = { { kind = "gold", amount = 1 } } end) > 0)
	check("quests_reward_xp_needs_amount", errorsFor(function(q) q.rewards = { { kind = "xp" } } end) > 0)
	check("quests_reward_module_needs_id", errorsFor(function(q) q.rewards = { { kind = "module" } } end) > 0)
	check("quests_abandonable_only_trial", errorsFor(function(q) q.abandonable = true end) > 0)
	check("quests_requires_unknown_quest", errorsFor(function(q) q.requires = { quests = { "ghost" } } end) > 0)

	local cycle = #QuestValidator.Validate({ a = { name = "A", giver = "n", kind = "side", requires = { quests = { "b" } },
		objectives = { { id = "o", kind = "talk", targetId = "n", count = 1 } } },
		b = { name = "B", giver = "n", kind = "side", requires = { quests = { "a" } },
		objectives = { { id = "o", kind = "talk", targetId = "n", count = 1 } } } })
	check("quests_circular_requires", cycle > 0)

	check("quest_rules_main_not_abandonable", QuestRules.CanAbandon({ name = "x", giver = "n", kind = "main", objectives = {} }) == false)
	check("quest_rules_side_abandonable", QuestRules.CanAbandon({ name = "x", giver = "n", kind = "side", objectives = {} }) == true)
	check("quest_rules_trial_default_no", QuestRules.CanAbandon({ name = "x", giver = "n", kind = "trial", objectives = {} }) == false)
	check("quest_rules_trial_flag_yes", QuestRules.CanAbandon({ name = "x", giver = "n", kind = "trial", abandonable = true, objectives = {} }) == true)
	check("quest_rules_one_main", QuestRules.CanAcceptKind("main", {}) == true and QuestRules.CanAcceptKind("main", { "main" }) == false)
	check("quest_rules_three_side", QuestRules.CanAcceptKind("side", { "side", "side" }) == true and QuestRules.CanAcceptKind("side", { "side", "side", "side" }) == false)
	check("quest_rules_main_does_not_fill_side", QuestRules.CanAcceptKind("side", { "main", "main" }) == true)
	check("quest_limits_tracker_is_main_plus_side", QuestLimits.maxTracked == QuestLimits.maxActiveMain + QuestLimits.maxActiveSide)

	check("areas_training_yard_inside", Areas.IsInside("training_yard", TrainingYard.floorCenter + Vector3.new(0, 3, 0)) == true)
	check("areas_training_yard_outside", Areas.IsInside("training_yard", Vector3.new(0, 3, 24)) == false)
	check("areas_unknown_is_false", Areas.IsInside("nowhere", Vector3.new(0, 0, 0)) == false)
end

-- Quests stage 2. Profile v7 migration (quest records, ledger, flags)
do
	local function v6Base(): any
		local base: any = PlayerDataService.CreateDefaultProfile()
		base.schemaVersion = 6
		base.level = 7
		base.xp = 33
		base.arcana = 120
		base.unlockedModules.mod_explosion = true
		base.mastery.ember = { xp = 90, rank = 1 }
		base.questLedger = nil
		base.flags = nil
		return base
	end

	local defaultV7 = PlayerDataService.CreateDefaultProfile()
	check("quests_v7_default_has_ledger_and_flags", typeof(defaultV7.questLedger) == "table" and typeof(defaultV7.flags) == "table")

	-- v6 with no quests: nothing lost, new fields empty
	local emptyV6 = PlayerDataService.ReconcileProfile(v6Base())
	check("quests_v6_empty_migrates", emptyV6 ~= nil)
	if emptyV6 then
		check("quests_v6_schema_becomes_v7", emptyV6.schemaVersion == 8)
		check("quests_v6_keeps_progress", emptyV6.level == 7 and emptyV6.xp == 33 and emptyV6.arcana == 120)
		check("quests_v6_keeps_modules_and_mastery", emptyV6.unlockedModules.mod_explosion == true and emptyV6.mastery.ember.xp == 90)
		check("quests_v6_empty_ledger_and_flags", next(emptyV6.quests) == nil and next(emptyV6.questLedger) == nil and next(emptyV6.flags) == nil)
	end

	-- v6 old-shaped records
	local oldShape = v6Base()
	oldShape.quests = {
		q_done = { state = "turnedIn", step = 2, progress = 1 },
		q_ready = { state = "completed", step = 1, progress = 1 },
		q_active = { state = "active", step = 1, progress = 0 },
	}
	local migratedQuests = PlayerDataService.ReconcileProfile(oldShape)
	check("quests_v6_old_records_migrate", migratedQuests ~= nil)
	if migratedQuests then
		check("quests_old_turnedin_is_rewarded", migratedQuests.quests.q_done.rewardClaimed == true)
		check("quests_old_turnedin_in_ledger", migratedQuests.questLedger.q_done == 1)
		check("quests_old_completed_still_claimable", migratedQuests.quests.q_ready.state == "completed" and migratedQuests.quests.q_ready.rewardClaimed == false)
		check("quests_old_completed_not_in_ledger", migratedQuests.questLedger.q_ready == nil)
		check("quests_old_active_stays_active", migratedQuests.quests.q_active.state == "active" and migratedQuests.quests.q_active.rewardClaimed == false)
		check("quests_old_records_get_objectives_table", typeof(migratedQuests.quests.q_active.objectives) == "table")
		check("quests_old_legacy_fields_kept", migratedQuests.quests.q_done.step == 2)
	end

	-- damaged entries are dropped, the profile still loads
	local damaged = v6Base()
	damaged.quests = {
		good = { state = "active", objectives = { a = 2 }, acceptedAt = 10, rewardClaimed = false },
		junk = "not a table",
		badState = { state = "finished" },
	}
	local damagedLoaded = PlayerDataService.ReconcileProfile(damaged)
	check("quests_damaged_profile_still_loads", damagedLoaded ~= nil)
	if damagedLoaded then
		check("quests_damaged_entries_dropped", damagedLoaded.quests.junk == nil and damagedLoaded.quests.badState == nil)
		check("quests_good_entry_kept", damagedLoaded.quests.good ~= nil and damagedLoaded.quests.good.objectives.a == 2)
	end

	-- v7 round trip keeps everything
	local v7 = PlayerDataService.CreateDefaultProfile()
	v7.quests = {
		q1 = { state = "completed", objectives = { kill = 5, talk = 1 }, acceptedAt = 100, completedAt = 200, rewardClaimed = false },
		q2 = { state = "turnedIn", objectives = { kill = 3 }, acceptedAt = 50, completedAt = 60, turnedInAt = 70, rewardClaimed = true },
	}
	v7.questLedger = { q2 = 1 }
	v7.flags = { prologue_seen = true }
	local round = PlayerDataService.ReconcileProfile(v7)
	check("quests_v7_round_trip_loads", round ~= nil)
	if round then
		check("quests_v7_objectives_kept", round.quests.q1.objectives.kill == 5 and round.quests.q1.objectives.talk == 1)
		check("quests_v7_timestamps_kept", round.quests.q1.completedAt == 200 and round.quests.q2.turnedInAt == 70)
		check("quests_v7_ledger_kept", round.questLedger.q2 == 1)
		check("quests_v7_flags_kept", round.flags.prologue_seen == true)
		check("quests_v7_is_a_copy", round.quests ~= v7.quests and round.flags ~= v7.flags)
	end

	-- double reward guards
	local inconsistent = PlayerDataService.CreateDefaultProfile()
	inconsistent.quests = { q = { state = "turnedIn", objectives = {}, acceptedAt = 1, rewardClaimed = false } }
	local fixed = PlayerDataService.ReconcileProfile(inconsistent)
	check("quests_turnedin_always_rewarded", fixed ~= nil and fixed.quests.q.rewardClaimed == true and fixed.questLedger.q == 1)

	local ledgerOnly: any = PlayerDataService.CreateDefaultProfile()
	ledgerOnly.quests = {}
	ledgerOnly.questLedger = { gone = 2, zero = 0, bad = "x" }
	local ledgerLoaded = PlayerDataService.ReconcileProfile(ledgerOnly)
	check("quests_ledger_survives_missing_record", ledgerLoaded ~= nil and ledgerLoaded.questLedger.gone == 2)
	check("quests_ledger_drops_invalid_values", ledgerLoaded ~= nil and ledgerLoaded.questLedger.zero == nil and ledgerLoaded.questLedger.bad == nil)

	local badCounters: any = PlayerDataService.CreateDefaultProfile()
	badCounters.quests = { q = { state = "active", objectives = { ok = 3, neg = -1, frac = 1.5, text = "x" }, acceptedAt = 1, rewardClaimed = false } }
	local counters = PlayerDataService.ReconcileProfile(badCounters)
	check(
		"quests_invalid_counters_dropped",
		counters ~= nil
			and counters.quests.q.objectives.ok == 3
			and counters.quests.q.objectives.neg == nil
			and counters.quests.q.objectives.frac == nil
			and counters.quests.q.objectives.text == nil
	)

	local future = PlayerDataService.CreateDefaultProfile()
	future.schemaVersion = 99
	check("quests_unknown_future_version_rejected", PlayerDataService.ReconcileProfile(future) == nil)
end

-- Quests stage 3: QuestEngine (accept, progress, turn-in, double reward guards)
do
	local defs: { [string]: Types.QuestDef } = {
		q_a = {
			name = "A",
			giver = "npc",
			kind = "main",
			objectives = { { id = "kill", kind = "kill", targetId = "shadow", count = 3 } },
			rewards = { { kind = "xp", amount = 40 }, { kind = "flag", id = "a_done" }, { kind = "module", id = "mod_split" } },
		},
		q_b = {
			name = "B",
			giver = "npc",
			kind = "side",
			requires = { quests = { "q_a" } },
			objectives = { { id = "kill", kind = "kill", targetId = "*", count = 1 } },
		},
		q_c = { name = "C", giver = "npc", kind = "main", objectives = { { id = "x", kind = "floor", targetId = "f1", count = 1 } } },
		q_hi = {
			name = "Hi",
			giver = "npc",
			kind = "side",
			requires = { level = 50 },
			objectives = { { id = "x", kind = "floor", targetId = "f1", count = 1 } },
		},
		q_seq = {
			name = "Seq",
			giver = "npc",
			kind = "side",
			sequential = true,
			objectives = {
				{ id = "one", kind = "talk", targetId = "npc1", count = 1 },
				{ id = "two", kind = "kill", targetId = "shadow", count = 2 },
			},
		},
	}
	local function freshProfile(): Types.Profile
		return PlayerDataService.CreateDefaultProfile()
	end
	local function accept(profile: Types.Profile, questId: string): (boolean, string?)
		local result = QuestEngine.Accept(profile, questId, defs[questId], defs, 1000)
		return result.ok, result.error
	end

	-- accept
	local p = freshProfile()
	local okAccept = accept(p, "q_a")
	check("quest_accept_ok", okAccept and p.quests.q_a ~= nil and p.quests.q_a.state == "active")
	check("quest_accept_counters_zero", p.quests.q_a.objectives.kill == 0 and p.quests.q_a.rewardClaimed == false)
	local _, againErr = accept(p, "q_a")
	check("quest_accept_twice_rejected", againErr == "already_active", tostring(againErr))
	local _, lowErr = accept(p, "q_hi")
	check("quest_accept_level_too_low", lowErr == "level_too_low", tostring(lowErr))
	local _, reqErr = accept(p, "q_b")
	check("quest_accept_requires_quest", reqErr == "requirements_not_met", tostring(reqErr))
	local _, limitErr = accept(p, "q_c")
	check("quest_accept_main_limit", limitErr == "quest_limit", tostring(limitErr))

	-- progress
	check("quest_event_wrong_kind_ignored", #QuestEngine.RecordEvent(p, defs, "floor", "shadow", 1, 1001) == 0)
	check("quest_event_wrong_target_ignored", #QuestEngine.RecordEvent(p, defs, "kill", "wolf", 1, 1001) == 0)
	local changed = QuestEngine.RecordEvent(p, defs, "kill", "shadow", 1, 1001)
	check("quest_event_counts", #changed == 1 and p.quests.q_a.objectives.kill == 1 and p.quests.q_a.state == "active")
	QuestEngine.RecordEvent(p, defs, "kill", "shadow", 10, 1002)
	check("quest_counter_capped_and_completed", p.quests.q_a.objectives.kill == 3 and p.quests.q_a.state == "completed")
	check("quest_completed_at_set", p.quests.q_a.completedAt == 1002)
	QuestEngine.RecordEvent(p, defs, "kill", "shadow", 1, 1003)
	check("quest_event_after_completed_ignored", p.quests.q_a.objectives.kill == 3)
	check("quest_bad_amount_ignored", #QuestEngine.RecordEvent(p, defs, "kill", "shadow", 0, 1) == 0)
	local _, completedLimitErr = accept(p, "q_c")
	check("quest_completed_still_occupies_slot", completedLimitErr == "quest_limit", tostring(completedLimitErr))

	-- turn-in
	local early = freshProfile()
	accept(early, "q_a")
	local earlyTurn = QuestEngine.TurnIn(early, "q_a", defs.q_a, 2000)
	check("quest_turn_in_before_complete", not earlyTurn.ok and earlyTurn.error == "not_completed")
	check("quest_turn_in_unknown_record", QuestEngine.TurnIn(early, "q_b", defs.q_b, 2000).error == "not_active")

	local turn = QuestEngine.TurnIn(p, "q_a", defs.q_a, 2000)
	check("quest_turn_in_ok", turn.ok and p.quests.q_a.state == "turnedIn" and p.quests.q_a.rewardClaimed)
	check("quest_turn_in_ledger", p.questLedger.q_a == 1)
	check("quest_turn_in_flag_written", p.flags.a_done == true)
	local granted = turn.rewards or {}
	local kinds: { string } = {}
	for _, reward in granted do
		table.insert(kinds, reward.kind)
	end
	table.sort(kinds)
	check("quest_turn_in_returns_non_flag_rewards", table.concat(kinds, ",") == "module,xp", table.concat(kinds, ","))
	local second = QuestEngine.TurnIn(p, "q_a", defs.q_a, 2001)
	check("quest_double_turn_in_rejected", not second.ok and second.error == "already_turned_in")
	check("quest_double_turn_in_ledger_unchanged", p.questLedger.q_a == 1)
	local _, doneErr = accept(p, "q_a")
	check("quest_accept_after_done_rejected", doneErr == "already_done", tostring(doneErr))

	-- requirements now met, slot freed
	check("quest_side_unlocked_after_prerequisite", (accept(p, "q_b")))
	check("quest_main_slot_freed_after_turn_in", (accept(p, "q_c")))

	-- ledger guard when the record is lost or forged
	local lost = freshProfile()
	lost.questLedger.q_a = 1
	local _, lostErr = accept(lost, "q_a")
	check("quest_ledger_blocks_accept_when_record_lost", lostErr == "already_done", tostring(lostErr))
	local forged = freshProfile()
	forged.questLedger.q_a = 1
	forged.quests.q_a = QuestEngine.NewRecord(defs.q_a, 1)
	forged.quests.q_a.state = "completed"
	local forgedTurn = QuestEngine.TurnIn(forged, "q_a", defs.q_a, 2)
	check("quest_ledger_blocks_turn_in", not forgedTurn.ok and forgedTurn.error == "already_rewarded")

	-- wildcard target and two quests from one event
	local multi = freshProfile()
	accept(multi, "q_a")
	multi.quests.q_a.state = "turnedIn"
	multi.questLedger.q_a = 1
	accept(multi, "q_b")
	QuestEngine.RecordEvent(multi, defs, "kill", "anything", 1, 5)
	check("quest_wildcard_target_matches", multi.quests.q_b.state == "completed")

	-- sequential objectives
	local seq = freshProfile()
	accept(seq, "q_seq")
	QuestEngine.RecordEvent(seq, defs, "kill", "shadow", 2, 5)
	check("quest_sequential_blocks_later_objective", seq.quests.q_seq.objectives.two == 0)
	QuestEngine.RecordEvent(seq, defs, "talk", "npc1", 1, 6)
	QuestEngine.RecordEvent(seq, defs, "kill", "shadow", 2, 7)
	check("quest_sequential_completes_in_order", seq.quests.q_seq.state == "completed")
end

-- Quests stage 4: event mapping, new sources (saveSpell, useModule), chapter 1 data rules
do
	-- kill / floor / equip mapping
	local kill = QuestEventMap.Kill("ember_wisp")
	check("quest_map_kill", kill ~= nil and kill.kind == "kill" and kill.targetId == "ember_wisp")
	local killNoDef = QuestEventMap.Kill(nil)
	check("quest_map_kill_without_def_uses_fallback", killNoDef ~= nil and killNoDef.targetId == QuestEventMap.UnknownTarget)
	local killEmpty = QuestEventMap.Kill("")
	check("quest_map_kill_empty_def_uses_fallback", killEmpty ~= nil and killEmpty.targetId == QuestEventMap.UnknownTarget)
	local floor = QuestEventMap.Floor("cinder_1")
	check("quest_map_floor", floor ~= nil and floor.kind == "floor" and floor.targetId == "cinder_1")
	check("quest_map_floor_nil_ignored", QuestEventMap.Floor(nil) == nil)
	check("quest_map_floor_non_string_ignored", QuestEventMap.Floor(5) == nil)
	local equip = QuestEventMap.Equip("cinder_spark")
	check("quest_map_equip", equip ~= nil and equip.kind == "equip" and equip.targetId == "cinder_spark")
	check("quest_map_unequip_ignored", QuestEventMap.Equip(nil) == nil)

	-- recipe modules: sequence (v6) and the legacy shape
	local seqModules = QuestEventMap.RecipeModules({ sequence = { "mod_projectile", "mod_explosion", "mod_projectile" } })
	check("quest_map_recipe_sequence_distinct_in_order", #seqModules == 2 and seqModules[1] == "mod_projectile" and seqModules[2] == "mod_explosion")
	local legacyModules = QuestEventMap.RecipeModules({ delivery = "mod_projectile", element = "elem_ember", augments = { "mod_split" } })
	check("quest_map_recipe_legacy_shape", #legacyModules == 3 and legacyModules[3] == "mod_split")
	check("quest_map_recipe_nil_is_empty", #QuestEventMap.RecipeModules(nil) == 0 and #QuestEventMap.RecipeModules(5) == 0)
	check("quest_map_recipe_skips_malformed", #QuestEventMap.RecipeModules({ sequence = { 5, "", "mod_beam" } }) == 1)
	local saved = QuestEventMap.SaveSpell({ sequence = { "mod_projectile", "mod_split" } })
	check("quest_map_save_spell_one_event_per_module", #saved == 2 and saved[1].kind == "saveSpell" and saved[2].targetId == "mod_split")
	local used = QuestEventMap.UseModule({ sequence = { "mod_projectile" } })
	check("quest_map_use_module", #used == 1 and used[1].kind == "useModule" and used[1].targetId == "mod_projectile")
	local dummyHit = QuestEventMap.HitDummy({ sequence = { "mod_projectile" } })
	check("quest_map_hit_dummy", #dummyHit == 1 and dummyHit[1].kind == "hitDummy" and dummyHit[1].targetId == "mod_projectile")
	check("quest_map_cleared_slot_gives_no_events", #QuestEventMap.SaveSpell(nil) == 0)

	-- current state (applied once right after accepting)
	local stateEvents = QuestEventMap.StateEvents(
		{ primary = { sequence = { "mod_projectile" } }, defense = { sequence = { "mod_projectile", "mod_split" } } },
		{ core = "cinder_spark" }
	)
	check("quest_map_state_events_dedupe_modules_across_slots", #stateEvents == 3)
	check("quest_map_state_events_empty", #QuestEventMap.StateEvents(nil, nil) == 0)

	-- Real quest data: every target is something the sources can report.
	local floorIds: { [string]: boolean } = {}
	for _, tower in Towers do
		for _, floorDef in tower.floors do
			floorIds[floorDef.id] = true
		end
	end
	local badTargets: { string } = {}
	for questId, def in Quests do
		for _, objective in def.objectives do
			local known = true
			if objective.kind == "floor" then
				known = floorIds[objective.targetId] == true
			elseif objective.kind == "equip" or objective.kind == "saveSpell" or objective.kind == "useModule" or objective.kind == "hitDummy" then
				known = objective.targetId == "*" or Modules[objective.targetId] ~= nil
			elseif objective.kind == "kill" then
				known = objective.targetId == "*" or Enemies[objective.targetId] ~= nil
			elseif objective.kind == "reach" then
				known = Areas.defs[objective.targetId] ~= nil
			elseif objective.kind == "inspect" then
				known = Inspectables.defs[objective.targetId] ~= nil
			elseif objective.kind == "talk" then
				known = Npcs.defs[objective.targetId] ~= nil
			elseif objective.kind == "reachLevel" then
				known = objective.targetId == "level"
			end
			if not known then
				table.insert(badTargets, questId .. "." .. objective.id)
			end
		end
	end
	check("quest_data_targets_exist", #badTargets == 0, table.concat(badTargets, ", "))

	-- Neutral magic rule (PROJECT_CONTEXT 3.1): quests below level 10 never ask for or give an element or Order module.
	local function isElemental(id: string): boolean
		return string.sub(id, 1, 5) == "elem_" or id == "cinder_spark" or id == "ash_lance" or id == "kiln_ward"
	end
	local elementalInTutorial: { string } = {}
	for questId, def in Quests do
		local requiredLevel = if def.requires and def.requires.level then def.requires.level else 1
		if requiredLevel < 10 then
			for _, objective in def.objectives do
				if isElemental(objective.targetId) then
					table.insert(elementalInTutorial, questId .. "." .. objective.id)
				end
			end
			for _, reward in def.rewards or {} do
				if reward.kind == "module" and reward.id ~= nil and isElemental(reward.id) then
					table.insert(elementalInTutorial, questId .. ".reward." .. reward.id)
				end
			end
		end
	end
	check("quest_tutorial_quests_are_neutral_magic", #elementalInTutorial == 0, table.concat(elementalInTutorial, ", "))

	-- first_spark played through the real mapping and engine
	-- first_spark requires quest 0 ("awakened") to be handed in first.
	local function markAwakenedDone(profile: Types.Profile)
		local record = QuestEngine.NewRecord(Quests.awakened, 1)
		record.state = "turnedIn"
		record.rewardClaimed = true
		profile.quests.awakened = record
		profile.questLedger.awakened = 1
	end
	local function startFirstSpark(): Types.Profile
		local profile = PlayerDataService.CreateDefaultProfile()
		markAwakenedDone(profile)
		QuestEngine.Accept(profile, "first_spark", Quests.first_spark, Quests, 10)
		return profile
	end
	local function feed(profile: Types.Profile, events: { QuestEventMap.Event })
		for _, event in events do
			QuestEngine.RecordEvent(profile, Quests, event.kind, event.targetId, 1, 20)
		end
	end
	local projectileSpell = { sequence = { "mod_projectile" } }
	local fullFlow = startFirstSpark()
	feed(fullFlow, QuestEventMap.SaveSpell(projectileSpell))
	check("quest_first_spark_save_counts_build_objective", fullFlow.quests.first_spark.objectives.build_spell == 1 and fullFlow.quests.first_spark.state == "active")
	for _ = 1, 3 do
		feed(fullFlow, QuestEventMap.UseModule(projectileSpell))
	end
	check("quest_first_spark_casts_away_from_dummy_do_not_count", fullFlow.quests.first_spark.state == "active" and fullFlow.quests.first_spark.objectives.hit_dummy == 0)
	for _ = 1, 3 do
		feed(fullFlow, QuestEventMap.HitDummy(projectileSpell))
	end
	check("quest_first_spark_completes_after_save_and_three_dummy_hits", fullFlow.quests.first_spark.state == "completed")

	local twoCasts = startFirstSpark()
	feed(twoCasts, QuestEventMap.SaveSpell(projectileSpell))
	feed(twoCasts, QuestEventMap.HitDummy(projectileSpell))
	feed(twoCasts, QuestEventMap.HitDummy(projectileSpell))
	check("quest_first_spark_two_dummy_hits_not_enough", twoCasts.quests.first_spark.state == "active" and twoCasts.quests.first_spark.objectives.hit_dummy == 2)

	local withExtra = startFirstSpark()
	feed(withExtra, QuestEventMap.SaveSpell({ sequence = { "mod_projectile", "mod_explosion" } }))
	for _ = 1, 3 do
		feed(withExtra, QuestEventMap.HitDummy({ sequence = { "mod_projectile", "mod_explosion" } }))
	end
	check("quest_first_spark_counts_per_cast_with_extra_modules", withExtra.quests.first_spark.state == "completed")

	local wrongModule = startFirstSpark()
	feed(wrongModule, QuestEventMap.SaveSpell({ sequence = { "mod_beam" } }))
	feed(wrongModule, QuestEventMap.HitDummy({ sequence = { "mod_beam" } }))
	check("quest_first_spark_other_module_does_not_count", wrongModule.quests.first_spark.objectives.build_spell == 0 and wrongModule.quests.first_spark.objectives.hit_dummy == 0)

	local turned = fullFlow
	local turnIn = QuestEngine.TurnIn(turned, "first_spark", Quests.first_spark, 30)
	check("quest_first_spark_turn_in_ok", turnIn.ok and turned.flags.first_spark_done == true and turned.questLedger.first_spark == 1)
	local hasXp = false
	for _, reward in turnIn.rewards or {} do
		if reward.kind == "xp" and reward.amount == 50 then
			hasXp = true
		end
	end
	check("quest_first_spark_xp_reward_returned", hasXp)

	-- A spell saved BEFORE accepting still counts (applied to the new quest only).
	local early = PlayerDataService.CreateDefaultProfile()
	early.spells.primary = { sequence = { "mod_projectile" } }
	markAwakenedDone(early)
	QuestEngine.Accept(early, "first_spark", Quests.first_spark, Quests, 10)
	for _, event in QuestEventMap.StateEvents(early.spells, early.loadout) do
		QuestEngine.RecordEventForQuest(early, "first_spark", Quests.first_spark, event.kind, event.targetId, 1, 11)
	end
	check("quest_state_seeding_counts_spell_saved_before_accept", early.quests.first_spark.objectives.build_spell == 1)

	local seedDefs: { [string]: Types.QuestDef } = {
		a = { name = "A", giver = "n", kind = "side", objectives = { { id = "s", kind = "saveSpell", targetId = "mod_projectile", count = 3 } } },
		b = { name = "B", giver = "n", kind = "side", objectives = { { id = "s", kind = "saveSpell", targetId = "mod_projectile", count = 3 } } },
	}
	local both = PlayerDataService.CreateDefaultProfile()
	QuestEngine.Accept(both, "a", seedDefs.a, seedDefs, 1)
	QuestEngine.Accept(both, "b", seedDefs.b, seedDefs, 2)
	QuestEngine.RecordEventForQuest(both, "b", seedDefs.b, "saveSpell", "mod_projectile", 1, 3)
	check("quest_record_for_quest_touches_only_that_quest", both.quests.b.objectives.s == 1 and both.quests.a.objectives.s == 0)
	check("quest_record_for_quest_ignores_missing_quest", not QuestEngine.RecordEventForQuest(both, "zzz", seedDefs.a, "saveSpell", "mod_projectile", 1, 3))
	check("quest_record_for_quest_ignores_bad_amount", not QuestEngine.RecordEventForQuest(both, "b", seedDefs.b, "saveSpell", "mod_projectile", 0, 3))

	-- Events for a quest that was never accepted change nothing.
	local idle = PlayerDataService.CreateDefaultProfile()
	feed(idle, QuestEventMap.HitDummy(projectileSpell))
	check("quest_event_without_accepted_quest_ignored", next(idle.quests) == nil)
end

-- Quests stage 5. NPC dialogue and the quest 0 / quest 1 cycle
do
	local QuestEngine = require(ReplicatedStorage.Shared.QuestEngine)
	local Quests = require(ReplicatedStorage.Shared.Config.Quests)
	local Dialogues = require(ReplicatedStorage.Shared.Config.Dialogues)
	local Npcs = require(ReplicatedStorage.Shared.Config.Npcs)
	local DialogueRules = require(ReplicatedStorage.Shared.DialogueRules)
	local QuestValidator = require(ReplicatedStorage.Shared.QuestValidator)

	check("dialogue_quest_config_valid", #QuestValidator.Validate(Quests) == 0)
	check("dialogue_first_spark_requires_awakened", Quests.first_spark.requires ~= nil and Quests.first_spark.requires.quests ~= nil and Quests.first_spark.requires.quests[1] == "awakened")
	check("dialogue_awakened_talks_to_giver", Quests.awakened.objectives[1].kind == "talk" and Quests.awakened.objectives[1].targetId == Quests.awakened.giver)

	-- Config completeness: every quest has all three texts, every NPC id exists.
	local complete = true
	local npcsExist = true
	local linesValid = true
	for questId, def in Quests do
		local text = Dialogues.quests[questId]
		if text == nil or #text.offer.lines == 0 or #text.active.lines == 0 or #text.ready.lines == 0 or text.offer.acceptLabel == "" or text.ready.turnInLabel == "" then
			complete = false
		end
		if Npcs.defs[def.giver] == nil or Npcs.defs[def.turnInTo or def.giver] == nil then
			npcsExist = false
		end
		if text then
			for _, group in { text.offer.lines, text.active.lines, text.ready.lines } do
				for _, line in group do
					if (line.s ~= "npc" and line.s ~= "player") or line.t == "" then
						linesValid = false
					end
				end
			end
		end
	end
	check("dialogue_every_quest_has_all_texts", complete)
	check("dialogue_quest_npcs_exist", npcsExist)
	check("dialogue_lines_valid", linesValid)
	local talkTargetsExist = true
	for _, def in Quests do
		for _, objective in def.objectives do
			if objective.kind == "talk" and Npcs.defs[objective.targetId] == nil then
				talkTargetsExist = false
			end
		end
	end
	check("dialogue_talk_targets_exist", talkTargetsExist)

	-- Token formatting
	local formatted = DialogueRules.Format({ { s = "npc", t = "holds {capacity} items {unknown}" } }, { capacity = "5" })
	check("dialogue_format_replaces_token", formatted[1].t == "holds 5 items {unknown}")

	local profile = PlayerDataService.CreateDefaultProfile()
	local now = 1000
	local function statusOf(questId: string): string
		local def = Quests[questId]
		if not def then
			return "locked"
		end
		return QuestEngine.Status(profile, questId, def, Quests)
	end
	local function selectFor(npcId: string)
		return DialogueRules.Select(npcId, statusOf, Quests, Dialogues.quests, Dialogues.idle, { capacity = "5" })
	end

	-- Fresh player
	check("dialogue_status_awakened_available", statusOf("awakened") == "available")
	check("dialogue_status_first_spark_locked", statusOf("first_spark") == "locked")
	local talia1 = selectFor("talia")
	check("dialogue_talia_offers_awakened", talia1.kind == "offer" and talia1.questId == "awakened" and talia1.action == "accept")
	check("dialogue_archivist_idle_before_awakened", selectFor("archivist").kind == "idle")
	check("dialogue_unknown_npc_idle_empty", selectFor("nobody").kind == "idle" and #selectFor("nobody").lines == 0)

	-- Quest 0: accept, the conversation counts, turn in
	local accepted = QuestEngine.Accept(profile, "awakened", Quests.awakened, Quests, now)
	check("dialogue_accept_awakened_ok", accepted.ok == true)
	check("dialogue_talk_to_wrong_npc_no_progress", #QuestEngine.RecordEvent(profile, Quests, "talk", "archivist", 1, now) == 0)
	check("dialogue_talk_to_giver_completes", #QuestEngine.RecordEvent(profile, Quests, "talk", "talia", 1, now) == 1 and profile.quests.awakened.state == "completed")
	local talia2 = selectFor("talia")
	check("dialogue_talia_ready_to_turn_in", talia2.kind == "ready" and talia2.action == "turnin" and talia2.questId == "awakened")
	check("dialogue_archivist_still_idle_until_turn_in", selectFor("archivist").kind == "idle")

	local turnIn = QuestEngine.TurnIn(profile, "awakened", Quests.awakened, now)
	check("dialogue_turn_in_awakened_ok", turnIn.ok == true)
	check("dialogue_awakened_sets_flag", profile.flags.awakened_done == true)
	local module_reward = false
	for _, reward in turnIn.rewards or {} do
		if reward.kind == "module" and reward.id == "mod_projectile" then
			module_reward = true
		end
	end
	check("dialogue_awakened_rewards_projectile", module_reward)
	check("dialogue_awakened_second_turn_in_refused", QuestEngine.TurnIn(profile, "awakened", Quests.awakened, now).ok == false)
	check("dialogue_awakened_cannot_be_retaken", QuestEngine.Accept(profile, "awakened", Quests.awakened, Quests, now).ok == false)
	-- Talia now also offers the test side quest yard_drill once quest 0 is handed in.
	check("dialogue_talia_offers_side_quest_after_quest", selectFor("talia").kind == "offer" and selectFor("talia").questId == "yard_drill")

	-- Quest 1 at the Archivist
	local archivist1 = selectFor("archivist")
	check("dialogue_archivist_offers_first_spark", archivist1.kind == "offer" and archivist1.questId == "first_spark")
	local hasCapacityToken = false
	for _, line in archivist1.lines do
		if string.find(line.t, "{capacity}", 1, true) then
			hasCapacityToken = true
		end
	end
	check("dialogue_capacity_token_replaced", hasCapacityToken == false)
	check("dialogue_capacity_number_shown", string.find(table.concat((function()
		local texts: { string } = {}
		for _, line in archivist1.lines do
			table.insert(texts, line.t)
		end
		return texts
	end)(), " "), "5", 1, true) ~= nil)
	check("dialogue_accept_first_spark_ok", QuestEngine.Accept(profile, "first_spark", Quests.first_spark, Quests, now).ok == true)
	check("dialogue_archivist_reminds_when_active", selectFor("archivist").kind == "active" and selectFor("archivist").action == nil)
	QuestEngine.RecordEvent(profile, Quests, "saveSpell", "mod_projectile", 1, now)
	QuestEngine.RecordEvent(profile, Quests, "hitDummy", "mod_projectile", 3, now)
	check("dialogue_first_spark_completed", profile.quests.first_spark.state == "completed")
	check("dialogue_archivist_ready_to_turn_in", selectFor("archivist").kind == "ready")
	check("dialogue_first_spark_turn_in_ok", QuestEngine.TurnIn(profile, "first_spark", Quests.first_spark, now).ok == true)
	check("dialogue_archivist_idle_at_end", selectFor("archivist").kind == "idle")

	-- Status helper edge cases
	local fresh = PlayerDataService.CreateDefaultProfile()
	fresh.questLedger = { awakened = 1 }
	check("dialogue_status_done_by_ledger_only", QuestEngine.Status(fresh, "awakened", Quests.awakened, Quests) == "done")
end

do
	-- Stage 5b: abandon + tracker model
	local now = 5000
	local function withAwakened(): Types.Profile
		local profile = PlayerDataService.CreateDefaultProfile()
		local record = QuestEngine.NewRecord(Quests.awakened, 1)
		record.state = "turnedIn"
		record.rewardClaimed = true
		profile.quests.awakened = record
		profile.questLedger.awakened = 1
		return profile
	end

	local p = withAwakened()
	check("abandon_side_accept_ok", QuestEngine.Accept(p, "yard_drill", Quests.yard_drill, Quests, now).ok == true)
	QuestEngine.RecordEvent(p, Quests, "hitDummy", "mod_projectile", 4, now)
	check("abandon_side_progress_recorded", p.quests.yard_drill.objectives.dummy_hits == 4)
	local ledgerBefore = p.questLedger.yard_drill
	local ab = QuestEngine.Abandon(p, "yard_drill", Quests.yard_drill)
	check("abandon_side_ok", ab.ok == true and p.quests.yard_drill == nil)
	check("abandon_keeps_ledger", p.questLedger.yard_drill == ledgerBefore)
	check("abandon_retake_ok", QuestEngine.Accept(p, "yard_drill", Quests.yard_drill, Quests, now).ok == true)
	check("abandon_retake_progress_reset", p.quests.yard_drill.objectives.dummy_hits == 0)
	check("abandon_not_active_refused", QuestEngine.Abandon(p, "first_spark", Quests.first_spark).error == "not_active")

	local m = PlayerDataService.CreateDefaultProfile()
	QuestEngine.Accept(m, "awakened", Quests.awakened, Quests, now)
	check("abandon_main_refused", QuestEngine.Abandon(m, "awakened", Quests.awakened).error == "cannot_abandon")
	check("abandon_main_still_active", m.quests.awakened ~= nil and m.quests.awakened.state == "active")

	local c = withAwakened()
	QuestEngine.Accept(c, "yard_drill", Quests.yard_drill, Quests, now)
	QuestEngine.RecordEvent(c, Quests, "hitDummy", "mod_projectile", 10, now)
	check("abandon_completed_refused", c.quests.yard_drill.state == "completed" and QuestEngine.Abandon(c, "yard_drill", Quests.yard_drill).ok == false)

	-- Tracker model
	local t = withAwakened()
	QuestEngine.Accept(t, "yard_drill", Quests.yard_drill, Quests, now)
	QuestEngine.Accept(t, "first_spark", Quests.first_spark, Quests, now + 1)
	local entries = QuestTracker.Build(t.quests, Quests)
	check("tracker_shows_active_only", #entries == 2)
	check("tracker_main_before_side", entries[1].questId == "first_spark" and entries[2].questId == "yard_drill")
	check("tracker_side_can_abandon", entries[2].canAbandon == true and entries[1].canAbandon == false)
	check("tracker_line_uses_label", entries[2].lines[1].text == Quests.yard_drill.objectives[1].label and entries[2].lines[1].count == 10)
	QuestEngine.RecordEvent(t, Quests, "hitDummy", "mod_projectile", 10, now)
	local after = QuestTracker.Build(t.quests, Quests)
	local drill
	for _, e in after do
		if e.questId == "yard_drill" then
			drill = e
		end
	end
	check("tracker_completed_has_hint", drill ~= nil and drill.completed and drill.hint ~= nil and drill.canAbandon == false)
	local junk: any = { ghost = { state = "active", objectives = {}, acceptedAt = 1, rewardClaimed = false } }
	check("tracker_ignores_unknown_quest", #QuestTracker.Build(junk, Quests) == 0)

	-- yard_drill dialogues are complete
	local d = Dialogues.quests.yard_drill
	check("dialogue_yard_drill_complete", d ~= nil and #d.offer.lines > 0 and #d.active.lines > 0 and #d.ready.lines > 0 and d.ready.turnInLabel ~= "")
end

do
	-- Stage 6: shared kill credit + quest 2 (too_many_shadows)
	local cfg = Contribution.Default
	local map: { [any]: Contribution.Entry } = {}
	Contribution.Record(map, "a", 40, 100)
	Contribution.Record(map, "b", 20, 101)
	Contribution.Record(map, "scratch", 1, 102)
	Contribution.Record(map, "stale", 50, 10)
	Contribution.Record(map, "nan", 0 / 0, 100)
	Contribution.Record(map, "neg", -5, 100)
	local q = Contribution.Qualified(map, 100, 110, "a", cfg)
	local set: { [any]: boolean } = {}
	for _, key in q do
		set[key] = true
	end
	check("contribution_killer_first", q[1] == "a")
	check("contribution_helper_counts", set.b == true)
	check("contribution_scratch_ignored", set.scratch == nil)
	check("contribution_stale_ignored", set.stale == nil)
	check("contribution_invalid_amounts_ignored", map.nan == nil and map.neg == nil)
	check("contribution_stranger_no_credit", set.stranger == nil)
	local solo: { [any]: Contribution.Entry } = {}
	Contribution.Record(solo, "x", 1, 5)
	check("contribution_killer_with_tiny_damage_counts", #Contribution.Qualified(solo, 1000, 6, "x", cfg) == 1)
	check("contribution_no_killer_entry_no_credit", #Contribution.Qualified({}, 100, 6, "ghost", cfg) == 0)
	check("contribution_accumulates", (function()
		local m: { [any]: Contribution.Entry } = {}
		for _ = 1, 5 do
			Contribution.Record(m, "p", 3, 50)
		end
		return m.p.damage == 15
	end)())

	check("shadow_enemy_defined", Enemies.shadow ~= nil and Enemies.shadow.maxHealth ~= nil and Enemies.shadow.boss == false)
	for zoneId, zone in SpawnZones.defs do
		check("spawn_zone_enemy_exists_" .. zoneId, Enemies[zone.enemyId] ~= nil and #zone.positions > 0)
		for index, position in zone.positions do
			check(string.format("spawn_zone_%s_%d_in_open_ground", zoneId, index), TrainingYard.IsInBounds(position) or not (position.X >= -52 and position.X <= 52 and position.Z >= -62 and position.Z <= 42))
		end
	end

	local def = Quests.too_many_shadows
	check("quest2_defined", def ~= nil and def.kind == "main" and def.giver == "talia")
	local p = PlayerDataService.CreateDefaultProfile()
	check("quest2_locked_without_first_spark", QuestEngine.Accept(p, "too_many_shadows", def, Quests, 1).ok == false)
	for _, id in { "awakened", "first_spark" } do
		local record = QuestEngine.NewRecord(Quests[id], 1)
		record.state = "turnedIn"
		record.rewardClaimed = true
		p.quests[id] = record
		p.questLedger[id] = 1
	end
	check("quest2_accept_ok", QuestEngine.Accept(p, "too_many_shadows", def, Quests, 2).ok == true)
	local killEvent = QuestEventMap.Kill("shadow")
	check("quest2_kill_event_mapped", killEvent ~= nil and killEvent.kind == "kill" and killEvent.targetId == "shadow")
	QuestEngine.RecordEvent(p, Quests, "kill", "shadow", 7, 3)
	check("quest2_not_done_at_7", p.quests.too_many_shadows.state == "active")
	QuestEngine.RecordEvent(p, Quests, "kill", "ember_wisp", 5, 3)
	check("quest2_other_enemies_do_not_count", p.quests.too_many_shadows.state == "active")
	QuestEngine.RecordEvent(p, Quests, "kill", "shadow", 1, 4)
	check("quest2_done_at_8", p.quests.too_many_shadows.state == "completed")
	local turn = QuestEngine.TurnIn(p, "too_many_shadows", def, 5)
	local gotSplit = false
	for _, reward in turn.rewards or {} do
		if reward.kind == "module" and reward.id == "mod_split" then
			gotSplit = true
		end
	end
	check("quest2_turn_in_gives_split", turn.ok == true and gotSplit and p.flags.too_many_shadows_done == true)
	check("quest2_no_second_reward", QuestEngine.TurnIn(p, "too_many_shadows", def, 6).ok == false)
	local d2 = Dialogues.quests.too_many_shadows
	check("dialogue_quest2_complete", d2 ~= nil and #d2.offer.lines > 0 and #d2.active.lines > 0 and #d2.ready.lines > 0)
end

do
	-- Stage 7: quests 3 (The Line, Beam) and 4 (Cracked Gate, Explosion)
	local function seedDone(profile: Types.Profile, ids: { string })
		for _, id in ids do
			local record = QuestEngine.NewRecord(Quests[id], 1)
			record.state = "turnedIn"
			record.rewardClaimed = true
			profile.quests[id] = record
			profile.questLedger[id] = 1
		end
	end
	local function hasModuleReward(rewards: { Types.QuestReward }?, moduleId: string): boolean
		for _, reward in rewards or {} do
			if reward.kind == "module" and reward.id == moduleId then
				return true
			end
		end
		return false
	end

	check("enemy_defiled_breacher_defined", Enemies.defiled ~= nil and Enemies.breacher ~= nil)
	local lineProfile = PlayerDataService.CreateDefaultProfile()
	seedDone(lineProfile, { "awakened", "first_spark" })
	check("quest3_locked_before_quest2", QuestEngine.Accept(lineProfile, "line", Quests.line, Quests, 2).ok == false)
	seedDone(lineProfile, { "too_many_shadows" })
	check("quest3_accept_ok", QuestEngine.Accept(lineProfile, "line", Quests.line, Quests, 3).ok == true)
	QuestEngine.RecordEvent(lineProfile, Quests, "kill", "shadow", 9, 4)
	check("quest3_shadows_do_not_count", lineProfile.quests.line.state == "active")
	QuestEngine.RecordEvent(lineProfile, Quests, "kill", "defiled", 5, 4)
	check("quest3_done_after_five", lineProfile.quests.line.state == "completed")
	local lineTurn = QuestEngine.TurnIn(lineProfile, "line", Quests.line, 5)
	check("quest3_gives_beam", lineTurn.ok == true and hasModuleReward(lineTurn.rewards, "mod_beam"))

	local gateProfile = PlayerDataService.CreateDefaultProfile()
	seedDone(gateProfile, { "awakened", "first_spark", "too_many_shadows" })
	check("quest4_locked_before_quest3", QuestEngine.Accept(gateProfile, "cracked_gate", Quests.cracked_gate, Quests, 2).ok == false)
	seedDone(gateProfile, { "line" })
	check("quest4_accept_ok", QuestEngine.Accept(gateProfile, "cracked_gate", Quests.cracked_gate, Quests, 3).ok == true)
	QuestEngine.RecordEvent(gateProfile, Quests, "kill", "defiled", 9, 4)
	check("quest4_defiled_do_not_count", gateProfile.quests.cracked_gate.state == "active")
	QuestEngine.RecordEvent(gateProfile, Quests, "kill", "breacher", 6, 4)
	check("quest4_done_after_six", gateProfile.quests.cracked_gate.state == "completed")
	local gateTurn = QuestEngine.TurnIn(gateProfile, "cracked_gate", Quests.cracked_gate, 5)
	check("quest4_gives_explosion", gateTurn.ok == true and hasModuleReward(gateTurn.rewards, "mod_explosion"))
	check("quest4_no_second_reward", QuestEngine.TurnIn(gateProfile, "cracked_gate", Quests.cracked_gate, 6).ok == false)

	for _, id in { "line", "cracked_gate" } do
		local d = Dialogues.quests[id]
		check("dialogue_complete_" .. id, d ~= nil and #d.offer.lines > 0 and #d.active.lines > 0 and #d.ready.lines > 0 and d.ready.turnInLabel ~= "")
	end

	-- Explosion no longer comes from Cinder Ascent floor 2.
	local floorGivesModule = false
	for _, floorDef in Towers.cinder_ascent.floors do
		if floorDef.id == "cinder_2" and floorDef.rewards ~= nil and floorDef.rewards.moduleId ~= nil then
			floorGivesModule = true
		end
	end
	check("explosion_not_from_cinder_floor_2", floorGivesModule == false)

	-- Ward no longer comes from the Cinder Ascent boss (floor 4); quest 5 gives it.
	local bossFloorGivesModule = false
	for _, floorDef in Towers.cinder_ascent.floors do
		if floorDef.id == "cinder_4" and floorDef.rewards ~= nil and floorDef.rewards.moduleId ~= nil then
			bossFloorGivesModule = true
		end
	end
	check("ward_not_from_cinder_boss_floor", bossFloorGivesModule == false)

	-- Line zone: all on one row; barrel zone: tight cluster (all within 6 studs of the center).
	local lineZone = SpawnZones.defs.defiled_line
	local sameRow = true
	for _, position in lineZone.positions do
		if position.Z ~= lineZone.positions[1].Z then
			sameRow = false
		end
	end
	check("zone_defiled_line_is_a_row", sameRow and #lineZone.positions >= 5)
	local cluster = SpawnZones.defs.gate_barrels
	local center = Vector3.zero
	for _, position in cluster.positions do
		center += position
	end
	center /= #cluster.positions
	local tight = true
	for _, position in cluster.positions do
		if (position - center).Magnitude > 6 then
			tight = false
		end
	end
	check("zone_gate_barrels_is_a_cluster", tight)
end

do
	-- Stage 8: the Refuge layout (Config/Refuge.lua)
	local buildingById: { [string]: Refuge.BuildingDef } = {}
	for _, def in Refuge.buildings do
		buildingById[def.id] = def
	end
	local function footprint(def: Refuge.BuildingDef): (number, number, number, number)
		return def.center.X - def.size.X / 2, def.center.X + def.size.X / 2, def.center.Z - def.size.Z / 2, def.center.Z + def.size.Z / 2
	end
	local function insideFootprint(def: Refuge.BuildingDef, p: Vector3): boolean
		local x1, x2, z1, z2 = footprint(def)
		return p.X > x1 and p.X < x2 and p.Z > z1 and p.Z < z2
	end

	local half = Refuge.wallHalf - Refuge.wallThickness / 2
	local overlapFound = false
	local outsideFound = false
	for indexA, a in Refuge.buildings do
		local ax1, ax2, az1, az2 = footprint(a)
		if a.kind ~= "tower" and (ax1 < -half or ax2 > half or az1 < -half or az2 > half) then
			outsideFound = true
		end
		-- no building overlaps the plaza circle
		local nearestX = math.clamp(0, ax1, ax2)
		local nearestZ = math.clamp(0, az1, az2)
		if math.sqrt(nearestX * nearestX + nearestZ * nearestZ) < Refuge.plazaRadius then
			overlapFound = true
		end
		for indexB, b in Refuge.buildings do
			if indexB > indexA then
				local bx1, bx2, bz1, bz2 = footprint(b)
				if ax1 < bx2 and ax2 > bx1 and az1 < bz2 and az2 > bz1 then
					overlapFound = true
				end
			end
		end
	end
	check("refuge_buildings_inside_walls", outsideFound == false)
	check("refuge_buildings_do_not_overlap", overlapFound == false)
	check("refuge_has_required_buildings", buildingById.AwakeningHouse ~= nil and buildingById.ArcaneArchive ~= nil and buildingById.GateTower_West ~= nil)

	local trainingMin, trainingMax = Refuge.TrainingBounds()
	local tx1, tx2, tz1, tz2 = trainingMin.X, trainingMax.X, trainingMin.Z, trainingMax.Z
	local trainingOverlap = false
	for _, def in Refuge.buildings do
		local x1, x2, z1, z2 = footprint(def)
		local worldX1, worldX2 = x1 + Refuge.origin.X, x2 + Refuge.origin.X
		local worldZ1, worldZ2 = z1 + Refuge.origin.Z, z2 + Refuge.origin.Z
		if worldX1 < tx2 and worldX2 > tx1 and worldZ1 < tz2 and worldZ2 > tz1 then
			trainingOverlap = true
		end
	end
	check("refuge_training_free_of_buildings", trainingOverlap == false)
	for index, dummy in Refuge.ToWorldList(Refuge.training.dummies) do
		check("refuge_dummy_in_training_" .. tostring(index), Refuge.IsInTraining(dummy))
	end

	check("refuge_spawn_inside_awakening_house", insideFootprint(buildingById.AwakeningHouse, Refuge.spawn))
	check("refuge_talia_inside_awakening_house", insideFootprint(buildingById.AwakeningHouse, Refuge.npcs.talia.position))
	check("refuge_archivist_inside_archive", insideFootprint(buildingById.ArcaneArchive, Refuge.npcs.archivist.position))
	check("npcs_use_refuge_positions", Npcs.defs.talia.position == Refuge.NpcPosition("talia") and Npcs.defs.archivist.position == Refuge.NpcPosition("archivist") and Npcs.defs.archivist.anchor == nil)

	-- Safe zone: settlement safe, courtyard and outside not
	check("refuge_plaza_is_safe", Refuge.IsInSafeZone(Refuge.ToWorld(Vector3.new(0, 3, 0))))
	check("refuge_house_is_safe", CombatService:IsInSafeZone(Refuge.SpawnPosition()))
	check("refuge_courtyard_not_safe", not CombatService:IsInSafeZone(Refuge.ToWorld(Refuge.training.center + Vector3.new(0, 3, 0))))
	check("refuge_outside_gate_not_safe", not CombatService:IsInSafeZone(Refuge.ToWorld(Vector3.new(0, 3, 175))))
	check("refuge_courtyard_boundary_not_safe", not CombatService:IsInSafeZone(Vector3.new(tx1 + 0.1, 3, (tz1 + tz2) / 2)))
	check("refuge_next_to_courtyard_is_safe", CombatService:IsInSafeZone(Vector3.new(tx1 - 0.1, 3, (tz1 + tz2) / 2)))

	-- Enemy zones are outside the walls, on the ground plate, and in combat territory
	for zoneId, zone in SpawnZones.defs do
		for index, position in zone.positions do
			local localPos = position - Refuge.origin
			check(string.format("refuge_zone_%s_%d_outside_walls_on_ground", zoneId, index), localPos.Z > Refuge.wallHalf + 4 and localPos.Z < Refuge.groundMax.Z and math.abs(localPos.X) < Refuge.groundMax.X and not CombatService:IsInSafeZone(position))
		end
	end

	-- The Refuge does not touch the Red Sanctum (its safe box spans X -52..88, Z -62..42)
	local worldGroundMaxX = Refuge.origin.X + Refuge.groundMax.X
	check("refuge_far_from_sanctum", worldGroundMaxX < -52 - 50)

	-- Temporary travel pads: the Refuge pad is inside the walls (safe), the return pad is in the Sanctum hall.
	local padWorld = Refuge.ToWorld(Refuge.travel.toSanctumPad)
	check("travel_refuge_pad_inside_walls", Refuge.IsInSafeZone(padWorld + Vector3.new(0, 3, 0)))
	check("travel_sanctum_arrival_in_hall", Refuge.travel.sanctumArrival.X > -52 and Refuge.travel.sanctumArrival.X < 52 and Refuge.travel.sanctumArrival.Z > -62 and Refuge.travel.sanctumArrival.Z < 42)
	check("travel_return_pad_in_hall", Refuge.travel.fromSanctumPad.X > -52 and Refuge.travel.fromSanctumPad.X < 52 and Refuge.travel.fromSanctumPad.Z > -62 and Refuge.travel.fromSanctumPad.Z < 42)
	check("travel_pad_not_in_building", (function()
		local local_ = Refuge.travel.toSanctumPad
		for _, def in Refuge.buildings do
			if math.abs(local_.X - def.center.X) < def.size.X / 2 and math.abs(local_.Z - def.center.Z) < def.size.Z / 2 then
				return false
			end
		end
		return true
	end)())
end

-- Quest 5: Fire Guardian encounter (data, trial spell, pure rules)
do
	local def = Encounters.defs.fire_guardian
	check("encounter_def_exists", def ~= nil)
	if def then
		local quest = Quests[def.questId]
		check("encounter_quest_exists", quest ~= nil)
		local hasBossObjective = false
		if quest then
			for _, objective in quest.objectives do
				if objective.kind == "defeatBoss" and objective.targetId == def.bossId then
					hasBossObjective = true
				end
			end
		end
		check("encounter_quest_has_defeat_boss_objective", hasBossObjective)
		check("encounter_boss_is_a_boss", Enemies[def.bossId] ~= nil and Enemies[def.bossId].boss == true)
		local trialModulesExist = #def.trialSequence > 0
		for _, moduleId in def.trialSequence do
			if Modules[moduleId] == nil then
				trialModulesExist = false
			end
		end
		check("encounter_trial_modules_exist", trialModulesExist)
		local trialCompile = SpellCompilerV2.Compile(def.trialSequence, { playerLevel = 5, ignoreProgression = true, capacity = 4 })
		check("encounter_trial_spell_compiles", trialCompile.ok and trialCompile.root ~= nil)
		check("encounter_trial_slot_valid", def.trialSlot == "defense" or def.trialSlot == "primary")
		check("encounter_pad_outside_boss_attack_range", (def.padPosition - def.bossPosition).Magnitude > 22)
		check("encounter_boss_inside_yard", Refuge.IsInTraining(def.bossPosition))
		check("encounter_pad_inside_yard", Refuge.IsInTraining(def.padPosition))
		check("encounter_leave_distance_covers_arena", def.leaveDistance > (def.padPosition - def.bossPosition).Magnitude)

		check("encounter_pad_center_is_on_pad", EncounterRules.IsOnPad(def, def.padPosition))
		check("encounter_far_is_not_on_pad", not EncounterRules.IsOnPad(def, def.padPosition + Vector3.new(def.padRadius + 3, 0, 0)))
		check("encounter_other_floor_is_not_on_pad", not EncounterRules.IsOnPad(def, def.padPosition + Vector3.new(0, 40, 0)))
		check("encounter_near_boss_not_left", not EncounterRules.HasLeft(def, def.bossPosition + Vector3.new(10, 0, 0)))
		check("encounter_far_from_boss_has_left", EncounterRules.HasLeft(def, def.bossPosition + Vector3.new(def.leaveDistance + 5, 0, 0)))
	end
	check("encounter_start_when_active_on_pad", EncounterRules.ShouldStart("active", true, false, false))
	check("encounter_no_start_without_quest", not EncounterRules.ShouldStart(nil, true, false, false))
	check("encounter_no_start_when_completed", not EncounterRules.ShouldStart("completed", true, false, false))
	check("encounter_no_start_off_pad", not EncounterRules.ShouldStart("active", false, false, false))
	check("encounter_no_start_with_own_fight", not EncounterRules.ShouldStart("active", true, true, false))
	check("encounter_no_start_when_busy", not EncounterRules.ShouldStart("active", true, false, true))

	local quest5 = Quests.fire_guardian
	check("quest5_exists", quest5 ~= nil)
	if quest5 then
		local rewardsWard = false
		for _, reward in quest5.rewards or {} do
			if reward.kind == "module" and reward.id == "mod_ward" then
				rewardsWard = true
			end
		end
		check("quest5_rewards_permanent_ward", rewardsWard)
		check("quest5_requires_previous_quest", quest5.requires ~= nil and quest5.requires.quests ~= nil and quest5.requires.quests[1] == "cracked_gate")
		check("quest5_requires_level_5", quest5.requires ~= nil and quest5.requires.level == 5)
	end
end

do
	-- Starter staff in hand (ownership rule + looks data)
	local fresh = PlayerDataService.CreateDefaultProfile()
	check("staff_not_owned_before_quest0", StaffOwnership.OwnsStarterStaff(fresh) == false)
	local accepted = PlayerDataService.CreateDefaultProfile()
	accepted.quests.awakened = QuestEngine.NewRecord(Quests.awakened, 1)
	check("staff_owned_after_accepting_quest0", StaffOwnership.OwnsStarterStaff(accepted) == true)
	local flagged = PlayerDataService.CreateDefaultProfile()
	flagged.flags.awakened_done = true
	check("staff_owned_with_done_flag", StaffOwnership.OwnsStarterStaff(flagged) == true)
	local other = PlayerDataService.CreateDefaultProfile()
	other.quests.first_spark = QuestEngine.NewRecord(Quests.first_spark, 1)
	check("staff_not_owned_by_other_quests", StaffOwnership.OwnsStarterStaff(other) == false)

	local look = StaffLooks.defs[StaffLooks.fallbackId]
	check("staff_look_for_starter", look ~= nil and look.length > StaffLooks.gripFromBottom and look.glowRange > 0)
	check("staff_look_matches_starter_def", StaffLooks.defs[StaffData.GetDefForSlot("primary").id] ~= nil)
	check("staff_animation_ids_are_strings", typeof(StaffLooks.animations.idle) == "string" and typeof(StaffLooks.animations.cast) == "string" and typeof(StaffLooks.animations.run) == "string" and typeof(StaffLooks.animations.equip) == "string")

	-- Cast gate rules (the server applies them in CombatService:RequestCast)
	local noStaff = StaffRules.CanCast(false, false, false)
	check("staffrules_no_staff_cannot_cast", noStaff.ok == false and noStaff.error == "no_staff")
	local inHand = StaffRules.CanCast(true, false, false)
	check("staffrules_in_hand_casts", inHand.ok == true and inHand.drawNow == false)
	local onBack = StaffRules.CanCast(true, true, false)
	check("staffrules_stowed_cannot_cast", onBack.ok == false and onBack.error == "staff_stowed" and onBack.drawNow == false)
	check("staffrules_dev_mode_casts_without_staff", StaffRules.CanCast(false, false, true).ok == true)
	check("staffrules_toggle_needs_staff", StaffRules.Toggle(false, false) == nil)
	check("staffrules_toggle_flips", StaffRules.Toggle(true, false) == true and StaffRules.Toggle(true, true) == false)

	-- Quest 0 teaching flow keeps working: whoever accepted quest 0 may cast, and the first quests need no more.
	local tutorial = PlayerDataService.CreateDefaultProfile()
	check("tutorial_cannot_cast_before_quest0", StaffRules.CanCast(StaffOwnership.OwnsStarterStaff(tutorial), false, false).ok == false)
	QuestEngine.Accept(tutorial, "awakened", Quests.awakened, Quests, 1)
	check("tutorial_can_cast_after_accepting_quest0", StaffRules.CanCast(StaffOwnership.OwnsStarterStaff(tutorial), false, false).ok == true)
end

-- Service lifecycle: Bootstrap calls Init, Start and OnPlayerReady on every registered service,
-- so a service without one of them breaks player loading for all services after it.
-- Quest 6 "Tracks of the Ruined Tower": reach, inspect and reachLevel sources, the tower, Miro
do
	local QuestValidator = require(ReplicatedStorage.Shared.QuestValidator)
	local DialogueRules = require(ReplicatedStorage.Shared.DialogueRules)
	local function newProfile(level: number): Types.Profile
		local profile = PlayerDataService.CreateDefaultProfile()
		profile.level = level
		return profile
	end
	local function turnedIn(profile: Types.Profile, questId: string)
		local record = QuestEngine.NewRecord(Quests[questId], 1)
		record.state = "turnedIn"
		profile.quests[questId] = record
	end

	-- Validator rules for the new kinds
	local function validCount(kind: string, targetId: string, count: number): boolean
		return #QuestValidator.Validate({ q = { name = "Q", giver = "n", kind = "side", objectives = { { id = "o", kind = kind, targetId = targetId, count = count } } } }) == 0
	end
	check("validator_inspect_count_one_ok", validCount("inspect", "tower_sigil", 1))
	check("validator_inspect_count_two_rejected", not validCount("inspect", "tower_sigil", 2))
	check("validator_reach_level_target_ok", validCount("reachLevel", "level", 8))
	check("validator_reach_level_wrong_target_rejected", not validCount("reachLevel", "ten", 8))
	check("validator_reach_ok", validCount("reach", "ruined_tower", 1))

	-- Pending targets: what the server still waits for
	local profile = newProfile(6)
	turnedIn(profile, "fire_guardian")
	check("quest6_accepts_at_level_6_after_quest_5", QuestEngine.Accept(profile, "tower_traces", Quests.tower_traces, Quests, 10).ok == true)
	check("quest6_is_sequential", Quests.tower_traces.sequential == true)
	check("pending_reach_first", QuestEngine.PendingTargets(profile, Quests, "reach").ruined_tower == true)
	check("pending_inspect_waits_for_its_turn", next(QuestEngine.PendingTargets(profile, Quests, "inspect")) == nil)
	check("pending_talk_waits_for_its_turn", next(QuestEngine.PendingTargets(profile, Quests, "talk")) == nil)

	-- Out of order events change nothing
	QuestEngine.RecordEvent(profile, Quests, "talk", "miro", 1, 11)
	QuestEngine.RecordEvent(profile, Quests, "inspect", "tower_sigil", 1, 11)
	check("quest6_out_of_order_events_ignored", profile.quests.tower_traces.objectives.talk_miro == 0 and profile.quests.tower_traces.objectives.inspect_sigil == 0)

	QuestEngine.RecordEvent(profile, Quests, "reach", "ruined_tower", 1, 12)
	check("quest6_reach_counts", profile.quests.tower_traces.objectives.reach_tower == 1 and profile.quests.tower_traces.state == "active")
	check("pending_reach_gone_after_arrival", next(QuestEngine.PendingTargets(profile, Quests, "reach")) == nil)
	check("pending_talk_after_reach", QuestEngine.PendingTargets(profile, Quests, "talk").miro == true)
	QuestEngine.RecordEvent(profile, Quests, "talk", "miro", 1, 13)
	check("pending_inspect_after_talk", QuestEngine.PendingTargets(profile, Quests, "inspect").tower_sigil == true)
	QuestEngine.RecordEvent(profile, Quests, "inspect", "tower_sigil", 1, 14)
	QuestEngine.RecordEvent(profile, Quests, "inspect", "tower_sigil", 1, 15)
	check("quest6_inspect_repeat_adds_nothing", profile.quests.tower_traces.objectives.inspect_sigil == 1)
	check("quest6_completes_in_order", profile.quests.tower_traces.state == "completed")
	check("pending_empty_when_completed", next(QuestEngine.PendingTargets(profile, Quests, "inspect")) == nil)

	local turn = QuestEngine.TurnIn(profile, "tower_traces", Quests.tower_traces, 20)
	local gaveChain, gaveXp = false, false
	for _, reward in turn.rewards or {} do
		if reward.kind == "module" and reward.id == "mod_chain" then
			gaveChain = true
		end
		if reward.kind == "xp" and reward.amount == 100 then
			gaveXp = true
		end
	end
	check("quest6_turn_in_gives_chain_xp_and_flag", turn.ok == true and gaveChain and gaveXp and profile.flags.tower_traces_done == true)
	check("quest6_no_second_reward", QuestEngine.TurnIn(profile, "tower_traces", Quests.tower_traces, 21).ok == false)

	-- Requirements
	local lowLevel = newProfile(5)
	turnedIn(lowLevel, "fire_guardian")
	local lowOk, lowWhy = QuestEngine.CanAccept(lowLevel, "tower_traces", Quests.tower_traces, Quests)
	check("quest6_needs_level_6", lowOk == false and lowWhy == "level_too_low")
	local noQuest5 = newProfile(6)
	local noOk, noWhy = QuestEngine.CanAccept(noQuest5, "tower_traces", Quests.tower_traces, Quests)
	check("quest6_needs_quest_5", noOk == false and noWhy == "requirements_not_met")

	-- Non sequential quests expose every waiting objective
	local flatDefs: { [string]: Types.QuestDef } = {
		flat = { name = "F", giver = "n", kind = "side", objectives = { { id = "a", kind = "reach", targetId = "ruined_tower", count = 1 }, { id = "b", kind = "inspect", targetId = "tower_sigil", count = 1 } } },
	}
	local flat = newProfile(1)
	QuestEngine.Accept(flat, "flat", flatDefs.flat, flatDefs, 1)
	check("pending_non_sequential_exposes_all", QuestEngine.PendingTargets(flat, flatDefs, "reach").ruined_tower == true and QuestEngine.PendingTargets(flat, flatDefs, "inspect").tower_sigil == true)

	-- reachLevel
	local levelDefs: { [string]: Types.QuestDef } = {
		lv = { name = "L", giver = "n", kind = "side", objectives = { { id = "lv", kind = "reachLevel", targetId = "level", count = 10 } } },
	}
	local leveler = newProfile(1)
	QuestEngine.Accept(leveler, "lv", levelDefs.lv, levelDefs, 1)
	check("level_event_moves_progress", #QuestEngine.RecordLevel(leveler, levelDefs, 4, 2) == 1 and leveler.quests.lv.objectives.lv == 4)
	check("level_progress_never_lowered", #QuestEngine.RecordLevel(leveler, levelDefs, 3, 3) == 0 and leveler.quests.lv.objectives.lv == 4)
	QuestEngine.RecordLevel(leveler, levelDefs, 10, 4)
	check("level_event_completes_quest", leveler.quests.lv.state == "completed" and leveler.quests.lv.objectives.lv == 10)
	check("level_event_ignored_when_completed", #QuestEngine.RecordLevel(leveler, levelDefs, 12, 5) == 0)
	local late = newProfile(12)
	QuestEngine.Accept(late, "lv", levelDefs.lv, levelDefs, 1)
	check("level_counts_at_accept_for_that_quest", QuestEngine.RecordLevelForQuest(late, "lv", levelDefs.lv, late.level, 2) == true and late.quests.lv.state == "completed" and late.quests.lv.objectives.lv == 10)
	check("level_for_quest_ignores_missing_quest", QuestEngine.RecordLevelForQuest(late, "zzz", levelDefs.lv, 12, 3) == false)

	-- Areas and inspectables
	local doorZ = Refuge.RuinedTowerDoorZ()
	check("area_ruined_tower_in_front_of_door", Areas.IsInside("ruined_tower", Refuge.ToWorld(Vector3.new(0, 3, doorZ + 4))))
	check("area_ruined_tower_not_at_north_gate", not Areas.IsInside("ruined_tower", Refuge.ToWorld(Vector3.new(0, 3, -Refuge.wallHalf - 10))))
	check("area_ruined_tower_not_in_plaza", not Areas.IsInside("ruined_tower", Refuge.ToWorld(Vector3.new(0, 3, 0))))
	check("area_ruined_tower_contains_miro", Areas.IsInside("ruined_tower", Refuge.NpcPosition("miro") + Vector3.new(0, 3, 0)))
	check("inspectable_sigil_at_tower_sigil", Inspectables.defs.tower_sigil ~= nil and Inspectables.defs.tower_sigil.position == Refuge.RuinedTowerSigilPosition())

	-- The tower: outside the walls to the north, tall, open world, sigil inside, Miro at the door
	local tower = Refuge.ruinedTower
	local towerNorthSouthEdge = tower.center.Z + tower.footprint.Z / 2
	check("tower_north_of_the_north_wall", towerNorthSouthEdge < -Refuge.wallHalf - 100)
	check("tower_on_the_ground_plate", tower.center.Z - tower.footprint.Z / 2 - 40 > Refuge.groundMin.Z and math.abs(tower.center.X) + tower.footprint.X / 2 + 40 < Refuge.groundMax.X)
	check("tower_visible_over_the_walls", tower.height >= Refuge.wallHeight * 2.5)
	local sigil = tower.sigil
	check("tower_sigil_inside_the_ruin", math.abs(sigil.X - tower.center.X) < tower.footprint.X / 2 - 3 and math.abs(sigil.Z - tower.center.Z) < tower.footprint.Z / 2 - 3)
	local miro = Refuge.npcs.miro.position
	check("tower_miro_outside_at_the_door", math.abs(miro.X - tower.center.X) < 14 and miro.Z > doorZ and miro.Z - doorZ < 30)
	check("tower_is_open_world_not_safe", not CombatService:IsInSafeZone(Refuge.RuinedTowerSigilPosition() + Vector3.new(0, 3, 0)))
	local towerInBuildings = false
	for _, def in Refuge.buildings do
		if def.id == "RuinedTower" then
			towerInBuildings = true
		end
	end
	check("tower_not_a_settlement_building", towerInBuildings == false)
	check("tower_road_wide_enough_for_the_door", tower.roadWidth >= tower.doorWidth)
	check("tower_door_not_wider_than_wall", tower.doorWidth < tower.footprint.X - 12)
	local northGateTowers = 0
	for _, def in Refuge.buildings do
		if def.id == "GateTower_North_West" or def.id == "GateTower_North_East" then
			northGateTowers += 1
			check("north_gate_tower_beside_the_gate_" .. def.id, math.abs(def.center.X) >= Refuge.gateWidth / 2 and def.center.Z == -Refuge.wallHalf)
		end
	end
	check("north_gate_has_two_towers", northGateTowers == 2)
	local gloomOrdered = true
	for index = 2, #tower.gloom do
		if tower.gloom[index].transparency >= tower.gloom[index - 1].transparency then
			gloomOrdered = false
		end
	end
	check("tower_ground_gets_darker_towards_the_tower", gloomOrdered and #tower.gloom >= 2)
	check("npc_miro_uses_refuge_position", Npcs.defs.miro ~= nil and Npcs.defs.miro.position == Refuge.NpcPosition("miro"))

	-- Dialogue: Miro is a "talk" target, Irven gives and takes the quest
	local function statusMap(map: { [string]: string }): (string) -> string
		return function(questId: string): string
			return map[questId] or "locked"
		end
	end
	local function selectNpc(npcId: string, map: { [string]: string })
		return DialogueRules.Select(npcId, statusMap(map), Quests, Dialogues.quests, Dialogues.idle, {})
	end
	local miroActive = selectNpc("miro", { tower_traces = "active" })
	check("dialogue_miro_has_quest_lines_when_active", miroActive.kind == "active" and miroActive.action == nil and #miroActive.lines > 0 and miroActive.lines[1].t == Dialogues.quests.tower_traces.talk.miro.lines[1].t)
	check("dialogue_miro_idle_without_quest", selectNpc("miro", { tower_traces = "available" }).kind == "idle" and #selectNpc("miro", {}).lines > 0)
	check("dialogue_miro_idle_after_quest", selectNpc("miro", { tower_traces = "done" }).kind == "idle")
	check("dialogue_irven_offers_quest_6", selectNpc("archivist", { tower_traces = "available" }).kind == "offer" and selectNpc("archivist", { tower_traces = "available" }).questId == "tower_traces")
	check("dialogue_irven_reminds_about_quest_6", selectNpc("archivist", { tower_traces = "active" }).kind == "active")
	check("dialogue_irven_takes_back_quest_6", selectNpc("archivist", { tower_traces = "completed" }).action == "turnin")
	check("dialogue_giver_still_uses_active_lines", selectNpc("talia", { awakened = "active" }).lines[1].t == Dialogues.quests.awakened.active.lines[1].t)
	check("dialogue_quest6_talk_target_has_text", Dialogues.quests.tower_traces.talk ~= nil and Dialogues.quests.tower_traces.talk.miro ~= nil and #Dialogues.quests.tower_traces.talk.miro.lines > 0)
end

-- Quests 7 and 8 (CHAPTER1_SCRIPT): combination trial and the envoys of the Orders
do
	local Dialogues = require(ReplicatedStorage.Shared.Config.Dialogues)
	local Npcs = require(ReplicatedStorage.Shared.Config.Npcs)
	local DialogueRules = require(ReplicatedStorage.Shared.DialogueRules)
	local QuestValidator = require(ReplicatedStorage.Shared.QuestValidator)
	local QuestEventMap = require(ReplicatedStorage.Shared.QuestEventMap)

	local function newProfile(level: number): Types.Profile
		local profile = PlayerDataService.CreateDefaultProfile()
		profile.level = level
		return profile
	end
	local function turnedIn(profile: Types.Profile, questId: string)
		local record = QuestEngine.NewRecord(Quests[questId], 1)
		record.state = "turnedIn"
		record.rewardClaimed = true
		profile.quests[questId] = record
		profile.questLedger[questId] = 1
	end
	local function feed(profile: Types.Profile, events: { QuestEventMap.Event })
		for _, event in events do
			QuestEngine.RecordEvent(profile, Quests, event.kind, event.targetId, 1, 50)
		end
	end

	check("quest7_8_data_valid", #QuestValidator.Validate(Quests) == 0)
	check("quest7_is_irven_main_quest", Quests.combinations ~= nil and Quests.combinations.giver == "archivist" and Quests.combinations.kind == "main")
	check("quest8_is_talia_main_quest", Quests.paths_of_magic ~= nil and Quests.paths_of_magic.giver == "talia" and Quests.paths_of_magic.kind == "main")
	check("quest7_requires_quest6_and_level8", Quests.combinations.requires ~= nil and Quests.combinations.requires.level == 8 and Quests.combinations.requires.quests[1] == "tower_traces")
	check("quest8_requires_quest7", Quests.paths_of_magic.requires ~= nil and Quests.paths_of_magic.requires.quests[1] == "combinations")

	-- Quest 7: gated by level and quest 6
	local low = newProfile(7)
	turnedIn(low, "tower_traces")
	check("quest7_not_offered_below_level_8", QuestEngine.Accept(low, "combinations", Quests.combinations, Quests, 10).ok == false)
	local noPrev = newProfile(8)
	check("quest7_not_offered_without_quest6", QuestEngine.Accept(noPrev, "combinations", Quests.combinations, Quests, 10).ok == false)

	local profile = newProfile(8)
	turnedIn(profile, "tower_traces")
	check("quest7_accepts_at_level_8_after_quest_6", QuestEngine.Accept(profile, "combinations", Quests.combinations, Quests, 10).ok == true)

	-- Only one module of the combination is not enough
	local onlySplit = { sequence = { "mod_projectile", "mod_split" } }
	for _ = 1, 3 do
		feed(profile, QuestEventMap.HitDummy(onlySplit))
	end
	check("quest7_one_module_is_not_enough", profile.quests.combinations.state == "active" and profile.quests.combinations.objectives.hit_split == 3 and profile.quests.combinations.objectives.hit_chain == 0)

	-- Casts that did not hit a dummy never count
	local noHit = newProfile(8)
	turnedIn(noHit, "tower_traces")
	QuestEngine.Accept(noHit, "combinations", Quests.combinations, Quests, 10)
	local fullSpell = { sequence = { "mod_projectile", "mod_split", "mod_chain", "mod_explosion" } }
	for _ = 1, 3 do
		feed(noHit, QuestEventMap.UseModule(fullSpell))
	end
	check("quest7_casts_away_from_dummy_do_not_count", noHit.quests.combinations.state == "active" and noHit.quests.combinations.objectives.hit_explosion == 0)

	-- One combined spell, three dummy hits: done
	for _ = 1, 3 do
		feed(noHit, QuestEventMap.HitDummy(fullSpell))
	end
	check("quest7_combined_spell_completes_after_three_dummy_hits", noHit.quests.combinations.state == "completed")
	local turn7 = QuestEngine.TurnIn(noHit, "combinations", Quests.combinations, 60)
	local xp7, module7 = false, false
	for _, reward in turn7.rewards or {} do
		if reward.kind == "xp" and reward.amount == 150 then
			xp7 = true
		end
		if reward.kind == "module" then
			module7 = true
		end
	end
	check("quest7_turn_in_gives_xp_flag_and_no_module", turn7.ok == true and xp7 and not module7 and noHit.flags.combinations_done == true)
	check("quest7_reward_only_once", QuestEngine.TurnIn(noHit, "combinations", Quests.combinations, 61).ok == false)

	-- Quest 8: three envoys
	local paths = newProfile(8)
	turnedIn(paths, "tower_traces")
	check("quest8_not_offered_before_quest7", QuestEngine.Accept(paths, "paths_of_magic", Quests.paths_of_magic, Quests, 70).ok == false)
	turnedIn(paths, "combinations")
	check("quest8_accepts_after_quest_7", QuestEngine.Accept(paths, "paths_of_magic", Quests.paths_of_magic, Quests, 71).ok == true)
	check("quest8_not_sequential_any_order", Quests.paths_of_magic.sequential ~= true)
	check("pending_talk_lists_all_three_envoys", (function(): boolean
		local pending = QuestEngine.PendingTargets(paths, Quests, "talk")
		return pending.kai_ember == true and pending.laris_veil == true and pending.orm_dolmen == true
	end)())
	QuestEngine.RecordEvent(paths, Quests, "talk", "orm_dolmen", 1, 72)
	QuestEngine.RecordEvent(paths, Quests, "talk", "talia", 1, 72)
	check("quest8_wrong_npc_or_one_envoy_not_enough", paths.quests.paths_of_magic.state == "active" and paths.quests.paths_of_magic.objectives.talk_orm == 1)
	QuestEngine.RecordEvent(paths, Quests, "talk", "orm_dolmen", 1, 73)
	check("quest8_repeat_talk_does_not_double_count", paths.quests.paths_of_magic.objectives.talk_orm == 1)
	QuestEngine.RecordEvent(paths, Quests, "talk", "kai_ember", 1, 74)
	QuestEngine.RecordEvent(paths, Quests, "talk", "laris_veil", 1, 75)
	check("quest8_completes_after_all_three_in_any_order", paths.quests.paths_of_magic.state == "completed")
	local turn8 = QuestEngine.TurnIn(paths, "paths_of_magic", Quests.paths_of_magic, 76)
	local module8 = false
	for _, reward in turn8.rewards or {} do
		if reward.kind == "module" then
			module8 = true
		end
	end
	check("quest8_gives_nothing_permanent_but_xp_and_flag", turn8.ok == true and not module8 and paths.flags.paths_of_magic_done == true)

	-- The Order is not chosen here: no quest below level 10 gives an element or an Order module (global rule, spot check)
	local objectiveTargets: { string } = {}
	for _, questId in { "combinations", "paths_of_magic" } do
		for _, objective in Quests[questId].objectives do
			table.insert(objectiveTargets, objective.targetId)
		end
	end
	local neutral = true
	for _, target in objectiveTargets do
		if string.sub(target, 1, 5) == "elem_" then
			neutral = false
		end
	end
	check("quest7_8_objectives_are_neutral", neutral)

	-- NPCs: positions come from the Refuge, stand on the plaza, away from buildings, roads and each other
	local envoyIds = { "kai_ember", "laris_veil", "orm_dolmen" }
	for _, npcId in envoyIds do
		local def = Npcs.defs[npcId]
		check("envoy_" .. npcId .. "_defined", def ~= nil and def.id == npcId and def.name ~= "" and def.title ~= "")
		local localPos = Refuge.npcs[npcId].position
		check("envoy_" .. npcId .. "_uses_refuge_position", def.position == Refuge.NpcPosition(npcId))
		check("envoy_" .. npcId .. "_on_plaza", math.sqrt(localPos.X * localPos.X + localPos.Z * localPos.Z) < Refuge.plazaRadius)
		check("envoy_" .. npcId .. "_clear_of_crystal_and_north_south_road", math.sqrt(localPos.X * localPos.X + localPos.Z * localPos.Z) > 10 and math.abs(localPos.X) > 10)
		check("envoy_" .. npcId .. "_in_safe_zone", Refuge.IsInSafeZone(Refuge.NpcPosition(npcId)))
		local inBuilding = false
		for _, building in Refuge.buildings do
			local half = building.size / 2
			if math.abs(localPos.X - building.center.X) <= half.X + 2 and math.abs(localPos.Z - building.center.Z) <= half.Z + 2 then
				inBuilding = true
			end
		end
		check("envoy_" .. npcId .. "_not_inside_a_building", not inBuilding)
	end
	local spaced = true
	for i = 1, #envoyIds do
		for j = i + 1, #envoyIds do
			if (Npcs.defs[envoyIds[i]].position - Npcs.defs[envoyIds[j]].position).Magnitude <= Npcs.interactDistance * 2 then
				spaced = false
			end
		end
	end
	check("envoys_far_enough_apart_for_separate_prompts", spaced)

	-- Dialogue
	local function statusMap(map: { [string]: string }): (string) -> string
		return function(questId: string): string
			return map[questId] or "locked"
		end
	end
	local function selectNpc(npcId: string, map: { [string]: string })
		return DialogueRules.Select(npcId, statusMap(map), Quests, Dialogues.quests, Dialogues.idle, { capacity = "4" })
	end
	check("dialogue_irven_offers_quest_7", selectNpc("archivist", { combinations = "available" }).questId == "combinations" and selectNpc("archivist", { combinations = "available" }).kind == "offer")
	check("dialogue_irven_takes_back_quest_7", selectNpc("archivist", { combinations = "completed" }).action == "turnin")
	check("dialogue_talia_offers_quest_8", selectNpc("talia", { paths_of_magic = "available" }).questId == "paths_of_magic" and selectNpc("talia", { paths_of_magic = "available" }).kind == "offer")
	check("dialogue_talia_takes_back_quest_8", selectNpc("talia", { paths_of_magic = "completed" }).action == "turnin")
	check("dialogue_quest7_token_is_replaced", (function(): boolean
		for _, line in selectNpc("archivist", { combinations = "available" }).lines do
			if string.find(line.t, "{capacity}", 1, true) then
				return false
			end
		end
		return true
	end)())
	for _, npcId in envoyIds do
		local active = selectNpc(npcId, { paths_of_magic = "active" })
		check("dialogue_" .. npcId .. "_has_quest_lines_when_active", active.kind == "active" and active.action == nil and #active.lines > 0 and active.lines[1].t == Dialogues.quests.paths_of_magic.talk[npcId].lines[1].t)
		check("dialogue_" .. npcId .. "_idle_without_quest", selectNpc(npcId, { paths_of_magic = "available" }).kind == "idle" and #selectNpc(npcId, {}).lines > 0)
		check("dialogue_" .. npcId .. "_idle_after_quest", selectNpc(npcId, { paths_of_magic = "done" }).kind == "idle")
	end
end

-- Quest 9 (CHAPTER1_SCRIPT): preparation before the trial, Talia
do
	local LevelsCfg = require(ReplicatedStorage.Shared.Config.Levels)
	local Dialogues = require(ReplicatedStorage.Shared.Config.Dialogues)
	local DialogueRules = require(ReplicatedStorage.Shared.DialogueRules)
	local QuestValidator = require(ReplicatedStorage.Shared.QuestValidator)

	local function newProfile(level: number): Types.Profile
		local profile = PlayerDataService.CreateDefaultProfile()
		profile.level = level
		return profile
	end
	local function turnedIn(profile: Types.Profile, questId: string)
		local record = QuestEngine.NewRecord(Quests[questId], 1)
		record.state = "turnedIn"
		record.rewardClaimed = true
		profile.quests[questId] = record
		profile.questLedger[questId] = 1
	end
	local function ready(level: number): Types.Profile
		local profile = newProfile(level)
		turnedIn(profile, "paths_of_magic")
		return profile
	end
	local function kills(profile: Types.Profile, enemyId: string, count: number)
		for i = 1, count do
			QuestEngine.RecordEvent(profile, Quests, "kill", enemyId, 1, 100 + i)
		end
	end

	local quest = Quests.novice_trial
	check("quest9_data_valid", quest ~= nil and #QuestValidator.Validate(Quests) == 0)
	check("quest9_is_talia_main_quest", quest.giver == "talia" and quest.kind == "main")
	check("quest9_requires_level9_and_quest8", quest.requires ~= nil and quest.requires.level == 9 and quest.requires.quests[1] == "paths_of_magic")

	-- Access
	check("quest9_not_offered_below_level_9", QuestEngine.Accept(ready(8), "novice_trial", quest, Quests, 90).ok == false)
	local noPrev = newProfile(9)
	check("quest9_not_offered_without_quest8", QuestEngine.Accept(noPrev, "novice_trial", quest, Quests, 90).ok == false)

	-- Reaching the level alone is not enough; the current level counts right after accepting
	local early = ready(9)
	check("quest9_accepts_at_level_9_after_quest_8", QuestEngine.Accept(early, "novice_trial", quest, Quests, 91).ok == true)
	QuestEngine.RecordLevelForQuest(early, "novice_trial", quest, 9, 91)
	check("quest9_level_progress_starts_at_current_level", early.quests.novice_trial.objectives.reach_level_10 == 9)
	QuestEngine.RecordLevel(early, Quests, 10, 92)
	check("quest9_level_10_alone_does_not_complete", early.quests.novice_trial.state == "active" and early.quests.novice_trial.objectives.reach_level_10 == 10)

	-- Kills alone are not enough either; the wrong enemy counts for nothing
	local profile = ready(9)
	QuestEngine.Accept(profile, "novice_trial", quest, Quests, 93)
	QuestEngine.RecordLevelForQuest(profile, "novice_trial", quest, 9, 93)
	kills(profile, "training_dummy", 5)
	kills(profile, "cindermote", 2)
	check("quest9_wrong_enemies_do_not_count", profile.quests.novice_trial.objectives.kill_shadows == 0 and profile.quests.novice_trial.objectives.kill_defiled == 0)
	kills(profile, "shadow", 5)
	kills(profile, "defiled", 3)
	kills(profile, "breacher", 3)
	check("quest9_all_kills_without_level_10_stay_active", profile.quests.novice_trial.state == "active" and profile.quests.novice_trial.objectives.kill_breachers == 3)
	QuestEngine.RecordLevel(profile, Quests, 10, 94)
	check("quest9_completes_with_kills_and_level_10", profile.quests.novice_trial.state == "completed")

	-- Reward: admission flag and a little XP, nothing permanent
	local turn = QuestEngine.TurnIn(profile, "novice_trial", quest, 95)
	local xpOk, moduleGiven = false, false
	for _, reward in turn.rewards or {} do
		if reward.kind == "xp" and reward.amount == 50 then
			xpOk = true
		end
		if reward.kind == "module" then
			moduleGiven = true
		end
	end
	check("quest9_turn_in_gives_admission_flag_and_xp_only", turn.ok == true and xpOk and not moduleGiven and profile.flags.novice_trial_done == true)
	check("quest9_reward_only_once", QuestEngine.TurnIn(profile, "novice_trial", quest, 96).ok == false)

	-- Balance: the required kills alone give the 100 XP that level 9 -> 10 costs
	local killXp = 0
	for _, objective in quest.objectives do
		if objective.kind == "kill" then
			killXp += Enemies[objective.targetId].xpReward * objective.count
		end
	end
	check("quest9_kill_xp_covers_one_level", killXp >= LevelsCfg.xpPerLevel)
	local neutral = true
	for _, objective in quest.objectives do
		if string.sub(objective.targetId, 1, 5) == "elem_" or objective.targetId == "cindermote" then
			neutral = false
		end
	end
	check("quest9_objectives_are_neutral", neutral)

	-- Dialogue
	local function selectTalia(map: { [string]: string })
		return DialogueRules.Select("talia", function(questId: string): string
			return map[questId] or "locked"
		end, Quests, Dialogues.quests, Dialogues.idle, { capacity = "4" })
	end
	check("dialogue_talia_offers_quest_9", selectTalia({ novice_trial = "available" }).questId == "novice_trial" and selectTalia({ novice_trial = "available" }).kind == "offer")
	check("dialogue_talia_quest_9_active_text", selectTalia({ novice_trial = "active" }).kind == "active" and #selectTalia({ novice_trial = "active" }).lines > 0)
	check("dialogue_talia_takes_back_quest_9", selectTalia({ novice_trial = "completed" }).action == "turnin")
end

do
	local okRegistry, Registry = pcall(function()
		return require(script.Parent.Services.Registry)
	end)
	check("registry_loads", okRegistry == true)
	if okRegistry then
		for _, service in Registry.Ordered do
			local serviceName = tostring(service.Name)
			check("service_has_init_" .. serviceName, typeof(service.Init) == "function")
			check("service_has_start_" .. serviceName, typeof(service.Start) == "function")
			check("service_has_on_player_ready_" .. serviceName, typeof(service.OnPlayerReady) == "function")
		end
	end
end

do
	local UiVisibility = require(game:GetService("ReplicatedStorage").Shared.Config.UiVisibility)
	local QuestsCfg = require(game:GetService("ReplicatedStorage").Shared.Config.Quests)
	check("ui_distances_match_spec", UiVisibility.distances.npc == 20 and UiVisibility.distances.building == 35 and UiVisibility.distances.marker == 50 and UiVisibility.promptDistance == 10)
	check("ui_alpha_full_inside", UiVisibility.Alpha(5, 20) == 1)
	check("ui_alpha_zero_at_max", UiVisibility.Alpha(20, 20) == 0 and UiVisibility.Alpha(99, 20) == 0)
	local mid = UiVisibility.Alpha(20 - UiVisibility.fadeWidth / 2, 20)
	check("ui_alpha_fades_smoothly", mid > 0.45 and mid < 0.55)
	check("ui_emphasis_extends_distance", UiVisibility.MaxDistance("npc", true) > UiVisibility.MaxDistance("npc", false))
	check("ui_unknown_kind_falls_back", UiVisibility.MaxDistance("weird") == UiVisibility.distances.building)
	check("ui_emphasis_wins_priority", UiVisibility.Priority("building", true) > UiVisibility.Priority("marker", false))
	local hidden = UiVisibility.ResolveOverlaps({
		{ id = "a", priority = 1, distance = 5, x = 100, y = 100, w = 100, h = 30 },
		{ id = "b", priority = 2, distance = 15, x = 110, y = 110, w = 100, h = 30 },
		{ id = "c", priority = 1, distance = 8, x = 600, y = 100, w = 100, h = 30 },
	})
	check("ui_overlap_hides_lower_priority", hidden.a == true and hidden.b == nil and hidden.c == nil)
	local tie = UiVisibility.ResolveOverlaps({
		{ id = "far", priority = 1, distance = 20, x = 0, y = 0, w = 50, h = 20 },
		{ id = "near", priority = 1, distance = 3, x = 10, y = 0, w = 50, h = 20 },
	})
	check("ui_overlap_tie_keeps_nearest", tie.far == true and tie.near == nil)
	local npcs = UiVisibility.EmphasizedNpcs({
		awakened = { state = "active", objectives = { talk_talia = 0 } },
	}, QuestsCfg :: any)
	check("ui_emphasis_active_talk_target", npcs.talia == true)
	local done = UiVisibility.EmphasizedNpcs({
		awakened = { state = "active", objectives = { talk_talia = 1 } },
	}, QuestsCfg :: any)
	check("ui_emphasis_skips_finished_talk", done.talia == nil)
	check("ui_emphasis_empty_without_quests", next(UiVisibility.EmphasizedNpcs({}, QuestsCfg :: any)) == nil)
	local Npcs = require(game:GetService("ReplicatedStorage").Shared.Config.Npcs)
	check("ui_tower_panel_distance_sane", UiVisibility.towerPanelDistance > UiVisibility.promptDistance and UiVisibility.towerPanelDistance <= 100)
	check("ui_npc_prompt_distance_is_config", Npcs.interactDistance == UiVisibility.promptDistance)
end

do
	local Places = require(game:GetService("ReplicatedStorage").Shared.Config.Places)
	local RefugeCfg = require(game:GetService("ReplicatedStorage").Shared.Config.Refuge)
	local function at(localPos: Vector3): string?
		local place = Places.Find(RefugeCfg.ToWorld(localPos))
		return if place then place.id else nil
	end
	check("places_refuge_inside_walls", at(Vector3.new(0, 3, 70)) == "refuge")
	check("places_plaza_beats_refuge", at(Vector3.new(0, 3, 0)) == "central_plaza")
	check("places_training_courtyard", at(RefugeCfg.training.center + Vector3.new(0, 3, 0)) == "refuge_training")
	check("places_forest_road_outside", at(Vector3.new(0, 3, 200)) == "forest_road")
	check("places_ruined_tower", at(Vector3.new(0, 3, -380)) == "ruined_tower")
	check("places_open_ground_is_nil", Places.Find(Vector3.new(5000, 0, 5000)) == nil)
	check("places_sanctum_spawn", (Places.Find(Vector3.new(0, 3.5, 24)) :: any).id == "sanctum")
	for id, place in Places.defs do
		check("places_valid_" .. id, place.id == id and place.minX < place.maxX and place.minZ < place.maxZ and place.title ~= "")
	end
end

do
	local HotbarCfg = require(game:GetService("ReplicatedStorage").Shared.Config.Hotbar)
	local slots = HotbarCfg.slots
	check("hotbar_two_spell_slots_in_order", #slots == 3 and slots[1].index == 1 and slots[2].index == 2 and slots[3].index == 3)
	local questDone = { fire_guardian_done = true }
	check("hotbar_slot1_always_open", HotbarCfg.LockedText(slots[1], {}, false, false) == nil)
	check("hotbar_slot2_locked_without_quest", HotbarCfg.LockedText(slots[2], {}, false, false) ~= nil)
	check("hotbar_slot2_locked_without_flags", HotbarCfg.LockedText(slots[2], nil, false, false) ~= nil)
	check("hotbar_slot2_open_after_quest5", HotbarCfg.LockedText(slots[2], questDone, false, false) == nil)
	check("hotbar_slot2_open_with_trial_spell", HotbarCfg.LockedText(slots[2], {}, false, true) == nil)
	check("hotbar_dev_unlocks_slot2", HotbarCfg.LockedText(slots[2], {}, true, false) == nil)
	check("hotbar_reserved_slot_always_locked", HotbarCfg.LockedText({ index = 9, spellSlot = nil, key = nil, keyText = "", lockedText = "Скоро" }, questDone, true, true) == "Скоро")
	check("hotbar_spell_keys_q_e", (HotbarCfg.SlotForKey(Enum.KeyCode.Q) :: any).index == 1 and (HotbarCfg.SlotForKey(Enum.KeyCode.E) :: any).index == 2 and HotbarCfg.SlotForKey(Enum.KeyCode.One) == nil)
	check("hotbar_staff_keys_one_and_z", HotbarCfg.IsStaffKey(Enum.KeyCode.One) and HotbarCfg.IsStaffKey(Enum.KeyCode.Z) and not HotbarCfg.IsStaffKey(Enum.KeyCode.Q))
	check("hotbar_cooldown_ratio", HotbarCfg.CooldownRatio(5, 10) == 0.5 and HotbarCfg.CooldownRatio(0, 10) == 0 and HotbarCfg.CooldownRatio(12, 10) == 1 and HotbarCfg.CooldownRatio(3, 0) == 0)
	check("hotbar_spell_slots_exist_in_loadout", slots[1].spellSlot == "primary" and slots[2].spellSlot == "defense")
	check("hotbar_stowed_error_text", HotbarCfg.errorTexts.staff_stowed ~= nil)
	check("hotbar_known_error_texts", HotbarCfg.errorTexts.no_staff ~= nil and HotbarCfg.errorTexts.on_cooldown ~= nil)
end

do
	local SlotAccess = require(game:GetService("ReplicatedStorage").Shared.SlotAccess)
	local LevelsForSlots = require(game:GetService("ReplicatedStorage").Shared.Config.Levels)
	local QuestsCfg = require(game:GetService("ReplicatedStorage").Shared.Config.Quests)
	check("slotaccess_primary_always_open", SlotAccess.IsUnlocked({}, "primary", false) and SlotAccess.IsUnlocked(nil, "primary", false))
	check("slotaccess_defense_closed_by_default", not SlotAccess.IsUnlocked({}, "defense", false) and not SlotAccess.IsUnlocked(nil, "defense", false))
	check("slotaccess_defense_ignores_other_flags", not SlotAccess.IsUnlocked({ awakened_done = true }, "defense", false))
	check("slotaccess_defense_open_after_quest5", SlotAccess.IsUnlocked({ fire_guardian_done = true }, "defense", false))
	check("slotaccess_dev_unlocks_known_slots", SlotAccess.IsUnlocked({}, "defense", true))
	check("slotaccess_unknown_slot_closed", not SlotAccess.IsUnlocked({}, "utility", true) and not SlotAccess.IsUnlocked({}, "bogus", false))
	-- The flag must really be set by quest 5's reward, otherwise nobody could ever open slot E.
	local grantsFlag = false
	local fireGuardian = (QuestsCfg :: any).fire_guardian or ((QuestsCfg :: any).defs and (QuestsCfg :: any).defs.fire_guardian)
	if fireGuardian then
		for _, reward in fireGuardian.rewards do
			if reward.kind == "flag" and reward.id == SlotAccess.UnlockFlags.defense then
				grantsFlag = true
			end
		end
	end
	check("slotaccess_quest5_reward_sets_flag", grantsFlag)
	check("slotaccess_equip_defense_needs_quest_not_level", not SlotAccess.CanEquipLoadoutSlot({}, "defense", 30, 5, false) and not SlotAccess.CanEquipLoadoutSlot(nil, "defense", 30, 5, false))
	check("slotaccess_equip_defense_ignores_other_flags", not SlotAccess.CanEquipLoadoutSlot({ awakened_done = true, paths_of_magic_done = true }, "defense", 30, 5, false))
	check("slotaccess_equip_defense_open_after_quest5", SlotAccess.CanEquipLoadoutSlot({ fire_guardian_done = true }, "defense", 5, 5, false))
	check("slotaccess_equip_defense_dev_unlock", SlotAccess.CanEquipLoadoutSlot({}, "defense", 1, 5, true))
	check("slotaccess_equip_core_keeps_level_rule", SlotAccess.CanEquipLoadoutSlot({}, "core", 1, 1, false) and not SlotAccess.CanEquipLoadoutSlot({}, "core", 0, 1, false))
	check("slotaccess_equip_other_slots_keep_level_rule", SlotAccess.CanEquipLoadoutSlot({}, "offense", 1, 1, false) and not SlotAccess.CanEquipLoadoutSlot({}, "utility", 11, 12, false) and SlotAccess.CanEquipLoadoutSlot({}, "utility", 12, 12, false) and not SlotAccess.CanEquipLoadoutSlot({}, "signature", 17, 18, false))
	check("slotaccess_equip_matches_levels_config_for_defense_slot", (function(): boolean
		for _, entry in LevelsForSlots.slots do
			if entry.slot == "defense" then
				return SlotAccess.CanEquipLoadoutSlot({ fire_guardian_done = true }, "defense", entry.level, entry.level, false)
			end
		end
		return false
	end)())
end

-- Phase 3: Orders config, OrderRules, schema v8 reconcile, CharacterData.GetOrderId
do
	local Orders = require(ReplicatedStorage.Shared.Config.Orders)
	local OrderRules = require(ReplicatedStorage.Shared.OrderRules)
	local CharacterData = require(ReplicatedStorage.Shared.CharacterData)
	local PlayerDataService = require(script.Parent.Services.PlayerDataService)

	check("orders_has_three_release_orders", #Orders.List == 3 and Orders.ById.red ~= nil and Orders.ById.white ~= nil and Orders.ById.brown ~= nil)
	check("orders_each_has_valid_element_module", (function(): boolean
		for _, id in Orders.List do
			local def = Orders.ById[id]
			if not def or not def.elementModule or ModuleRegistry.Get(def.elementModule) == nil then
				return false
			end
		end
		return true
	end)())

	local pLow = PlayerDataService.CreateDefaultProfile()
	pLow.level = 9
	local okLow, errLow = OrderRules.CanChoose(pLow, "red")
	check("order_rules_blocks_below_level_10", not okLow and errLow == "level_too_low")

	local pReady = PlayerDataService.CreateDefaultProfile()
	pReady.level = 10
	local okBad, errBad = OrderRules.CanChoose(pReady, "purple")
	check("order_rules_rejects_unknown_order", not okBad and errBad == "bad_order")

	local okRedNoQ10, errRedNoQ10 = OrderRules.CanChoose(pReady, "red")
	check("order_rules_blocks_without_quest10", not okRedNoQ10 and errRedNoQ10 == "requirements_not_met")

	pReady.flags.rift_commander_done = true
	local okRedNoQ11, errRedNoQ11 = OrderRules.CanChoose(pReady, "red")
	check("order_rules_blocks_without_active_quest11", not okRedNoQ11 and errRedNoQ11 == "not_active")

	pReady.quests.order_choice = {
		questId = "order_choice",
		state = "active",
		objectives = { choose_order = 0 },
		rewardClaimed = false,
		startedAt = 1,
	}
	local okRed, errRed = OrderRules.CanChoose(pReady, "red")
	check("order_rules_allows_during_quest11", okRed and errRed == nil)

	pReady.orderId = "red"
	check("character_data_get_order_id", CharacterData.GetOrderId(pReady) == "red" and CharacterData.GetOrderId(nil) == nil)
	local okSecond, errSecond = OrderRules.CanChoose(pReady, "white")
	check("order_rules_blocks_second_order", not okSecond and errSecond == "already_in_order")

	-- Schema v7 profile reconciles cleanly to v8 with orderId = nil, and v8 preserves valid orderId
	local v7 = PlayerDataService.CreateDefaultProfile()
	v7.schemaVersion = 7
	local recV7 = PlayerDataService.ReconcileProfile(v7)
	check("reconcile_v7_to_v8_succeeds", recV7 ~= nil and recV7.schemaVersion == 8 and recV7.orderId == nil)

	local v8 = PlayerDataService.CreateDefaultProfile()
	v8.orderId = "white"
	local recV8 = PlayerDataService.ReconcileProfile(v8)
	check("reconcile_v8_preserves_order_id", recV8 ~= nil and recV8.orderId == "white")

	local v8Bad = PlayerDataService.CreateDefaultProfile()
	v8Bad.orderId = "bogus"
	local recV8Bad = PlayerDataService.ReconcileProfile(v8Bad)
	check("reconcile_v8_drops_invalid_order_id", recV8Bad ~= nil and recV8Bad.orderId == nil)

	-- Order-locked gating in ModuleRegistry.IsUsableInProfile
	local gated = PlayerDataService.CreateDefaultProfile()
	gated.level = 15
	gated.unlockedModules.elem_stone = true
	gated.modules.elements.stone = true
	check("order_module_blocked_without_order", not ModuleRegistry.IsUsableInProfile(gated, "elem_stone", true))
	gated.orderId = "red"
	check("order_module_blocked_for_wrong_order", not ModuleRegistry.IsUsableInProfile(gated, "elem_stone", true))
	gated.orderId = "brown"
	check("order_module_usable_for_matching_order", ModuleRegistry.IsUsableInProfile(gated, "elem_stone", true))
end

-- Quests 10 and 11 (CHAPTER1_SCRIPT): Rift Commander & Order Choice
do
	local QuestsCfg = require(ReplicatedStorage.Shared.Config.Quests)
	local Dialogues = require(ReplicatedStorage.Shared.Config.Dialogues)
	local DialogueRules = require(ReplicatedStorage.Shared.DialogueRules)
	local QuestValidator = require(ReplicatedStorage.Shared.QuestValidator)
	local QuestEngine = require(ReplicatedStorage.Shared.QuestEngine)
	local Encounters = require(ReplicatedStorage.Shared.Config.Encounters)
	local Enemies = require(ReplicatedStorage.Shared.Config.Enemies)
	local PlayerDataService = require(script.Parent.Services.PlayerDataService)

	check("quest10_11_data_valid", #QuestValidator.Validate(QuestsCfg) == 0)
	check("quest10_encounter_and_boss_exist", Encounters.defs.rift_commander ~= nil and Enemies.rift_commander ~= nil and Enemies.rift_commander.boss == true)

	local function makeProfile(level: number)
		local p = PlayerDataService.CreateDefaultProfile()
		p.level = level
		return p
	end
	local function markDone(p, qid: string)
		local rec = QuestEngine.NewRecord(QuestsCfg[qid], 1)
		rec.state = "turnedIn"
		rec.rewardClaimed = true
		p.quests[qid] = rec
		p.questLedger[qid] = 1
	end

	local p10 = makeProfile(10)
	markDone(p10, "novice_trial")
	check("quest10_accepts_at_level_10", QuestEngine.Accept(p10, "rift_commander", QuestsCfg.rift_commander, QuestsCfg, 10).ok == true)
	QuestEngine.RecordEvent(p10, QuestsCfg, "defeatBoss", "rift_commander", 1, 11)
	check("quest10_completes_on_boss_defeat", p10.quests.rift_commander.state == "completed")
	local t10 = QuestEngine.TurnIn(p10, "rift_commander", QuestsCfg.rift_commander, 12)
	check("quest10_turnin_sets_flag", t10.ok == true and p10.flags.rift_commander_done == true)

	check("quest11_accepts_after_quest10", QuestEngine.Accept(p10, "order_choice", QuestsCfg.order_choice, QuestsCfg, 13).ok == true)
	QuestEngine.RecordEvent(p10, QuestsCfg, "chooseOrder", "white", 1, 14)
	check("quest11_completes_on_choose_order", p10.quests.order_choice.state == "completed")
	local t11 = QuestEngine.TurnIn(p10, "order_choice", QuestsCfg.order_choice, 15)
	check("quest11_turnin_sets_flag", t11.ok == true and p10.flags.order_choice_done == true)

	local function statusMap(map: { [string]: string }): (string) -> string
		return function(questId: string): string
			return map[questId] or "locked"
		end
	end
	local dlg10 = DialogueRules.Select("talia", statusMap({ rift_commander = "available" }), QuestsCfg, Dialogues.quests, Dialogues.idle, {})
	local dlg11 = DialogueRules.Select("talia", statusMap({ order_choice = "available" }), QuestsCfg, Dialogues.quests, Dialogues.idle, {})
	check("quest10_dialogue_offer", dlg10.questId == "rift_commander" and dlg10.kind == "offer")
	check("quest11_dialogue_offer", dlg11.questId == "order_choice" and dlg11.kind == "offer")
end

-- Phase 3: Signature Order modules (Ignite, Gust, Fortify)
do
	local Orders = require(ReplicatedStorage.Shared.Config.Orders)
	local PlayerDataService = require(script.Parent.Services.PlayerDataService)

	for _, orderId in Orders.List do
		local def = Orders.ById[orderId]
		local hasOrderMod = def.orderModules ~= nil and #def.orderModules > 0
		check("order_" .. orderId .. "_has_order_modules", hasOrderMod)
		if hasOrderMod then
			for _, modId in def.orderModules do
				local entry = ModuleRegistry.Get(modId)
				check("order_mod_" .. modId .. "_registered", entry ~= nil and entry.orderId == orderId)
			end
		end
	end

	-- Compilation & stat bonuses
	local baseProj = SpellCompiler.Compile({ delivery = "mod_projectile", augments = {} })
	local igniteProj = SpellCompiler.Compile({ delivery = "mod_projectile", augments = { "mod_ignite" } })
	check("order_mod_ignite_adds_damage", baseProj.ok and igniteProj.ok and igniteProj.spell and baseProj.spell and igniteProj.spell.damage > baseProj.spell.damage)

	local gustProj = SpellCompiler.Compile({ delivery = "mod_projectile", augments = { "mod_gust" } })
	check("order_mod_gust_adds_speed_and_range", gustProj.ok and gustProj.spell and baseProj.spell and gustProj.spell.projectileSpeed > baseProj.spell.projectileSpeed and gustProj.spell.range > baseProj.spell.range)

	local baseWard = SpellCompiler.Compile({ delivery = "mod_ward", augments = {} })
	local fortifyWard = SpellCompiler.Compile({ delivery = "mod_ward", augments = { "mod_fortify" } })
	check("order_mod_fortify_buffs_ward", baseWard.ok and fortifyWard.ok and fortifyWard.spell and baseWard.spell and (fortifyWard.spell.shield or 0) > (baseWard.spell.shield or 0))

	-- Order-locked gating for signature modules
	local p = PlayerDataService.CreateDefaultProfile()
	p.level = 10
	p.unlockedModules.mod_ignite = true
	p.modules.augments.ignite = true
	check("order_mod_ignite_blocked_for_white", not ModuleRegistry.IsUsableInProfile(p, "mod_ignite", true))
	p.orderId = "red"
	check("order_mod_ignite_usable_for_red", ModuleRegistry.IsUsableInProfile(p, "mod_ignite", true))

	-- Envoy NPC mapping (Order choice goes through the 3 NPCs, not a menu)
	check("order_envoy_kai_is_red", Orders.GetByEnvoyId("kai_ember") ~= nil and Orders.GetByEnvoyId("kai_ember").id == "red")
	check("order_envoy_laris_is_white", Orders.GetByEnvoyId("laris_veil") ~= nil and Orders.GetByEnvoyId("laris_veil").id == "white")
	check("order_envoy_orm_is_brown", Orders.GetByEnvoyId("orm_dolmen") ~= nil and Orders.GetByEnvoyId("orm_dolmen").id == "brown")
	check("order_envoy_unknown_is_nil", Orders.GetByEnvoyId("talia") == nil)
end

-- Chapter 1 Finale: Minimal Cutscene Engine
do
	local Cutscenes = require(ReplicatedStorage.Shared.Config.Cutscenes)
	local Net = require(ReplicatedStorage.Shared.Net)

	check("cutscene_net_play_defined", Net.Get("CutscenePlay") ~= nil and Net.Get("CutscenePlay").direction == "ServerToClient")
	check("cutscene_net_done_defined", Net.Get("CutsceneDone") ~= nil and Net.Get("CutsceneDone").direction == "ClientToServer")

	local requiredIds = { "awakening_fall", "refuge_assault_intro", "order_envoys_approach" }
	for _, id in requiredIds do
		local def = Cutscenes.Get(id)
		check("cutscene_" .. id .. "_exists", def ~= nil)
		if def then
			local validShots = #def.shots > 0
			for _, shot in def.shots do
				if shot.duration <= 0 then
					validShots = false
				end
			end
			check("cutscene_" .. id .. "_valid_shots", validShots and Cutscenes.TotalDuration(id) > 0)
		end
	end
	check("cutscene_flag_for", Cutscenes.FlagFor("refuge_assault_intro") == "cutscene_refuge_assault_intro_seen")
end

-- Chapter 1 Finale: Private Refuge Siege Phase 1
do
	local RefugeSiege = require(ReplicatedStorage.Shared.Config.RefugeSiege)
	local Enemies = require(ReplicatedStorage.Shared.Config.Enemies)
	local Net = require(ReplicatedStorage.Shared.Net)
	local RefugeSiegeService = require(script.Parent.Services.RefugeSiegeService)

	check("siege_net_state_defined", Net.Get("SiegeState") ~= nil and Net.Get("SiegeState").direction == "ServerToClient")
	check("siege_service_methods", typeof(RefugeSiegeService.OnPlayerReady) == "function" and typeof(RefugeSiegeService.StartSiege) == "function" and typeof(RefugeSiegeService.EndSiege) == "function")
	check("siege_phase1_has_waves", #RefugeSiege.PHASE1_WAVES == 3)

	local allWavesValid = true
	for _, wave in RefugeSiege.PHASE1_WAVES do
		if #wave.enemies == 0 or #wave.enemies ~= #wave.offsets then
			allWavesValid = false
			break
		end
		for _, enemyId in wave.enemies do
			if not Enemies[enemyId] then
				allWavesValid = false
				break
			end
		end
	end
	check("siege_phase1_waves_valid", allWavesValid)
	check("siege_boss_malkazar_named", Enemies.rift_commander ~= nil and string.find(Enemies.rift_commander.name, "Мал'Казар") ~= nil)
	check("siege_boss_config_valid", RefugeSiege.BOSS_ID == "rift_commander" and RefugeSiege.BOSS_CIRCLE_DAMAGE > 0 and RefugeSiege.BOSS_LINE_DAMAGE > 0)
	check("combat_set_target_invuln_exists", typeof(CombatService.SetTargetInvulnerable) == "function")
end

-- Chapter 1 Finale: Level 9 warning-sign dialogues (idleByFlag)
do
	local DialogueRules = require(ReplicatedStorage.Shared.DialogueRules)
	local Dialogues = require(ReplicatedStorage.Shared.Config.Dialogues)
	local QuestsCfg = require(ReplicatedStorage.Shared.Config.Quests)

	local function noQuests(_questId: string): string
		return "locked"
	end

	local baseMiro = DialogueRules.Select("miro", noQuests, QuestsCfg, Dialogues.quests, Dialogues.idle, {}, {}, Dialogues.idleByFlag)
	check("lv9_warning_off_before_flag", baseMiro.kind == "idle" and baseMiro.lines[1].t == Dialogues.idle.miro.lines[1].t)

	local warnFlags = { paths_of_magic_done = true }
	for _, npcId in { "talia", "archivist", "miro", "kai_ember", "laris_veil", "orm_dolmen" } do
		local sel = DialogueRules.Select(npcId, noQuests, QuestsCfg, Dialogues.quests, Dialogues.idle, {}, warnFlags, Dialogues.idleByFlag)
		check("lv9_warning_on_" .. npcId, sel.kind == "idle" and sel.lines[1].t ~= Dialogues.idle[npcId].lines[1].t)
	end

	local afterSiegeFlags = { paths_of_magic_done = true, rift_commander_done = true }
	local postMiro = DialogueRules.Select("miro", noQuests, QuestsCfg, Dialogues.quests, Dialogues.idle, {}, afterSiegeFlags, Dialogues.idleByFlag)
	check("lv9_warning_off_after_siege", postMiro.kind == "idle" and postMiro.lines[1].t == Dialogues.idle.miro.lines[1].t)
end

-- Chapter 1 Finale: Memory Shard relic + Robux Spell Slot 3
do
	local Relics = require(ReplicatedStorage.Shared.Config.Relics)
	local Shop = require(ReplicatedStorage.Shared.Config.Shop)
	local SlotAccess = require(ReplicatedStorage.Shared.SlotAccess)
	local HotbarCfg = require(ReplicatedStorage.Shared.Config.Hotbar)
	local StavesCfg = require(ReplicatedStorage.Shared.Config.Staves)
	local StaffData = require(ReplicatedStorage.Shared.StaffData)
	local Net = require(ReplicatedStorage.Shared.Net)
	local ShopService = require(script.Parent.Services.ShopService)
	local PlayerDataService = require(script.Parent.Services.PlayerDataService)
	local ModuleService = require(script.Parent.Services.ModuleService)

	check("relic_memory_shard_defined", Relics.ById.memory_shard ~= nil and Relics.ById.memory_shard.flag == "fire_guardian_done")
	check("relic_owned_empty_before_quest5", #Relics.Owned({}) == 0 and #Relics.Owned(nil) == 0)
	local owned = Relics.Owned({ fire_guardian_done = true })
	check("relic_owned_after_quest5", #owned == 1 and owned[1].id == "memory_shard")

	check("slot3_locked_by_default", not SlotAccess.IsUnlocked({}, "slot3", false))
	check("slot3_open_with_paid_flag", SlotAccess.IsUnlocked({ paid_slot_3 = true }, "slot3", false))
	check("slot3_hotbar_defined_r", #HotbarCfg.slots >= 3 and HotbarCfg.slots[3].spellSlot == "slot3" and HotbarCfg.slots[3].key == Enum.KeyCode.R)
	check("hotbar_slot3_locked_without_flag", HotbarCfg.LockedText(HotbarCfg.slots[3], {}, false, false) ~= nil)
	check("hotbar_slot3_open_with_flag", HotbarCfg.LockedText(HotbarCfg.slots[3], { paid_slot_3 = true }, false, false) == nil)
	check("slot3_staff_default_valid", StavesCfg.slotDefaults.slot3 ~= nil and StaffData.CapacityForSlot("slot3") == 4)

	check("shop_net_buy_slot3_defined", Net.Get("RequestBuySlot3") ~= nil and Net.Get("RequestBuySlot3").direction == "ClientToServer")
	check("shop_flag_matches_slotaccess", Shop.Slot3Flag == SlotAccess.UnlockFlags.slot3)
	check("shop_service_methods", typeof(ShopService.OnPlayerReady) == "function" and typeof(ShopService.RequestSlot3Purchase) == "function")
	check("shop_never_free_on_live", not ShopService.CanGrantFreeInEnv(false, 0) and ShopService.CanGrantFreeInEnv(true, 0) and not ShopService.CanGrantFreeInEnv(true, 12345))

	local p3 = PlayerDataService.CreateDefaultProfile()
	p3.flags.paid_slot_3 = true
	local built3, err3 = ModuleService.ValidateAndBuildSequenceRecipe(p3, "slot3", { "mod_projectile" }, function(id)
		return id == "mod_projectile"
	end, function(id)
		return id == "mod_projectile"
	end)
	check("slot3_sequence_builds_when_paid", built3 ~= nil and err3 == nil)
end

-- Chapter 1: Clean Neutral Start (Ember unlocked via Red Order Lv 10, starter = mod_projectile only)
do
	local PlayerDataService = require(script.Parent.Services.PlayerDataService)
	local ModuleService = require(script.Parent.Services.ModuleService)

	local fresh = PlayerDataService.CreateDefaultProfile()
	check("neutral_start_only_projectile", fresh.unlockedModules.mod_projectile == true and fresh.unlockedModules.elem_ember ~= true)

	local neutralRecipe, neutralErr = ModuleService.ValidateAndBuildSequenceRecipe(fresh, "primary", { "mod_projectile" }, function(id)
		return id == "mod_projectile"
	end, function(id)
		return id == "mod_projectile"
	end)
	check("neutral_spell_compiles_without_element", neutralRecipe ~= nil and neutralErr == nil and neutralRecipe.element == nil)

	fresh.unlockedModules.elem_ember = true
	fresh.modules.elements.ember = true
	fresh.level = 9
	check("neutral_ember_blocked_lv9_no_order", not ModuleRegistry.IsUsableInProfile(fresh, "ember", true))
	fresh.level = 10
	check("neutral_ember_blocked_lv10_no_order", not ModuleRegistry.IsUsableInProfile(fresh, "ember", true))
	fresh.orderId = "red"
	check("neutral_ember_usable_lv10_red_order", ModuleRegistry.IsUsableInProfile(fresh, "ember", true))
end

-- Stage B: Stylized 3D Builders for NPCs, Enemies, Bosses, and Refuge Architecture
do
	local CharacterModelBuilder = require(script.Parent.Internal.CharacterModelBuilder)
	local RefugeModelBuilder = require(script.Parent.Internal.RefugeModelBuilder)

	local tempFolder = Instance.new("Folder")
	tempFolder.Name = "__SelfTestStageB"
	for _, npcId in { "talia", "archivist", "miro", "kai_ember", "laris_veil", "orm_dolmen" } do
		local model, body, head = CharacterModelBuilder.BuildNpcModel(npcId, npcId, "Test", CFrame.new(0, 0, 0), tempFolder)
		local rigKind = model:GetAttribute("AnimatedRig")
		local validCustomRig = rigKind == "npc" and model:FindFirstChild("RigHead") ~= nil and model:FindFirstChild("RigTorso") ~= nil
		local validR15Rig = rigKind == "r15_npc" and model:FindFirstChildOfClass("Humanoid") ~= nil and (model:FindFirstChild("UpperTorso", true) ~= nil or model:FindFirstChild("NpcRoot") ~= nil)
		local validImportedOverride = rigKind == "static_npc" and model:FindFirstChild("NpcRoot") ~= nil
		check(
			"stage_b_npc_model_" .. npcId,
			model.PrimaryPart == body
				and head:IsA("BasePart")
				and body:IsA("BasePart")
				and (validCustomRig or validR15Rig or validImportedOverride)
		)
	end
	tempFolder:Destroy()

	for _, enemyId in { "shadow", "defiled", "breacher", "cindermote", "rift_commander", "training_dummy" } do
		local eModel = CharacterModelBuilder.BuildEnemyModel(enemyId, "Test_" .. enemyId, Vector3.new(0, 2000, 0))
		check("stage_b_enemy_model_" .. enemyId, eModel.PrimaryPart ~= nil and eModel:FindFirstChild("Body", true) ~= nil)
		eModel:Destroy()
	end

	check("stage_b_refuge_builders_exist", typeof(RefugeModelBuilder.BuildGateArchComplex) == "function" and typeof(RefugeModelBuilder.BuildAwakeningHouse) == "function" and typeof(RefugeModelBuilder.BuildArcaneArchive) == "function" and typeof(RefugeModelBuilder.BuildRuinedTower) == "function")

	-- Stage B+ custom imported asset normalization (Talya_R15 / starter_magic_staff multi-part meshes without PrimaryPart)
	local StaffServiceModule = require(script.Parent.Services.StaffService)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")

	local mockStaff = Instance.new("Model")
	mockStaff.Name = "starter_magic_staff"
	local sShaft = Instance.new("Part")
	sShaft.Name = "shaft"
	sShaft.Size = Vector3.new(0.3, 4.5, 0.3)
	sShaft.Anchored = true
	sShaft.Parent = mockStaff
	local sGrip = Instance.new("Part")
	sGrip.Name = "leather_grip"
	sGrip.Size = Vector3.new(0.35, 1.0, 0.35)
	sGrip.Position = Vector3.new(0, -0.4, 0)
	sGrip.Anchored = true
	sGrip.Parent = mockStaff
	local sCrystal = Instance.new("Part")
	sCrystal.Name = "crystal"
	sCrystal.Size = Vector3.new(0.5, 0.9, 0.5)
	sCrystal.Position = Vector3.new(0, 2.7, 0)
	sCrystal.Anchored = true
	sCrystal.Parent = mockStaff

	local preparedStaff = StaffServiceModule.PrepareCustomModel(mockStaff, "starter_staff")
	local crystalClone = if preparedStaff then preparedStaff:FindFirstChild("crystal") else nil
	local hasWeld = if crystalClone then crystalClone:FindFirstChildOfClass("WeldConstraint") ~= nil else false
	local hasLight = if crystalClone then crystalClone:FindFirstChildOfClass("PointLight") ~= nil else false
	check(
		"stage_b_custom_staff_prep",
		preparedStaff ~= nil
			and preparedStaff.PrimaryPart ~= nil
			and preparedStaff.PrimaryPart.Name == "leather_grip"
			and hasWeld
			and hasLight
	)
	if preparedStaff then
		preparedStaff:Destroy()
	end
	mockStaff:Destroy()

	local assetsFolder = ReplicatedStorage:FindFirstChild("Assets")
	local createdAssets = false
	if not assetsFolder then
		assetsFolder = Instance.new("Folder")
		assetsFolder.Name = "Assets"
		assetsFolder.Parent = ReplicatedStorage
		createdAssets = true
	end
	local modelsFolder = assetsFolder:FindFirstChild("Models")
	local createdModels = false
	if not modelsFolder then
		modelsFolder = Instance.new("Folder")
		modelsFolder.Name = "Models"
		modelsFolder.Parent = assetsFolder
		createdModels = true
	end
	local npcsFolder = modelsFolder:FindFirstChild("Npcs")
	local createdNpcs = false
	if not npcsFolder then
		npcsFolder = Instance.new("Folder")
		npcsFolder.Name = "Npcs"
		npcsFolder.Parent = modelsFolder
		createdNpcs = true
	end

	local hadTalyaTemplate = npcsFolder:FindFirstChild("talia") ~= nil
		or npcsFolder:FindFirstChild("talya") ~= nil
		or npcsFolder:FindFirstChild("Talya") ~= nil
		or npcsFolder:FindFirstChild("Talya_R15") ~= nil
		or npcsFolder:FindFirstChild("Talia_R15") ~= nil
	if not hadTalyaTemplate then
		local mockNpc = Instance.new("Model")
		mockNpc.Name = "Talya_R15"
		local tBody = Instance.new("Part")
		tBody.Name = "Talya_UpperTorso"
		tBody.Size = Vector3.new(2, 2, 1)
		tBody.Position = Vector3.new(0, 3, 0)
		tBody.Parent = mockNpc
		local tHead = Instance.new("Part")
		tHead.Name = "Talya_Head"
		tHead.Size = Vector3.new(1.2, 1.2, 1.2)
		tHead.Position = Vector3.new(0, 4.6, 0)
		tHead.Parent = mockNpc
		local tFoot = Instance.new("Part")
		tFoot.Name = "Talya_LeftFoot"
		tFoot.Size = Vector3.new(0.8, 0.6, 1)
		tFoot.Position = Vector3.new(-0.5, 0.3, 0)
		tFoot.Parent = mockNpc
		mockNpc.Parent = npcsFolder

		local overrideParent = Instance.new("Folder")
		overrideParent.Name = "__SelfTestOverride"
		local builtModel, builtBody, builtHead = CharacterModelBuilder.BuildNpcModel("talia", "Талья", "Test", CFrame.new(0, 0.12, 0), overrideParent)
		local bbCf, bbSize = builtModel:GetBoundingBox()
		local bottomY = bbCf.Position.Y - bbSize.Y * 0.5
		check(
			"stage_b_custom_npc_override_talya",
			builtModel.Name == "Npc_talia"
				and builtModel.PrimaryPart == builtBody
				and builtHead.Name == "Talya_Head"
				and math.abs(bottomY - 0.12) < 0.05
		)
		overrideParent:Destroy()
		mockNpc:Destroy()

		-- Also verify tiny Import 3D meshes (~1.67 studs) auto-scale to player R15 height (~5.55 studs)
		local tinyNpc = Instance.new("Model")
		tinyNpc.Name = "Talya_R15"
		local tBody2 = Instance.new("Part")
		tBody2.Name = "Talya_UpperTorso"
		tBody2.Size = Vector3.new(0.6, 0.6, 0.3)
		tBody2.Position = Vector3.new(0, 1.0, 0)
		tBody2.Parent = tinyNpc
		local tHead2 = Instance.new("Part")
		tHead2.Name = "Talya_Head"
		tHead2.Size = Vector3.new(0.35, 0.35, 0.35)
		tHead2.Position = Vector3.new(0, 1.5, 0)
		tHead2.Parent = tinyNpc
		local tFoot2 = Instance.new("Part")
		tFoot2.Name = "Talya_LeftFoot"
		tFoot2.Size = Vector3.new(0.25, 0.18, 0.3)
		tFoot2.Position = Vector3.new(-0.15, 0.09, 0)
		tFoot2.Parent = tinyNpc
		tinyNpc.Parent = npcsFolder

		local scaledParent = Instance.new("Folder")
		scaledParent.Name = "__SelfTestScaled"
		local scaledModel = CharacterModelBuilder.BuildNpcModel("talia", "Талья", "Test", CFrame.new(0, 0.12, 0), scaledParent)
		local sBbCf, sBbSize = scaledModel:GetBoundingBox()
		local sBottomY = sBbCf.Position.Y - sBbSize.Y * 0.5
		check(
			"stage_b_custom_npc_autoscale_r15",
			math.abs(sBbSize.Y - 6.15) < 0.25 and math.abs(sBottomY - 0.12) < 0.05
		)
		scaledParent:Destroy()
		tinyNpc:Destroy()
	end
	if createdNpcs then
		npcsFolder:Destroy()
	end
	if createdModels then
		modelsFolder:Destroy()
	end
	if createdAssets then
		assetsFolder:Destroy()
	end
	-- Stage B++ Building3D override normalization (auto-scaling + door swing + floor seating)
	local bAssetsFolder = ReplicatedStorage:FindFirstChild("Assets")
	local createdBAssets = false
	if not bAssetsFolder then
		bAssetsFolder = Instance.new("Folder")
		bAssetsFolder.Name = "Assets"
		bAssetsFolder.Parent = ReplicatedStorage
		createdBAssets = true
	end
	local bModelsFolder = bAssetsFolder:FindFirstChild("Models")
	local createdBModels = false
	if not bModelsFolder then
		bModelsFolder = Instance.new("Folder")
		bModelsFolder.Name = "Models"
		bModelsFolder.Parent = bAssetsFolder
		createdBModels = true
	end
	local bBuildingsFolder = bModelsFolder:FindFirstChild("Buildings")
	local createdBBuildings = false
	if not bBuildingsFolder then
		bBuildingsFolder = Instance.new("Folder")
		bBuildingsFolder.Name = "Buildings"
		bBuildingsFolder.Parent = bModelsFolder
		createdBBuildings = true
	end

	local hadWatchtowerTemplate = bBuildingsFolder:FindFirstChild("Building03_C_Watchtower", true) ~= nil
	if not hadWatchtowerTemplate then
		local mockTower = Instance.new("Model")
		mockTower.Name = "Building03_C_Watchtower"
		local towerMesh = Instance.new("Part")
		towerMesh.Name = "TowerBody"
		towerMesh.Size = Vector3.new(5.4, 11.2, 5.4)
		towerMesh.Position = Vector3.new(0, 5.6, 0)
		towerMesh.Anchored = true
		towerMesh.Parent = mockTower
		local towerDoor = Instance.new("Part")
		towerDoor.Name = "TowerDoor"
		towerDoor.Size = Vector3.new(1.5, 2.5, 0.2)
		towerDoor.Position = Vector3.new(0, 1.25, 2.7)
		towerDoor.Anchored = true
		towerDoor.Parent = mockTower
		mockTower.Parent = bBuildingsFolder

		local testParentModel = Instance.new("Model")
		testParentModel.Name = "__SelfTestBuildingOverride"
		local placed = RefugeModelBuilder.TryPlaceImportedBuilding(testParentModel, { "Building03_C_Watchtower" }, Vector3.new(0, 0.12, 0), 0, 40, { openDoors = true })
		local bbCf, bbSize = if placed then placed:GetBoundingBox() else CFrame.new(), Vector3.new()
		local placedBottom = bbCf.Position.Y - bbSize.Y * 0.5
		local placedDoor = if placed then placed:FindFirstChild("TowerDoor") else nil
		check(
			"stage_b_custom_building_autoscale_doors",
			placed ~= nil
				and math.abs(bbSize.Y - 40) < 0.8
				and math.abs(placedBottom - 0.12) < 0.2
				and placedDoor ~= nil
				and (placedDoor :: BasePart).CanCollide == false
		)
		testParentModel:Destroy()
		mockTower:Destroy()
	end

	-- Also verify GLB Scene wrapper promotion (Scene -> { Building01_Shell, Building01_Roof, Building01_Door }) keeps roof & door together
	local hadHouseTemplate = bBuildingsFolder:FindFirstChild("Building01_Shell", true) ~= nil
		or bBuildingsFolder:FindFirstChild("Building01_AwakeningHouse_Full", true) ~= nil
	if not hadHouseTemplate then
		local sceneWrap = Instance.new("Model")
		sceneWrap.Name = "Scene"
		local mockShell = Instance.new("Part")
		mockShell.Name = "Building01_Shell"
		mockShell.Size = Vector3.new(11.5, 6.6, 11.0)
		mockShell.Position = Vector3.new(0, 3.3, 0)
		mockShell.Anchored = true
		mockShell.Parent = sceneWrap
		local mockRoof = Instance.new("Part")
		mockRoof.Name = "Building01_Roof"
		mockRoof.Size = Vector3.new(12.5, 3.0, 11.6)
		mockRoof.Position = Vector3.new(0, 7.0, 0)
		mockRoof.Anchored = true
		mockRoof.Parent = sceneWrap
		local mockDoor = Instance.new("Part")
		mockDoor.Name = "Building01_Door"
		mockDoor.Size = Vector3.new(2.2, 2.8, 0.4)
		mockDoor.Position = Vector3.new(0, 1.4, 5.5)
		mockDoor.Anchored = true
		mockDoor.Parent = sceneWrap
		local mockCrystal = Instance.new("Part")
		mockCrystal.Name = "Building01_Crystal"
		mockCrystal.Material = Enum.Material.Neon
		mockCrystal.Color = Color3.fromRGB(0, 200, 255)
		mockCrystal.Size = Vector3.new(0.8, 1.4, 0.8)
		mockCrystal.Position = Vector3.new(2, 1.2, 5.0)
		mockCrystal.Anchored = true
		mockCrystal.Parent = sceneWrap
		sceneWrap.Parent = bBuildingsFolder

		local houseTestModel = Instance.new("Model")
		houseTestModel.Name = "__SelfTestSceneHouse"
		local placedHouse = RefugeModelBuilder.TryPlaceImportedBuilding(houseTestModel, { "Building01_AwakeningHouse_Full", "Building01_Shell" }, Vector3.new(0, 0, 0), 0, 30.3, {
			openDoors = true,
			faceDoorSouth = true,
			hollowDoorway = { kind = "house", bakeKey = "b01", wallHeight = 16, doorWidth = 9, doorHeight = 11 },
		})
		check(
			"stage_b_scene_wrapper_keeps_roof_and_door",
			placedHouse ~= nil
				and placedHouse:FindFirstChild("Building01_Shell") ~= nil
				and placedHouse:FindFirstChild("Building01_Roof") ~= nil
				and placedHouse:FindFirstChild("Building01_Door") ~= nil
		)
		local colFolder = if placedHouse then placedHouse:FindFirstChild("AutoDoorwayColliders") else nil
		local colParts = if colFolder then colFolder:GetChildren() else {}
		local allCollide = #colParts >= 20
		local doorwayClear = true
		local hitsNorthWall = false
		for _, p in colParts do
			if p:IsA("BasePart") then
				if not p.CanCollide then
					allCollide = false
				end
				-- Doorway passage in Building01_Shell mock (X in [-2.5..2.5], Y in [1.5..8.5], Z in [6..12]) must stay clear
				local minB = p.Position - p.Size * 0.5
				local maxB = p.Position + p.Size * 0.5
				if maxB.X > -2.5 and minB.X < 2.5 and maxB.Y > 1.5 and minB.Y < 8.5 and maxB.Z > 6.5 and minB.Z < 12.0 then
					doorwayClear = false
				end
				-- Back wall (Z around -12..-9) must have solid colliders
				if minB.Z < -9.0 and maxB.Y > 3.0 and minB.Y < 7.0 then
					hitsNorthWall = true
				end
			end
		end
		local placedCrystal = if placedHouse then placedHouse:FindFirstChild("Building01_Crystal") else nil
		local placedDoor = if placedHouse then placedHouse:FindFirstChild("Building01_Door") else nil
		check(
			"stage_b_house_perimeter_colliders_and_no_neon",
			allCollide
				and doorwayClear
				and hitsNorthWall
				and placedDoor ~= nil
				and (placedDoor :: BasePart).CanCollide == false
				and placedCrystal ~= nil
				and (placedCrystal :: BasePart).Material ~= Enum.Material.Neon
		)
		houseTestModel:Destroy()

		-- Verify 180-deg Studio Import 3D flip (door at -Z before PivotTo => yaw=180 places door at +Z, colliders stay unflipped!)
		mockDoor.Position = Vector3.new(0, 1.4, -5.5)
		local flipTestModel = Instance.new("Model")
		flipTestModel.Name = "__SelfTestFlippedHouse"
		local placedFlipped = RefugeModelBuilder.TryPlaceImportedBuilding(flipTestModel, { "Building01_AwakeningHouse_Full", "Building01_Shell" }, Vector3.new(0, 0, 0), 0, 30.3, {
			openDoors = true,
			faceDoorSouth = true,
			hollowDoorway = { kind = "house", bakeKey = "b01", roofBakeKey = "b01_roof", wallHeight = 16, doorWidth = 9, doorHeight = 11 },
		})
		local flipCols = if placedFlipped and placedFlipped:FindFirstChild("AutoDoorwayColliders") then placedFlipped:FindFirstChild("AutoDoorwayColliders") :: Folder else nil
		local flipClear = flipCols ~= nil and #flipCols:GetChildren() >= 20
		local flipHitsBack = false
		if flipCols then
			for _, p in flipCols:GetChildren() do
				if p:IsA("BasePart") then
					local minB = p.Position - p.Size * 0.5
					local maxB = p.Position + p.Size * 0.5
					if maxB.X > -2.5 and minB.X < 2.5 and maxB.Y > 1.5 and minB.Y < 8.5 and maxB.Z > 6.5 and minB.Z < 12.0 then
						flipClear = false
					end
					if minB.Z < -9.0 and maxB.Y > 3.0 and minB.Y < 7.0 then
						flipHitsBack = true
					end
				end
			end
		end
		check("stage_b_flipped_import_keeps_doorway_clear", flipClear and flipHitsBack)
		flipTestModel:Destroy()
		sceneWrap:Destroy()
	end
	if createdBBuildings then
		bBuildingsFolder:Destroy()
	end
	if createdBModels then
		bModelsFolder:Destroy()
	end
	if createdBAssets then
		bAssetsFolder:Destroy()
	end
end

print(string.format("[SpellCompilerSelfTest] Passed %d, Failed %d", passed, failed))
