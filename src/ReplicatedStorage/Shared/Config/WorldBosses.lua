--!strict

local Types = require(script.Parent.Parent.Types)
type WorldBossDef = Types.WorldBossDef

local WorldBosses: { [string]: WorldBossDef } = {
	hollow_pyre = {
		name = "Hollow Pyre",
		element = "ember",
		intervalSeconds = 60 * 60,
		despawnSeconds = 15 * 60,
	},
}

return WorldBosses
