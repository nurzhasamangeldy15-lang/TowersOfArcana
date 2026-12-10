--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Signal = require(script.Parent.Parent.Internal.Signal)
local PlayerDataService = require(script.Parent.PlayerDataService)
local UnlockService = require(script.Parent.UnlockService)
local Types = require(ReplicatedStorage.Shared.Types)
local CharacterData = require(ReplicatedStorage.Shared.CharacterData)
local Net = require(ReplicatedStorage.Shared.Net)
local SpellCompiler = require(ReplicatedStorage.Shared.SpellCompiler)
local ModuleRegistry = require(ReplicatedStorage.Shared.ModuleRegistry)
local Modules = require(ReplicatedStorage.Shared.Config.Modules)
local Levels = require(ReplicatedStorage.Shared.Config.Levels)

type ActionResult = Types.ActionResult
type ErrorCode = Types.ErrorCode
type GrantReason = Types.GrantReason
type Loadout = Types.Loadout
type SpellRecipe = Types.SpellRecipe

local IS_STUDIO = RunService:IsStudio()
local STARTER_COMPONENTS = { "mod_projectile", "elem_ember" }
local DEBUG_SPELL_ID = "arcane_delete"
local DEBUG_TEST_LEVEL = 12
local DEBUG_TEST_MODULES = {
	"mod_explosion",
	"mod_split",
	"mod_ward",
	"mod_beam",
	"elem_stone",
	"elem_wind",
	"mod_chain",
}
local LEGACY_COMPONENT_UNLOCKS: { [string]: { string } } = {
	cinder_spark = { "mod_projectile", "elem_ember" },
	ash_lance = { "mod_explosion", "elem_ember" },
	kiln_ward = { "mod_ward", "elem_ember" },
}
local SPELL_SLOT_TO_LEVEL_SLOT: { [string]: string } = {
	primary = "core",
	defense = "defense",
}

local started = false

local ModuleService = {
	Name = "ModuleService",
	ModuleUnlocked = Signal.new(),
	ModuleEquipped = Signal.new(),
	RecipeUpdated = Signal.new(),
}

local function getRequiredSlotLevel(slot: string): number?
	for _, entry in Levels.slots do
		if entry.slot == slot then
			return entry.level
		end
	end
	return nil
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

function ModuleService:Init() end

function ModuleService:Start()
	if started then
		return
	end
	started = true

	local folder = ReplicatedStorage:FindFirstChild(Net.FolderName)
	if not folder then
		return
	end

	local requestEquip = folder:FindFirstChild("RequestEquip")
	if requestEquip and requestEquip:IsA("RemoteFunction") then
		requestEquip.OnServerInvoke = function(player: Player, slot: any, moduleId: any): ActionResult
			if typeof(slot) ~= "string" then
				return { ok = false, error = "bad_slot" }
			end
			if moduleId ~= nil and typeof(moduleId) ~= "string" then
				return { ok = false, error = "bad_module" }
			end
			return ModuleService:Equip(player, slot, moduleId)
		end
	end

	local requestSetRecipe = folder:FindFirstChild("RequestSetSpellRecipe")
	if requestSetRecipe and requestSetRecipe:IsA("RemoteFunction") then
		requestSetRecipe.OnServerInvoke = function(player: Player, spellSlot: any, recipe: any): ActionResult
			if typeof(spellSlot) ~= "string" then
				return { ok = false, error = "bad_slot" }
			end
			if recipe ~= nil and typeof(recipe) ~= "table" then
				return { ok = false, error = "invalid_recipe" }
			end
			return ModuleService:SetSpellRecipe(player, spellSlot, recipe)
		end
	end

	if RunService:IsStudio() then
		local requestDebugGrant = folder:FindFirstChild("RequestDebugGrant")
		if requestDebugGrant and requestDebugGrant:IsA("RemoteFunction") then
			requestDebugGrant.OnServerInvoke = function(player: Player): ActionResult
				local levelResult = PlayerDataService:SetMinimumLevelForDebug(player, DEBUG_TEST_LEVEL)
				if not levelResult.ok then
					return levelResult
				end
				for _, moduleId in DEBUG_TEST_MODULES do
					local unlockResult = ModuleService:Unlock(player, moduleId, "debug")
					if not unlockResult.ok and unlockResult.error ~= "already_unlocked" then
						return unlockResult
					end
				end
				return { ok = true }
			end
		end
	end
end

function ModuleService:OnPlayerReady(player: Player)
	local profile = PlayerDataService:GetProfile(player)
	if not profile then
		return
	end
	for _, componentId in STARTER_COMPONENTS do
		if not ModuleService:HasModule(player, componentId) then
			ModuleService:Unlock(player, componentId, "starter")
		end
	end
	local spells = CharacterData.GetSpells(profile)
	if spells and spells.primary == nil then
		PlayerDataService:SetSpellRecipe(player, "primary", {
			delivery = "mod_projectile",
			element = "elem_ember",
			augments = {},
		})
	end
end

function ModuleService:HasModule(player: Player, moduleId: string): boolean
	if IS_STUDIO and moduleId == DEBUG_SPELL_ID and PlayerDataService:IsReady(player) then
		return true
	end
	return UnlockService:IsUnlocked(player, moduleId)
end

function ModuleService:IsUsable(player: Player, moduleId: string): boolean
	if IS_STUDIO and moduleId == DEBUG_SPELL_ID and PlayerDataService:IsReady(player) then
		return true
	end
	return UnlockService:IsUsable(player, moduleId)
end

local function syncLegacyComponents(player: Player, legacyModuleId: string, reason: GrantReason)
	local components = LEGACY_COMPONENT_UNLOCKS[legacyModuleId]
	if not components then
		return
	end
	for _, componentId in components do
		local compResult = PlayerDataService:UnlockModule(player, componentId, reason)
		if compResult.ok then
			ModuleService.ModuleUnlocked:Fire(player, componentId, reason)
		end
	end

	local profile = PlayerDataService:GetProfile(player)
	if not profile then
		return
	end
	local spells = CharacterData.GetSpells(profile)
	if not spells then
		return
	end
	if legacyModuleId == "cinder_spark" and spells.primary == nil then
		PlayerDataService:SetSpellRecipe(player, "primary", {
			delivery = "mod_projectile",
			element = "elem_ember",
			augments = {},
		})
	elseif legacyModuleId == "kiln_ward" and spells.defense == nil and profile.level >= 5 then
		PlayerDataService:SetSpellRecipe(player, "defense", {
			delivery = "mod_ward",
			element = "elem_ember",
			augments = {},
		})
	end
end

function ModuleService:Unlock(player: Player, moduleId: string, reason: GrantReason): ActionResult
	if moduleId == DEBUG_SPELL_ID then
		return { ok = false, error = "bad_module" }
	end
	if typeof(moduleId) ~= "string" or moduleId == "" or Modules[moduleId] == nil then
		return { ok = false, error = "bad_module" }
	end
	local result = UnlockService:Unlock(player, moduleId, reason)
	if result.ok then
		ModuleService.ModuleUnlocked:Fire(player, moduleId, reason)
	end
	if result.ok or result.error == "already_unlocked" then
		syncLegacyComponents(player, moduleId, reason)
		if moduleId == "mod_ward" then
			local profile = PlayerDataService:GetProfile(player)
			local spells = CharacterData.GetSpells(profile)
			if profile and spells and spells.defense == nil and profile.level >= 5 then
				PlayerDataService:SetSpellRecipe(player, "defense", {
					delivery = "mod_ward",
					element = "elem_ember",
					augments = {},
				})
			end
		end
	end
	return result
end

function ModuleService:SetSpellRecipe(player: Player, spellSlot: string, recipe: SpellRecipe?): ActionResult
	local profile = PlayerDataService:GetProfile(player)
	if not profile then
		return { ok = false, error = "not_ready" }
	end
	if typeof(spellSlot) ~= "string" or SPELL_SLOT_TO_LEVEL_SLOT[spellSlot] == nil then
		return { ok = false, error = "bad_slot" }
	end

	local requiredLevel = getRequiredSlotLevel(SPELL_SLOT_TO_LEVEL_SLOT[spellSlot])
	if not requiredLevel or (not ModuleRegistry.IsDevUnlockAll() and profile.level < requiredLevel) then
		return { ok = false, error = "bad_slot" }
	end

	if recipe == nil then
		local clearRes = PlayerDataService:SetSpellRecipe(player, spellSlot, nil)
		if clearRes.ok then
			ModuleService.RecipeUpdated:Fire(player, spellSlot, nil)
		end
		return clearRes
	end

	if typeof(recipe) ~= "table" then
		return { ok = false, error = "invalid_recipe" }
	end

	local hasDelivery = recipe.delivery ~= nil and recipe.delivery ~= ""
	if hasDelivery then
		if typeof(recipe.delivery) ~= "string" or Modules[recipe.delivery] == nil then
			return { ok = false, error = "bad_module" }
		end
		if not ModuleService:HasModule(player, recipe.delivery) then
			return { ok = false, error = "not_unlocked" }
		end
		if not ModuleService:IsUsable(player, recipe.delivery) then
			return { ok = false, error = "not_usable" }
		end
	elseif recipe.delivery ~= nil and typeof(recipe.delivery) ~= "string" then
		return { ok = false, error = "bad_module" }
	end

	local hasElement = recipe.element ~= nil and recipe.element ~= ""
	if hasElement then
		if typeof(recipe.element) ~= "string" or Modules[recipe.element] == nil then
			return { ok = false, error = "bad_module" }
		end
		if not ModuleService:HasModule(player, recipe.element) then
			return { ok = false, error = "not_unlocked" }
		end
		if not ModuleService:IsUsable(player, recipe.element) then
			return { ok = false, error = "not_usable" }
		end
	elseif recipe.element ~= nil and typeof(recipe.element) ~= "string" then
		return { ok = false, error = "bad_module" }
	end

	local augments: { string } = {}
	if recipe.augments ~= nil then
		if typeof(recipe.augments) ~= "table" then
			return { ok = false, error = "invalid_recipe" }
		end
		for _, augId in recipe.augments do
			if typeof(augId) ~= "string" or augId == "" or Modules[augId] == nil then
				return { ok = false, error = "bad_module" }
			end
			if not ModuleService:HasModule(player, augId) then
				return { ok = false, error = "not_unlocked" }
			end
			if not ModuleService:IsUsable(player, augId) then
				return { ok = false, error = "not_usable" }
			end
			table.insert(augments, augId)
		end
	end

	if not hasDelivery and not hasElement and #augments == 0 then
		return { ok = false, error = "invalid_recipe" }
	end

	local compiledRes = SpellCompiler.Compile({
		delivery = if hasDelivery then recipe.delivery else nil,
		element = if hasElement then recipe.element else nil,
		augments = augments,
	}, {
		playerLevel = profile.level,
		ignoreProgression = ModuleRegistry.IsDevUnlockAll(),
	})
	if not compiledRes.ok or not compiledRes.spell then
		local err: ErrorCode = if compiledRes.error == "locked_element"
			then "locked_floor"
			elseif
				compiledRes.error == "invalid_delivery"
				or compiledRes.error == "invalid_element"
				or compiledRes.error == "invalid_augment"
			then "bad_module"
			else "invalid_recipe"
		return { ok = false, error = err }
	end

	local compiled = compiledRes.spell

	local normalized: SpellRecipe = {
		delivery = if compiled.delivery ~= "" then compiled.delivery else nil,
		element = if compiled.elementModule ~= "" then compiled.elementModule else nil,
		augments = compiled.augments,
	}
	local result = PlayerDataService:SetSpellRecipe(player, spellSlot, normalized)
	if result.ok then
		ModuleService.RecipeUpdated:Fire(player, spellSlot, normalized)
	end
	return result
end

function ModuleService:Equip(player: Player, slot: string, moduleId: string?): ActionResult
	local profile = PlayerDataService:GetProfile(player)
	if not profile then
		return { ok = false, error = "not_ready" }
	end

	if typeof(slot) ~= "string" then
		return { ok = false, error = "bad_slot" }
	end
	local requiredLevel = getRequiredSlotLevel(slot)
	if not requiredLevel then
		return { ok = false, error = "bad_slot" }
	end

	if moduleId ~= nil then
		if typeof(moduleId) ~= "string" or moduleId == "" or moduleId == DEBUG_SPELL_ID then
			return { ok = false, error = "bad_module" }
		end
		local def = Modules[moduleId]
		if not def then
			return { ok = false, error = "bad_module" }
		end
		if def.slot ~= slot or profile.level < requiredLevel then
			return { ok = false, error = "bad_slot" }
		end
		if not ModuleService:HasModule(player, moduleId) then
			return { ok = false, error = "not_unlocked" }
		end
	end

	local loadout = CharacterData.GetLoadout(profile)
	local previousModuleId = if loadout then getLoadoutSlot(loadout, slot) else nil
	local result = PlayerDataService:SetLoadoutSlot(player, slot, moduleId)
	if result.ok and previousModuleId ~= moduleId then
		ModuleService.ModuleEquipped:Fire(player, moduleId, slot)
	end
	return result
end

return ModuleService
