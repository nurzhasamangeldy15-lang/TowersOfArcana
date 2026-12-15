--!strict

--[[
	Pure dialogue rules (no Roblox services, unit tested): which conversation an NPC offers a player.
	Priority: turn in a finished quest > offer a new quest > remind about an active quest > idle talk.
	Status per quest comes from QuestEngine.Status; the server computes it from the player's live profile.
]]

local Types = require(script.Parent.Types)

type QuestDef = Types.QuestDef
export type Line = { s: string, t: string }

export type FlaggedIdleEntry = {
	flag: string,
	excludedFlag: string?,
	lines: { Line },
}

export type Selection = {
	kind: "ready" | "offer" | "active" | "idle",
	questId: string?,
	lines: { Line },
	buttonLabel: string?,
	action: "accept" | "turnin" | nil,
}

local KIND_ORDER = { main = 1, trial = 2, side = 3, daily = 4, bounty = 5 }

local DialogueRules = {}

-- Replaces {token} with tokens[token]; an unknown token stays as written.
function DialogueRules.Format(lines: { Line }, tokens: { [string]: string }): { Line }
	local result: { Line } = {}
	for _, line in lines do
		local text = string.gsub(line.t, "{(%w+)}", function(name: string)
			return tokens[name]
		end)
		table.insert(result, { s = line.s, t = text })
	end
	return result
end

-- True if one of the quest's objectives is to talk to this NPC.
local function talksTo(def: QuestDef, npcId: string): boolean
	for _, objective in def.objectives do
		if objective.kind == "talk" and objective.targetId == npcId then
			return true
		end
	end
	return false
end

-- Quests this NPC takes part in (gives, takes back, or is the "talk" target of), main quests first, then by id.
local function questsOf(npcId: string, quests: { [string]: QuestDef }): { string }
	local ids: { string } = {}
	for questId, def in quests do
		if def.giver == npcId or (def.turnInTo or def.giver) == npcId or talksTo(def, npcId) then
			table.insert(ids, questId)
		end
	end
	table.sort(ids, function(a, b)
		local ka = KIND_ORDER[quests[a].kind] or 9
		local kb = KIND_ORDER[quests[b].kind] or 9
		if ka ~= kb then
			return ka < kb
		end
		return a < b
	end)
	return ids
end

function DialogueRules.Select(
	npcId: string,
	statusOf: (questId: string) -> string,
	quests: { [string]: QuestDef },
	questDialogues: { [string]: any },
	idle: { [string]: { lines: { Line } } },
	tokens: { [string]: string },
	flags: { [string]: boolean }?,
	idleByFlag: { [string]: { FlaggedIdleEntry } }?
): Selection
	local ids = questsOf(npcId, quests)

	for _, questId in ids do
		local def = quests[questId]
		local text = questDialogues[questId]
		if text and statusOf(questId) == "completed" and (def.turnInTo or def.giver) == npcId then
			return {
				kind = "ready",
				questId = questId,
				lines = DialogueRules.Format(text.ready.lines, tokens),
				buttonLabel = text.ready.turnInLabel,
				action = "turnin",
			}
		end
	end
	for _, questId in ids do
		local def = quests[questId]
		local text = questDialogues[questId]
		if text and statusOf(questId) == "available" and def.giver == npcId then
			return {
				kind = "offer",
				questId = questId,
				lines = DialogueRules.Format(text.offer.lines, tokens),
				buttonLabel = text.offer.acceptLabel,
				action = "accept",
			}
		end
	end
	for _, questId in ids do
		local def = quests[questId]
		local text = questDialogues[questId]
		local status = statusOf(questId)
		if text and (status == "active" or status == "completed") then
			-- The giver and the turn-in NPC remind about the quest; a plain "talk" target has its own lines.
			local isQuestNpc = def.giver == npcId or (def.turnInTo or def.giver) == npcId
			local lines = if isQuestNpc then text.active.lines elseif text.talk and text.talk[npcId] then text.talk[npcId].lines else nil
			if lines then
				return {
					kind = "active",
					questId = questId,
					lines = DialogueRules.Format(lines, tokens),
					buttonLabel = nil,
					action = nil,
				}
			end
		end
	end

	if flags and idleByFlag and idleByFlag[npcId] then
		for _, entry in idleByFlag[npcId] do
			if flags[entry.flag] == true and (not entry.excludedFlag or flags[entry.excludedFlag] ~= true) then
				return {
					kind = "idle",
					questId = nil,
					lines = DialogueRules.Format(entry.lines, tokens),
					buttonLabel = nil,
					action = nil,
				}
			end
		end
	end

	local talk = idle[npcId]
	return {
		kind = "idle",
		questId = nil,
		lines = if talk then DialogueRules.Format(talk.lines, tokens) else {},
		buttonLabel = nil,
		action = nil,
	}
end

return DialogueRules
