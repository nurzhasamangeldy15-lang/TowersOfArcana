--!strict

local Types = require(script.Parent.Types)
type RemoteSpec = Types.RemoteSpec

local Net = {}

Net.FolderName = "Remotes"

--[[
	ClientToServer entries are RemoteFunctions. The server returns ActionResult.
	ServerToClient entries are RemoteEvents. Payloads are snapshots, never grants.
]]
local specs: { RemoteSpec } = {
	{ name = "ProfileSnapshot", kind = "Event", direction = "ServerToClient" },
	{ name = "RequestEquip", kind = "Function", direction = "ClientToServer" },
	{ name = "RequestSetSpellRecipe", kind = "Function", direction = "ClientToServer" },
	{ name = "RequestSetSpellSequence", kind = "Function", direction = "ClientToServer" },
	{ name = "RequestMasteryRankUp", kind = "Function", direction = "ClientToServer" },
	{ name = "RequestSell", kind = "Function", direction = "ClientToServer" },
	{ name = "RequestCast", kind = "Function", direction = "ClientToServer" },
	{ name = "RequestStaffToggle", kind = "Function", direction = "ClientToServer" },
	{ name = "CombatState", kind = "Event", direction = "ServerToClient" },
	{ name = "CombatRecoil", kind = "Event", direction = "ServerToClient" },
	{ name = "SpellVfx", kind = "Event", direction = "ServerToClient" },
	{ name = "RequestDebugGrant", kind = "Function", direction = "ClientToServer" },
	{ name = "RequestTowerStart", kind = "Function", direction = "ClientToServer" },
	{ name = "RequestTowerLeave", kind = "Function", direction = "ClientToServer" },
	{ name = "TowerState", kind = "Event", direction = "ServerToClient" },
	{ name = "RequestQuestAccept", kind = "Function", direction = "ClientToServer" },
	{ name = "RequestQuestTurnIn", kind = "Function", direction = "ClientToServer" },
	{ name = "RequestQuestAbandon", kind = "Function", direction = "ClientToServer" },
	{ name = "QuestState", kind = "Event", direction = "ServerToClient" },
	{ name = "DialogOpen", kind = "Event", direction = "ServerToClient" },
	{ name = "RequestDialogAction", kind = "Function", direction = "ClientToServer" },
	{ name = "RequestAchievementClaim", kind = "Function", direction = "ClientToServer" },
	{ name = "RequestTradeInvite", kind = "Function", direction = "ClientToServer" },
	{ name = "TradeAction", kind = "Function", direction = "ClientToServer" },
	{ name = "TradeState", kind = "Event", direction = "ServerToClient" },
	{ name = "BossState", kind = "Event", direction = "ServerToClient" },
	{ name = "OrderEnvoyOpen", kind = "Event", direction = "ServerToClient" },
	{ name = "ChooseOrder", kind = "Function", direction = "ClientToServer" },
	{ name = "CutscenePlay", kind = "Event", direction = "ServerToClient" },
	{ name = "CutsceneDone", kind = "Event", direction = "ClientToServer" },
	{ name = "SiegeState", kind = "Event", direction = "ServerToClient" },
	{ name = "RequestBuySlot3", kind = "Function", direction = "ClientToServer" },
}

Net.Specs = specs

function Net.Get(name: string): RemoteSpec?
	for _, spec in specs do
		if spec.name == name then
			return spec
		end
	end
	return nil
end

return Net
