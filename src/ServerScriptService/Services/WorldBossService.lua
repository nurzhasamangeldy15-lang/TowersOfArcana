--!strict

local Signal = require(script.Parent.Parent.Internal.Signal)

local WorldBossService = {
	Name = "WorldBossService",
	BossDefeated = Signal.new(),
}

function WorldBossService:Init() end

function WorldBossService:Start() end

function WorldBossService:OnPlayerReady(_player: Player) end

return WorldBossService
