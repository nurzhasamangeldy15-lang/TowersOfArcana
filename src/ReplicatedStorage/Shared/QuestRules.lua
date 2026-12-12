--!strict

--[[
	Pure quest rules (no game state, unit tested): abandon policy and active limits.
	Decisions (author): main quests cannot be abandoned, side quests can, trials decide per quest.
	Abandoning drops unfinished progress but never takes rewards back and never re-opens one-time rewards.
]]

local Limits = require(script.Parent.Config.QuestLimits)
local Types = require(script.Parent.Types)

type QuestDef = Types.QuestDef

local QuestRules = {}

function QuestRules.CanAbandon(def: QuestDef): boolean
	if def.kind == "main" then
		return false
	elseif def.kind == "side" then
		return true
	elseif def.kind == "trial" then
		return def.abandonable == true
	end
	return false
end

-- Max simultaneously active quests of this kind (nil = no explicit limit yet).
function QuestRules.ActiveLimit(kind: Types.QuestKind): number?
	if kind == "main" then
		return Limits.maxActiveMain
	elseif kind == "side" then
		return Limits.maxActiveSide
	elseif kind == "trial" then
		return Limits.maxActiveTrial
	end
	return nil
end

-- activeKinds: the kinds of the player's currently active quests (one entry per quest).
function QuestRules.CanAcceptKind(kind: Types.QuestKind, activeKinds: { Types.QuestKind }): boolean
	local limit = QuestRules.ActiveLimit(kind)
	if limit == nil then
		return true
	end
	local count = 0
	for _, activeKind in activeKinds do
		if activeKind == kind then
			count += 1
		end
	end
	return count < limit
end

return QuestRules
