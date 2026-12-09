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
	windRecoilSpeed = 45,
	windRecoilLift = 18,
}

return Statuses
