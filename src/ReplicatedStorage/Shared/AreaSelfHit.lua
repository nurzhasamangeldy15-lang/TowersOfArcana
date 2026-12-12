--!strict

--[[
	Pure check: does an explosion area reach the caster? (V2-4c)
	Used by CombatService. No game state, so it can be unit tested.
]]

local AreaSelfHit = {}

function AreaSelfHit.Reaches(casterPos: Vector3, epicenters: { Vector3 }, radius: number): boolean
	if radius <= 0 then
		return false
	end
	for _, center in epicenters do
		if (casterPos - center).Magnitude <= radius then
			return true
		end
	end
	return false
end

return AreaSelfHit
