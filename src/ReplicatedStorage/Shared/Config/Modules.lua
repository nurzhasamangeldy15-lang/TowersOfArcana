--!strict

local Types = require(script.Parent.Parent.Types)
type ModuleDef = Types.ModuleDef

-- Numbers are placeholders. Tuning belongs to later phases.
local Modules: { [string]: ModuleDef } = {
	cinder_spark = {
		name = "Cinder Spark",
		element = "ember",
		slot = "core",
		rarity = "common",
		focusCost = 0,
		cooldown = 0.4,
		effect = { kind = "projectile", element = "ember", damage = 12 },
	},
	ash_lance = {
		name = "Ash Lance",
		element = "ember",
		slot = "offense",
		rarity = "rare",
		focusCost = 20,
		cooldown = 6,
		effect = { kind = "line", element = "ember", damage = 28 },
	},
	kiln_ward = {
		name = "Kiln Ward",
		element = "ember",
		slot = "defense",
		rarity = "rare",
		focusCost = 25,
		cooldown = 12,
		effect = { kind = "shield", element = "ember", shield = 40, duration = 6 },
	},
}

return Modules
