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

-- Distinct module ids of a spell recipe, in order. A recipe is either a sequence (schema v6) or the
-- legacy delivery / element / augments shape. Anything malformed is skipped.
function QuestEventMap.RecipeModules(recipe: any): { string }
	local result: { string } = {}
	if typeof(recipe) ~= "table" then
		return result
	end
	local seen: { [string]: boolean } = {}
	local function add(id: any)
		if isId(id) and not seen[id] then
			seen[id] = true
			table.insert(result, id)
		end
	end
	if typeof(recipe.sequence) == "table" and #recipe.sequence > 0 then
		for _, id in recipe.sequence do
			add(id)
		end
		return result
	end
	add(recipe.delivery)
	add(recipe.element)
	if typeof(recipe.augments) == "table" then
		for _, id in recipe.augments do
			add(id)
		end
	end
	return result
end

local function eventsForRecipe(kind: string, recipe: any): { Event }
	local events: { Event } = {}
	for _, id in QuestEventMap.RecipeModules(recipe) do
		table.insert(events, { kind = kind, targetId = id })
	end
	return events
end

-- ModuleService.RecipeUpdated(player, slot, recipe): the player saved a spell. One event per module in it.
function QuestEventMap.SaveSpell(recipe: any): { Event }
	return eventsForRecipe("saveSpell", recipe)
end

-- CombatService.SpellCast(player, slot, recipe): a cast of the saved spell succeeded. One event per module in it.
function QuestEventMap.UseModule(recipe: any): { Event }
	return eventsForRecipe("useModule", recipe)
end

-- CombatService.SpellCast(player, slot, recipe, hitDummy) with hitDummy == true: the cast hit a training dummy.
-- One event per module in the spell, so an objective can require a given module to be used on a dummy.
function QuestEventMap.HitDummy(recipe: any): { Event }
	return eventsForRecipe("hitDummy", recipe)
end

-- What the player already has right now, as events for the kinds that describe a state
-- (saveSpell: modules in saved spells; equip: modules in the loadout). Each module counts once even if it
-- sits in several slots. Applied only to a quest that was just accepted, so it cannot be stuck waiting for
-- an action the player did before accepting.
function QuestEventMap.StateEvents(spells: any, loadout: any): { Event }
	local events: { Event } = {}
	local seenSaved: { [string]: boolean } = {}
	if typeof(spells) == "table" then
		for _, recipe in spells do
			for _, id in QuestEventMap.RecipeModules(recipe) do
				if not seenSaved[id] then
					seenSaved[id] = true
					table.insert(events, { kind = "saveSpell", targetId = id })
				end
			end
		end
	end
	local seenEquipped: { [string]: boolean } = {}
	if typeof(loadout) == "table" then
		for _, id in loadout do
			if isId(id) and not seenEquipped[id] then
				seenEquipped[id] = true
				table.insert(events, { kind = "equip", targetId = id })
			end
		end
	end
	return events
end

return QuestEventMap
