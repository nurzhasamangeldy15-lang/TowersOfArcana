--!strict

--[[
	Pure rule lookup for interactions (V2-5). No game state, so it can be unit tested.
	Used by CombatService.applyDamageToTarget. Rules come from Config/Interactions.lua.
]]

local Interactions = require(script.Parent.Config.Interactions)

export type Rule = Interactions.InteractionRule

local InteractionRules = {}

InteractionRules.KNOWN_KINDS = {
	damageMultiplier = true,
	spreadBurn = true,
} :: { [string]: boolean }

-- Returns every rule that matches the hit element and the target's current statuses.
function InteractionRules.Find(element: string?, statuses: { [string]: boolean }, rules: { Rule }?): { Rule }
	local result: { Rule } = {}
	if element == nil then
		return result
	end
	local list: { Rule } = rules or Interactions
	for _, rule in list do
		if rule.element == element and statuses[rule.targetHas] == true then
			table.insert(result, rule)
		end
	end
	return result
end

-- Combined damage multiplier of all matched "damageMultiplier" rules (1 when none).
function InteractionRules.DamageMultiplier(found: { Rule }): number
	local multiplier = 1
	for _, rule in found do
		if rule.kind == "damageMultiplier" and rule.value ~= nil then
			multiplier *= rule.value
		end
	end
	return multiplier
end

return InteractionRules
