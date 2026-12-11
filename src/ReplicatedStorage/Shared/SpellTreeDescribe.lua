--!strict

local ModuleRegistry = require(script.Parent.ModuleRegistry)
local Types = require(script.Parent.Types)

type SpellNode = Types.SpellNode

local SpellTreeDescribe = {}

local function getModuleName(moduleId: string): string
	local def = ModuleRegistry.Get(moduleId)
	if def and def.name ~= "" then
		return def.name
	end
	return moduleId
end

local function countOccurrences(list: { string }): ({ string }, { [string]: number })
	local order: { string } = {}
	local counts: { [string]: number } = {}
	for _, id in list do
		if counts[id] == nil then
			counts[id] = 1
			table.insert(order, id)
		else
			counts[id] += 1
		end
	end
	return order, counts
end

local function formatModifierList(node: SpellNode, putAugmentsFirst: boolean): { string }
	local parts: { string } = {}
	local augOrder, augCounts = countOccurrences(node.augments)

	local function appendElements()
		for _, elemId in node.element do
			table.insert(parts, getModuleName(elemId))
		end
	end

	local function appendAugments()
		for _, augId in augOrder do
			local name = getModuleName(augId)
			local count = augCounts[augId]
			if count > 1 then
				table.insert(parts, string.format("%s x%d", name, count))
			else
				table.insert(parts, name)
			end
		end
	end

	if putAugmentsFirst then
		appendAugments()
		appendElements()
	else
		appendElements()
		appendAugments()
	end

	return parts
end

local function describeBareEffectSuffix(node: SpellNode, parentCarrier: string?): string
	local bare = node.stats.bare
	if not bare then
		return "(всплеск)"
	end
	if not bare.hasEffect then
		return "(без эффекта)"
	end

	local locationHint = if parentCarrier == "mod_ward" then " у щита" elseif parentCarrier ~= nil then " у цели" else ""

	if bare.chain and node.stats.aoeRadius > 0 then
		return string.format("(цепь + взрыв%s)", locationHint)
	elseif bare.chain then
		return string.format("(цепь%s)", locationHint)
	elseif node.stats.aoeRadius > 0 then
		return string.format("(взрыв-всплеск%s)", locationHint)
	elseif node.stats.element == "stone" and parentCarrier == nil then
		return "(бросок камня)"
	else
		return string.format("(всплеск%s)", locationHint)
	end
end

local function describeSingleNode(node: SpellNode, parentCarrier: string?): string
	if node.carrier ~= nil and node.carrier ~= "" then
		local parts = formatModifierList(node, true)
		table.insert(parts, getModuleName(node.carrier))
		return table.concat(parts, " + ")
	end

	local parts = formatModifierList(node, true)
	local base = if #parts > 0 then table.concat(parts, " + ") else "Neutral"
	return base .. " " .. describeBareEffectSuffix(node, parentCarrier)
end

function SpellTreeDescribe.Describe(root: SpellNode?): string
	if root == nil then
		return ""
	end

	local segments: { string } = { describeSingleNode(root, nil) }
	local prevCarrier = root.carrier
	local current = root.payload

	while current ~= nil do
		table.insert(segments, "при ударе: " .. describeSingleNode(current, prevCarrier))
		prevCarrier = current.carrier
		current = current.payload
	end

	return table.concat(segments, " -> ")
end

return SpellTreeDescribe
