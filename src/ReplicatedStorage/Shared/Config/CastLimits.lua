--!strict

local CastLimits = {
	defaultCapacity = 4,
	-- Temporary cast capacity until replaced by staff capacity in the staves step.
	interimCapacity = 5,
	maxPayloadDepth = 3,
	maxTotalShots = 12,
	maxChainJumps = 6,
	payloadCooldownStep = 0.2,
	wardTriggerCooldown = 0.6,
}

return CastLimits
