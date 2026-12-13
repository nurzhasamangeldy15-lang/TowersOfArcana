--!strict

--[[
	Does the player hold the starter staff? Pure rule, unit tested.
	Quest 0 ("The Awakened"): Talia hands the staff over when the player accepts it. Ownership is derived from
	the saved quest state, so nothing extra is stored and it survives leaving the game; players who already
	finished quest 0 have it too. Later (S4) staves become real profile items and this rule is replaced.
]]

local Types = require(script.Parent.Types)

local StaffOwnership = {}

function StaffOwnership.OwnsStarterStaff(profile: Types.Profile): boolean
	return profile.quests.awakened ~= nil or profile.flags.awakened_done == true
end

return StaffOwnership
