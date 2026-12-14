--!strict

--[[
	Quest engine, pure logic (docs/QUEST_SYSTEM.md sections 2, 3, 5). No services, no Roblox objects,
	so every rule is unit tested. All functions take the LIVE profile and mutate it in one synchronous
	step; callers must not yield between a check and the write that follows it.

	Rewards: flag rewards are written here (pure profile data). Other rewards (xp, arcana, shards, module)
	are returned to the caller, which grants them through the existing services right after, with no yield.
]]

local QuestRules = require(script.Parent.QuestRules)
local Types = require(script.Parent.Types)

type Profile = Types.Profile
type QuestDef = Types.QuestDef
type QuestRecord = Types.QuestRecord
type QuestReward = Types.QuestReward
type ActionResult = Types.ActionResult

export type TurnInResult = {
	ok: boolean,
	error: string?,
	rewards: { QuestReward }?,
}

local QuestEngine = {}

local function wasRewarded(profile: Profile, questId: string): boolean
	return (profile.questLedger[questId] or 0) >= 1
end

function QuestEngine.NewRecord(def: QuestDef, now: number): QuestRecord
	local counters: { [string]: number } = {}
	for _, objective in def.objectives do
		counters[objective.id] = 0
	end
	return {
		state = "active",
		objectives = counters,
		acceptedAt = now,
		rewardClaimed = false,
	}
end

-- Can the player take this quest now? Returns (true) or (false, errorCode).
function QuestEngine.CanAccept(profile: Profile, questId: string, def: QuestDef, defs: { [string]: QuestDef }): (boolean, string?)
	local record = profile.quests[questId]
	if record ~= nil and record.state ~= "turnedIn" then
		return false, "already_active"
	end
	-- One-time quests: a turned-in record or a ledger entry means it is finished for good.
	if (record ~= nil and record.state == "turnedIn") or wasRewarded(profile, questId) then
		return false, "already_done"
	end
	local requires = def.requires
	if requires then
		if requires.level ~= nil and profile.level < requires.level then
			return false, "level_too_low"
		end
		if requires.quests then
			for _, requiredId in requires.quests do
				local requiredRecord = profile.quests[requiredId]
				if requiredRecord == nil or requiredRecord.state ~= "turnedIn" then
					return false, "requirements_not_met"
				end
			end
		end
	end
	-- Active limit per kind. A completed quest that is not turned in still occupies its slot.
	local activeKinds: { Types.QuestKind } = {}
	for otherId, otherRecord in profile.quests do
		if otherRecord.state ~= "turnedIn" then
			local otherDef = defs[otherId]
			if otherDef then
				table.insert(activeKinds, otherDef.kind)
			end
		end
	end
	if not QuestRules.CanAcceptKind(def.kind, activeKinds) then
		return false, "quest_limit"
	end
	return true, nil
end

function QuestEngine.Accept(profile: Profile, questId: string, def: QuestDef, defs: { [string]: QuestDef }, now: number): ActionResult
	local allowed, reason = QuestEngine.CanAccept(profile, questId, def, defs)
	if not allowed then
		return { ok = false, error = reason or "cannot_accept" }
	end
	profile.quests[questId] = QuestEngine.NewRecord(def, now)
	return { ok = true }
end

export type QuestStatus = "done" | "completed" | "active" | "available" | "locked"

-- Where the quest stands for this player (used by dialogue to decide what an NPC says).
function QuestEngine.Status(profile: Profile, questId: string, def: QuestDef, defs: { [string]: QuestDef }): QuestStatus
	local record = profile.quests[questId]
	if (record ~= nil and record.state == "turnedIn") or wasRewarded(profile, questId) then
		return "done"
	end
	if record ~= nil then
		if record.state == "completed" then
			return "completed"
		end
		return "active"
	end
	local allowed = QuestEngine.CanAccept(profile, questId, def, defs)
	if allowed then
		return "available"
	end
	return "locked"
end

local function allObjectivesDone(def: QuestDef, record: QuestRecord): boolean
	for _, objective in def.objectives do
		if (record.objectives[objective.id] or 0) < objective.count then
			return false
		end
	end
	return true
end

-- Applies one event to one quest record. Returns true when progress changed.
-- Counters never exceed the objective count; sequential quests progress only the first unfinished objective.
local function applyEventToQuest(def: QuestDef, record: QuestRecord, kind: string, targetId: string, amount: number, now: number): boolean
	local touched = false
	for _, objective in def.objectives do
		local current = record.objectives[objective.id] or 0
		local matches = objective.kind == kind and (objective.targetId == targetId or objective.targetId == "*")
		if matches and current < objective.count then
			record.objectives[objective.id] = math.min(objective.count, current + amount)
			touched = true
		end
		-- Sequential quests: only the first unfinished objective may progress.
		if def.sequential and (record.objectives[objective.id] or 0) < objective.count then
			break
		end
	end
	if touched and allObjectivesDone(def, record) then
		record.state = "completed"
		record.completedAt = now
	end
	return touched
end

-- Applies one server-side event ("kill", "floor", ...) to every active quest.
-- Returns the ids of quests that changed (progress or completion). Events for completed or
-- turned-in quests are ignored, counters never exceed the objective count.
function QuestEngine.RecordEvent(
	profile: Profile,
	defs: { [string]: QuestDef },
	kind: string,
	targetId: string,
	amount: number,
	now: number
): { string }
	local changed: { string } = {}
	if amount < 1 or amount % 1 ~= 0 then
		return changed
	end
	for questId, record in profile.quests do
		local def = defs[questId]
		if def ~= nil and record.state == "active" and applyEventToQuest(def, record, kind, targetId, amount, now) then
			table.insert(changed, questId)
		end
	end
	return changed
end

-- Same as RecordEvent but for ONE quest. Used right after accepting, to count what the player
-- already has (a saved spell, an equipped module) without touching other active quests.
function QuestEngine.RecordEventForQuest(
	profile: Profile,
	questId: string,
	def: QuestDef,
	kind: string,
	targetId: string,
	amount: number,
	now: number
): boolean
	if amount < 1 or amount % 1 ~= 0 then
		return false
	end
	local record = profile.quests[questId]
	if record == nil or record.state ~= "active" then
		return false
	end
	return applyEventToQuest(def, record, kind, targetId, amount, now)
end

-- Drops an unfinished quest and its progress (author's rule: story quests cannot be abandoned, side quests can,
-- trials per quest). Rewards already given stay; the ledger is untouched, so a one-time reward can never be
-- collected twice by abandoning and retaking. A finished quest (completed or turned in) cannot be abandoned.
function QuestEngine.Abandon(profile: Profile, questId: string, def: QuestDef): ActionResult
	local record = profile.quests[questId]
	if record == nil or record.state ~= "active" then
		return { ok = false, error = "not_active" }
	end
	if not QuestRules.CanAbandon(def) then
		return { ok = false, error = "cannot_abandon" }
	end
	profile.quests[questId] = nil
	return { ok = true }
end

-- Targets of a given objective kind that still wait for progress right now (active quests only;
-- sequential quests expose only their first unfinished objective). The server polls or listens only
-- for these, so a finished or out-of-order objective costs nothing.
function QuestEngine.PendingTargets(profile: Profile, defs: { [string]: QuestDef }, kind: string): { [string]: boolean }
	local targets: { [string]: boolean } = {}
	for questId, record in profile.quests do
		local def = defs[questId]
		if def ~= nil and record.state == "active" then
			for _, objective in def.objectives do
				local done = (record.objectives[objective.id] or 0) >= objective.count
				if not done and objective.kind == kind then
					targets[objective.targetId] = true
				end
				if def.sequential and not done then
					break
				end
			end
		end
	end
	return targets
end

-- reachLevel objectives: progress is the player's current level, capped at the objective count, never lowered.
local function applyLevelToQuest(def: QuestDef, record: QuestRecord, level: number, now: number): boolean
	local touched = false
	for _, objective in def.objectives do
		local current = record.objectives[objective.id] or 0
		if objective.kind == "reachLevel" and current < objective.count then
			local value = math.min(objective.count, math.floor(level))
			if value > current then
				record.objectives[objective.id] = value
				touched = true
			end
		end
		if def.sequential and (record.objectives[objective.id] or 0) < objective.count then
			break
		end
	end
	if touched and allObjectivesDone(def, record) then
		record.state = "completed"
		record.completedAt = now
	end
	return touched
end

-- The player reached a level: updates every active quest with a reachLevel objective. Returns changed quest ids.
function QuestEngine.RecordLevel(profile: Profile, defs: { [string]: QuestDef }, level: number, now: number): { string }
	local changed: { string } = {}
	for questId, record in profile.quests do
		local def = defs[questId]
		if def ~= nil and record.state == "active" and applyLevelToQuest(def, record, level, now) then
			table.insert(changed, questId)
		end
	end
	return changed
end

-- Same for ONE quest, right after accepting (the player may already be above the level).
function QuestEngine.RecordLevelForQuest(profile: Profile, questId: string, def: QuestDef, level: number, now: number): boolean
	local record = profile.quests[questId]
	if record == nil or record.state ~= "active" then
		return false
	end
	return applyLevelToQuest(def, record, level, now)
end

-- Turn-in is one synchronous step: check, mark, ledger, flags. Nothing here can yield.
-- Returns the rewards the caller must still grant (xp, arcana, shards, module).
function QuestEngine.TurnIn(profile: Profile, questId: string, def: QuestDef, now: number): TurnInResult
	local record = profile.quests[questId]
	if record == nil then
		return { ok = false, error = "not_active" }
	end
	if record.state == "turnedIn" or record.rewardClaimed then
		return { ok = false, error = "already_turned_in" }
	end
	if record.state ~= "completed" then
		return { ok = false, error = "not_completed" }
	end
	-- Second guard: the ledger remembers the reward even if the record was reset by a bug.
	if wasRewarded(profile, questId) then
		return { ok = false, error = "already_rewarded" }
	end

	record.rewardClaimed = true
	record.state = "turnedIn"
	record.turnedInAt = now
	profile.questLedger[questId] = (profile.questLedger[questId] or 0) + 1

	local toGrant: { QuestReward } = {}
	for _, reward in def.rewards or {} do
		if reward.kind == "flag" and reward.id ~= nil then
			profile.flags[reward.id] = true
		else
			table.insert(toGrant, reward)
		end
	end
	return { ok = true, rewards = toGrant }
end

return QuestEngine
