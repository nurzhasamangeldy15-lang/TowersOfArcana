--!strict

--[[
	Compiler v2: parses an ordered module sequence into a recursive SpellNode tree,
	enforces server-safe cast limits, and delegates per-node stat math to SpellCompiler.
]]

local Types = require(script.Parent.Types)
local ModuleRegistry = require(script.Parent.ModuleRegistry)
local SpellCompiler = require(script.Parent.SpellCompiler)
local CastLimits = require(script.Parent.Config.CastLimits)

type CompiledSpell = Types.CompiledSpell
type MasteryBook = Types.MasteryBook
type SpellCompileV2Result = Types.SpellCompileV2Result
type SpellNode = Types.SpellNode
type SpellRecipe = Types.SpellRecipe
type SpellWarningCode = Types.SpellWarningCode

export type CompileOptions = {
	playerLevel: number?,
	maxAugments: number?,
	mastery: MasteryBook?,
	ignoreProgression: boolean?,
	capacity: number?,
}

local WEIGHT_BY_OCCURRENCE = { 1.0, 0.5, 0.25 }

local SpellCompilerV2 = {}

local function roundStat(value: number, decimals: number): number
	local factor = 10 ^ decimals
	return math.floor(value * factor + 0.5) / factor
end

local function getOccurrenceWeight(count: number): number
	if count <= 1 then
		return WEIGHT_BY_OCCURRENCE[1]
	elseif count == 2 then
		return WEIGHT_BY_OCCURRENCE[2]
	end
	return WEIGHT_BY_OCCURRENCE[3]
end

local function fail(err: string): SpellCompileV2Result
	return {
		ok = false,
		error = err,
	}
end

function SpellCompilerV2.FromLegacyRecipe(recipe: SpellRecipe): { string }
	local seq: { string } = {}
	if typeof(recipe) ~= "table" then
		return seq
	end
	if typeof(recipe.element) == "string" and recipe.element ~= "" then
		table.insert(seq, recipe.element)
	end
	if typeof(recipe.augments) == "table" and #recipe.augments > 0 then
		local augs = table.clone(recipe.augments)
		table.sort(augs)
		for _, augId in augs do
			if typeof(augId) == "string" and augId ~= "" then
				table.insert(seq, augId)
			end
		end
	end
	if typeof(recipe.delivery) == "string" and recipe.delivery ~= "" then
		table.insert(seq, recipe.delivery)
	end
	return seq
end

local function parseNodeRecursive(
	sequence: { string },
	startIndex: number,
	payloadDepth: number,
	options: CompileOptions?
): (SpellNode?, number, string?)
	if payloadDepth > CastLimits.maxPayloadDepth then
		return nil, payloadDepth, "too_deep"
	end

	local elements: { string } = {}
	local rawAugments: { string } = {}
	local uniqueAugments: { string } = {}
	local augCounts: { [string]: number } = {}
	local augmentWeights: { [string]: number } = {}
	local carrier: string? = nil
	local nextStart: number? = nil

	for index = startIndex, #sequence do
		local rawId = sequence[index]
		local def = ModuleRegistry.Get(rawId)
		if not def then
			return nil, payloadDepth, "invalid_recipe"
		end

		if def.kind == "delivery" then
			carrier = def.moduleId
			if index < #sequence then
				nextStart = index + 1
			end
			break
		elseif def.kind == "element" then
			table.insert(elements, def.moduleId)
		elseif def.kind == "augment" then
			table.insert(rawAugments, def.moduleId)
			local nextCount = (augCounts[def.moduleId] or 0) + 1
			augCounts[def.moduleId] = nextCount
			if nextCount == 1 then
				table.insert(uniqueAugments, def.moduleId)
			end
			augmentWeights[def.moduleId] = (augmentWeights[def.moduleId] or 0) + getOccurrenceWeight(nextCount)
		else
			return nil, payloadDepth, "invalid_recipe"
		end
	end

	local legacyRecipe: SpellRecipe = {
		delivery = carrier,
		element = elements[1],
		augments = uniqueAugments,
	}

	local legacyOptions: SpellCompiler.CompileOptions? = if options
		then {
			playerLevel = options.playerLevel,
			maxAugments = options.maxAugments,
			mastery = options.mastery,
			ignoreProgression = options.ignoreProgression,
		}
		else nil

	local compileRes = SpellCompiler.Compile(legacyRecipe, legacyOptions)
	if not compileRes.ok or not compileRes.spell then
		return nil, payloadDepth, compileRes.error or "invalid_recipe"
	end

	local payloadNode: SpellNode? = nil
	local maxDepth = payloadDepth
	if nextStart then
		local child, childMaxDepth, childErr = parseNodeRecursive(sequence, nextStart, payloadDepth + 1, options)
		if not child then
			return nil, childMaxDepth, childErr or "invalid_recipe"
		end
		payloadNode = child
		maxDepth = childMaxDepth
	end

	local node: SpellNode = {
		carrier = carrier,
		element = elements,
		augments = rawAugments,
		augmentWeights = augmentWeights,
		stats = compileRes.spell,
		payload = payloadNode,
	}

	return node, maxDepth, nil
end

local function countTotalShots(node: SpellNode, incomingMultiplier: number): number
	local ownShots = 0
	local nextMultiplier = incomingMultiplier
	if node.carrier ~= nil and (node.stats.deliveryMode == "single" or node.stats.deliveryMode == "line") then
		local perCastShots = math.max(1, node.stats.targetCount)
		ownShots = incomingMultiplier * perCastShots
		nextMultiplier = ownShots
	end
	if node.payload then
		return ownShots + countTotalShots(node.payload, nextMultiplier)
	end
	return ownShots
end

local function countTotalChainJumps(node: SpellNode): number
	local nodeChainJumps = node.stats.chainCount
	if nodeChainJumps > 0 then
		local chainOccurrences = 0
		for _, augId in node.augments do
			if augId == "mod_chain" then
				chainOccurrences += 1
			end
		end
		if chainOccurrences > 1 then
			nodeChainJumps *= chainOccurrences
		end
	end
	if node.payload then
		return nodeChainJumps + countTotalChainJumps(node.payload)
	end
	return nodeChainJumps
end

local function collectSummaryStats(node: SpellNode): (number, number)
	local totalFocus = node.stats.focusCost
	local maxCooldown = node.stats.cooldown
	if node.payload then
		local childFocus, childMaxCooldown = collectSummaryStats(node.payload)
		totalFocus += childFocus
		if childMaxCooldown > maxCooldown then
			maxCooldown = childMaxCooldown
		end
	end
	return totalFocus, maxCooldown
end

function SpellCompilerV2.Compile(sequence: { string }, options: CompileOptions?): SpellCompileV2Result
	if typeof(sequence) ~= "table" or #sequence == 0 then
		return fail("invalid_recipe")
	end

	local capacity = if options and options.capacity ~= nil then options.capacity else CastLimits.defaultCapacity
	if #sequence > capacity then
		return fail("over_capacity")
	end

	for _, rawId in sequence do
		if typeof(rawId) ~= "string" or rawId == "" or ModuleRegistry.Get(rawId) == nil then
			return fail("invalid_recipe")
		end
	end

	local root, maxDepth, parseErr = parseNodeRecursive(sequence, 1, 0, options)
	if not root then
		return fail(parseErr or "invalid_recipe")
	end

	if countTotalShots(root, 1) > CastLimits.maxTotalShots then
		return fail("too_many_shots")
	end

	if countTotalChainJumps(root) > CastLimits.maxChainJumps then
		return fail("too_many_chains")
	end

	local totalFocus, maxCooldown = collectSummaryStats(root)
	local finalCooldown = roundStat(maxCooldown + CastLimits.payloadCooldownStep * maxDepth, 2)

	local warnings: { SpellWarningCode } = {}
	if root.carrier == nil and root.stats.bare then
		if root.stats.bare.hitsCaster then
			table.insert(warnings, "hits_caster")
		end
		if not root.stats.bare.hasEffect then
			table.insert(warnings, "no_effect")
		end
	end

	return {
		ok = true,
		root = root,
		focusCost = totalFocus,
		cooldown = finalCooldown,
		warnings = warnings,
	}
end

return SpellCompilerV2
