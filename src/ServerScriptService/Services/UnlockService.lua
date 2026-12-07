--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(script.Parent.Parent.Internal.Signal)
local PlayerDataService = require(script.Parent.PlayerDataService)
local Types = require(ReplicatedStorage.Shared.Types)
local ModuleRegistry = require(ReplicatedStorage.Shared.ModuleRegistry)

type ActionResult = Types.ActionResult
type GrantReason = Types.GrantReason

local UnlockService = {
	Name = "UnlockService",
	ModuleUnlocked = Signal.new(),
}

function UnlockService:Init() end

function UnlockService:Start() end

function UnlockService:OnPlayerReady(player: Player)
	for _, def in ModuleRegistry.GetAll() do
		if def.starter and not UnlockService:IsOwned(player, def.id) then
			UnlockService:Unlock(player, def.id, "starter")
		end
	end
end

function UnlockService:IsOwned(player: Player, idOrModuleId: string): boolean
	if typeof(idOrModuleId) ~= "string" or idOrModuleId == "" then
		return false
	end
	return PlayerDataService:HasOwnedModule(player, idOrModuleId)
end

function UnlockService:IsUnlocked(player: Player, idOrModuleId: string): boolean
	if typeof(idOrModuleId) ~= "string" or idOrModuleId == "" then
		return false
	end
	if ModuleRegistry.IsDevUnlockAll() and ModuleRegistry.Get(idOrModuleId) ~= nil then
		return PlayerDataService:IsReady(player)
	end
	return PlayerDataService:HasModule(player, idOrModuleId)
end

-- Owned means the module was found. Usable means it can be used right now:
-- owned AND its access requirements (currently the level) are met.
-- A module stays Owned even when it is not Usable.
function UnlockService:IsUsable(player: Player, idOrModuleId: string): boolean
	if not UnlockService:IsUnlocked(player, idOrModuleId) then
		return false
	end
	if ModuleRegistry.IsDevUnlockAll() then
		return true
	end
	local def = ModuleRegistry.Get(idOrModuleId)
	if def == nil or def.requiredLevel == nil then
		return true
	end
	local profile = PlayerDataService:GetProfile(player)
	return profile ~= nil and profile.level >= def.requiredLevel
end

function UnlockService:Unlock(player: Player, idOrModuleId: string, reason: GrantReason): ActionResult
	if typeof(idOrModuleId) ~= "string" or idOrModuleId == "" then
		return { ok = false, error = "bad_module" }
	end
	local def = ModuleRegistry.Get(idOrModuleId)
	local targetId = if def then def.moduleId else idOrModuleId
	local result = PlayerDataService:UnlockModule(player, targetId, reason)
	if result.ok then
		UnlockService.ModuleUnlocked:Fire(player, targetId, reason)
	end
	return result
end

function UnlockService:GetProgress(player: Player): (number, number)
	local profile = PlayerDataService:GetProfile(player)
	return ModuleRegistry.CountUnlocked(profile, false)
end

return UnlockService
