--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Signal = require(script.Parent.Parent.Internal.Signal)
local PlayerDataService = require(script.Parent.PlayerDataService)
local Types = require(ReplicatedStorage.Shared.Types)
local Net = require(ReplicatedStorage.Shared.Net)
local Modules = require(ReplicatedStorage.Shared.Config.Modules)
local Levels = require(ReplicatedStorage.Shared.Config.Levels)

type ActionResult = Types.ActionResult
type GrantReason = Types.GrantReason
type Loadout = Types.Loadout

local STARTER_MODULE_ID = "cinder_spark"
local DEBUG_TEST_LEVEL = 5
local DEBUG_TEST_MODULES = { "ash_lance", "kiln_ward" }

local started = false

local ModuleService = {
	Name = "ModuleService",
	ModuleUnlocked = Signal.new(),
	ModuleEquipped = Signal.new(),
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
	if not ModuleService:HasModule(player, STARTER_MODULE_ID) then
		ModuleService:Unlock(player, STARTER_MODULE_ID, "starter")
	end
end

function ModuleService:HasModule(player: Player, moduleId: string): boolean
	return PlayerDataService:HasModule(player, moduleId)
end

function ModuleService:Unlock(player: Player, moduleId: string, reason: GrantReason): ActionResult
	if typeof(moduleId) ~= "string" or moduleId == "" or Modules[moduleId] == nil then
		return { ok = false, error = "bad_module" }
	end
	local result = PlayerDataService:UnlockModule(player, moduleId, reason)
	if result.ok then
		ModuleService.ModuleUnlocked:Fire(player, moduleId, reason)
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
		if typeof(moduleId) ~= "string" or moduleId == "" then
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

	local previousModuleId = getLoadoutSlot(profile.loadout, slot)
	local result = PlayerDataService:SetLoadoutSlot(player, slot, moduleId)
	if result.ok and previousModuleId ~= moduleId then
		ModuleService.ModuleEquipped:Fire(player, moduleId, slot)
	end
	return result
end

return ModuleService
