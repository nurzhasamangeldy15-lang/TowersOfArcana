--!strict

--[[
	Training Yard bounds and dummy layout inside Sanctum (V2-7).
	CombatService.IsInSafeZone returns false inside these bounds so spells and self-damage work.
]]

local TrainingYard = {}

TrainingYard.floorCenter = Vector3.new(68, 0, -10)
TrainingYard.floorSize = Vector3.new(40, 2, 40)
TrainingYard.innerPadSize = Vector3.new(34, 0.16, 34)

TrainingYard.boundsMin = Vector3.new(48, -16, -30)
TrainingYard.boundsMax = Vector3.new(88, 48, 10)

TrainingYard.archZMin = -16
TrainingYard.archZMax = -4

TrainingYard.dummyPositions = {
	Vector3.new(68, 2.4, -18),
	Vector3.new(68, 2.4, -10),
	Vector3.new(68, 2.4, -2),
}

TrainingYard.lastDamageDuration = 2

function TrainingYard.IsInBounds(position: Vector3): boolean
	return position.X >= TrainingYard.boundsMin.X
		and position.X <= TrainingYard.boundsMax.X
		and position.Y >= TrainingYard.boundsMin.Y
		and position.Y <= TrainingYard.boundsMax.Y
		and position.Z >= TrainingYard.boundsMin.Z
		and position.Z <= TrainingYard.boundsMax.Z
end

return TrainingYard
