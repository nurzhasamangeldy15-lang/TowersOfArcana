--!strict

--[[
	Staff definitions (V2-8, docs/STAFF_ENTITY.md). Data only.
	capacity: max modules in the staff's sequence. Capacity grows only by replacing the staff
	(upgrades later strengthen bonuses, never capacity).
	elementBonus: damage multiplier for the staff's own Order element only (other elements unaffected).
	S1: only capacity is used; cooldown/focus/element multipliers are reserved and equal to 1.
]]

local CastLimits = require(script.Parent.CastLimits)

export type StaffDef = {
	id: string,
	name: string,
	capacity: number,
	cooldownMultiplier: number,
	focusCostMultiplier: number,
	bonusElement: string?,
	elementBonus: number,
}

local Staves = {}

Staves.defs = {
	starter_staff = {
		id = "starter_staff",
		name = "Starter Staff",
		-- Target design capacity is 4 (CastLimits.defaultCapacity). Until balancing, keep the interim 5
		-- so existing builds and tests behave exactly as before.
		capacity = CastLimits.interimCapacity,
		cooldownMultiplier = 1,
		focusCostMultiplier = 1,
		bonusElement = nil,
		elementBonus = 1,
	},
	order_staff = {
		id = "order_staff",
		name = "Order Staff",
		capacity = 8,
		cooldownMultiplier = 1,
		focusCostMultiplier = 1,
		bonusElement = nil, -- set per Order when Orders are granted (S4)
		elementBonus = 1.1,
	},
} :: { [string]: StaffDef }

-- Which staff def sits in each legacy spell slot until staves become profile items (S4).
-- Slot 2 is a placeholder of starter type: how it is obtained is not decided yet.
Staves.slotDefaults = {
	primary = "starter_staff",
	defense = "starter_staff",
} :: { [string]: string }

Staves.fallbackId = "starter_staff"

return Staves
