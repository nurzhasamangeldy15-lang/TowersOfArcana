--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Signal = require(script.Parent.Parent.Internal.Signal)
local Types = require(ReplicatedStorage.Shared.Types)
type ActionResult = Types.ActionResult

local ModuleService = {
	Name = "ModuleService",
	ModuleEquipped = Signal.new(),
}

function ModuleService:Init() end

function ModuleService:Start() end

function ModuleService:OnPlayerReady(_player: Player) end

function ModuleService:Equip(_player: Player, _itemGuid: string, _slot: string): ActionResult
	return { ok = false, error = "not_implemented" }
end

function ModuleService:Sell(_player: Player, _itemGuid: string): ActionResult
	return { ok = false, error = "not_implemented" }
end

function ModuleService:GiveItem(_player: Player, _defId: string, _reason: Types.GrantReason): ActionResult
	return { ok = false, error = "not_implemented" }
end

return ModuleService
