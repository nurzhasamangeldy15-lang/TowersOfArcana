--!strict
-- Character data container accessors: currently the character container is the account Profile.
-- When multiple character slots are added later, only this file changes to resolve the active character.

local Types = require(script.Parent.Types)

type Loadout = Types.Loadout
type MasteryBook = Types.MasteryBook
type ModulesBook = Types.ModulesBook
type Profile = Types.Profile
type SpellBook = Types.SpellBook

local CharacterData = {}

function CharacterData.GetModulesBook(profile: Profile?): ModulesBook?
	if not profile then
		return nil
	end
	return profile.modules
end

function CharacterData.GetUnlockedModules(profile: Profile?): { [string]: boolean }?
	if not profile then
		return nil
	end
	return profile.unlockedModules
end

function CharacterData.GetMasteryBook(profile: Profile?): MasteryBook?
	if not profile then
		return nil
	end
	return profile.mastery
end

function CharacterData.GetLoadout(profile: Profile?): Loadout?
	if not profile then
		return nil
	end
	return profile.loadout
end

function CharacterData.GetSpells(profile: Profile?): SpellBook?
	if not profile then
		return nil
	end
	return profile.spells
end

function CharacterData.GetOrderId(profile: Profile?): string?
	if not profile then
		return nil
	end
	return profile.orderId
end

return CharacterData
