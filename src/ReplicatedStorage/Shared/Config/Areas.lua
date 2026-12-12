--!strict

--[[
	Named areas for "reach" quest objectives. Boxes in world coordinates.
	The server checks the player's position against these; the client never reports arrival.
]]

local TrainingYard = require(script.Parent.TrainingYard)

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
