--!strict

--[[
	Bottom hotbar layout (UI redesign, stage 3). Display only: the server still decides what can be cast.
	One staff slot; drawing the staff reveals the spell slots above it (Q, E) mapped to the existing loadout
	slots (primary, defense). When a "slot granted by quest" entity exists (plan S2) the lock rules move there;
	today the level numbers mirror what the server already enforces.
]]

export type SlotDef = {
	index: number,
	spellSlot: string?, -- existing loadout slot ("primary" | "defense"); nil = reserved, not castable yet
	key: Enum.KeyCode?,
	keyText: string,
	unlockLevel: number?, -- locked below this level (nil = always open)
	lockedText: string, -- short text on the locked slot
}

local Hotbar = {}

-- One staff slot at the bottom; keys Z and 1 draw / stow it (StaffController).
Hotbar.staffKeys = { Enum.KeyCode.One, Enum.KeyCode.Z }

-- Spell slots: shown above the staff slot, only while the staff is drawn. Q and E cast.
-- Later slots (Order spell at level 10, paid slots) are added here, e.g. R and F.
Hotbar.slots = {
	{ index = 1, spellSlot = "primary", key = Enum.KeyCode.Q, keyText = "Q", unlockLevel = nil, lockedText = "" },
	{ index = 2, spellSlot = "defense", key = Enum.KeyCode.E, keyText = "E", unlockLevel = 5, lockedText = "Ур. 5" },
} :: { SlotDef }

-- Locked text if the slot cannot be used, nil if it is open. Slots without a spell slot are always locked.
function Hotbar.LockedText(def: SlotDef, level: number, devUnlockAll: boolean): string?
	if def.spellSlot == nil then
		return def.lockedText
	end
	if devUnlockAll then
		return nil
	end
	if def.unlockLevel ~= nil and level < def.unlockLevel then
		return def.lockedText
	end
	return nil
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
