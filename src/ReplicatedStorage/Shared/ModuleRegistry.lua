--!strict

local RunService = game:GetService("RunService")

local Types = require(script.Parent.Types)
local CharacterData = require(script.Parent.CharacterData)
local ModuleDefinition = require(script.Parent.ModuleDefinition)
local ModuleTiers = require(script.Parent.Config.ModuleTiers)

type ModuleBucketKey = ModuleDefinition.ModuleBucketKey
type ModuleDefEntry = ModuleDefinition.ModuleDefinition
type ModulesBook = Types.ModulesBook
type Profile = Types.Profile

local ModuleRegistry = {}

-- Developer override: when enabled, all registered modules appear unlocked
-- and progression requirements are ignored across Spellbook, Spell Builder, and Combat.
ModuleRegistry.DEV_UNLOCK_ALL_MODULES = true

ModuleRegistry.BucketOrder = {
	"deliveries",
	"elements",
	"augments",
} :: { ModuleBucketKey }

ModuleRegistry.BucketTitles = {
	deliveries = "Deliveries",
	elements = "Elements",
	augments = "Augments",
} :: { [ModuleBucketKey]: string }

local definitions: { ModuleDefEntry } = {
	-- Deliveries
	ModuleDefinition.Define({
		id = "projectile",
		moduleId = "mod_projectile",
		kind = "delivery",
		bucket = "deliveries",
		accessGroup = "global",
		tier = "common",
		sourceType = "starter",
		name = "Projectile",
		description = "Balanced elemental bolt with reliable damage and zero base focus cost.",
		requirementText = "Starter Module",
		starter = true,
		order = 1,
	}),
	ModuleDefinition.Define({
		id = "beam",
		moduleId = "mod_beam",
		kind = "delivery",
		bucket = "deliveries",
		accessGroup = "global",
		tier = "common",
		sourceType = "unassigned",
		name = "Beam",
		description = "High-focus piercing ray that strikes all targets along a wide line.",
		requirementText = "Quest: The Line",
		order = 2,
	}),
	ModuleDefinition.Define({
		id = "ward",
		moduleId = "mod_ward",
		kind = "delivery",
		bucket = "deliveries",
		accessGroup = "global",
		tier = "common",
		sourceType = "unassigned",
		name = "Ward",
		description = "Projects a protective aura around the caster that absorbs incoming damage.",
		requirementText = "Quest: Fire Guardian • Defense Slot Lv 5",
		requiredLevel = 5,
		order = 3,
	}),

	-- Elements
	ModuleDefinition.Define({
		id = "ember",
		moduleId = "elem_ember",
		kind = "element",
		bucket = "elements",
		accessGroup = "order",
		orderId = "red",
		tier = "common",
		sourceType = "quest",
		name = "Ember",
		description = "High raw damage archetype with balanced range and fiery impact.",
		requirementText = "Red Order • Lv 10",
		element = "ember",
		requiredLevel = 10,
		starter = false,
		order = 1,
	}),
	ModuleDefinition.Define({
		id = "stone",
		moduleId = "elem_stone",
		kind = "element",
		bucket = "elements",
		accessGroup = "order",
		orderId = "brown",
		tier = "common",
		sourceType = "level",
		name = "Stone",
		description = "Heavy defensive archetype: highest hit damage, stronger Wards, and brief stagger at shorter range.",
		requirementText = "Level 8 & Collect Stone Module",
		element = "stone",
		requiredLevel = 8,
		order = 2,
	}),
	ModuleDefinition.Define({
		id = "wind",
		moduleId = "elem_wind",
		kind = "element",
		bucket = "elements",
		accessGroup = "order",
		orderId = "white",
		tier = "common",
		sourceType = "level",
		name = "Wind",
		description = "Fast mobility and control archetype: longer range, faster bolts, extended chains, and shorter cooldowns.",
		requirementText = "Level 12 & Collect Wind Module",
		element = "gale",
		requiredLevel = 12,
		order = 3,
	}),

	-- Augments
	ModuleDefinition.Define({
		id = "explosion",
		moduleId = "mod_explosion",
		kind = "augment",
		bucket = "augments",
		accessGroup = "global",
		tier = "common",
		sourceType = "unassigned",
		name = "Explosion",
		description = "Detonates on impact for 18-stud area splash damage against clustered enemies.",
		requirementText = "Quest: Cracked Gate",
		order = 1,
	}),
	ModuleDefinition.Define({
		id = "split",
		moduleId = "mod_split",
		kind = "augment",
		bucket = "augments",
		accessGroup = "global",
		tier = "common",
		sourceType = "unassigned",
		name = "Split",
		description = "Fires 3 shots per cast; focuses all shots onto a single boss if no other targets exist.",
		requirementText = "Quest: Too Many Shadows",
		order = 2,
	}),
	ModuleDefinition.Define({
		id = "chain",
		moduleId = "mod_chain",
		kind = "augment",
		bucket = "augments",
		accessGroup = "global",
		tier = "common",
		sourceType = "unassigned",
		name = "Chain",
		description = "Arcs across up to 3 additional targets (100/70/50/30% damage) for crowd clearing.",
		requirementText = "Quest: Tracks of the Ruined Tower",
		order = 3,
	}),
	ModuleDefinition.Define({
		id = "ignite",
		moduleId = "mod_ignite",
		kind = "augment",
		bucket = "augments",
		accessGroup = "order",
		orderId = "red",
		tier = "common",
		sourceType = "quest",
		requiredLevel = 10,
		name = "Ignite",
		description = "Модуль Красного Ордена: усиливает заклинание огнём (+10 урона, +4 дальности).",
		requirementText = "Выбрать Красный Орден (10 ур.)",
		order = 4,
	}),
	ModuleDefinition.Define({
		id = "gust",
		moduleId = "mod_gust",
		kind = "augment",
		bucket = "augments",
		accessGroup = "order",
		orderId = "white",
		tier = "common",
		sourceType = "quest",
		requiredLevel = 10,
		name = "Gust",
		description = "Модуль Белого Ордена: ускоряет заклинание и увеличивает дальность (+14 дальности, x1.35 скорости).",
		requirementText = "Выбрать Белый Орден (10 ур.)",
		order = 5,
	}),
	ModuleDefinition.Define({
		id = "fortify",
		moduleId = "mod_fortify",
		kind = "augment",
		bucket = "augments",
		accessGroup = "order",
		orderId = "brown",
		tier = "common",
		sourceType = "quest",
		requiredLevel = 10,
		name = "Fortify",
		description = "Модуль Коричневого Ордена: укрепляет щит (+30 прочности, +2.5 с) и добавляет +6 урона.",
		requirementText = "Выбрать Коричневый Орден (10 ур.)",
		order = 6,
	}),
}

local byId: { [string]: ModuleDefEntry } = {}
local byModuleId: { [string]: ModuleDefEntry } = {}
local byBucket: { [ModuleBucketKey]: { ModuleDefEntry } } = {
	deliveries = {},
	elements = {},
	augments = {},
}

for _, def in definitions do
	if not ModuleTiers.IsValidTier(def.tier) then
		warn(string.format("[ModuleRegistry] Module '%s' has unknown tier '%s'", def.id, tostring(def.tier)))
	end
	if not ModuleTiers.IsValidSourceType(def.sourceType) then
		warn(string.format("[ModuleRegistry] Module '%s' has unknown sourceType '%s'", def.id, tostring(def.sourceType)))
	end
	byId[def.id] = def
	byModuleId[def.moduleId] = def
	table.insert(byBucket[def.bucket], def)
end

for _, list in byBucket do
	table.sort(list, function(a, b)
		if a.order ~= b.order then
			return a.order < b.order
		end
		return a.id < b.id
	end)
end

ModuleRegistry.Definitions = definitions

function ModuleRegistry.IsDevUnlockAll(): boolean
	-- Only ever active inside Roblox Studio. Published servers always enforce progression.
	return ModuleRegistry.DEV_UNLOCK_ALL_MODULES == true and RunService:IsStudio()
end

function ModuleRegistry.Get(idOrModuleId: string): ModuleDefEntry?
	return byId[idOrModuleId] or byModuleId[idOrModuleId]
end

function ModuleRegistry.GetAll(): { ModuleDefEntry }
	return definitions
end

function ModuleRegistry.GetByBucket(bucket: ModuleBucketKey): { ModuleDefEntry }
	return byBucket[bucket] or {}
end

function ModuleRegistry.GetDisplayHint(def: ModuleDefEntry): string?
	local tierDef = ModuleTiers.GetTier(def.tier)
	if not tierDef then
		return nil
	end
	if tierDef.hintMode == "full" then
		return def.requirementText
	elseif tierDef.hintMode == "sourceOnly" then
		local sourceDef = ModuleTiers.GetSourceType(def.sourceType)
		return if sourceDef then sourceDef.displayName else nil
	end
	return nil
end

function ModuleRegistry.CreateDefaultModulesBook(): ModulesBook
	local book: ModulesBook = {
		deliveries = {},
		elements = {},
		augments = {},
	}
	for _, def in definitions do
		local bucketMap = book[def.bucket]
		bucketMap[def.id] = def.starter == true
	end
	return book
end

function ModuleRegistry.GetProfileBucket(book: ModulesBook?, bucket: ModuleBucketKey): { [string]: boolean }?
	if not book then
		return nil
	end
	if bucket == "deliveries" then
		return book.deliveries
	elseif bucket == "elements" then
		return book.elements
	elseif bucket == "augments" then
		return book.augments
	end
	return nil
end

function ModuleRegistry.IsUnlockedInProfile(
	profile: Profile?,
	idOrModuleId: string,
	ignoreDevOverride: boolean?
): boolean
	local def = ModuleRegistry.Get(idOrModuleId)
	if not def then
		return false
	end
	if not ignoreDevOverride and ModuleRegistry.IsDevUnlockAll() then
		return true
	end
	if not profile then
		return false
	end
	local modulesBook = CharacterData.GetModulesBook(profile)
	if modulesBook then
		local bucketMap = ModuleRegistry.GetProfileBucket(modulesBook, def.bucket)
		if bucketMap and bucketMap[def.id] == true then
			return true
		end
	end
	local unlockedModules = CharacterData.GetUnlockedModules(profile)
	if unlockedModules and unlockedModules[def.moduleId] == true then
		return true
	end
	return false
end

function ModuleRegistry.IsUsableInProfile(
	profile: Profile?,
	idOrModuleId: string,
	ignoreDevOverride: boolean?
): boolean
	local def = ModuleRegistry.Get(idOrModuleId)
	if not def then
		return false
	end
	if not ModuleRegistry.IsUnlockedInProfile(profile, def.id, ignoreDevOverride) then
		return false
	end
	if not ignoreDevOverride and ModuleRegistry.IsDevUnlockAll() then
		return true
	end
	if def.orderId ~= nil and not def.starter then
		if not profile or profile.orderId ~= def.orderId then
			return false
		end
	end
	if def.requiredLevel == nil then
		return true
	end
	return profile ~= nil and profile.level >= def.requiredLevel
end

function ModuleRegistry.CountUnlocked(profile: Profile?, ignoreDevOverride: boolean?): (number, number)
	local total = #definitions
	local unlocked = 0
	for _, def in definitions do
		if ModuleRegistry.IsUnlockedInProfile(profile, def.id, ignoreDevOverride) then
			unlocked += 1
		end
	end
	return unlocked, total
end

return ModuleRegistry
