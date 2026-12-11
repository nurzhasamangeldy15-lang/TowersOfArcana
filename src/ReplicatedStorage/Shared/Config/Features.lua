--!strict

--[[
	Feature flags.
	payloadExecution: which carriers actually execute their payload in combat.
	Keys are carrier module ids. A carrier that is false shows "[нагрузка скоро]" in the UI.
]]
local Features = {}

Features.payloadExecution = {
	mod_ward = true,
	mod_projectile = false,
	mod_beam = false,
} :: { [string]: boolean }

-- carrier == nil means a bare cast, whose payload (if any) is the cast itself and always runs.
function Features.PayloadExecutes(carrier: string?): boolean
	if carrier == nil then
		return true
	end
	return Features.payloadExecution[carrier] == true
end

return Features
