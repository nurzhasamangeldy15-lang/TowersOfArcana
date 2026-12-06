--!strict

local Types = require(script.Parent.Types)

type ElementId = Types.ElementId

export type ModuleCategoryKind = "delivery" | "element" | "augment"
export type ModuleBucketKey = "deliveries" | "elements" | "augments"

export type ModuleDefinition = {
	id: string, -- Profile key inside profile.modules.<bucket>
	moduleId: string, -- Key in Config.Modules / SpellRecipe
	kind: ModuleCategoryKind,
	bucket: ModuleBucketKey,
	name: string,
	description: string,
	requirementText: string,
	requiredLevel: number?,
	element: ElementId?,
	starter: boolean?,
	order: number,
}

local ModuleDefinition = {}

function ModuleDefinition.Define(spec: ModuleDefinition): ModuleDefinition
	return spec
end

return ModuleDefinition
