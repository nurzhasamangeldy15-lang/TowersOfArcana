--!strict

--[[
	Pure rules for quest encounters (no services, no Roblox objects besides Vector3), unit tested.
	Used by EncounterService.
]]

local Encounters = require(script.Parent.Config.Encounters)

type EncounterDef = Encounters.EncounterDef

local EncounterRules = {}

local MAX_PAD_HEIGHT_DIFF = 12

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

function EncounterRules.IsOnPad(def: EncounterDef, position: Vector3): boolean
	return flatDistance(position, def.padPosition) <= def.padRadius
		and math.abs(position.Y - def.padPosition.Y) <= MAX_PAD_HEIGHT_DIFF
end

function EncounterRules.HasLeft(def: EncounterDef, position: Vector3): boolean
	return (position - def.bossPosition).Magnitude > def.leaveDistance
end

-- A fight starts only for a player whose quest is active, who stands on the pad,
-- has no fight of their own and while nobody else is fighting this boss.
function EncounterRules.ShouldStart(questState: string?, onPad: boolean, hasOwnEncounter: boolean, defBusy: boolean): boolean
	return questState == "active" and onPad and not hasOwnEncounter and not defBusy
end

return EncounterRules
