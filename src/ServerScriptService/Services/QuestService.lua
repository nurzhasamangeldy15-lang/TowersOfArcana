--!strict

--[[
	Quest service (docs/QUEST_SYSTEM.md, stage 3): accept, turn in, progress, rewards, snapshot.
	Rules live in Shared/QuestEngine.lua (pure, unit tested). This file only connects them to the
	profile, the reward services and the client.

	Event sources connected (stage 4): kill (CombatService.EnemyDefeated), floor
	(TowerService.FloorCleared), equip (ModuleService.ModuleEquipped), saveSpell
	(ModuleService.RecipeUpdated), useModule (CombatService.SpellCast, only after a successful cast),
	hitDummy (the same signal, only when the cast damaged a training dummy).
	The mapping from a service event to a quest event lives in Shared/QuestEventMap.lua. Other services can still report
	events through QuestService:ReportEvent().

	talk events come from NpcService (dialogue). NPC distance: remote requests are checked through SetNpcChecker.

	Abandon: side quests and abandonable trials (QuestRules.CanAbandon), no NPC needed.

	reachLevel: PlayerDataService.LevelUp (QuestService:ReportLevel), and the current level counts when a quest is accepted.
	reach and inspect come from QuestWorldService (area polling and inspect prompts), which reports through ReportEvent.

	Not here yet (later stages): temporary modules.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(script.Parent.Parent.Internal.Signal)
local Net = require(ReplicatedStorage.Shared.Net)
local Quests = require(ReplicatedStorage.Shared.Config.Quests)
local QuestEngine = require(ReplicatedStorage.Shared.QuestEngine)
local QuestEventMap = require(ReplicatedStorage.Shared.QuestEventMap)
local Types = require(ReplicatedStorage.Shared.Types)
local CharacterData = require(ReplicatedStorage.Shared.CharacterData)
local CombatService = require(script.Parent.CombatService)
local ModuleService = require(script.Parent.ModuleService)
local OrderService = require(script.Parent.OrderService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local TowerService = require(script.Parent.TowerService)

type ActionResult = Types.ActionResult
type QuestReward = Types.QuestReward

local REQUEST_COOLDOWN = 0.5

local QuestService = {
	Name = "QuestService",
	QuestTurnedIn = Signal.new(),
	StateChanged = Signal.new(), -- (player) after every snapshot push: quest state may have changed
}

local started = false
local lastRequestAt: { [Player]: number } = {}
local npcChecker: ((Player, string) -> boolean)? = nil

local function questStateRemote(): RemoteEvent?
	local folder = ReplicatedStorage:FindFirstChild(Net.FolderName)
	local remote = if folder then folder:FindFirstChild("QuestState") else nil
	if remote and remote:IsA("RemoteEvent") then
		return remote
	end
	return nil
end

-- The server is the source of truth: the client always receives the full state.
function QuestService:PushSnapshot(player: Player)
	local profile = PlayerDataService:GetProfile(player)
	local remote = questStateRemote()
	if not profile or not remote then
		return
	end
	remote:FireClient(player, {
		quests = profile.quests,
		flags = profile.flags,
	})
	QuestService.StateChanged:Fire(player)
end

local function rateLimited(player: Player): boolean
	local now = os.clock()
	local last = lastRequestAt[player]
	if last ~= nil and now - last < REQUEST_COOLDOWN then
		return true
	end
	lastRequestAt[player] = now
	return false
end

-- Grants one non-flag reward through the existing services. A failed grant is logged, never retried:
-- the quest is already marked as rewarded, so a duplicate reward is impossible (section 5).
local function grantReward(player: Player, reward: QuestReward)
	local result: ActionResult? = nil
	if reward.kind == "xp" and reward.amount ~= nil then
		result = PlayerDataService:AddXP(player, reward.amount, "quest_turn_in")
	elseif reward.kind == "arcana" and reward.amount ~= nil then
		result = PlayerDataService:AddArcana(player, reward.amount, "quest_turn_in")
	elseif reward.kind == "shards" and reward.amount ~= nil and reward.id ~= nil then
		result = PlayerDataService:AddShards(player, reward.id, reward.amount, "quest_turn_in")
	elseif reward.kind == "module" and reward.id ~= nil then
		result = ModuleService:Unlock(player, reward.id, "quest_turn_in")
		if result and not result.ok and result.error == "already_unlocked" then
			result = { ok = true } -- not an error: the player already owns it
		end
	end
	if result == nil or not result.ok then
		warn(
			string.format(
				"[QuestService] reward %s failed for %s: %s",
				reward.kind,
				player.Name,
				if result then tostring(result.error) else "unsupported reward"
			)
		)
	end
end

function QuestService:Accept(player: Player, questId: string): ActionResult
	local def = Quests[questId]
	if def == nil then
		return { ok = false, error = "unknown_quest" }
	end
	-- The NPC distance check lives where the request comes from (NpcService, and the remote handlers below).
	local ok, result = PlayerDataService:Transact(player, function(profile)
		local now = os.time()
		local accepted = QuestEngine.Accept(profile, questId, def, Quests, now)
		if accepted.ok then
			-- Count what the player already has (a saved spell, an equipped module), only for this quest:
			-- otherwise an objective could wait for an action the player did before accepting.
			local events =
				QuestEventMap.StateEvents(CharacterData.GetSpells(profile), CharacterData.GetLoadout(profile))
			for _, event in events do
				QuestEngine.RecordEventForQuest(profile, questId, def, event.kind, event.targetId, 1, now)
			end
			QuestEngine.RecordLevelForQuest(profile, questId, def, profile.level, now)
			local existingOrder = CharacterData.GetOrderId(profile)
			if existingOrder ~= nil then
				QuestEngine.RecordEventForQuest(profile, questId, def, "chooseOrder", existingOrder, 1, now)
			end
		end
		return accepted
	end)
	if not ok then
		return { ok = false, error = tostring(result) }
	end
	local actionResult = result :: ActionResult
	if actionResult.ok then
		QuestService:PushSnapshot(player)
	end
	return actionResult
end

function QuestService:Abandon(player: Player, questId: string): ActionResult
	local def = Quests[questId]
	if def == nil then
		return { ok = false, error = "unknown_quest" }
	end
	local ok, result = PlayerDataService:Transact(player, function(profile)
		return QuestEngine.Abandon(profile, questId, def)
	end)
	if not ok then
		return { ok = false, error = tostring(result) }
	end
	local actionResult = result :: ActionResult
	if actionResult.ok then
		QuestService:PushSnapshot(player)
	end
	return actionResult
end

function QuestService:TurnIn(player: Player, questId: string): ActionResult
	local def = Quests[questId]
	if def == nil then
		return { ok = false, error = "unknown_quest" }
	end
	-- The NPC distance check lives where the request comes from (NpcService, and the remote handlers below).
	local ok, result = PlayerDataService:Transact(player, function(profile)
		return QuestEngine.TurnIn(profile, questId, def, os.time())
	end)
	if not ok then
		return { ok = false, error = tostring(result) }
	end
	local turnIn = result :: QuestEngine.TurnInResult
	if not turnIn.ok then
		return { ok = false, error = turnIn.error or "cannot_turn_in" }
	end
	-- No yield between marking the quest and granting: the reward cannot be duplicated.
	for _, reward in turnIn.rewards or {} do
		grantReward(player, reward)
	end
	QuestService:PushSnapshot(player)
	QuestService.QuestTurnedIn:Fire(player, questId)
	return { ok = true }
end

-- Server-side events arrive here (docs section 3). Sources are connected in connectEventSources().
-- Several events from one source (the modules of one spell) go through ONE transaction and ONE snapshot.
function QuestService:ReportEvents(player: Player, events: { QuestEventMap.Event })
	if #events == 0 then
		return
	end
	local ok, changed = PlayerDataService:Transact(player, function(profile)
		local touched: { string } = {}
		for _, event in events do
			for _, questId in QuestEngine.RecordEvent(profile, Quests, event.kind, event.targetId, 1, os.time()) do
				table.insert(touched, questId)
			end
		end
		return touched
	end)
	if ok and #(changed :: { string }) > 0 then
		QuestService:PushSnapshot(player)
	end
end

function QuestService:ReportEvent(player: Player, kind: string, targetId: string, amount: number?)
	local ok, changed = PlayerDataService:Transact(player, function(profile)
		return QuestEngine.RecordEvent(profile, Quests, kind, targetId, amount or 1, os.time())
	end)
	if ok and #(changed :: { string }) > 0 then
		QuestService:PushSnapshot(player)
	end
end

-- Source signals call listeners synchronously and without pcall. A quest bug must never break
-- combat or tower flow, so every listener is wrapped and failures only log a warning.
-- A level-up (PlayerDataService.LevelUp) moves reachLevel objectives.
function QuestService:ReportLevel(player: Player, level: number)
	local ok, changed = PlayerDataService:Transact(player, function(profile)
		return QuestEngine.RecordLevel(profile, Quests, level, os.time())
	end)
	if ok and #(changed :: { string }) > 0 then
		QuestService:PushSnapshot(player)
	end
end

local function reportMapped(player: any, events: { QuestEventMap.Event })
	if typeof(player) ~= "Instance" or not player:IsA("Player") or #events == 0 then
		return
	end
	local ok, err = pcall(function()
		QuestService:ReportEvents(player, events)
	end)
	if not ok then
		warn(string.format("[QuestService] events failed for %s: %s", player.Name, tostring(err)))
	end
end

local function single(event: QuestEventMap.Event?): { QuestEventMap.Event }
	if event == nil then
		return {}
	end
	return { event }
end

local function connectEventSources()
	CombatService.EnemyDefeated:Connect(function(killer: any, _targetId: any, defId: any)
		reportMapped(killer, single(QuestEventMap.Kill(defId)))
	end)
	TowerService.FloorCleared:Connect(function(player: any, _towerId: any, floorId: any, _floorIndex: any)
		reportMapped(player, single(QuestEventMap.Floor(floorId)))
	end)
	ModuleService.ModuleEquipped:Connect(function(player: any, moduleId: any, _slot: any)
		reportMapped(player, single(QuestEventMap.Equip(moduleId)))
	end)
	-- A saved spell: recipe is nil when the slot was cleared, which maps to no events.
	ModuleService.RecipeUpdated:Connect(function(player: any, _slot: any, recipe: any)
		reportMapped(player, QuestEventMap.SaveSpell(recipe))
	end)
	PlayerDataService.LevelUp:Connect(function(player: any, level: any)
		if typeof(player) == "Instance" and player:IsA("Player") and typeof(level) == "number" then
			local ok, err = pcall(function()
				QuestService:ReportLevel(player, level)
			end)
			if not ok then
				warn(string.format("[QuestService] level event failed for %s: %s", player.Name, tostring(err)))
			end
		end
	end)
	OrderService.OrderChosen:Connect(function(player: any, orderId: any)
		if typeof(player) == "Instance" and player:IsA("Player") and typeof(orderId) == "string" then
			local ok, err = pcall(function()
				QuestService:ReportEvent(player, "chooseOrder", orderId, 1)
			end)
			if not ok then
				warn(string.format("[QuestService] order event failed for %s: %s", player.Name, tostring(err)))
			end
		end
	end)
	CombatService.SpellCast:Connect(function(player: any, _slot: any, recipe: any, hitDummy: any)
		local events = QuestEventMap.UseModule(recipe)
		if hitDummy == true then
			for _, event in QuestEventMap.HitDummy(recipe) do
				table.insert(events, event)
			end
		end
		reportMapped(player, events)
	end)
end

-- NpcService registers a check "is this player standing at that NPC?". Remote requests from clients
-- (RequestQuestAccept / RequestQuestTurnIn) are refused when no check exists or it fails, so a client cannot
-- take or hand in a quest from anywhere. Server code that already checked the NPC calls Accept/TurnIn directly.
function QuestService:SetNpcChecker(checker: ((Player, string) -> boolean)?)
	npcChecker = checker
end

local function nearNpc(player: Player, npcId: string): boolean
	local checker = npcChecker
	return checker ~= nil and checker(player, npcId)
end

function QuestService:Init() end

function QuestService:Start()
	if started then
		return
	end
	started = true
	connectEventSources()
	Players.PlayerRemoving:Connect(function(player: Player)
		lastRequestAt[player] = nil
	end)
	local folder = ReplicatedStorage:FindFirstChild(Net.FolderName)
	if not folder then
		return
	end

	local requestAccept = folder:FindFirstChild("RequestQuestAccept")
	if requestAccept and requestAccept:IsA("RemoteFunction") then
		requestAccept.OnServerInvoke = function(player: Player, questId: any): ActionResult
			if typeof(questId) ~= "string" then
				return { ok = false, error = "bad_quest" }
			end
			if rateLimited(player) then
				return { ok = false, error = "rate_limited" }
			end
			local def = Quests[questId]
			if def == nil then
				return { ok = false, error = "unknown_quest" }
			end
			if not nearNpc(player, def.giver) then
				return { ok = false, error = "no_npc" }
			end
			return QuestService:Accept(player, questId)
		end
	end

	local requestAbandon = folder:FindFirstChild("RequestQuestAbandon")
	if requestAbandon and requestAbandon:IsA("RemoteFunction") then
		requestAbandon.OnServerInvoke = function(player: Player, questId: any): ActionResult
			if typeof(questId) ~= "string" then
				return { ok = false, error = "bad_quest" }
			end
			if rateLimited(player) then
				return { ok = false, error = "rate_limited" }
			end
			return QuestService:Abandon(player, questId)
		end
	end

	local requestTurnIn = folder:FindFirstChild("RequestQuestTurnIn")
	if requestTurnIn and requestTurnIn:IsA("RemoteFunction") then
		requestTurnIn.OnServerInvoke = function(player: Player, questId: any): ActionResult
			if typeof(questId) ~= "string" then
				return { ok = false, error = "bad_quest" }
			end
			if rateLimited(player) then
				return { ok = false, error = "rate_limited" }
			end
			local def = Quests[questId]
			if def == nil then
				return { ok = false, error = "unknown_quest" }
			end
			if not nearNpc(player, def.turnInTo or def.giver) then
				return { ok = false, error = "no_npc" }
			end
			return QuestService:TurnIn(player, questId)
		end
	end
end

function QuestService:OnPlayerReady(player: Player)
	QuestService:PushSnapshot(player)
end

return QuestService
