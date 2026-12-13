--!strict

--[[
	Pure quest tracker model (no Roblox objects, unit tested): which quests the on-screen tracker shows and
	what each line says. The client only displays this; it never decides quest state.
	Order: story (main) first, then trials, then side quests. Limit: Config/QuestLimits.maxTracked.
]]

local Limits = require(script.Parent.Config.QuestLimits)
local Npcs = require(script.Parent.Config.Npcs)
local QuestRules = require(script.Parent.QuestRules)
local Types = require(script.Parent.Types)

type QuestDef = Types.QuestDef
type QuestRecord = Types.QuestRecord

export type ObjectiveLine = {
	text: string,
	progress: number,
	count: number,
	done: boolean,
}

export type Entry = {
	questId: string,
	name: string,
	kind: string,
	completed: boolean,
	canAbandon: boolean,
	lines: { ObjectiveLine },
	hint: string?, -- shown when the quest is finished and waits for a hand-in
}

local KIND_ORDER = { main = 1, trial = 2, side = 3, daily = 4, bounty = 5 }

local QuestTracker = {}

local function objectiveText(objective: Types.QuestObjective): string
	if objective.label ~= nil and objective.label ~= "" then
		return objective.label
	end
	return string.format("%s: %s", objective.kind, objective.targetId)
end

function QuestTracker.Build(quests: { [string]: QuestRecord }, defs: { [string]: QuestDef }): { Entry }
	local entries: { { questId: string, def: QuestDef, record: QuestRecord } } = {}
	for questId, record in quests do
		local def = defs[questId]
		if def ~= nil and (record.state == "active" or record.state == "completed") then
			table.insert(entries, { questId = questId, def = def, record = record })
		end
	end
	table.sort(entries, function(a, b)
		local ka = KIND_ORDER[a.def.kind] or 9
		local kb = KIND_ORDER[b.def.kind] or 9
		if ka ~= kb then
			return ka < kb
		end
		if a.record.acceptedAt ~= b.record.acceptedAt then
			return a.record.acceptedAt < b.record.acceptedAt
		end
		return a.questId < b.questId
	end)

	local result: { Entry } = {}
	for _, item in entries do
		if #result >= Limits.maxTracked then
			break
		end
		local lines: { ObjectiveLine } = {}
		for _, objective in item.def.objectives do
			local progress = math.min(objective.count, item.record.objectives[objective.id] or 0)
			table.insert(lines, {
				text = objectiveText(objective),
				progress = progress,
				count = objective.count,
				done = progress >= objective.count,
			})
		end
		local completed = item.record.state == "completed"
		local hint: string? = nil
		if completed then
			local npc = Npcs.defs[item.def.turnInTo or item.def.giver]
			hint = if npc then "Вернись к: " .. npc.name else "Можно сдать задание"
		end
		table.insert(result, {
			questId = item.questId,
			name = item.def.name,
			kind = item.def.kind,
			completed = completed,
			canAbandon = item.record.state == "active" and QuestRules.CanAbandon(item.def),
			lines = lines,
			hint = hint,
		})
	end
	return result
end

return QuestTracker
