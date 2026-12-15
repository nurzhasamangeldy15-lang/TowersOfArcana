--!strict

--[[
	Pure validator for quest data (Config/Quests.lua). Returns a list of human-readable errors.
	Runs in the self-test so a bad quest definition is caught before it reaches players.
]]

local Types = require(script.Parent.Types)

type QuestDef = Types.QuestDef

local QuestValidator = {}

-- Objective kinds the engine supports. "defeat", "shard", "trade", "boss_damage" are legacy names without handlers.
QuestValidator.ObjectiveKinds = {
	kill = true,
	useModule = true,
	hitDummy = true,
	inspect = true,
	reach = true,
	talk = true,
	saveSpell = true,
	defeatBoss = true,
	reachLevel = true,
	chooseOrder = true,
	floor = true,
	equip = true,
} :: { [string]: boolean }

-- Kinds that can be offered now. daily and bounty are reserved for later.
QuestValidator.QuestKinds = {
	main = true,
	side = true,
	trial = true,
} :: { [string]: boolean }

QuestValidator.RewardKinds = {
	xp = true,
	arcana = true,
	module = true,
	shards = true,
	flag = true,
} :: { [string]: boolean }

local function isPositiveInteger(value: any): boolean
	return typeof(value) == "number" and value >= 1 and value % 1 == 0
end

local function validateQuest(questId: string, def: any, all: { [string]: any }, errors: { string })
	local function fail(message: string)
		table.insert(errors, string.format("%s: %s", questId, message))
	end

	if typeof(def) ~= "table" then
		fail("definition is not a table")
		return
	end
	if typeof(def.name) ~= "string" or def.name == "" then
		fail("name is required")
	end
	if typeof(def.giver) ~= "string" or def.giver == "" then
		fail("giver is required")
	end
	if def.turnInTo ~= nil and (typeof(def.turnInTo) ~= "string" or def.turnInTo == "") then
		fail("turnInTo must be a non-empty string")
	end
	if typeof(def.kind) ~= "string" or not QuestValidator.QuestKinds[def.kind] then
		fail("kind must be main, side or trial (daily and bounty are reserved)")
	end
	if def.repeatable ~= nil then
		fail("repeatable is reserved and not accepted yet")
	end
	if def.abandonable ~= nil and def.kind ~= "trial" then
		fail("abandonable is only for trial quests")
	end

	if typeof(def.objectives) ~= "table" or #def.objectives == 0 then
		fail("at least one objective is required")
	else
		local seen: { [string]: boolean } = {}
		for index, objective in def.objectives do
			if typeof(objective) ~= "table" then
				fail(string.format("objective %d is not a table", index))
				continue
			end
			if typeof(objective.id) ~= "string" or objective.id == "" then
				fail(string.format("objective %d needs an id", index))
			elseif seen[objective.id] then
				fail(string.format("duplicate objective id %s", objective.id))
			else
				seen[objective.id] = true
			end
			if typeof(objective.kind) ~= "string" or not QuestValidator.ObjectiveKinds[objective.kind] then
				fail(string.format("objective %d has unknown kind %s", index, tostring(objective.kind)))
			end
			if typeof(objective.targetId) ~= "string" or objective.targetId == "" then
				fail(string.format("objective %d needs a targetId", index))
			end
			if not isPositiveInteger(objective.count) then
				fail(string.format("objective %d count must be an integer >= 1", index))
			end
			-- Looking at an object is a one-time action: repeating it must never add progress.
			if objective.kind == "inspect" and objective.count ~= 1 then
				fail(string.format("objective %d (inspect) count must be 1", index))
			end
			-- reachLevel has no target object; the level itself is the progress.
			if objective.kind == "reachLevel" and objective.targetId ~= "level" then
				fail(string.format("objective %d (reachLevel) targetId must be \"level\"", index))
			end
		end
	end

	if def.rewards ~= nil then
		if typeof(def.rewards) ~= "table" then
			fail("rewards must be a list")
		else
			for index, reward in def.rewards do
				if typeof(reward) ~= "table" or typeof(reward.kind) ~= "string" or not QuestValidator.RewardKinds[reward.kind] then
					fail(string.format("reward %d has unknown kind", index))
					continue
				end
				if reward.kind == "xp" or reward.kind == "arcana" or reward.kind == "shards" then
					if not isPositiveInteger(reward.amount) then
						fail(string.format("reward %d (%s) needs an integer amount >= 1", index, reward.kind))
					end
				end
				if reward.kind == "module" or reward.kind == "flag" or reward.kind == "shards" then
					if typeof(reward.id) ~= "string" or reward.id == "" then
						fail(string.format("reward %d (%s) needs an id", index, reward.kind))
					end
				end
			end
		end
	end

	if def.requires ~= nil then
		if typeof(def.requires) ~= "table" then
			fail("requires must be a table")
		else
			if def.requires.level ~= nil and not isPositiveInteger(def.requires.level) then
				fail("requires.level must be an integer >= 1")
			end
			if def.requires.quests ~= nil then
				if typeof(def.requires.quests) ~= "table" then
					fail("requires.quests must be a list")
				else
					for _, requiredId in def.requires.quests do
						if typeof(requiredId) ~= "string" or all[requiredId] == nil then
							fail(string.format("requires unknown quest %s", tostring(requiredId)))
						elseif requiredId == questId then
							fail("requires itself")
						end
					end
				end
			end
		end
	end
end

-- True if following requires.quests from questId ever returns to questId.
local function hasCycle(questId: string, all: { [string]: any }): boolean
	local visiting: { [string]: boolean } = {}
	local function visit(id: string): boolean
		if visiting[id] then
			return id == questId
		end
		local def = all[id]
		if typeof(def) ~= "table" or typeof(def.requires) ~= "table" or typeof(def.requires.quests) ~= "table" then
			return false
		end
		visiting[id] = true
		for _, requiredId in def.requires.quests do
			if typeof(requiredId) == "string" and all[requiredId] ~= nil then
				if requiredId == questId then
					return true
				end
				if not visiting[requiredId] and visit(requiredId) then
					return true
				end
			end
		end
		return false
	end
	return visit(questId)
end

function QuestValidator.Validate(quests: { [string]: any }): { string }
	local errors: { string } = {}
	for questId, def in quests do
		validateQuest(questId, def, quests, errors)
	end
	for questId, def in quests do
		if typeof(def) == "table" and typeof(def.requires) == "table" and typeof(def.requires.quests) == "table" then
			if hasCycle(questId, quests) then
				table.insert(errors, string.format("%s: circular requires", questId))
			end
		end
	end
	return errors
end

return QuestValidator
