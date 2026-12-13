--!strict

--[[
	Trial access (docs/QUEST_SYSTEM.md section 7): a spell recipe that exists only in server memory for the
	duration of a quest encounter. It is NEVER written to the profile or to unlockedModules.
	The client sees it because the profile snapshot it receives is rewritten through PlayerDataService's
	view hook; CombatService reads it first when casting. Revoke removes it and the real spells return.
	Not a registered service: plain functions, so CombatService and ModuleService can require it.
]]

local Players = game:GetService("Players")

local Types = require(game:GetService("ReplicatedStorage").Shared.Types)
local PlayerDataService = require(script.Parent.PlayerDataService)

type SpellRecipe = Types.SpellRecipe
type Profile = Types.Profile

local overrides: { [Player]: { [string]: SpellRecipe } } = {}
local installed = false

local TrialAccess = {}

function TrialAccess.GetRecipe(player: Player, slot: string): SpellRecipe?
	local perPlayer = overrides[player]
	return if perPlayer then perPlayer[slot] else nil
end

function TrialAccess.IsActive(player: Player): boolean
	return overrides[player] ~= nil
end

function TrialAccess.Grant(player: Player, slot: string, sequence: { string })
	local perPlayer = overrides[player]
	if perPlayer == nil then
		perPlayer = {}
		overrides[player] = perPlayer
	end
	perPlayer[slot] = { sequence = table.clone(sequence) }
	PlayerDataService:Refresh(player)
end

function TrialAccess.Revoke(player: Player)
	if overrides[player] == nil then
		return
	end
	overrides[player] = nil
	if player.Parent ~= nil then
		PlayerDataService:Refresh(player)
	end
end

-- Rewrites the snapshot that is sent to the client. The real profile is not touched.
local function applyView(player: Player, snapshot: Profile)
	local perPlayer = overrides[player]
	if perPlayer == nil then
		return
	end
	for slot, recipe in perPlayer do
		local copy: SpellRecipe = { sequence = table.clone(recipe.sequence or {}) }
		if slot == "defense" then
			snapshot.spells.defense = copy
		elseif slot == "primary" then
			snapshot.spells.primary = copy
		end
	end
end

function TrialAccess.Install()
	if installed then
		return
	end
	installed = true
	PlayerDataService:SetViewHook(applyView)
	Players.PlayerRemoving:Connect(function(player: Player)
		overrides[player] = nil
	end)
end

return TrialAccess
