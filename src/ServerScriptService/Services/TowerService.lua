--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Signal = require(script.Parent.Parent.Internal.Signal)
local Types = require(ReplicatedStorage.Shared.Types)
type ActionResult = Types.ActionResult

local TowerService = {
	Name = "TowerService",
	FloorCleared = Signal.new(),
}

function TowerService:Init() end

function TowerService:Start() end

function TowerService:OnPlayerReady(_player: Player) end

function TowerService:StartRun(_player: Player, _towerId: string, _floorId: string): ActionResult
	return { ok = false, error = "not_implemented" }
end

function TowerService:Leave(_player: Player): ActionResult
	return { ok = false, error = "not_implemented" }
end

return TowerService
