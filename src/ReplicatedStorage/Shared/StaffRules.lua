--!strict

--[[
	Casting rules for the staff (pure, unit tested). The server applies them; the client only mirrors the result.
	  - No staff: no casting ("no_staff").
	  - Staff stowed on the back: no casting ("staff_stowed"); the player draws it first (key 1 / Z).
	  - Developer test mode (Studio only, decided by the caller): casting without a staff is allowed.
]]

local StaffRules = {}

export type CastDecision = {
	ok: boolean,
	error: string?,
	drawNow: boolean,
}

function StaffRules.CanCast(owned: boolean, stowed: boolean, devBypass: boolean): CastDecision
	if devBypass then
		return { ok = true, drawNow = false }
	end
	if not owned then
		return { ok = false, error = "no_staff", drawNow = false }
	end
	if stowed then
		return { ok = false, error = "staff_stowed", drawNow = false }
	end
	return { ok = true, drawNow = false }
end

-- Toggle request: only a staff owner can stow or draw. Returns the new stowed state, or nil if refused.
function StaffRules.Toggle(owned: boolean, stowed: boolean): boolean?
	if not owned then
		return nil
	end
	return not stowed
end

return StaffRules
