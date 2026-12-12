--!strict

--[[
	Staff lookups (V2-8 S1). Pure functions, no game state.
	Single place to read staff capacity and stats: later this resolves the staff from profile.staffSlots
	(S4); for now every slot maps to a default definition from Config/Staves.lua.
]]

local Staves = require(script.Parent.Config.Staves)

export type StaffDef = Staves.StaffDef

local StaffData = {}

function StaffData.GetDef(defId: string?): StaffDef
	local def = if defId ~= nil then Staves.defs[defId] else nil
	return def or Staves.defs[Staves.fallbackId]
end

-- spellSlot: "primary" | "defense" (legacy ids); nil or unknown falls back to the starter staff.
function StaffData.GetDefForSlot(spellSlot: string?): StaffDef
	local defId = if spellSlot ~= nil then Staves.slotDefaults[spellSlot] else nil
	return StaffData.GetDef(defId)
end

function StaffData.CapacityForSlot(spellSlot: string?): number
	return StaffData.GetDefForSlot(spellSlot).capacity
end

-- A saved sequence longer than capacity is kept (grandfathered); the effective limit never cuts it.
function StaffData.EffectiveCapacity(spellSlot: string?, sequenceLength: number): number
	return math.max(StaffData.CapacityForSlot(spellSlot), sequenceLength)
end

return StaffData
