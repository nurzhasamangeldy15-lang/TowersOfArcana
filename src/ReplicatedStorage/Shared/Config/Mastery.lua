--!strict

local Types = require(script.Parent.Parent.Types)

type ElementId = Types.ElementId
type MasteryBook = Types.MasteryBook
type MasteryCategoryId = Types.MasteryCategoryId

export type MasteryRankReq = {
	rank: number,
	xpRequired: number,
	shardCost: number,
}

export type MasteryBonusSpec = {
	damageBonus: number?,
	damageMultiplierBonus: number?,
	rangeBonus: number?,
	focusCostReduction: number?,
	shieldBonus: number?,
	durationBonus: number?,
	radiusBonus: number?,
	chainRangeBonus: number?,
}

export type MasteryCategoryDef = {
	id: MasteryCategoryId,
	name: string,
	kind: "delivery" | "element",
	moduleId: string,
	preferredShardElement: ElementId?,
	xpSourcesText: string,
	bonuses: { [number]: MasteryBonusSpec },
}

local SHARD_SPEND_ORDER: { ElementId } = { "ember", "gale", "tide", "stone", "arcane" }

local Mastery = {}

Mastery.MaxRank = 3

Mastery.Order = {
	"projectile",
	"beam",
	"ward",
	"ember",
	"wind",
} :: { MasteryCategoryId }

Mastery.Ranks = {
	{ rank = 1, xpRequired = 100, shardCost = 10 },
	{ rank = 2, xpRequired = 500, shardCost = 25 },
	{ rank = 3, xpRequired = 1500, shardCost = 50 },
} :: { MasteryRankReq }

Mastery.Categories = {
	projectile = {
		id = "projectile",
		name = "Projectile",
		kind = "delivery",
		moduleId = "mod_projectile",
		preferredShardElement = nil,
		xpSourcesText = "Hits, damage dealt & kills",
		bonuses = {
			[1] = { damageBonus = 1, rangeBonus = 3 },
			[2] = { damageBonus = 2, rangeBonus = 6, focusCostReduction = 1 },
			[3] = { damageBonus = 3, rangeBonus = 10, focusCostReduction = 2 },
		},
	},
	beam = {
		id = "beam",
		name = "Beam",
		kind = "delivery",
		moduleId = "mod_beam",
		preferredShardElement = nil,
		xpSourcesText = "Damage dealt & kills",
		bonuses = {
			[1] = { damageBonus = 3, rangeBonus = 4 },
			[2] = { damageBonus = 6, rangeBonus = 8, focusCostReduction = 2 },
			[3] = { damageBonus = 10, rangeBonus = 12, focusCostReduction = 4 },
		},
	},
	ward = {
		id = "ward",
		name = "Ward",
		kind = "delivery",
		moduleId = "mod_ward",
		preferredShardElement = nil,
		xpSourcesText = "Damage absorbed & active duration",
		bonuses = {
			[1] = { shieldBonus = 8, durationBonus = 1, radiusBonus = 1.5 },
			[2] = { shieldBonus = 16, durationBonus = 2, radiusBonus = 3 },
			[3] = { shieldBonus = 25, durationBonus = 3, radiusBonus = 4 },
		},
	},
	ember = {
		id = "ember",
		name = "Ember",
		kind = "element",
		moduleId = "elem_ember",
		preferredShardElement = "ember",
		xpSourcesText = "Ember damage dealt & kills",
		bonuses = {
			[1] = { damageMultiplierBonus = 0.05 },
			[2] = { damageMultiplierBonus = 0.10 },
			[3] = { damageMultiplierBonus = 0.18 },
		},
	},
	wind = {
		id = "wind",
		name = "Wind",
		kind = "element",
		moduleId = "elem_wind",
		preferredShardElement = "gale",
		xpSourcesText = "Wind damage, kills & chain hits",
		bonuses = {
			[1] = { rangeBonus = 5, chainRangeBonus = 3 },
			[2] = { rangeBonus = 10, chainRangeBonus = 6 },
			[3] = { rangeBonus = 15, chainRangeBonus = 10 },
		},
	},
} :: { [MasteryCategoryId]: MasteryCategoryDef }

Mastery.ModuleToCategory = {
	mod_projectile = "projectile",
	mod_beam = "beam",
	mod_ward = "ward",
	elem_ember = "ember",
	elem_wind = "wind",
} :: { [string]: MasteryCategoryId }

Mastery.ShardSpendOrder = SHARD_SPEND_ORDER

function Mastery.CreateDefaultBook(): MasteryBook
	local book: { [MasteryCategoryId]: Types.MasteryRecord } = {}
	for _, categoryId in Mastery.Order do
		book[categoryId] = { xp = 0, rank = 0 }
	end
	return book :: MasteryBook
end

function Mastery.GetNextRequirement(currentRank: number): MasteryRankReq?
	local nextRank = currentRank + 1
	if nextRank < 1 or nextRank > Mastery.MaxRank then
		return nil
	end
	return Mastery.Ranks[nextRank]
end

function Mastery.GetRankBonus(categoryId: MasteryCategoryId, rank: number): MasteryBonusSpec?
	if rank <= 0 then
		return nil
	end
	local def = Mastery.Categories[categoryId]
	if not def then
		return nil
	end
	local clampedRank = math.min(rank, Mastery.MaxRank)
	return def.bonuses[clampedRank]
end

function Mastery.GetTotalShards(shards: { [string]: number }?): number
	if not shards then
		return 0
	end
	local total = 0
	for _, amount in shards do
		if typeof(amount) == "number" and amount > 0 then
			total += amount
		end
	end
	return total
end

function Mastery.FormatBonus(spec: MasteryBonusSpec?): string
	if not spec then
		return "None"
	end
	local parts: { string } = {}
	if spec.damageBonus and spec.damageBonus > 0 then
		table.insert(parts, string.format("+%d Dmg", spec.damageBonus))
	end
	if spec.damageMultiplierBonus and spec.damageMultiplierBonus > 0 then
		table.insert(parts, string.format("+%d%% Dmg", math.floor(spec.damageMultiplierBonus * 100 + 0.5)))
	end
	if spec.shieldBonus and spec.shieldBonus > 0 then
		table.insert(parts, string.format("+%d Shield", spec.shieldBonus))
	end
	if spec.durationBonus and spec.durationBonus > 0 then
		table.insert(parts, string.format("+%gs Duration", spec.durationBonus))
	end
	if spec.radiusBonus and spec.radiusBonus > 0 then
		table.insert(parts, string.format("+%g Radius", spec.radiusBonus))
	end
	if spec.rangeBonus and spec.rangeBonus > 0 then
		table.insert(parts, string.format("+%d Range", spec.rangeBonus))
	end
	if spec.chainRangeBonus and spec.chainRangeBonus > 0 then
		table.insert(parts, string.format("+%d Chain Dist", spec.chainRangeBonus))
	end
	if spec.focusCostReduction and spec.focusCostReduction > 0 then
		table.insert(parts, string.format("-%d Focus", spec.focusCostReduction))
	end
	if #parts == 0 then
		return "None"
	end
	return table.concat(parts, ", ")
end

return Mastery
