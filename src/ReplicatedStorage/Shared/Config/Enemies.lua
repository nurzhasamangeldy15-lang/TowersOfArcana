--!strict

local Types = require(script.Parent.Parent.Types)
type EnemyDef = Types.EnemyDef

local Enemies: { [string]: EnemyDef } = {
	ember_wisp = { name = "Ember Wisp", element = "ember", boss = false },
	ash_brute = { name = "Ash Brute", element = "ember", boss = false },
	ash_caster = { name = "Ash Caster", element = "ember", boss = false },
	cindermote = { name = "Cindermote", element = "ember", boss = true },
	hollow_pyre = { name = "Hollow Pyre", element = "ember", boss = true },
}

return Enemies
