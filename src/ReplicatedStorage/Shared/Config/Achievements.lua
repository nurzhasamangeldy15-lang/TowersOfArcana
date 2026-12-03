--!strict

local Types = require(script.Parent.Parent.Types)
type AchievementDef = Types.AchievementDef

local Achievements: { [string]: AchievementDef } = {
	first_spark = { name = "First Spark", category = "tower", title = "Spark" },
	mote_breaker = { name = "Mote Breaker", category = "tower", title = "Ashclimber" },
	loaded = { name = "Loaded", category = "combat" },
	open_hands = { name = "Open Hands", category = "trade", title = "Broker" },
	witness = { name = "Witness", category = "world_boss" },
	set_bound = { name = "Set Bound", category = "collection" },
	fourfold = { name = "Fourfold", category = "collection", title = "Attuned" },
	daily_hand = { name = "Daily Hand", category = "quest" },
	crown_key = { name = "Crown Key", category = "tower", title = "Crownbound" },
	chronicle_start = { name = "Chronicle Start", category = "collection" },
}

return Achievements
