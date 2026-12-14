--!strict

--[[
	One place for "how far away may a world label / prompt be seen" (UI redesign, stage 1).
	Pure data + pure helpers (no Roblox objects), unit tested in SpellCompilerSelfTest.

	Kinds (the attribute `UiLabelKind` on a BillboardGui, see WorldLabelController):
	  npc      - NPC names
	  building - buildings, gates, zone signs, portals
	  marker   - quest markers / quest world objects
	  enemy    - kept for completeness; enemy bars are not managed by the label controller
	Interaction prompts (ProximityPrompt) use `UiVisibility.promptDistance`.
]]

local UiVisibility = {}

export type Kind = "npc" | "building" | "marker"

UiVisibility.distances = {
	npc = 20,
	building = 35,
	marker = 50,
}

UiVisibility.promptDistance = 10 -- ProximityPrompt.MaxActivationDistance everywhere
UiVisibility.towerPanelDistance = 40 -- the tower panel (floor list) appears this close to the tower portal
UiVisibility.fadeWidth = 6 -- studs before the max distance over which the label fades out
UiVisibility.emphasisBonus = 1.25 -- quest-relevant NPCs may be seen this much farther (still faded)

-- Higher wins when two labels overlap on screen.
UiVisibility.priority = {
	marker = 3,
	npc = 2,
	building = 1,
}

UiVisibility.emphasisPriority = 10 -- an NPC that matters for an active quest beats everything

-- Label box (pixels) used for the overlap test.
UiVisibility.overlapPadding = 6

function UiVisibility.MaxDistance(kind: string, emphasized: boolean?): number
	local base = UiVisibility.distances[kind :: Kind] or UiVisibility.distances.building
	if emphasized == true then
		return base * UiVisibility.emphasisBonus
	end
	return base
end

-- 1 = fully visible, 0 = hidden. Linear fade over the last `fadeWidth` studs.
function UiVisibility.Alpha(distance: number, maxDistance: number): number
	if distance >= maxDistance then
		return 0
	end
	local fadeStart = maxDistance - UiVisibility.fadeWidth
	if distance <= fadeStart then
		return 1
	end
	return (maxDistance - distance) / UiVisibility.fadeWidth
end

function UiVisibility.Priority(kind: string, emphasized: boolean?): number
	if emphasized == true then
		return UiVisibility.emphasisPriority
	end
	return UiVisibility.priority[kind :: Kind] or 0
end

-- NPC ids that matter for the player's active quests: unfinished "talk" targets, or the hand-in NPC of a
-- finished quest. `quests` is the QuestState payload map, `defs` is Config/Quests.
function UiVisibility.EmphasizedNpcs(quests: { [string]: any }, defs: { [string]: any }): { [string]: boolean }
	local result: { [string]: boolean } = {}
	for questId, record in quests do
		local def = defs[questId]
		if def ~= nil and typeof(record) == "table" then
			if record.state == "completed" then
				local npcId = def.turnInTo or def.giver
				if npcId ~= nil then
					result[npcId] = true
				end
			elseif record.state == "active" then
				for _, objective in def.objectives do
					local progress = if record.objectives then record.objectives[objective.id] or 0 else 0
					if objective.kind == "talk" and progress < objective.count then
						result[objective.targetId] = true
					end
				end
			end
		end
	end
	return result
end

export type Candidate = {
	id: string,
	priority: number,
	distance: number,
	x: number, -- screen centre, pixels
	y: number,
	w: number,
	h: number,
}

-- Greedy overlap resolution: labels are taken by priority (then nearest first); one that overlaps an already
-- kept label is hidden. Returns the set of ids to hide.
function UiVisibility.ResolveOverlaps(candidates: { Candidate }): { [string]: boolean }
	local sorted = table.clone(candidates)
	table.sort(sorted, function(a, b)
		if a.priority ~= b.priority then
			return a.priority > b.priority
		end
		if a.distance ~= b.distance then
			return a.distance < b.distance
		end
		return a.id < b.id
	end)
	local pad = UiVisibility.overlapPadding
	local kept: { Candidate } = {}
	local hidden: { [string]: boolean } = {}
	for _, item in sorted do
		local overlaps = false
		for _, other in kept do
			if math.abs(item.x - other.x) < (item.w + other.w) / 2 + pad and math.abs(item.y - other.y) < (item.h + other.h) / 2 + pad then
				overlaps = true
				break
			end
		end
		if overlaps then
			hidden[item.id] = true
		else
			table.insert(kept, item)
		end
	end
	return hidden
end

return UiVisibility
