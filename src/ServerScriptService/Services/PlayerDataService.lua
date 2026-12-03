--!strict

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local Net = require(ReplicatedStorage.Shared.Net)

type ActionResult = Types.ActionResult
type GrantReason = Types.GrantReason
type Profile = Types.Profile
type Item = Types.Item

type Envelope = {
	schemaVersion: number,
	lockJobId: string?,
	lockExpiresAt: number?,
	profile: Profile,
}

type Session = {
	profile: Profile,
	saving: boolean,
	lockHeld: boolean,
}

type LoadOutcome = "ok" | "locked" | "corrupt" | "cancelled"

local SCHEMA_VERSION = 1
local STORE_NAME = "TowersOfArcana_Profile_v1"
local AUTOSAVE_SECONDS = 60
local LOCK_TTL_SECONDS = 180
local MAX_ATTEMPTS = 4
local MAX_LEVEL = 9999
local MAX_CURRENCY = 1e15

local SESSION_ID = if game.JobId ~= "" then game.JobId else HttpService:GenerateGUID(false)
local ELEMENTS = { "ember", "tide", "stone", "gale", "arcane" }

local store = DataStoreService:GetDataStore(STORE_NAME)
local sessions: { [Player]: Session } = {}
local loading: { [Player]: boolean } = {}
local onReady: ((player: Player) -> ())? = nil
local started = false

local PlayerDataService = {
	Name = "PlayerDataService",
}

local function deepCopy(value: any): any
	if typeof(value) ~= "table" then
		return value
	end
	local copy: { [any]: any } = {}
	for key, child in value do
		copy[key] = deepCopy(child)
	end
	return copy
end

local function isInteger(value: any, min: number, max: number): boolean
	return typeof(value) == "number" and value == value and value >= min and value <= max and math.floor(value) == value
end

local function keyFor(player: Player): string
	return "player_" .. tostring(player.UserId)
end

function PlayerDataService.CreateDefaultProfile(): Profile
	return {
		schemaVersion = SCHEMA_VERSION,
		level = 1,
		xp = 0,
		arcana = 0,
		shards = {
			ember = 0,
			tide = 0,
			stone = 0,
			gale = 0,
			arcane = 0,
		},
		inventory = {},
		loadout = {},
		towers = {},
		quests = {},
		dailies = {
			dayKey = "",
			offered = {},
			completed = {},
		},
		achievements = {},
		titles = {
			owned = {},
		},
		seenBosses = {},
	}
end

local function readItems(saved: any): { Item }?
	if typeof(saved) ~= "table" then
		return nil
	end
	local items: { Item } = {}
	for _, entry in saved do
		if typeof(entry) ~= "table" then
			return nil
		end
		if typeof(entry.guid) ~= "string" or entry.guid == "" then
			return nil
		end
		if typeof(entry.defId) ~= "string" or entry.defId == "" then
			return nil
		end
		if typeof(entry.bound) ~= "boolean" or not isInteger(entry.count, 1, 1e6) then
			return nil
		end
		table.insert(items, {
			guid = entry.guid,
			defId = entry.defId,
			bound = entry.bound,
			count = entry.count,
		})
	end
	return items
end

local function readStringList(saved: any): { string }?
	if typeof(saved) ~= "table" then
		return nil
	end
	local list: { string } = {}
	for _, entry in saved do
		if typeof(entry) ~= "string" then
			return nil
		end
		table.insert(list, entry)
	end
	return list
end

local function readStringMap(saved: any): { [string]: boolean }?
	if typeof(saved) ~= "table" then
		return nil
	end
	local map: { [string]: boolean } = {}
	for key, value in saved do
		if typeof(key) ~= "string" or typeof(value) ~= "boolean" then
			return nil
		end
		map[key] = value
	end
	return map
end

local function reconcile(saved: any): Profile?
	if typeof(saved) ~= "table" then
		return nil
	end
	if saved.schemaVersion ~= nil and saved.schemaVersion ~= SCHEMA_VERSION then
		return nil
	end
	if not isInteger(saved.level, 1, MAX_LEVEL) or not isInteger(saved.xp, 0, MAX_CURRENCY) then
		return nil
	end
	if not isInteger(saved.arcana, 0, MAX_CURRENCY) then
		return nil
	end

	local profile = PlayerDataService.CreateDefaultProfile()
	profile.level = saved.level
	profile.xp = saved.xp
	profile.arcana = saved.arcana

	if typeof(saved.shards) ~= "table" then
		return nil
	end
	for _, elementId in ELEMENTS do
		local amount = saved.shards[elementId]
		if amount == nil then
			profile.shards[elementId] = 0
		elseif isInteger(amount, 0, MAX_CURRENCY) then
			profile.shards[elementId] = amount
		else
			return nil
		end
	end

	local inventory = readItems(saved.inventory)
	if not inventory then
		return nil
	end
	profile.inventory = inventory

	if saved.loadout == nil then
		profile.loadout = {}
	elseif typeof(saved.loadout) ~= "table" then
		return nil
	else
		for _, slot in { "core", "offense", "defense", "utility", "signature" } do
			local guid = saved.loadout[slot]
			if guid ~= nil and typeof(guid) ~= "string" then
				return nil
			end
			profile.loadout[slot] = guid
		end
	end

	if typeof(saved.towers) ~= "table" or typeof(saved.quests) ~= "table" or typeof(saved.achievements) ~= "table" then
		return nil
	end
	profile.towers = deepCopy(saved.towers)
	profile.quests = deepCopy(saved.quests)
	profile.achievements = deepCopy(saved.achievements)

	if typeof(saved.dailies) ~= "table" or typeof(saved.dailies.dayKey) ~= "string" then
		return nil
	end
	local offered = readStringList(saved.dailies.offered)
	local completed = readStringList(saved.dailies.completed)
	if not offered or not completed then
		return nil
	end
	profile.dailies = {
		dayKey = saved.dailies.dayKey,
		offered = offered,
		completed = completed,
	}

	if typeof(saved.titles) ~= "table" then
		return nil
	end
	local owned = readStringList(saved.titles.owned)
	if not owned then
		return nil
	end
	if saved.titles.equipped ~= nil and typeof(saved.titles.equipped) ~= "string" then
		return nil
	end
	profile.titles = {
		owned = owned,
		equipped = saved.titles.equipped,
	}

	local seen = readStringMap(saved.seenBosses)
	if not seen then
		return nil
	end
	profile.seenBosses = seen
	return profile
end

local function push(player: Player, profile: Profile)
	local folder = ReplicatedStorage:FindFirstChild(Net.FolderName)
	if not folder then
		return
	end
	local remote = folder:FindFirstChild("ProfileSnapshot")
	if remote and remote:IsA("RemoteEvent") then
		remote:FireClient(player, deepCopy(profile))
	end
end

local function updateStore(key: string, transform: (any) -> Envelope?): (boolean, any)
	local lastError: any = nil
	for attempt = 1, MAX_ATTEMPTS do
		local ok, result = pcall(function()
			return store:UpdateAsync(key, transform)
		end)
		if ok then
			return true, result
		end
		lastError = result
		if attempt < MAX_ATTEMPTS then
			task.wait(attempt)
		end
	end
	return false, lastError
end

local function commit(player: Player, session: Session, releaseLock: boolean): boolean
	while session.saving do
		task.wait()
	end
	session.saving = true

	local outcome = "cancelled"
	local payload = deepCopy(session.profile)
	local ok, result = updateStore(keyFor(player), function(old: any): Envelope?
		if typeof(old) ~= "table" or old.lockJobId ~= SESSION_ID then
			outcome = "lost"
			return nil
		end
		outcome = "ok"
		local envelope = old :: Envelope
		envelope.schemaVersion = SCHEMA_VERSION
		envelope.profile = payload
		if releaseLock then
			envelope.lockJobId = nil
			envelope.lockExpiresAt = nil
		else
			envelope.lockExpiresAt = os.time() + LOCK_TTL_SECONDS
		end
		return envelope
	end)

	session.saving = false
	if not ok then
		warn("[PlayerDataService] save failed for", player.UserId, result)
		return false
	end
	if outcome ~= "ok" or typeof(result) ~= "table" then
		session.lockHeld = false
		sessions[player] = nil
		warn("[PlayerDataService] lost session for", player.UserId, outcome)
		return false
	end
	if releaseLock then
		session.lockHeld = false
	end
	return true
end

function PlayerDataService:Init() end

function PlayerDataService:SetReadyHandler(handler: (player: Player) -> ())
	onReady = handler
end

function PlayerDataService:IsReady(player: Player): boolean
	local session = sessions[player]
	return session ~= nil and session.lockHeld
end

function PlayerDataService:GetProfile(player: Player): Profile?
	local session = sessions[player]
	if not session or not session.lockHeld then
		return nil
	end
	return deepCopy(session.profile)
end

function PlayerDataService:Load(player: Player): boolean
	if sessions[player] and sessions[player].lockHeld then
		return true
	end
	if loading[player] then
		while loading[player] do
			task.wait()
		end
		return PlayerDataService:IsReady(player)
	end
	loading[player] = true

	local outcome: LoadOutcome = "cancelled"
	local ok, result = updateStore(keyFor(player), function(old: any): Envelope?
		local now = os.time()
		if old == nil then
			outcome = "ok"
			return {
				schemaVersion = SCHEMA_VERSION,
				lockJobId = SESSION_ID,
				lockExpiresAt = now + LOCK_TTL_SECONDS,
				profile = PlayerDataService.CreateDefaultProfile(),
			}
		end
		if typeof(old) ~= "table" then
			outcome = "corrupt"
			return nil
		end
		local owner = old.lockJobId
		local expires = old.lockExpiresAt
		local held = typeof(owner) == "string" and owner ~= SESSION_ID and typeof(expires) == "number" and expires > now
		if held then
			outcome = "locked"
			return nil
		end
		local profile = reconcile(old.profile)
		if not profile then
			outcome = "corrupt"
			return nil
		end
		outcome = "ok"
		local envelope = old :: Envelope
		envelope.schemaVersion = SCHEMA_VERSION
		envelope.lockJobId = SESSION_ID
		envelope.lockExpiresAt = now + LOCK_TTL_SECONDS
		envelope.profile = profile
		return envelope
	end)

	if not ok or outcome ~= "ok" or typeof(result) ~= "table" then
		loading[player] = nil
		warn("[PlayerDataService] load failed for", player.UserId, outcome, result)
		return false
	end

	local committed = reconcile((result :: Envelope).profile)
	if not committed then
		loading[player] = nil
		warn("[PlayerDataService] committed profile rejected for", player.UserId)
		return false
	end

	if not player.Parent then
		local abandoned: Session = { profile = committed, saving = false, lockHeld = true }
		commit(player, abandoned, true)
		loading[player] = nil
		return false
	end

	sessions[player] = {
		profile = committed,
		saving = false,
		lockHeld = true,
	}
	loading[player] = nil
	push(player, committed)
	return true
end

function PlayerDataService:Save(player: Player): boolean
	local session = sessions[player]
	if not session or not session.lockHeld then
		return false
	end
	local saved = commit(player, session, false)
	if saved then
		push(player, session.profile)
	end
	return saved
end

function PlayerDataService:Release(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	if session.lockHeld then
		commit(player, session, true)
	end
end

function PlayerDataService:AddArcana(player: Player, amount: number, _reason: GrantReason): ActionResult
	local session = sessions[player]
	if not session or not session.lockHeld then
		return { ok = false, error = "not_ready" }
	end
	if not isInteger(amount, 1, MAX_CURRENCY) or session.profile.arcana + amount > MAX_CURRENCY then
		return { ok = false, error = "bad_item" }
	end
	session.profile.arcana += amount
	push(player, session.profile)
	return { ok = true }
end

function PlayerDataService:TrySpendArcana(player: Player, amount: number, _reason: GrantReason): ActionResult
	local session = sessions[player]
	if not session or not session.lockHeld then
		return { ok = false, error = "not_ready" }
	end
	if not isInteger(amount, 1, MAX_CURRENCY) or session.profile.arcana < amount then
		return { ok = false, error = "bad_item" }
	end
	session.profile.arcana -= amount
	push(player, session.profile)
	return { ok = true }
end

function PlayerDataService:AddShards(player: Player, elementId: string, amount: number, _reason: GrantReason): ActionResult
	local session = sessions[player]
	if not session or not session.lockHeld then
		return { ok = false, error = "not_ready" }
	end
	if session.profile.shards[elementId] == nil or not isInteger(amount, 1, MAX_CURRENCY) then
		return { ok = false, error = "bad_item" }
	end
	if session.profile.shards[elementId] + amount > MAX_CURRENCY then
		return { ok = false, error = "bad_item" }
	end
	session.profile.shards[elementId] += amount
	push(player, session.profile)
	return { ok = true }
end

local function bootPlayer(player: Player)
	local loaded = PlayerDataService:Load(player)
	if loaded and onReady then
		onReady(player)
	end
end

function PlayerDataService:Start()
	if started then
		return
	end
	started = true

	Players.PlayerAdded:Connect(bootPlayer)
	Players.PlayerRemoving:Connect(function(player)
		PlayerDataService:Release(player)
	end)

	game:BindToClose(function()
		for _, player in Players:GetPlayers() do
			PlayerDataService:Release(player)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_SECONDS)
			for _, player in Players:GetPlayers() do
				local session = sessions[player]
				if session and session.lockHeld then
					PlayerDataService:Save(player)
				end
			end
		end
	end)

	for _, player in Players:GetPlayers() do
		task.spawn(bootPlayer, player)
	end
end

function PlayerDataService:OnPlayerReady(_player: Player) end

return PlayerDataService
