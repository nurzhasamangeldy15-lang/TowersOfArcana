--!strict

--[[
	Bottom hotbar layout (UI redesign, stage 3). Display only: the server still decides what can be cast.
	Slots 1-2 map to the existing spell slots (primary, defense). Slot 3 (Order choice at level 10) and the
	paid slots 4-5 are shown as locked and cannot be cast yet. When a "slot granted by quest" entity exists
	(plan S2) the lock rules move there; today the level numbers mirror what the server already enforces.
]]

export type SlotDef = {
	index: number,
	spellSlot: string?, -- "primary" | "defense" (existing loadout slots); nil = not castable yet
	key: Enum.KeyCode?,
	keyText: string,
	unlockLevel: number?, -- locked below this level (nil = always open)
	lockedText: string, -- short text on the locked slot
}

local Hotbar = {}

Hotbar.slots = {
	{ index = 1, spellSlot = "primary", key = Enum.KeyCode.One, keyText = "1", unlockLevel = nil, lockedText = "" },
	{ index = 2, spellSlot = "defense", key = Enum.KeyCode.Two, keyText = "2", unlockLevel = 5, lockedText = "Ур. 5" },
	{ index = 3, spellSlot = nil, key = Enum.KeyCode.Three, keyText = "3", unlockLevel = 10, lockedText = "Орден" },
	{ index = 4, spellSlot = nil, key = Enum.KeyCode.Four, keyText = "4", unlockLevel = nil, lockedText = "Скоро" },
	{ index = 5, spellSlot = nil, key = Enum.KeyCode.Five, keyText = "5", unlockLevel = nil, lockedText = "Скоро" },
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

-- The slot a key press belongs to, or nil.
function Hotbar.SlotForKey(key: Enum.KeyCode): SlotDef?
	for _, def in Hotbar.slots do
		if def.key == key then
			return def
		end
	end
	return nil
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
	no_focus = "Не хватает Focus",
	on_cooldown = "Заклинание перезаряжается",
	not_ready = "Пока нельзя",
	safe_zone = "В безопасной зоне колдовать нельзя",
	not_unlocked = "Слот ещё закрыт",
	no_target = "Нет цели",
} :: { [string]: string }

return Hotbar
