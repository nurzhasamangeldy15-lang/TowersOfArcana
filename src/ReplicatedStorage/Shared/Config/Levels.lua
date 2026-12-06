--!strict

local Types = require(script.Parent.Parent.Types)
type LevelSlot = Types.LevelSlot
type LevelGate = Types.LevelGate

local Levels = {
	cap = 30,
	xpPerLevel = 100,
	slots = {
		{ level = 1, slot = "core" },
		{ level = 1, slot = "offense" },
		{ level = 5, slot = "defense" },
		{ level = 12, slot = "utility" },
		{ level = 18, slot = "signature" },
	} :: { LevelSlot },
	gates = {
		{ level = 1, element = "ember" },
		{ level = 5, element = "tide" },
		{ level = 8, element = "stone" },
		{ level = 12, element = "gale" },
		{ level = 24, element = "arcane" },
	} :: { LevelGate },
}

return Levels
