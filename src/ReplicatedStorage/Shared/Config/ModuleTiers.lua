--!strict

export type HintMode = "full" | "sourceOnly" | "hidden"

export type TierDef = {
	displayName: string,
	rank: number,
	hintMode: HintMode,
	twinPathBlocked: boolean,
}

export type SourceTypeDef = {
	displayName: string,
}

local ModuleTiers = {}

ModuleTiers.Tiers = {
	common = {
		displayName = "Common",
		rank = 1,
		hintMode = "full",
		twinPathBlocked = false,
	},
	rare = {
		displayName = "Rare",
		rank = 2,
		hintMode = "sourceOnly",
		twinPathBlocked = true,
	},
	secret = {
		displayName = "Secret",
		rank = 3,
		hintMode = "hidden",
		twinPathBlocked = true,
	},
} :: { [string]: TierDef }

ModuleTiers.SourceTypes = {
	starter = {
		displayName = "Starter",
	},
	level = {
		displayName = "Level Reward",
	},
	ascent = {
		displayName = "Ascent Reward",
	},
	boss = {
		displayName = "Boss Reward",
	},
	quest = {
		displayName = "Quest Reward",
	},
	secret = {
		displayName = "Secret",
	},
	unassigned = {
		displayName = "Unknown",
	},
} :: { [string]: SourceTypeDef }

function ModuleTiers.GetTier(id: string): TierDef?
	if typeof(id) ~= "string" then
		return nil
	end
	return ModuleTiers.Tiers[id]
end

function ModuleTiers.IsValidTier(id: string): boolean
	return ModuleTiers.GetTier(id) ~= nil
end

function ModuleTiers.GetSourceType(id: string): SourceTypeDef?
	if typeof(id) ~= "string" then
		return nil
	end
	return ModuleTiers.SourceTypes[id]
end

function ModuleTiers.IsValidSourceType(id: string): boolean
	return ModuleTiers.GetSourceType(id) ~= nil
end

return ModuleTiers
