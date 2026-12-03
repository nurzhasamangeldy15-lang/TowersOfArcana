--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Types = require(ReplicatedStorage.Shared.Types)
type ActionResult = Types.ActionResult

local AchievementService = {
	Name = "AchievementService",
}

function AchievementService:Init() end

function AchievementService:Start() end

function AchievementService:OnPlayerReady(_player: Player) end

function AchievementService:Claim(_player: Player, _achievementId: string): ActionResult
	return { ok = false, error = "not_implemented" }
end

return AchievementService
