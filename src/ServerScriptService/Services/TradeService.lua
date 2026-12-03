--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Signal = require(script.Parent.Parent.Internal.Signal)
local Types = require(ReplicatedStorage.Shared.Types)
type ActionResult = Types.ActionResult

export type Offer = {
	itemGuids: { string },
	shards: { [string]: number },
	arcana: number,
}

export type Trade = {
	id: string,
	a: Player,
	b: Player,
	offerA: Offer,
	offerB: Offer,
	lockedA: boolean,
	lockedB: boolean,
	confirmedA: boolean,
	confirmedB: boolean,
}

local TradeService = {
	Name = "TradeService",
	TradeCommitted = Signal.new(),
}

function TradeService:Init() end

function TradeService:Start() end

function TradeService:OnPlayerReady(_player: Player) end

function TradeService:Invite(_player: Player, _targetUserId: number): ActionResult
	return { ok = false, error = "not_implemented" }
end

function TradeService:Act(_player: Player, _action: string): ActionResult
	return { ok = false, error = "not_implemented" }
end

return TradeService
