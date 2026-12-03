--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Signal = require(script.Parent.Parent.Internal.Signal)
local Types = require(ReplicatedStorage.Shared.Types)
type ActionResult = Types.ActionResult

local CombatService = {
	Name = "CombatService",
	DamageDealt = Signal.new(),
	EnemyDefeated = Signal.new(),
}

function CombatService:Init() end

function CombatService:Start() end

function CombatService:OnPlayerReady(_player: Player) end

function CombatService:RequestCast(_player: Player, _abilityId: string): ActionResult
	return { ok = false, error = "not_implemented" }
end

return CombatService
