--!strict

local Statuses = {
	burn = {
		duration = 3,
		tickInterval = 0.5,
		tickDamage = 2,
		selfIgniteChanceWhileMoving = 0.25,
		movingSpeedThreshold = 8,
		baseIgniteChance = 0.10,
		igniteChancePerMasteryRank = 0.05,
	},
	windRecoilSpeed = 70,
	windRecoilLift = 25,
	stoneThrowRange = 18,
	stoneThrowHalfAngleDegrees = 30,
	quakeRadiusMultiplier = 1.25,
	quakeStaggerSeconds = 1.2,
}

return Statuses
