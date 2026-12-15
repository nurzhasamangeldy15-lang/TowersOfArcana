--!strict

--[[
	Which spell slots a character may use (decision 2026-12-15, PROJECT_CONTEXT 3.10).
	Slot Q (primary) is always open. Slot E (defense) opens only when quest 5 "Fire Guardian" is turned in:
	the quest reward sets the story flag below (Config/Quests.lua). Level no longer matters, the quest itself
	requires level 5. Slot 3 (Order) and paid slots are added here later.
	Shared by the server (ModuleService), the hotbar and the Spell Constructor so they cannot disagree.
]]

local SlotAccess = {}

-- Spell slot -> story flag that opens it. A slot that is missing here is always open.
SlotAccess.UnlockFlags = {
	defense = "fire_guardian_done",
} :: { [string]: string }

-- Short hint for a closed slot (shown in the UI).
SlotAccess.QuestHint = "Квест «Огненный страж»"

local KNOWN_SLOTS = { primary = true, defense = true }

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

return SlotAccess
