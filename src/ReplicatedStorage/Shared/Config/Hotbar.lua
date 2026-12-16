--!strict

--[[
	Bottom hotbar layout (UI redesign, stage 3). Display only: the server still decides what can be cast.
	One staff slot; drawing the staff reveals the spell slots above it (Q, E) mapped to the existing loadout
	slots (primary, defense). Which slots are open is decided by Shared/SlotAccess (slot E: quest 5 reward).
]]

local SlotAccess = require(script.Parent.Parent.SlotAccess)

export type SlotDef = {
	index: number,
	spellSlot: string?, -- existing loadout slot ("primary" | "defense"); nil = reserved, not castable yet
	key: Enum.KeyCode?,
	keyText: string,
	lockedText: string, -- short text on the locked slot
}

local Hotbar = {}

-- One staff slot at the bottom; keys Z and 1 draw / stow it (StaffController).
Hotbar.staffKeys = { Enum.KeyCode.One, Enum.KeyCode.Z }

-- Spell slots: shown above the staff slot, only while the staff is drawn. Q, E, and R cast.
-- Slot 1 (Q) is open from start, Slot 2 (E) opens via Quest 5 (Memory Shard), Slot 3 (R) is paid (Robux).
Hotbar.slots = {
	{ index = 1, spellSlot = "primary", key = Enum.KeyCode.Q, keyText = "Q", lockedText = "" },
	{ index = 2, spellSlot = "defense", key = Enum.KeyCode.E, keyText = "E", lockedText = "Квест" },
	{ index = 3, spellSlot = "slot3", key = Enum.KeyCode.R, keyText = "R", lockedText = "Robux" },
} :: { SlotDef }

-- Locked text if the slot cannot be used, nil if it is open. Slots without a spell slot are always locked.
function Hotbar.LockedText(def: SlotDef, flags: { [string]: boolean }?, devUnlockAll: boolean, holdsSpell: boolean): string?
	if def.spellSlot == nil then
		return def.lockedText
	end
	-- A slot that already holds a spell is usable: quest trial spells and older saves.
	if holdsSpell or SlotAccess.IsUnlocked(flags, def.spellSlot, devUnlockAll) then
		return nil
	end
	return def.lockedText
end

-- The spell slot a key press belongs to, or nil.
function Hotbar.SlotForKey(key: Enum.KeyCode): SlotDef?
	for _, def in Hotbar.slots do
		if def.key == key then
			return def
		end
	end
	return nil
end

function Hotbar.IsStaffKey(key: Enum.KeyCode): boolean
	return table.find(Hotbar.staffKeys, key) ~= nil
end

-- Share (0..1) of the cooldown bar still to go.
function Hotbar.CooldownRatio(remaining: number, total: number): number
	if remaining <= 0 or total <= 0 then
		return 0
	end
	return math.clamp(remaining / total, 0, 1)
end

Hotbar.errorTexts = {
	no_staff = "Нужен посох: его выдаёт Талья",
	staff_stowed = "Достань посох (клавиша 1)",
	no_focus = "Не хватает Focus",
	on_cooldown = "Заклинание перезаряжается",
	not_ready = "Пока нельзя",
	safe_zone = "В безопасной зоне колдовать нельзя",
	not_unlocked = "Слот ещё закрыт",
	no_target = "Нет цели",
} :: { [string]: string }

return Hotbar
