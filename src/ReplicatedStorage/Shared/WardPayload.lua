--!strict

--[[
	Pure rules for Ward payload triggering (V2-4a). No game state, so it can be unit tested.
	Server-only consumers: CombatService. See docs/COMPILER_V2_SPEC.md section 10.
]]

local CastLimits = require(script.Parent.Config.CastLimits)
local Features = require(script.Parent.Config.Features)
local Types = require(script.Parent.Types)

type SpellNode = Types.SpellNode

export type SourceInfo = {
	kind: string,
	alive: boolean,
}

local WardPayload = {}

-- Only a living enemy can trigger the payload. Self damage, burn and unknown sources never do.
function WardPayload.ShouldTrigger(hasPayload: boolean, source: SourceInfo?, now: number, nextAllowedAt: number): boolean
	if not hasPayload or source == nil then
		return false
	end
	if source.kind ~= "enemy" or not source.alive then
		return false
	end
	return now >= nextAllowedAt
end

function WardPayload.NextAllowedAt(now: number): number
	return now + CastLimits.wardTriggerCooldown
end

-- True when the root's payload is something the server executes today (V2-4a):
-- the carrier is enabled in Features and the payload is a bare node (no carrier of its own).
-- Example: Ward, Chain, Ember -> true. Ward, Projectile -> false (comes in V2-4b).
function WardPayload.CanExecute(root: SpellNode): boolean
	local payload = root.payload
	if payload == nil then
		return false
	end
	if not Features.PayloadExecutes(root.carrier) then
		return false
	end
	return payload.carrier == nil and payload.payload == nil
end

-- For the UI: show "[нагрузка скоро]" when this is false.
function WardPayload.IsFullyExecuted(root: SpellNode): boolean
	return root.payload == nil or WardPayload.CanExecute(root)
end

return WardPayload
