--!strict

--[[
	Quest event map (docs/QUEST_SYSTEM.md stage 4). Pure functions: turn what a server service
	reports (enemy defeated, floor cleared, module equipped) into the (kind, targetId) pair that
	QuestEngine.RecordEvent understands. No services, no Roblox objects, so it is unit tested.

	Every function returns nil when the source event carries nothing a quest could match
	(for example an unequip), so callers simply skip it.
]]

local QuestEventMap = {}

export type Event = {
	kind: string,
	targetId: string,
}

-- Fallback id for a kill without a definition id. Wildcard ("*") objectives still count it.
QuestEventMap.UnknownTarget = "unknown"

local function isId(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

-- CombatService.EnemyDefeated(player, targetId, defId). Objective targetId is the enemy def id.
function QuestEventMap.Kill(defId: any): Event?
	return { kind = "kill", targetId = if isId(defId) then defId else QuestEventMap.UnknownTarget }
end

-- TowerService.FloorCleared(player, towerId, floorId, floorIndex). Objective targetId is the floor id.
function QuestEventMap.Floor(floorId: any): Event?
	if not isId(floorId) then
		return nil
	end
	return { kind = "floor", targetId = floorId }
end

-- ModuleService.ModuleEquipped(player, moduleId, slot). moduleId is nil when a slot is emptied.
function QuestEventMap.Equip(moduleId: any): Event?
	if not isId(moduleId) then
		return nil
	end
	return { kind = "equip", targetId = moduleId }
end

return QuestEventMap
