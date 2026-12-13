--!strict

local CastLimits = {
	defaultCapacity = 4,
	-- Old temporary capacity; only used by migration/grandfathering tests now (the starter staff holds defaultCapacity).
	interimCapacity = 5,
	maxPayloadDepth = 3,
	maxTotalShots = 12,
	maxChainJumps = 6,
	payloadCooldownStep = 0.2,
	wardTriggerCooldown = 0.6,
}

return CastLimits
