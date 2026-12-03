--!strict

local PartyService = {
	Name = "PartyService",
}

function PartyService:Init() end

function PartyService:Start() end

function PartyService:OnPlayerReady(_player: Player) end

function PartyService:IsLeader(_player: Player): boolean
	return false
end

return PartyService
