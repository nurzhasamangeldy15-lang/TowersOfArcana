--!strict

--[[
	Deterministic spell compiler for combining modular spell components
	(delivery + element + optional augments) into a CompiledSpell definition.
]]

local Types = require(script.Parent.Types)
local Modules = require(script.Parent.Config.Modules)
local Levels = require(script.Parent.Config.Levels)
local Mastery = require(script.Parent.Config.Mastery)

type CompiledSpell = Types.CompiledSpell
type MasteryBook = Types.MasteryBook
type ModuleDef = Types.ModuleDef
type SpellCompileResult = Types.SpellCompileResult
type SpellComponentSpec = Types.SpellComponentSpec
type SpellDeliveryMode = Types.SpellDeliveryMode
type SpellRecipe = Types.SpellRecipe
type SpellTargeting = Types.SpellTargeting

export type CompileOptions = {
	playerLevel: number?,
	maxAugments: number?,
	mastery: MasteryBook?,
	ignoreProgression: boolean?,
}

local DEFAULT_CAST_RANGE = 45
local DEFAULT_PROJECTILE_SPEED = 135
local DEFAULT_WARD_RADIUS = 6
local DEFAULT_MAX_AUGMENTS = 3
local AUGMENT_SLOTS: { [string]: boolean } = {
	offense = true,
	utility = true,
	signature = true,
}

local NAMED_RECIPES: { [string]: string } = {
	["mod_projectile+elem_ember"] = "Cinder Spark",
	["mod_projectile+elem_ember+mod_explosion"] = "Fire Burst",
	["mod_projectile+elem_ember+mod_split"] = "Ember Volley",
	["mod_projectile+elem_ember+mod_chain"] = "Cinder Arc",
	["mod_projectile+elem_ember+mod_explosion+mod_split"] = "Meteor Volley",
	["mod_beam+elem_ember"] = "Ember Beam",
	["mod_beam+elem_ember+mod_explosion"] = "Solar Flare",
	["mod_beam+elem_ember+mod_chain"] = "Solar Arc",
	["mod_projectile+elem_wind"] = "Gale Shot",
	["mod_projectile+elem_wind+mod_explosion"] = "Tempest Burst",
	["mod_projectile+elem_wind+mod_split"] = "Gale Volley",
	["mod_projectile+elem_wind+mod_chain"] = "Lightning Arc",
	["mod_beam+elem_wind"] = "Gale Beam",
	["mod_beam+elem_wind+mod_explosion"] = "Cyclone Blast",
	["mod_beam+elem_wind+mod_chain"] = "Storm Arc",
	["mod_projectile+elem_stone"] = "Boulder Shot",
	["mod_projectile+elem_stone+mod_explosion"] = "Quake Burst",
	["mod_projectile+elem_stone+mod_split"] = "Shatter Volley",
	["mod_projectile+elem_stone+mod_chain"] = "Tremor Arc",
	["mod_projectile+elem_stone+mod_explosion+mod_split"] = "Meteor Shatter",
	["mod_beam+elem_stone"] = "Seismic Ray",
	["mod_beam+elem_stone+mod_explosion"] = "Tectonic Blast",
	["mod_beam+elem_stone+mod_split"] = "Monolith Split",
	["mod_beam+elem_stone+mod_chain"] = "Faultline Arc",
	["mod_ward+elem_ember"] = "Kiln Ward",
	["mod_ward+elem_stone"] = "Bastion Ward",
	["mod_ward+elem_wind"] = "Zephyr Ward",
}

local SpellCompiler = {
	NamedRecipes = NAMED_RECIPES,
}

local function roundStat(value: number, decimals: number): number
	local factor = 10 ^ decimals
	return math.floor(value * factor + 0.5) / factor
end

local function getRequiredElementLevel(element: string): number
	for _, gate in Levels.gates do
		if gate.element == element then
			return gate.level
		end
	end
	return 1
end

local function isTargetedDelivery(deliveryMode: SpellDeliveryMode): boolean
	return deliveryMode == "single" or deliveryMode == "line"
end

function SpellCompiler.GetRequiredElementLevel(element: string): number
	return getRequiredElementLevel(element)
end

function SpellCompiler.GetComponentSpec(moduleId: string): SpellComponentSpec?
	local def = Modules[moduleId]
	if not def then
		return nil
	end
	return def.component
end

function SpellCompiler.GetMaxAugmentsForLevel(playerLevel: number): number
	local count = 0
	for _, entry in Levels.slots do
		if AUGMENT_SLOTS[entry.slot] and playerLevel >= entry.level then
			count += 1
		end
	end
	return count
end

function SpellCompiler.BuildRecipeKey(deliveryId: string, elementModuleId: string, sortedAugments: { string }): string
	if #sortedAugments == 0 then
		return deliveryId .. "+" .. elementModuleId
	end
	return deliveryId .. "+" .. elementModuleId .. "+" .. table.concat(sortedAugments, "+")
end

local function resolveTargeting(
	deliveryMode: SpellDeliveryMode,
	hasMulti: boolean,
	hasArea: boolean,
	hasChain: boolean
): SpellTargeting
	if deliveryMode == "self" then
		return "self"
	end

	if deliveryMode == "line" then
		if hasMulti and hasArea and not hasChain then
			return "line_multi_area"
		elseif hasChain and not hasMulti and not hasArea then
			return "line_chain"
		elseif hasArea and not hasMulti and not hasChain then
			return "line_area"
		elseif hasMulti and not hasArea and not hasChain then
			return "line_multi"
		elseif not hasMulti and not hasArea and not hasChain then
			return "line"
		end
		return "custom"
	end

	if hasMulti and hasArea and not hasChain then
		return "multi_area"
	elseif hasMulti and hasChain and not hasArea then
		return "multi_chain"
	elseif hasChain and hasArea and not hasMulti then
		return "chain_area"
	elseif hasArea and not hasMulti and not hasChain then
		return "area"
	elseif hasMulti and not hasArea and not hasChain then
		return "multi"
	elseif hasChain and not hasMulti and not hasArea then
		return "chain"
	elseif not hasMulti and not hasArea and not hasChain then
		return "single"
	end
	return "custom"
end

local function resolveDisplayName(
	recipeKey: string,
	elementDef: ModuleDef,
	deliveryDef: ModuleDef,
	sortedAugments: { string }
): string
	local named = NAMED_RECIPES[recipeKey]
	if named then
		return named
	end
	local baseName = elementDef.name .. " " .. deliveryDef.name
	if #sortedAugments == 0 then
		return baseName
	end
	local augNames: { string } = {}
	for _, augId in sortedAugments do
		local augDef = Modules[augId]
		table.insert(augNames, if augDef then augDef.name else augId)
	end
	return baseName .. " (" .. table.concat(augNames, " + ") .. ")"
end

function SpellCompiler.Compile(recipe: SpellRecipe, options: CompileOptions?): SpellCompileResult
	if typeof(recipe) ~= "table" then
		return { ok = false, error = "invalid_recipe" }
	end

	local deliveryId = recipe.delivery
	local elementModuleId = recipe.element
	if typeof(deliveryId) ~= "string" or deliveryId == "" then
		return { ok = false, error = "invalid_delivery" }
	end
	if typeof(elementModuleId) ~= "string" or elementModuleId == "" then
		return { ok = false, error = "invalid_element" }
	end

	local deliveryDef = Modules[deliveryId]
	local deliverySpec = if deliveryDef then deliveryDef.component else nil
	if not deliveryDef or not deliverySpec or deliverySpec.kind ~= "delivery" then
		return { ok = false, error = "invalid_delivery" }
	end

	local elementDef = Modules[elementModuleId]
	local elementSpec = if elementDef then elementDef.component else nil
	if not elementDef or not elementSpec or elementSpec.kind ~= "element" then
		return { ok = false, error = "invalid_element" }
	end

	local ignoreProgression = options ~= nil and options.ignoreProgression == true
	if not ignoreProgression and options and options.playerLevel ~= nil then
		if options.playerLevel < getRequiredElementLevel(elementDef.element) then
			return { ok = false, error = "locked_element" }
		end
	end

	local rawAugments = recipe.augments or {}
	if typeof(rawAugments) ~= "table" then
		return { ok = false, error = "invalid_augment" }
	end

	local maxAugments = DEFAULT_MAX_AUGMENTS
	if options and options.maxAugments ~= nil then
		maxAugments = options.maxAugments
	elseif not ignoreProgression and options and options.playerLevel ~= nil then
		maxAugments = SpellCompiler.GetMaxAugmentsForLevel(options.playerLevel)
	end

	if #rawAugments > maxAugments then
		return { ok = false, error = "too_many_augments" }
	end

	if #rawAugments > 0 and deliverySpec.allowsAugments == false then
		return { ok = false, error = "incompatible_component" }
	end

	local deliveryMode: SpellDeliveryMode = deliverySpec.deliveryMode
		or (if deliverySpec.targeting == "self" then "self" elseif deliverySpec.targeting == "line" then "line" else "single")
	local sortedAugments: { string } = {}
	local seenAugments: { [string]: boolean } = {}

	for _, augId in rawAugments do
		if typeof(augId) ~= "string" or augId == "" then
			return { ok = false, error = "invalid_augment" }
		end
		if seenAugments[augId] then
			return { ok = false, error = "duplicate_augment" }
		end
		local augDef = Modules[augId]
		local augSpec = if augDef then augDef.component else nil
		if not augDef or not augSpec or augSpec.kind ~= "augment" then
			return { ok = false, error = "invalid_augment" }
		end
		if augSpec.requiresTargetedDelivery and not isTargetedDelivery(deliveryMode) then
			return { ok = false, error = "incompatible_component" }
		end
		seenAugments[augId] = true
		table.insert(sortedAugments, augId)
	end
	table.sort(sortedAugments)

	local damageBase = (deliverySpec.baseDamage or 0) + (elementSpec.damageBonus or 0)
	local damageMultiplier = elementSpec.damageMultiplier or 1
	local cooldownMultiplier = elementSpec.cooldownMultiplier or 1
	local focusCost = (deliverySpec.focusCostDelta or 0) + (elementSpec.focusCostDelta or 0)
	local cooldown = (deliverySpec.cooldownDelta or 0) + (elementSpec.cooldownDelta or 0)
	local range = DEFAULT_CAST_RANGE + (deliverySpec.rangeBonus or 0) + (elementSpec.rangeBonus or 0)
	if deliveryMode == "line" then
		range += elementSpec.beamRangeBonus or 0
	end
	local projectileSpeed = DEFAULT_PROJECTILE_SPEED
		* (deliverySpec.projectileSpeedMultiplier or 1)
		* (elementSpec.projectileSpeedMultiplier or 1)
	local lineWidth = deliverySpec.lineWidth or 0
	local targetCount = if isTargetedDelivery(deliveryMode) then 1 else 0
	local chainCount = 0
	local chainRange = 0
	local chainRangeBonus = elementSpec.chainRangeBonus or 0
	local chainFalloff: { number }? = nil
	local aoeRadius = 0
	local hasMulti = false
	local hasArea = false
	local hasChain = false

	for _, augId in sortedAugments do
		local augSpec = Modules[augId].component :: SpellComponentSpec
		damageBase += augSpec.damageBonus or 0
		if augSpec.damageMultiplier then
			damageMultiplier *= augSpec.damageMultiplier
		end
		if augSpec.cooldownMultiplier then
			cooldownMultiplier *= augSpec.cooldownMultiplier
		end
		if augSpec.projectileSpeedMultiplier then
			projectileSpeed *= augSpec.projectileSpeedMultiplier
		end
		focusCost += augSpec.focusCostDelta or 0
		cooldown += augSpec.cooldownDelta or 0
		range += augSpec.rangeBonus or 0
		if augSpec.beamRangeBonus and deliveryMode == "line" then
			range += augSpec.beamRangeBonus
		end
		if augSpec.chainRangeBonus then
			chainRangeBonus += augSpec.chainRangeBonus
		end
		if augSpec.extraTargets and augSpec.extraTargets > 0 then
			targetCount += augSpec.extraTargets
			hasMulti = true
		end
		if augSpec.chainCount and augSpec.chainCount > 0 then
			chainCount += augSpec.chainCount
			chainRange = math.max(chainRange, (augSpec.chainRange or 20) + chainRangeBonus)
			if augSpec.chainFalloff then
				chainFalloff = table.clone(augSpec.chainFalloff)
			end
			hasChain = true
		end
		if augSpec.aoeRadiusBonus and augSpec.aoeRadiusBonus > 0 then
			aoeRadius += augSpec.aoeRadiusBonus
			hasArea = true
		end
		if augSpec.targeting == "multi" then
			hasMulti = true
		elseif augSpec.targeting == "area" then
			hasArea = true
		elseif augSpec.targeting == "chain" then
			hasChain = true
		end
	end

	local shield = if deliverySpec.baseShield
		then deliverySpec.baseShield + (elementSpec.shieldBonus or 0)
		else nil
	local duration = if deliverySpec.duration
		then deliverySpec.duration + (elementSpec.durationBonus or 0)
		else nil
	local wardRadius: number? = if deliveryMode == "self" then DEFAULT_WARD_RADIUS else nil

	if options and options.mastery then
		local masteryBook = options.mastery
		for _, moduleId in { deliveryId, elementModuleId } do
			local categoryId = Mastery.ModuleToCategory[moduleId]
			local record = if categoryId then masteryBook[categoryId] else nil
			local bonus = if categoryId and record and record.rank > 0
				then Mastery.GetRankBonus(categoryId, record.rank)
				else nil
			if bonus then
				if bonus.damageBonus and damageBase > 0 then
					damageBase += bonus.damageBonus
				end
				if bonus.damageMultiplierBonus and bonus.damageMultiplierBonus > 0 then
					damageMultiplier *= (1 + bonus.damageMultiplierBonus)
				end
				if bonus.rangeBonus and bonus.rangeBonus > 0 and isTargetedDelivery(deliveryMode) then
					range += bonus.rangeBonus
				end
				if bonus.focusCostReduction and bonus.focusCostReduction > 0 then
					focusCost -= bonus.focusCostReduction
				end
				if bonus.chainRangeBonus and bonus.chainRangeBonus > 0 and chainCount > 0 then
					chainRange += bonus.chainRangeBonus
				end
				if bonus.shieldBonus and shield then
					shield += bonus.shieldBonus
				end
				if bonus.durationBonus and duration then
					duration += bonus.durationBonus
				end
				if bonus.radiusBonus and wardRadius then
					wardRadius += bonus.radiusBonus
				end
			end
		end
	end

	local finalTargeting = resolveTargeting(deliveryMode, hasMulti, hasArea, hasChain)
	local finalDamage = 0
	if damageBase > 0 then
		finalDamage = math.max(1, math.floor(damageBase * damageMultiplier + 0.5))
	end

	local recipeKey = SpellCompiler.BuildRecipeKey(deliveryId, elementModuleId, sortedAugments)

	local compiled: CompiledSpell = {
		recipeKey = recipeKey,
		displayName = resolveDisplayName(recipeKey, elementDef, deliveryDef, sortedAugments),
		delivery = deliveryId,
		deliveryMode = deliveryMode,
		element = elementDef.element,
		elementModule = elementModuleId,
		augments = sortedAugments,
		targeting = finalTargeting,
		focusCost = math.max(0, math.floor(focusCost + 0.5)),
		cooldown = math.max(0, roundStat(cooldown * cooldownMultiplier, 2)),
		damage = finalDamage,
		range = range,
		projectileSpeed = math.max(1, math.floor(projectileSpeed + 0.5)),
		lineWidth = lineWidth,
		targetCount = targetCount,
		chainCount = chainCount,
		chainRange = chainRange,
		chainFalloff = chainFalloff,
		aoeRadius = aoeRadius,
		shield = shield,
		duration = duration,
		wardRadius = wardRadius,
	}

	return {
		ok = true,
		spell = compiled,
	}
end

return SpellCompiler
