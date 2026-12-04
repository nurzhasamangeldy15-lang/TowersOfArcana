--!strict

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Types = require(ReplicatedStorage.Shared.Types)
local Net = require(ReplicatedStorage.Shared.Net)
local Modules = require(ReplicatedStorage.Shared.Config.Modules)

type ActionResult = Types.ActionResult
type GrantReason = Types.GrantReason
type Profile = Types.Profile
type Item = Types.Item
type Loadout = Types.Loadout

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

local SCHEMA_VERSION = 2
local STORE_NAME = "TowersOfArcana_Profile_v1"
local AUTOSAVE_SECONDS = 60
local LOCK_TTL_SECONDS = 180
local MAX_ATTEMPTS = 4
local MAX_LEVEL = 9999
local MAX_CURRENCY = 1e15

local IS_STUDIO = RunService:IsStudio()
local SESSION_ID = if game.JobId ~= "" then game.JobId else HttpService:GenerateGUID(false)
local ELEMENTS = { "ember", "tide", "stone", "gale", "arcane" }
local SLOT_ORDER = { "core", "offense", "defense", "utility", "signature" }
local VALID_SLOTS: { [string]: boolean } = {
	core = true,
	offense = true,
	defense = true,
	utility = true,
	signature = true,
}

local store = DataStoreService:GetDataStore(STORE_NAME)
local sessions: { [Player]: Session } = {}
local loading: { [Player]: boolean } = {}
local releasing: { [Player]: boolean } = {}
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

local function getLoadoutSlot(loadout: Loadout, slot: string): string?
	if slot == "core" then
		return loadout.core
	elseif slot == "offense" then
		return loadout.offense
	elseif slot == "defense" then
		return loadout.defense
	elseif slot == "utility" then
		return loadout.utility
	elseif slot == "signature" then
		return loadout.signature
	end
	return nil
end

local function writeLoadoutSlot(loadout: Loadout, slot: string, moduleId: string?)
	if slot == "core" then
		loadout.core = moduleId
	elseif slot == "offense" then
		loadout.offense = moduleId
	elseif slot == "defense" then
		loadout.defense = moduleId
	elseif slot == "utility" then
		loadout.utility = moduleId
	elseif slot == "signature" then
		loadout.signature = moduleId
	end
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
		unlockedModules = {},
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
	local savedVersion = saved.schemaVersion
	if savedVersion ~= nil and savedVersion ~= 1 and savedVersion ~= SCHEMA_VERSION then
		return nil
	end
	local isLegacyV1 = savedVersion == nil or savedVersion == 1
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

	local rawInventory = readItems(saved.inventory)
	if not rawInventory then
		return nil
	end

	local guidToModuleId: { [string]: string } = {}
	local filteredInventory: { Item } = {}
	for _, item in rawInventory do
		if Modules[item.defId] ~= nil then
			-- Migrate legacy module items (and guard v2 inventory) into permanent unlocks.
			profile.unlockedModules[item.defId] = true
			if isLegacyV1 then
				guidToModuleId[item.guid] = item.defId
			end
		else
			table.insert(filteredInventory, item)
		end
	end
	profile.inventory = filteredInventory

	if saved.unlockedModules ~= nil then
		local savedUnlocked = readStringMap(saved.unlockedModules)
		if not savedUnlocked then
			return nil
		end
		for moduleId, unlocked in savedUnlocked do
			if unlocked and moduleId ~= "" and Modules[moduleId] ~= nil then
				profile.unlockedModules[moduleId] = true
			end
		end
	elseif not isLegacyV1 then
		return nil
	end

	if saved.loadout == nil then
		profile.loadout = {}
	elseif typeof(saved.loadout) ~= "table" then
		return nil
	else
		for _, slot in SLOT_ORDER do
			local entry = saved.loadout[slot]
			if entry ~= nil then
				if typeof(entry) ~= "string" then
					return nil
				end
				local resolvedId = if isLegacyV1 and guidToModuleId[entry] then guidToModuleId[entry] else entry
				if profile.unlockedModules[resolvedId] then
					writeLoadoutSlot(profile.loadout, slot, resolvedId)
				end
			end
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
			if not IS_STUDIO then
				outcome = "locked"
				return nil
			end
			warn("[PlayerDataService] Studio overriding stale lock for", player.UserId)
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
		if IS_STUDIO then
			releasing[player] = true
			commit(player, session, true)
			releasing[player] = nil
		else
			commit(player, session, true)
		end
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

function PlayerDataService:HasModule(player: Player, moduleId: string): boolean
	local session = sessions[player]
	if not session or not session.lockHeld then
		return false
	end
	if typeof(moduleId) ~= "string" or moduleId == "" then
		return false
	end
	return session.profile.unlockedModules[moduleId] == true
end

function PlayerDataService:UnlockModule(player: Player, moduleId: string, _reason: GrantReason): ActionResult
	local session = sessions[player]
	if not session or not session.lockHeld then
		return { ok = false, error = "not_ready" }
	end
	if typeof(moduleId) ~= "string" or moduleId == "" or Modules[moduleId] == nil then
		return { ok = false, error = "bad_module" }
	end
	if session.profile.unlockedModules[moduleId] then
		return { ok = false, error = "already_unlocked" }
	end
	session.profile.unlockedModules[moduleId] = true
	push(player, session.profile)
	return { ok = true }
end

function PlayerDataService:SetLoadoutSlot(player: Player, slot: string, moduleId: string?): ActionResult
	local session = sessions[player]
	if not session or not session.lockHeld then
		return { ok = false, error = "not_ready" }
	end
	if typeof(slot) ~= "string" or not VALID_SLOTS[slot] then
		return { ok = false, error = "bad_slot" }
	end
	if moduleId ~= nil then
		if typeof(moduleId) ~= "string" or moduleId == "" or Modules[moduleId] == nil then
			return { ok = false, error = "bad_module" }
		end
		if not session.profile.unlockedModules[moduleId] then
			return { ok = false, error = "not_unlocked" }
		end
	end
	if getLoadoutSlot(session.profile.loadout, slot) == moduleId then
		return { ok = true }
	end
	writeLoadoutSlot(session.profile.loadout, slot, moduleId)
	push(player, session.profile)
	return { ok = true }
end

function PlayerDataService:SetMinimumLevelForDebug(player: Player, minLevel: number): ActionResult
	if not IS_STUDIO then
		return { ok = false, error = "not_implemented" }
	end
	local session = sessions[player]
	if not session or not session.lockHeld then
		return { ok = false, error = "not_ready" }
	end
	if not isInteger(minLevel, 1, MAX_LEVEL) then
		return { ok = false, error = "bad_item" }
	end
	if session.profile.level >= minLevel then
		return { ok = true }
	end
	session.profile.level = minLevel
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
		if IS_STUDIO then
			local deadline = os.clock() + 5
			while next(releasing) ~= nil and os.clock() < deadline do
				task.wait()
			end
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
