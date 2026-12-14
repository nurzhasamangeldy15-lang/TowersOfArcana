--!strict

--[[
	Named areas for "reach" quest objectives. Boxes in world coordinates.
	The server checks the player's position against these; the client never reports arrival.
]]

local TrainingYard = require(script.Parent.TrainingYard)
local Refuge = require(script.Parent.Refuge)

local RefugeTrainingMin, RefugeTrainingMax = Refuge.TrainingBounds()
local TowerApproachMin, TowerApproachMax = Refuge.RuinedTowerApproachBounds()

export type Area = {
	min: Vector3,
	max: Vector3,
}

local Areas = {}

Areas.defs = {
	training_yard = {
		min = TrainingYard.boundsMin,
		max = TrainingYard.boundsMax,
	},
	refuge_training_courtyard = {
		min = RefugeTrainingMin,
		max = RefugeTrainingMax,
	},
	-- Quest 6: the ground in front of the ruined tower door, north of the Refuge.
	ruined_tower = {
		min = TowerApproachMin,
		max = TowerApproachMax,
	},
} :: { [string]: Area }

function Areas.IsInside(areaId: string, position: Vector3): boolean
	local area = Areas.defs[areaId]
	if not area then
		return false
	end
	return position.X >= area.min.X
		and position.X <= area.max.X
		and position.Y >= area.min.Y
		and position.Y <= area.max.Y
		and position.Z >= area.min.Z
		and position.Z <= area.max.Z
end

return Areas
