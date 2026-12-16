--!strict

--[[
	Story relics unlocked via quest flags (no separate item inventory needed, docs/CHAPTER1_FINALE.md).
	Shown in the Quest Journal / Tracker when their story flag is active.
]]

export type RelicDef = {
	id: string,
	name: string,
	flag: string,
	sourceQuest: string,
	effect: string,
	description: string,
	modelAsset: string,
}

local Relics = {}

Relics.List = { "memory_shard" }

Relics.ById = {
	memory_shard = {
		id = "memory_shard",
		name = "Осколок Памяти",
		flag = "fire_guardian_done",
		sourceQuest = "Квест 5: «Огненный страж»",
		effect = "Открывает 2-й слот заклинаний (E)",
		description = "Тёмный кристалл неправильной формы из следов вторжения со слабым фиолетовым свечением внутри и древними рунами на гранях.",
		modelAsset = "assets/models/memory_shard.glb",
	},
} :: { [string]: RelicDef }

function Relics.Owned(flags: { [string]: boolean }?): { RelicDef }
	local owned: { RelicDef } = {}
	if not flags then
		return owned
	end
	for _, relicId in Relics.List do
		local def = Relics.ById[relicId]
		if def and flags[def.flag] == true then
			table.insert(owned, def)
		end
	end
	return owned
end

return Relics
