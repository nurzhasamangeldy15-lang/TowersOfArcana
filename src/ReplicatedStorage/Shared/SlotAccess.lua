--!strict

--[[
	Which spell slots a character may use (decision 2026-12-15, PROJECT_CONTEXT 3.10).
	Slot Q (primary) is always open. Slot E (defense) opens only when quest 5 "Fire Guardian" is turned in:
	the quest reward sets the story flag below (Config/Quests.lua). Level no longer matters, the quest itself
	requires level 5. Slot 3 (Order) and paid slots are added here later.
	Shared by the server (ModuleService), the hotbar and the Spell Constructor so they cannot disagree.
]]

local SlotAccess = {}

-- Spell slot -> story or purchase flag that opens it. A slot that is missing here is always open.
SlotAccess.UnlockFlags = {
	defense = "fire_guardian_done",
	slot3 = "paid_slot_3",
} :: { [string]: string }

-- Short hint for a closed slot (shown in the UI).
SlotAccess.QuestHint = "Квест «Огненный страж»"
SlotAccess.Slot3Hint = "Доступно за Robux"

local KNOWN_SLOTS = { primary = true, defense = true, slot3 = true }

-- Legacy loadout slots (Config/Levels.slots names) that are also spell slots. Other loadout slots
-- (offense, utility, signature) have no spell slot and keep their plain level rule.
SlotAccess.LoadoutSlotToSpellSlot = {
	core = "primary",
	defense = "defense",
} :: { [string]: string }

function SlotAccess.IsUnlocked(flags: { [string]: boolean }?, spellSlot: string, devUnlockAll: boolean): boolean
	if KNOWN_SLOTS[spellSlot] ~= true then
		return false
	end
	if devUnlockAll then
		return true
	end
	local flag = SlotAccess.UnlockFlags[spellSlot]
	if flag == nil then
		return true
	end
	return flags ~= nil and flags[flag] == true
end

-- May a module be equipped into this legacy loadout slot (ModuleService:Equip, server side)?
-- A loadout slot that is a quest-gated spell slot (defense) follows the quest flag, not the level:
-- otherwise a level 5+ character could equip into slot E without the quest, around the rule above.
-- Every other loadout slot keeps its level rule (requiredLevel from Config/Levels.slots).
function SlotAccess.CanEquipLoadoutSlot(
	flags: { [string]: boolean }?,
	loadoutSlot: string,
	level: number,
	requiredLevel: number,
	devUnlockAll: boolean
): boolean
	local spellSlot = SlotAccess.LoadoutSlotToSpellSlot[loadoutSlot]
	if spellSlot ~= nil and SlotAccess.UnlockFlags[spellSlot] ~= nil then
		return SlotAccess.IsUnlocked(flags, spellSlot, devUnlockAll)
	end
	return level >= requiredLevel
end

return SlotAccess
