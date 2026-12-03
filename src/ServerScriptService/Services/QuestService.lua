--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Signal = require(script.Parent.Parent.Internal.Signal)
local Types = require(ReplicatedStorage.Shared.Types)
type ActionResult = Types.ActionResult

local QuestService = {
	Name = "QuestService",
	QuestTurnedIn = Signal.new(),
}

function QuestService:Init() end

function QuestService:Start() end

function QuestService:OnPlayerReady(_player: Player) end

function QuestService:Accept(_player: Player, _questId: string): ActionResult
	return { ok = false, error = "not_implemented" }
end

function QuestService:TurnIn(_player: Player, _questId: string): ActionResult
	return { ok = false, error = "not_implemented" }
end

return QuestService
