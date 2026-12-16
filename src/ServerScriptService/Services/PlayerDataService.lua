--!strict

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Signal = require(script.Parent.Parent.Internal.Signal)
local Types = require(ReplicatedStorage.Shared.Types)
local Net = require(ReplicatedStorage.Shared.Net)
local SpellCompiler = require(ReplicatedStorage.Shared.SpellCompiler)
local SpellCompilerV2 = require(ReplicatedStorage.Shared.SpellCompilerV2)
local StaffData = require(ReplicatedStorage.Shared.StaffData)
local ModuleRegistry = require(ReplicatedStorage.Shared.ModuleRegistry)
local Modules = require(ReplicatedStorage.Shared.Config.Modules)
local Levels = require(ReplicatedStorage.Shared.Config.Levels)
local Mastery = require(ReplicatedStorage.Shared.Config.Mastery)
local Orders = require(ReplicatedStorage.Shared.Config.Orders)
local Towers = require(ReplicatedStorage.Shared.Config.Towers)

type ActionResult = Types.ActionResult
type ErrorCode = Types.ErrorCode
type GrantReason = Types.GrantReason
type MasteryBook = Types.MasteryBook
type MasteryCategoryId = Types.MasteryCategoryId
type ModulesBook = Types.ModulesBook
type Profile = Types.Profile
type Item = Types.Item
type Loadout = Types.Loadout
type SpellBook = Types.SpellBook
type SpellRecipe = Types.SpellRecipe
type QuestRecord = Types.QuestRecord

type Envelope = {
	schemaVersion: number,
	lockJobId: string?,
	lockExpiresAt: number?,
	profile: Profile,
}

type Session = {
	profile: Profile,
	saving: boolean,
	lockHeld: boolean,
	localOnly: boolean?,
}

type LoadOutcome = "ok" | "locked" | "corrupt" | "cancelled"

local SCHEMA_VERSION = 8
local STORE_NAME = "TowersOfArcana_Profile_v1"
local AUTOSAVE_SECONDS = 60
local LOCK_TTL_SECONDS = 180
local MAX_ATTEMPTS = 4
local STUDIO_LOAD_TIMEOUT_SECONDS = 5
local MAX_LEVEL = 9999
local MAX_CURRENCY = 1e15

local IS_STUDIO = RunService:IsStudio()
local SESSION_ID = if game.JobId ~= "" then game.JobId else HttpService:GenerateGUID(false)
local ELEMENTS = { "ember", "tide", "stone", "gale", "arcane" }
local SLOT_ORDER = { "core", "offense", "defense", "utility", "signature" }
local VALID_SLOTS: { [string]: boolean } = {
	core = true,
	offense = true,
	defense = true,
	utility = true,
	signature = true,
}
local VALID_SPELL_SLOTS: { [string]: boolean } = {
	primary = true,
	defense = true,
	slot3 = true,
}
local LEGACY_COMPONENT_UNLOCKS: { [string]: { string } } = {
	cinder_spark = { "mod_projectile", "elem_ember" },
	ash_lance = { "mod_explosion", "elem_ember" },
	kiln_ward = { "mod_ward", "elem_ember" },
}

local store = DataStoreService:GetDataStore(STORE_NAME)
local sessions: { [Player]: Session } = {}
local loading: { [Player]: boolean } = {}
local releasing: { [Player]: boolean } = {}
local onReady: ((player: Player) -> ())? = nil
local started = false

local PlayerDataService = {
	Name = "PlayerDataService",
	-- Fired after the player's level went up through AddXP: (player, newLevel). Quests listen for reachLevel.
	LevelUp = Signal.new(),
}

local function deepCopy(value: any): any
	if typeof(value) ~= "table" then
		return value
	end
	local copy: { [any]: any } = {}
	for key, child in value do
		copy[key] = deepCopy(child)
	end
	return copy
end

local function isInteger(value: any, min: number, max: number): boolean
	return typeof(value) == "number" and value == value and value >= min and value <= max and math.floor(value) == value
end

local function keyFor(player: Player): string
	return "player_" .. tostring(player.UserId)
end

local function getLoadoutSlot(loadout: Loadout, slot: string): string?
	if slot == "core" then
		return loadout.core
	elseif slot == "offense" then
		return loadout.offense
	elseif slot == "defense" then
		return loadout.defense
	elseif slot == "utility" then
		return loadout.utility
	elseif slot == "signature" then
		return loadout.signature
	end
	return nil
end

local function writeLoadoutSlot(loadout: Loadout, slot: string, moduleId: string?)
	if slot == "core" then
		loadout.core = moduleId
	elseif slot == "offense" then
		loadout.offense = moduleId
	elseif slot == "defense" then
		loadout.defense = moduleId
	elseif slot == "utility" then
		loadout.utility = moduleId
	elseif slot == "signature" then
		loadout.signature = moduleId
	end
end

local function getSpellSlot(spells: SpellBook, spellSlot: string): SpellRecipe?
	if spellSlot == "primary" then
		return spells.primary
	elseif spellSlot == "defense" then
		return spells.defense
	elseif spellSlot == "slot3" then
		return spells.slot3
	end
	return nil
end

local function writeSpellSlot(spells: SpellBook, spellSlot: string, recipe: SpellRecipe?)
	if spellSlot == "primary" then
		spells.primary = recipe
	elseif spellSlot == "defense" then
		spells.defense = recipe
	elseif spellSlot == "slot3" then
		spells.slot3 = recipe
	end
end

local function mapCompileError(err: string?): ErrorCode
	if err == "locked_element" then
		return "locked_floor"
	elseif err == "invalid_delivery" or err == "invalid_element" or err == "invalid_augment" then
		return "bad_module"
	elseif err == "over_capacity" or err == "too_deep" or err == "too_many_shots" or err == "too_many_chains" then
		return err :: ErrorCode
	end
	return "invalid_recipe"
end

local function isModuleAvailable(
	id: string,
	unlockedModules: { [string]: boolean },
	bypassProgression: boolean?
): boolean
	if unlockedModules[id] == true then
		return true
	end
	if bypassProgression and ModuleRegistry.Get(id) ~= nil then
		return true
	end
	return false
end

local function syncModulesBook(profile: Profile)
	if typeof(profile.modules) ~= "table" then
		profile.modules = ModuleRegistry.CreateDefaultModulesBook()
	end
	for _, def in ModuleRegistry.GetAll() do
		local bucketMap = ModuleRegistry.GetProfileBucket(profile.modules, def.bucket)
		if bucketMap then
			local unlocked = profile.unlockedModules[def.moduleId] == true
				or bucketMap[def.id] == true
				or def.starter == true
			bucketMap[def.id] = unlocked
			if unlocked then
				profile.unlockedModules[def.moduleId] = true
			end
		end
	end
end

local function parseSequenceField(rawSequence: any): ({ string }?, ErrorCode?)
	if typeof(rawSequence) ~= "table" then
		return nil, "invalid_recipe"
	end
	local sequence: { string } = {}
	for _, moduleId in rawSequence do
		if typeof(moduleId) ~= "string" or moduleId == "" or Modules[moduleId] == nil or ModuleRegistry.Get(moduleId) == nil then
			return nil, "bad_module"
		end
		table.insert(sequence, moduleId)
	end
	if #sequence == 0 then
		return nil, "invalid_recipe"
	end
	return sequence, nil
end

local function copyStringArray(list: { string }?): { string }
	local out: { string } = {}
	if list then
		for _, v in list do
			table.insert(out, v)
		end
	end
	return out
end

local function validateAndNormalizeRecipe(
	raw: any,
	unlockedModules: { [string]: boolean },
	playerLevel: number,
	spellSlot: string,
	bypassProgression: boolean?
): (SpellRecipe?, ErrorCode?)
	if typeof(raw) ~= "table" then
		return nil, "invalid_recipe"
	end

	if raw.sequence ~= nil then
		local sequence, seqErr = parseSequenceField(raw.sequence)
		if not sequence then
			return nil, seqErr
		end
		for _, moduleId in sequence do
			if not isModuleAvailable(moduleId, unlockedModules, bypassProgression) then
				return nil, "not_unlocked"
			end
		end
		local v2Res = SpellCompilerV2.Compile(sequence, {
			playerLevel = playerLevel,
			ignoreProgression = bypassProgression,
			capacity = StaffData.CapacityForSlot(spellSlot),
		})
		if not v2Res.ok or not v2Res.root then
			return nil, mapCompileError(v2Res.error)
		end
		local root = v2Res.root
		return {
			delivery = root.carrier,
			element = root.element[1],
			augments = copyStringArray(root.stats.augments),
			sequence = sequence,
		},
			nil
	end

	local hasDelivery = raw.delivery ~= nil and raw.delivery ~= ""
	if hasDelivery then
		if typeof(raw.delivery) ~= "string" or Modules[raw.delivery] == nil then
			return nil, "bad_module"
		end
	elseif raw.delivery ~= nil and typeof(raw.delivery) ~= "string" then
		return nil, "bad_module"
	end

	local hasElement = raw.element ~= nil and raw.element ~= ""
	if hasElement then
		if typeof(raw.element) ~= "string" or Modules[raw.element] == nil then
			return nil, "bad_module"
		end
	elseif raw.element ~= nil and typeof(raw.element) ~= "string" then
		return nil, "bad_module"
	end

	local augments: { string } = {}
	if raw.augments ~= nil then
		if typeof(raw.augments) ~= "table" then
			return nil, "invalid_recipe"
		end
		for _, augId in raw.augments do
			if typeof(augId) ~= "string" or augId == "" or Modules[augId] == nil then
				return nil, "bad_module"
			end
			table.insert(augments, augId)
		end
	end

	if not hasDelivery and not hasElement and #augments == 0 then
		return nil, "invalid_recipe"
	end

	if hasDelivery and not isModuleAvailable(raw.delivery, unlockedModules, bypassProgression) then
		return nil, "not_unlocked"
	end
	if hasElement and not isModuleAvailable(raw.element, unlockedModules, bypassProgression) then
		return nil, "not_unlocked"
	end
	for _, augId in augments do
		if not isModuleAvailable(augId, unlockedModules, bypassProgression) then
			return nil, "not_unlocked"
		end
	end

	local compiledRes = SpellCompiler.Compile({
		delivery = if hasDelivery then raw.delivery else nil,
		element = if hasElement then raw.element else nil,
		augments = augments,
	}, {
		playerLevel = playerLevel,
		ignoreProgression = bypassProgression,
	})
	if not compiledRes.ok or not compiledRes.spell then
		return nil, mapCompileError(compiledRes.error)
	end

	local compiled = compiledRes.spell
	local normalized: SpellRecipe = {
		delivery = if compiled.delivery ~= "" then compiled.delivery else nil,
		element = if compiled.elementModule ~= "" then compiled.elementModule else nil,
		augments = compiled.augments,
	}
	normalized.sequence = SpellCompilerV2.FromLegacyRecipe(normalized)

	return normalized, nil
end

local function grandfatherRecipe(
	raw: any,
	unlockedModules: { [string]: boolean },
	playerLevel: number,
	spellSlot: string,
	bypassProgression: boolean?
): SpellRecipe?
	if typeof(raw) ~= "table" then
		return nil
	end

	if raw.sequence ~= nil then
		local sequence = parseSequenceField(raw.sequence)
		if not sequence then
			return nil
		end
		local v2Res = SpellCompilerV2.Compile(sequence, {
			playerLevel = playerLevel,
			ignoreProgression = true,
			capacity = StaffData.EffectiveCapacity(spellSlot, #sequence),
		})
		if v2Res.ok and v2Res.root then
			local root = v2Res.root
			return {
				delivery = root.carrier,
				element = root.element[1],
				augments = copyStringArray(root.stats.augments),
				sequence = sequence,
			}
		end
		-- Keep structurally valid sequence as-is (grandfathered) even if compilation fails limits
		local keptAugments: { string }? = nil
		if typeof(raw.augments) == "table" then
			local list: { string } = {}
			for _, augId in raw.augments do
				if typeof(augId) == "string" and augId ~= "" then
					table.insert(list, augId)
				end
			end
			keptAugments = list
		end
		return {
			delivery = if typeof(raw.delivery) == "string" and raw.delivery ~= "" then raw.delivery else nil,
			element = if typeof(raw.element) == "string" and raw.element ~= "" then raw.element else nil,
			augments = keptAugments,
			sequence = sequence,
		}
	end

	local normalized = validateAndNormalizeRecipe(raw, unlockedModules, playerLevel, spellSlot, bypassProgression)
	if normalized then
		return normalized
	end

	-- Legacy recipe failed strict checks (e.g., locked or incompatible): preserve if structurally parseable.
	local hasDelivery = raw.delivery ~= nil and raw.delivery ~= ""
	if hasDelivery and (typeof(raw.delivery) ~= "string" or Modules[raw.delivery] == nil) then
		return nil
	end
	if raw.delivery ~= nil and typeof(raw.delivery) ~= "string" then
		return nil
	end

	local hasElement = raw.element ~= nil and raw.element ~= ""
	if hasElement and (typeof(raw.element) ~= "string" or Modules[raw.element] == nil) then
		return nil
	end
	if raw.element ~= nil and typeof(raw.element) ~= "string" then
		return nil
	end

	local augments: { string } = {}
	if raw.augments ~= nil then
		if typeof(raw.augments) ~= "table" then
			return nil
		end
		for _, augId in raw.augments do
			if typeof(augId) ~= "string" or augId == "" or Modules[augId] == nil then
				return nil
			end
			table.insert(augments, augId)
		end
	end

	if not hasDelivery and not hasElement and #augments == 0 then
		return nil
	end

	local grandfathered: SpellRecipe = {
		delivery = if hasDelivery then raw.delivery else nil,
		element = if hasElement then raw.element else nil,
		augments = augments,
	}
	grandfathered.sequence = SpellCompilerV2.FromLegacyRecipe(grandfathered)
	return grandfathered
end

function PlayerDataService.CreateDefaultProfile(): Profile
	local unlockedModules: { [string]: boolean } = {}
	for _, def in ModuleRegistry.GetAll() do
		if def.starter then
			unlockedModules[def.moduleId] = true
		end
	end

	return {
		schemaVersion = SCHEMA_VERSION,
		level = 1,
		xp = 0,
		arcana = 0,
		shards = {
			ember = 0,
			tide = 0,
			stone = 0,
			gale = 0,
			arcane = 0,
		},
		inventory = {},
		unlockedModules = unlockedModules,
		modules = ModuleRegistry.CreateDefaultModulesBook(),
		loadout = {},
		spells = {},
		mastery = Mastery.CreateDefaultBook(),
		towers = {},
		quests = {},
		questLedger = {},
		flags = {},
		dailies = {
			dayKey = "",
			offered = {},
			completed = {},
		},
		achievements = {},
		titles = {
			owned = {},
		},
		seenBosses = {},
	}
end

local function readItems(saved: any): { Item }?
	if typeof(saved) ~= "table" then
		return nil
	end
	local items: { Item } = {}
	for _, entry in saved do
		if typeof(entry) ~= "table" then
			return nil
		end
		if typeof(entry.guid) ~= "string" or entry.guid == "" then
			return nil
		end
		if typeof(entry.defId) ~= "string" or entry.defId == "" then
			return nil
		end
		if typeof(entry.bound) ~= "boolean" or not isInteger(entry.count, 1, 1e6) then
			return nil
		end
		table.insert(items, {
			guid = entry.guid,
			defId = entry.defId,
			bound = entry.bound,
			count = entry.count,
		})
	end
	return items
end

local function readStringList(saved: any): { string }?
	if typeof(saved) ~= "table" then
		return nil
	end
	local list: { string } = {}
	for _, entry in saved do
		if typeof(entry) ~= "string" then
			return nil
		end
		table.insert(list, entry)
	end
	return list
end

local function readStringMap(saved: any): { [string]: boolean }?
	if typeof(saved) ~= "table" then
		return nil
	end
	local map: { [string]: boolean } = {}
	for key, value in saved do
		if typeof(key) ~= "string" or typeof(value) ~= "boolean" then
			return nil
		end
		map[key] = value
	end
	return map
end

local QUEST_STATES = { active = true, completed = true, turnedIn = true }

local function readNonNegativeInteger(value: any): number?
	if typeof(value) == "number" and value == value and value >= 0 and value <= MAX_CURRENCY and math.floor(value) == value then
		return value
	end
	return nil
end

-- One quest record from a saved profile. Returns nil when the record is unusable (it is dropped, the profile still loads).
-- Handles the schema v6 shape { state, step, progress } and the v7 shape.
local function readQuestRecord(raw: any): QuestRecord?
	if typeof(raw) ~= "table" then
		return nil
	end
	local state = raw.state
	if typeof(state) ~= "string" or not QUEST_STATES[state] then
		return nil
	end
	local objectives: { [string]: number } = {}
	if typeof(raw.objectives) == "table" then
		for objectiveId, counter in raw.objectives do
			local value = readNonNegativeInteger(counter)
			if typeof(objectiveId) == "string" and value ~= nil then
				objectives[objectiveId] = value
			end
		end
	end
	-- A turned-in quest always counts as rewarded (prevents a second payout after migration or a damaged flag).
	local rewardClaimed = raw.rewardClaimed == true or state == "turnedIn"
	local record: QuestRecord = {
		state = state :: Types.QuestState,
		objectives = objectives,
		acceptedAt = readNonNegativeInteger(raw.acceptedAt) or 0,
		completedAt = readNonNegativeInteger(raw.completedAt),
		turnedInAt = readNonNegativeInteger(raw.turnedInAt),
		rewardClaimed = rewardClaimed,
		dayKey = if typeof(raw.dayKey) == "string" then raw.dayKey else nil,
		step = readNonNegativeInteger(raw.step),
		progress = readNonNegativeInteger(raw.progress),
	}
	return record
end

-- Quest records + ledger + flags. Never fails the whole profile: bad entries are dropped with a warning.
local function readQuestData(saved: any, profile: Profile)
	local quests: { [string]: QuestRecord } = {}
	for questId, raw in saved.quests do
		local record = if typeof(questId) == "string" then readQuestRecord(raw) else nil
		if record then
			quests[questId] = record
		else
			warn("[PlayerDataService] dropped unreadable quest record", tostring(questId))
		end
	end
	profile.quests = quests

	local ledger: { [string]: number } = {}
	if typeof(saved.questLedger) == "table" then
		for questId, count in saved.questLedger do
			local value = readNonNegativeInteger(count)
			if typeof(questId) == "string" and value ~= nil and value >= 1 then
				ledger[questId] = value
			end
		end
	end
	for questId, record in quests do
		if record.state == "turnedIn" and (ledger[questId] or 0) < 1 then
			ledger[questId] = 1
		end
	end
	profile.questLedger = ledger

	local flags: { [string]: boolean } = {}
	if typeof(saved.flags) == "table" then
		for flagId, value in saved.flags do
			if typeof(flagId) == "string" and typeof(value) == "boolean" then
				flags[flagId] = value
			end
		end
	end
	profile.flags = flags
end

local function reconcile(saved: any): Profile?
	if typeof(saved) ~= "table" then
		return nil
	end
	local savedVersion = saved.schemaVersion
	if
		savedVersion ~= nil
		and savedVersion ~= 1
		and savedVersion ~= 2
		and savedVersion ~= 3
		and savedVersion ~= 4
		and savedVersion ~= 5
		and savedVersion ~= 6
		and savedVersion ~= 7
		and savedVersion ~= SCHEMA_VERSION
	then
		return nil
	end
	local isLegacyV1 = savedVersion == nil or savedVersion == 1
	if not isInteger(saved.level, 1, MAX_LEVEL) or not isInteger(saved.xp, 0, MAX_CURRENCY) then
		return nil
	end
	if not isInteger(saved.arcana, 0, MAX_CURRENCY) then
		return nil
	end

	local profile = PlayerDataService.CreateDefaultProfile()
	profile.level = saved.level
	profile.xp = saved.xp
	profile.arcana = saved.arcana

	if typeof(saved.shards) ~= "table" then
		return nil
	end
	for _, elementId in ELEMENTS do
		local amount = saved.shards[elementId]
		if amount == nil then
			profile.shards[elementId] = 0
		elseif isInteger(amount, 0, MAX_CURRENCY) then
			profile.shards[elementId] = amount
		else
			return nil
		end
	end

	local rawInventory = readItems(saved.inventory)
	if not rawInventory then
		return nil
	end

	local guidToModuleId: { [string]: string } = {}
	local filteredInventory: { Item } = {}
	for _, item in rawInventory do
		if Modules[item.defId] ~= nil then
			-- Migrate legacy module items (and guard v2 inventory) into permanent unlocks.
			profile.unlockedModules[item.defId] = true
			if isLegacyV1 then
				guidToModuleId[item.guid] = item.defId
			end
		else
			table.insert(filteredInventory, item)
		end
	end
	profile.inventory = filteredInventory

	if saved.unlockedModules ~= nil then
		local savedUnlocked = readStringMap(saved.unlockedModules)
		if not savedUnlocked then
			return nil
		end
		for moduleId, unlocked in savedUnlocked do
			if unlocked and moduleId ~= "" and Modules[moduleId] ~= nil then
				profile.unlockedModules[moduleId] = true
			end
		end
	elseif not isLegacyV1 then
		return nil
	end

	if saved.loadout == nil then
		profile.loadout = {}
	elseif typeof(saved.loadout) ~= "table" then
		return nil
	else
		for _, slot in SLOT_ORDER do
			local entry = saved.loadout[slot]
			if entry ~= nil then
				if typeof(entry) ~= "string" then
					return nil
				end
				local resolvedId = if isLegacyV1 and guidToModuleId[entry] then guidToModuleId[entry] else entry
				if profile.unlockedModules[resolvedId] then
					writeLoadoutSlot(profile.loadout, slot, resolvedId)
				end
			end
		end
	end

	-- Mirror legacy module unlocks into modular spell components without removing legacy IDs
	for legacyId, componentIds in LEGACY_COMPONENT_UNLOCKS do
		if profile.unlockedModules[legacyId] then
			for _, componentId in componentIds do
				if Modules[componentId] ~= nil then
					profile.unlockedModules[componentId] = true
				end
			end
		end
	end

	-- Merge structured profile.modules unlocks (v5+) and keep unlockedModules <-> modules in sync
	if saved.modules ~= nil then
		if typeof(saved.modules) ~= "table" then
			return nil
		end
		for _, def in ModuleRegistry.GetAll() do
			local savedBucket = saved.modules[def.bucket]
			if savedBucket ~= nil then
				if typeof(savedBucket) ~= "table" then
					return nil
				end
				if savedBucket[def.id] == true then
					profile.unlockedModules[def.moduleId] = true
				end
			end
		end
	end
	syncModulesBook(profile)

	local bypassProgression = ModuleRegistry.IsDevUnlockAll()

	if saved.spells ~= nil then
		if typeof(saved.spells) ~= "table" then
			return nil
		end
		for spellSlot in VALID_SPELL_SLOTS do
			local rawRecipe = saved.spells[spellSlot]
			if rawRecipe ~= nil then
				if typeof(rawRecipe) ~= "table" then
					return nil
				end
				local normalized = grandfatherRecipe(
					rawRecipe,
					profile.unlockedModules,
					profile.level,
					spellSlot,
					bypassProgression
				)
				if normalized then
					writeSpellSlot(profile.spells, spellSlot, normalized)
				end
			end
		end
	else
		-- Upgrade v1/v2 saves cleanly into initial SpellRecipe entries
		if profile.unlockedModules.mod_projectile and profile.unlockedModules.elem_ember then
			local primaryAugments: { string } = {}
			if profile.loadout.offense == "ash_lance" and profile.unlockedModules.mod_explosion then
				table.insert(primaryAugments, "mod_explosion")
			end
			local primary = validateAndNormalizeRecipe({
				delivery = "mod_projectile",
				element = "elem_ember",
				augments = primaryAugments,
			}, profile.unlockedModules, profile.level, "primary")
			if primary then
				profile.spells.primary = primary
			end
		end

		if
			(profile.loadout.defense == "kiln_ward" or (profile.unlockedModules.kiln_ward and profile.level >= 5))
			and profile.unlockedModules.mod_ward
			and profile.unlockedModules.elem_ember
		then
			local defense = validateAndNormalizeRecipe({
				delivery = "mod_ward",
				element = "elem_ember",
				augments = {},
			}, profile.unlockedModules, profile.level, "defense")
			if defense then
				profile.spells.defense = defense
			end
		end
	end

	if typeof(saved.towers) ~= "table" or typeof(saved.quests) ~= "table" or typeof(saved.achievements) ~= "table" then
		return nil
	end
	profile.towers = deepCopy(saved.towers)
	readQuestData(saved, profile)
	profile.achievements = deepCopy(saved.achievements)

	if typeof(saved.dailies) ~= "table" or typeof(saved.dailies.dayKey) ~= "string" then
		return nil
	end
	local offered = readStringList(saved.dailies.offered)
	local completed = readStringList(saved.dailies.completed)
	if not offered or not completed then
		return nil
	end
	profile.dailies = {
		dayKey = saved.dailies.dayKey,
		offered = offered,
		completed = completed,
	}

	if typeof(saved.titles) ~= "table" then
		return nil
	end
	local owned = readStringList(saved.titles.owned)
	if not owned then
		return nil
	end
	if saved.titles.equipped ~= nil and typeof(saved.titles.equipped) ~= "string" then
		return nil
	end
	profile.titles = {
		owned = owned,
		equipped = saved.titles.equipped,
	}

	local seen = readStringMap(saved.seenBosses)
	if not seen then
		return nil
	end
	profile.seenBosses = seen

	if saved.mastery ~= nil then
		if typeof(saved.mastery) ~= "table" then
			return nil
		end
		for _, categoryId in Mastery.Order do
			local rawEntry = saved.mastery[categoryId]
			if rawEntry ~= nil then
				if typeof(rawEntry) ~= "table" then
					return nil
				end
				if not isInteger(rawEntry.xp, 0, MAX_CURRENCY) or not isInteger(rawEntry.rank, 0, Mastery.MaxRank) then
					return nil
				end
				profile.mastery[categoryId] = {
					xp = rawEntry.xp,
					rank = rawEntry.rank,
				}
			end
		end
	end

	if typeof(saved.orderId) == "string" and Orders.ById[saved.orderId] ~= nil then
		profile.orderId = saved.orderId
	end

	return profile
end

function PlayerDataService.ReconcileProfile(saved: any): Profile?
	return reconcile(saved)
end

-- Optional rewrite of the snapshot sent to the client (trial spells, see TrialAccess). The saved profile is never changed.
local viewHook: ((Player, Profile) -> ())? = nil

local function push(player: Player, profile: Profile)
	local folder = ReplicatedStorage:FindFirstChild(Net.FolderName)
	if not folder then
		return
	end
	local remote = folder:FindFirstChild("ProfileSnapshot")
	if remote and remote:IsA("RemoteEvent") then
		local snapshot = deepCopy(profile)
		if viewHook then
			local ok, err = pcall(viewHook, player, snapshot)
			if not ok then
				warn("[PlayerDataService] view hook failed: " .. tostring(err))
			end
		end
		remote:FireClient(player, snapshot)
	end
end

function PlayerDataService:SetViewHook(hook: (Player, Profile) -> ())
	viewHook = hook
end

-- Sends the current profile to the client again (for example after a trial spell is granted or revoked).
function PlayerDataService:Refresh(player: Player)
	local session = sessions[player]
	if session and session.lockHeld then
		push(player, session.profile)
	end
end

local function updateStore(key: string, transform: (any) -> Envelope?): (boolean, any)
	local lastError: any = nil
	for attempt = 1, MAX_ATTEMPTS do
		local ok, result = pcall(function()
			return store:UpdateAsync(key, transform)
		end)
		if ok then
			return true, result
		end
		lastError = result
		if attempt < MAX_ATTEMPTS then
			task.wait(attempt)
		end
	end
	return false, lastError
end

local function updateStoreStudio(
	key: string,
	transform: (any) -> Envelope?,
	onTimeout: () -> ()
): (boolean, boolean, any)
	local finished = false
	local timedOut = false
	local ok = false
	local res: any = nil
	local waiter = coroutine.running()

	task.spawn(function()
		local callOk, callRes = pcall(function()
			return store:UpdateAsync(key, transform)
		end)
		if finished then
			return
		end
		finished = true
		ok = callOk
		res = callRes
		if coroutine.status(waiter) == "suspended" then
			task.spawn(waiter)
		end
	end)

	local timeoutThread = task.delay(STUDIO_LOAD_TIMEOUT_SECONDS, function()
		if finished then
			return
		end
		finished = true
		timedOut = true
		onTimeout()
		if coroutine.status(waiter) == "suspended" then
			task.spawn(waiter)
		end
	end)

	if not finished then
		coroutine.yield()
	end
	if not timedOut then
		task.cancel(timeoutThread)
	end

	return timedOut, ok, res
end

local function commit(player: Player, session: Session, releaseLock: boolean): boolean
	if session.localOnly then
		if releaseLock then
			session.lockHeld = false
		end
		return true
	end
	while session.saving do
		task.wait()
	end
	session.saving = true

	local outcome = "cancelled"
	local payload = deepCopy(session.profile)
	local ok, result = updateStore(keyFor(player), function(old: any): Envelope?
		if typeof(old) ~= "table" or old.lockJobId ~= SESSION_ID then
			outcome = "lost"
			return nil
		end
		outcome = "ok"
		local envelope = old :: Envelope
		envelope.schemaVersion = SCHEMA_VERSION
		envelope.profile = payload
		if releaseLock then
			envelope.lockJobId = nil
			envelope.lockExpiresAt = nil
		else
			envelope.lockExpiresAt = os.time() + LOCK_TTL_SECONDS
		end
		return envelope
	end)

	session.saving = false
	if not ok then
		warn("[PlayerDataService] save failed for", player.UserId, result)
		return false
	end
	if outcome ~= "ok" or typeof(result) ~= "table" then
		session.lockHeld = false
		sessions[player] = nil
		warn("[PlayerDataService] lost session for", player.UserId, outcome)
		return false
	end
	if releaseLock then
		session.lockHeld = false
	end
	return true
end

function PlayerDataService:Init() end

function PlayerDataService:SetReadyHandler(handler: (player: Player) -> ())
	onReady = handler
end

function PlayerDataService:IsReady(player: Player): boolean
	local session = sessions[player]
	return session ~= nil and session.lockHeld
end

function PlayerDataService:GetProfile(player: Player): Profile?
	local session = sessions[player]
	if not session or not session.lockHeld then
		return nil
	end
	return deepCopy(session.profile)
end

-- Runs fn on the LIVE profile in one synchronous step and pushes the result to the client.
-- fn must not yield (no task.wait, no network calls) so no other request can interleave.
-- Used by the quest system for atomic accept / progress / turn-in (docs/QUEST_SYSTEM.md section 5).
function PlayerDataService:Transact(player: Player, fn: (Profile) -> any): (boolean, any)
	local session = sessions[player]
	if not session or not session.lockHeld then
		return false, "not_ready"
	end
	local ok, result = pcall(fn, session.profile)
	if not ok then
		warn(string.format("[PlayerDataService] Transact failed for %s: %s", player.Name, tostring(result)))
		return false, "internal_error"
	end
	push(player, session.profile)
	return true, result
end

function PlayerDataService:Load(player: Player): boolean
	if sessions[player] and sessions[player].lockHeld then
		return true
	end
	if loading[player] then
		while loading[player] do
			task.wait()
		end
		return PlayerDataService:IsReady(player)
	end
	loading[player] = true

	local outcome: LoadOutcome = "cancelled"
	local aborted = false
	local function transform(old: any): Envelope?
		if aborted then
			outcome = "cancelled"
			return nil
		end
		local now = os.time()
		if old == nil then
			outcome = "ok"
			return {
				schemaVersion = SCHEMA_VERSION,
				lockJobId = SESSION_ID,
				lockExpiresAt = now + LOCK_TTL_SECONDS,
				profile = PlayerDataService.CreateDefaultProfile(),
			}
		end
		if typeof(old) ~= "table" then
			outcome = "corrupt"
			return nil
		end
		local owner = old.lockJobId
		local expires = old.lockExpiresAt
		local held = typeof(owner) == "string" and owner ~= SESSION_ID and typeof(expires) == "number" and expires > now
		if held then
			if not IS_STUDIO then
				outcome = "locked"
				return nil
			end
			warn("[PlayerDataService] Studio overriding stale lock for", player.UserId)
		end
		local profile = reconcile(old.profile)
		if not profile then
			outcome = "corrupt"
			return nil
		end
		outcome = "ok"
		local envelope = old :: Envelope
		envelope.schemaVersion = SCHEMA_VERSION
		envelope.lockJobId = SESSION_ID
		envelope.lockExpiresAt = now + LOCK_TTL_SECONDS
		envelope.profile = profile
		return envelope
	end

	local timedOut = false
	local ok: boolean
	local result: any
	if IS_STUDIO then
		timedOut, ok, result = updateStoreStudio(keyFor(player), transform, function()
			aborted = true
		end)
	else
		ok, result = updateStore(keyFor(player), transform)
	end

	if IS_STUDIO and (timedOut or not ok) then
		if not player.Parent then
			loading[player] = nil
			return false
		end
		warn(
			string.format(
				"[PlayerDataService] Studio DataStore %s for %d; using local in-memory profile",
				if timedOut then string.format("timed out after %ds", STUDIO_LOAD_TIMEOUT_SECONDS) else tostring(result),
				player.UserId
			)
		)
		local fallback = PlayerDataService.CreateDefaultProfile()
		sessions[player] = {
			profile = fallback,
			saving = false,
			lockHeld = true,
			localOnly = true,
		}
		loading[player] = nil
		push(player, fallback)
		return true
	end

	if not ok or outcome ~= "ok" or typeof(result) ~= "table" then
		loading[player] = nil
		warn("[PlayerDataService] load failed for", player.UserId, outcome, result)
		return false
	end

	local committed = reconcile((result :: Envelope).profile)
	if not committed then
		loading[player] = nil
		warn("[PlayerDataService] committed profile rejected for", player.UserId)
		return false
	end

	if not player.Parent then
		local abandoned: Session = { profile = committed, saving = false, lockHeld = true }
		commit(player, abandoned, true)
		loading[player] = nil
		return false
	end

	sessions[player] = {
		profile = committed,
		saving = false,
		lockHeld = true,
	}
	loading[player] = nil
	push(player, committed)
	return true
end

function PlayerDataService:Save(player: Player): boolean
	local session = sessions[player]
	if not session or not session.lockHeld then
		return false
	end
	local saved = commit(player, session, false)
	if saved then
		push(player, session.profile)
	end
	return saved
end

function PlayerDataService:Release(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	if session.lockHeld then
		if IS_STUDIO then
			releasing[player] = true
			commit(player, session, true)
			releasing[player] = nil
		else
			commit(player, session, true)
		end
	end
end

function PlayerDataService:AddArcana(player: Player, amount: number, _reason: GrantReason): ActionResult
	local session = sessions[player]
	if not session or not session.lockHeld then
		return { ok = false, error = "not_ready" }
	end
	if not isInteger(amount, 1, MAX_CURRENCY) or session.profile.arcana + amount > MAX_CURRENCY then
		return { ok = false, error = "bad_item" }
	end
	session.profile.arcana += amount
	push(player, session.profile)
	return { ok = true }
end

function PlayerDataService:TrySpendArcana(player: Player, amount: number, _reason: GrantReason): ActionResult
	local session = sessions[player]
	if not session or not session.lockHeld then
		return { ok = false, error = "not_ready" }
	end
	if not isInteger(amount, 1, MAX_CURRENCY) or session.profile.arcana < amount then
		return { ok = false, error = "bad_item" }
	end
	session.profile.arcana -= amount
	push(player, session.profile)
	return { ok = true }
end

function PlayerDataService:AddShards(player: Player, elementId: string, amount: number, _reason: GrantReason): ActionResult
	local session = sessions[player]
	if not session or not session.lockHeld then
		return { ok = false, error = "not_ready" }
	end
	if session.profile.shards[elementId] == nil or not isInteger(amount, 1, MAX_CURRENCY) then
		return { ok = false, error = "bad_item" }
	end
	if session.profile.shards[elementId] + amount > MAX_CURRENCY then
		return { ok = false, error = "bad_item" }
	end
	session.profile.shards[elementId] += amount
	push(player, session.profile)
	return { ok = true }
end

function PlayerDataService:AddXP(player: Player, amount: number, _reason: GrantReason): ActionResult
	local session = sessions[player]
	if not session or not session.lockHeld then
		return { ok = false, error = "not_ready" }
	end
	if not isInteger(amount, 1, MAX_CURRENCY) or session.profile.xp + amount > MAX_CURRENCY then
		return { ok = false, error = "bad_item" }
	end
	session.profile.xp += amount
	local levelBefore = session.profile.level
	while session.profile.level < Levels.cap and session.profile.xp >= Levels.xpPerLevel do
		session.profile.xp -= Levels.xpPerLevel
		session.profile.level += 1
	end
	push(player, session.profile)
	if session.profile.level > levelBefore then
		PlayerDataService.LevelUp:Fire(player, session.profile.level)
	end
	return { ok = true }
end

function PlayerDataService:RecordTowerClear(
	player: Player,
	towerId: string,
	floorNumber: number,
	floorId: string
): ActionResult
	local session = sessions[player]
	if not session or not session.lockHeld then
		return { ok = false, error = "not_ready" }
	end
	if typeof(towerId) ~= "string" or Towers[towerId] == nil then
		return { ok = false, error = "bad_item" }
	end
	if not isInteger(floorNumber, 1, 1000) or typeof(floorId) ~= "string" or floorId == "" then
		return { ok = false, error = "bad_item" }
	end
	local record = session.profile.towers[towerId]
	if not record then
		record = {
			bestFloor = 0,
			clears = {},
			pity = 0,
		}
		session.profile.towers[towerId] = record
	end
	if floorNumber > record.bestFloor then
		record.bestFloor = floorNumber
	end
	record.clears[floorId] = (record.clears[floorId] or 0) + 1
	push(player, session.profile)
	return { ok = true }
end

function PlayerDataService:HasOwnedModule(player: Player, idOrModuleId: string): boolean
	local session = sessions[player]
	if not session or not session.lockHeld then
		return false
	end
	if typeof(idOrModuleId) ~= "string" or idOrModuleId == "" then
		return false
	end
	local def = ModuleRegistry.Get(idOrModuleId)
	local targetId = if def then def.moduleId else idOrModuleId
	if session.profile.unlockedModules[targetId] == true then
		return true
	end
	if def and session.profile.modules then
		local bucketMap = ModuleRegistry.GetProfileBucket(session.profile.modules, def.bucket)
		if bucketMap and bucketMap[def.id] == true then
			return true
		end
	end
	return false
end

function PlayerDataService:HasModule(player: Player, moduleId: string): boolean
	local session = sessions[player]
	if not session or not session.lockHeld then
		return false
	end
	if typeof(moduleId) ~= "string" or moduleId == "" then
		return false
	end
	if ModuleRegistry.IsDevUnlockAll() and ModuleRegistry.Get(moduleId) ~= nil then
		return true
	end
	return PlayerDataService:HasOwnedModule(player, moduleId)
end

function PlayerDataService:UnlockModule(player: Player, moduleId: string, _reason: GrantReason): ActionResult
	local session = sessions[player]
	if not session or not session.lockHeld then
		return { ok = false, error = "not_ready" }
	end
	if typeof(moduleId) ~= "string" or moduleId == "" then
		return { ok = false, error = "bad_module" }
	end
	local def = ModuleRegistry.Get(moduleId)
	local targetId = if def then def.moduleId else moduleId
	if Modules[targetId] == nil then
		return { ok = false, error = "bad_module" }
	end
	if session.profile.unlockedModules[targetId] then
		return { ok = false, error = "already_unlocked" }
	end
	session.profile.unlockedModules[targetId] = true
	syncModulesBook(session.profile)
	push(player, session.profile)
	return { ok = true }
end

function PlayerDataService:SetOrder(player: Player, orderId: string, _reason: GrantReason): ActionResult
	local session = sessions[player]
	if not session or not session.lockHeld then
		return { ok = false, error = "not_ready" }
	end
	local orderDef = Orders.ById[orderId]
	if not orderDef then
		return { ok = false, error = "bad_order" }
	end
	if session.profile.orderId ~= nil then
		return { ok = false, error = "already_in_order" }
	end
	session.profile.orderId = orderId
	push(player, session.profile)
	return { ok = true }
end

function PlayerDataService:SetLoadoutSlot(player: Player, slot: string, moduleId: string?): ActionResult
	local session = sessions[player]
	if not session or not session.lockHeld then
		return { ok = false, error = "not_ready" }
	end
	if typeof(slot) ~= "string" or not VALID_SLOTS[slot] then
		return { ok = false, error = "bad_slot" }
	end
	if moduleId ~= nil then
		if typeof(moduleId) ~= "string" or moduleId == "" or Modules[moduleId] == nil then
			return { ok = false, error = "bad_module" }
		end
		if not session.profile.unlockedModules[moduleId] then
			return { ok = false, error = "not_unlocked" }
		end
	end
	if getLoadoutSlot(session.profile.loadout, slot) == moduleId then
		return { ok = true }
	end
	writeLoadoutSlot(session.profile.loadout, slot, moduleId)
	push(player, session.profile)
	return { ok = true }
end

function PlayerDataService:SetSpellRecipe(player: Player, spellSlot: string, recipe: SpellRecipe?): ActionResult
	local session = sessions[player]
	if not session or not session.lockHeld then
		return { ok = false, error = "not_ready" }
	end
	if typeof(spellSlot) ~= "string" or not VALID_SPELL_SLOTS[spellSlot] then
		return { ok = false, error = "bad_slot" }
	end

	local nextRecipe: SpellRecipe? = nil
	if recipe ~= nil then
		local normalized, err = validateAndNormalizeRecipe(
			recipe,
			session.profile.unlockedModules,
			session.profile.level,
			spellSlot,
			ModuleRegistry.IsDevUnlockAll()
		)
		if not normalized then
			return { ok = false, error = err or "invalid_recipe" }
		end
		nextRecipe = normalized
	end

	local current = getSpellSlot(session.profile.spells, spellSlot)
	if current == nil and nextRecipe == nil then
		return { ok = true }
	end

	writeSpellSlot(session.profile.spells, spellSlot, nextRecipe)
	push(player, session.profile)
	return { ok = true }
end

function PlayerDataService:AddMasteryXPBatch(player: Player, awards: { [MasteryCategoryId]: number }): boolean
	local session = sessions[player]
	if not session or not session.lockHeld then
		return false
	end
	if not session.profile.mastery then
		session.profile.mastery = Mastery.CreateDefaultBook()
	end

	local changed = false
	for categoryId, amount in awards do
		if Mastery.Categories[categoryId] ~= nil and typeof(amount) == "number" and amount > 0 then
			local delta = math.floor(amount)
			if delta > 0 then
				local entry = session.profile.mastery[categoryId]
				if not entry then
					entry = { xp = 0, rank = 0 }
					session.profile.mastery[categoryId] = entry
				end
				local nextXp = math.min(MAX_CURRENCY, entry.xp + delta)
				if nextXp ~= entry.xp then
					entry.xp = nextXp
					changed = true
				end
			end
		end
	end

	if changed then
		push(player, session.profile)
	end
	return changed
end

function PlayerDataService:RankUpMastery(player: Player, categoryId: string): ActionResult
	local session = sessions[player]
	if not session or not session.lockHeld then
		return { ok = false, error = "not_ready" }
	end
	if typeof(categoryId) ~= "string" then
		return { ok = false, error = "bad_item" }
	end
	local def = Mastery.Categories[categoryId :: MasteryCategoryId]
	if not def then
		return { ok = false, error = "bad_item" }
	end

	if not session.profile.mastery then
		session.profile.mastery = Mastery.CreateDefaultBook()
	end
	local catId = categoryId :: MasteryCategoryId
	local record = session.profile.mastery[catId]
	if not record then
		record = { xp = 0, rank = 0 }
		session.profile.mastery[catId] = record
	end

	local req = Mastery.GetNextRequirement(record.rank)
	if not req then
		return { ok = false, error = "max_rank" }
	end
	if record.xp < req.xpRequired then
		return { ok = false, error = "not_enough_xp" }
	end

	local totalShards = Mastery.GetTotalShards(session.profile.shards)
	if totalShards < req.shardCost then
		return { ok = false, error = "not_enough_shards" }
	end

	local remaining = req.shardCost
	local spendOrder: { string } = {}
	if def.preferredShardElement then
		table.insert(spendOrder, def.preferredShardElement)
	end
	for _, elemId in Mastery.ShardSpendOrder do
		if elemId ~= def.preferredShardElement then
			table.insert(spendOrder, elemId)
		end
	end

	for _, elemId in spendOrder do
		if remaining <= 0 then
			break
		end
		local have = session.profile.shards[elemId] or 0
		if have > 0 then
			local take = math.min(have, remaining)
			session.profile.shards[elemId] = have - take
			remaining -= take
		end
	end

	record.rank = req.rank
	push(player, session.profile)
	return { ok = true }
end

PlayerDataService.ReconcileProfile = reconcile

function PlayerDataService:SetMinimumLevelForDebug(player: Player, minLevel: number): ActionResult
	if not IS_STUDIO then
		return { ok = false, error = "not_implemented" }
	end
	local session = sessions[player]
	if not session or not session.lockHeld then
		return { ok = false, error = "not_ready" }
	end
	if not isInteger(minLevel, 1, MAX_LEVEL) then
		return { ok = false, error = "bad_item" }
	end
	if session.profile.level >= minLevel then
		return { ok = true }
	end
	session.profile.level = minLevel
	push(player, session.profile)
	return { ok = true }
end

function PlayerDataService:UnlockPaidSlot3(player: Player): ActionResult
	local ok, res = PlayerDataService:Transact(player, function(profile)
		if profile.flags.paid_slot_3 == true then
			return true
		end
		profile.flags.paid_slot_3 = true
		return true
	end)
	if not ok then
		return { ok = false, error = tostring(res) }
	end
	return { ok = true }
end

local function bootPlayer(player: Player)
	local loaded = PlayerDataService:Load(player)
	if loaded and onReady then
		onReady(player)
	end
end

function PlayerDataService:Start()
	if started then
		return
	end
	started = true

	Players.PlayerAdded:Connect(bootPlayer)
	Players.PlayerRemoving:Connect(function(player)
		PlayerDataService:Release(player)
	end)

	game:BindToClose(function()
		for _, player in Players:GetPlayers() do
			PlayerDataService:Release(player)
		end
		if IS_STUDIO then
			local deadline = os.clock() + 5
			while next(releasing) ~= nil and os.clock() < deadline do
				task.wait()
			end
		end
	end)

	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_SECONDS)
			for _, player in Players:GetPlayers() do
				local session = sessions[player]
				if session and session.lockHeld then
					PlayerDataService:Save(player)
				end
			end
		end
	end)

	for _, player in Players:GetPlayers() do
		task.spawn(bootPlayer, player)
	end
end

function PlayerDataService:OnPlayerReady(_player: Player) end

return PlayerDataService
