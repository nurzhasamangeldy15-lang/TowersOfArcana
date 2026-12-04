--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Signal = require(script.Parent.Parent.Internal.Signal)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ModuleService = require(script.Parent.ModuleService)
local Types = require(ReplicatedStorage.Shared.Types)
local Net = require(ReplicatedStorage.Shared.Net)
local Modules = require(ReplicatedStorage.Shared.Config.Modules)

type ActionResult = Types.ActionResult
type Loadout = Types.Loadout

type PlayerCombatState = {
	focus: number,
	lastFocusAt: number,
	cooldowns: { [string]: number },
}

type TrainingDummy = {
	id: string,
	maxHealth: number,
	health: number,
	defaultPosition: Vector3,
	model: Model?,
}

local SUPPORTED_ABILITY_ID = "cinder_spark"
local DEFAULT_DUMMY_ID = "training_dummy"
local DEFAULT_DUMMY_NAME = "TrainingDummy"
local DEFAULT_DUMMY_MAX_HEALTH = 100
local DEFAULT_DUMMY_POSITION = Vector3.new(0, 3, -15)

local MAX_FOCUS = 100
local FOCUS_REGEN_PER_SECOND = 10
local CAST_RANGE = 45

local playerStates: { [Player]: PlayerCombatState } = {}
local dummies: { [string]: TrainingDummy } = {}
local started = false

local CombatService = {
	Name = "CombatService",
	DamageDealt = Signal.new(),
	EnemyDefeated = Signal.new(),
}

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

local function ensurePlayerState(player: Player, now: number): PlayerCombatState
	local state = playerStates[player]
	if not state then
		state = {
			focus = MAX_FOCUS,
			lastFocusAt = now,
			cooldowns = {},
		}
		playerStates[player] = state
	end
	return state
end

local function recomputeFocus(state: PlayerCombatState, now: number): number
	local elapsed = math.max(0, now - state.lastFocusAt)
	if elapsed > 0 then
		state.focus = math.min(MAX_FOCUS, state.focus + elapsed * FOCUS_REGEN_PER_SECOND)
		state.lastFocusAt = now
	end
	return state.focus
end

local function syncDummyAttributes(dummy: TrainingDummy)
	local model = dummy.model
	if not model or not model.Parent then
		return
	end
	model:SetAttribute("DummyId", dummy.id)
	model:SetAttribute("Health", dummy.health)
	model:SetAttribute("MaxHealth", dummy.maxHealth)
end

local function getDummyPosition(dummy: TrainingDummy): Vector3
	local model = dummy.model
	if model and model.Parent then
		if model.PrimaryPart then
			return model.PrimaryPart.Position
		end
		return model:GetPivot().Position
	end
	return dummy.defaultPosition
end

local function getOrCreateDummyModel(): Model
	local existing = Workspace:FindFirstChild(DEFAULT_DUMMY_NAME)
	if existing and existing:IsA("Model") then
		if not existing.PrimaryPart then
			local part = existing:FindFirstChildWhichIsA("BasePart")
			if part then
				existing.PrimaryPart = part
			end
		end
		return existing
	end

	local model = Instance.new("Model")
	model.Name = DEFAULT_DUMMY_NAME

	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = Vector3.new(4, 6, 4)
	body.Position = DEFAULT_DUMMY_POSITION
	body.Anchored = true
	body.CanCollide = true
	body.Parent = model

	model.PrimaryPart = body
	model.Parent = Workspace
	return model
end

local function registerDefaultDummy()
	local model = getOrCreateDummyModel()
	local dummy: TrainingDummy = {
		id = DEFAULT_DUMMY_ID,
		maxHealth = DEFAULT_DUMMY_MAX_HEALTH,
		health = DEFAULT_DUMMY_MAX_HEALTH,
		defaultPosition = DEFAULT_DUMMY_POSITION,
		model = model,
	}
	dummies[DEFAULT_DUMMY_ID] = dummy
	syncDummyAttributes(dummy)
end

local function resolveTargetDummy(origin: Vector3, targetId: string?): (TrainingDummy?, Types.ErrorCode?)
	if targetId ~= nil then
		if targetId == "" then
			return nil, "no_target"
		end
		local dummy = dummies[targetId]
		if not dummy then
			return nil, "no_target"
		end
		if (getDummyPosition(dummy) - origin).Magnitude > CAST_RANGE then
			return nil, "too_far"
		end
		return dummy, nil
	end

	local nearest: TrainingDummy? = nil
	local nearestDistance = math.huge
	for _, dummy in dummies do
		local distance = (getDummyPosition(dummy) - origin).Magnitude
		if distance < nearestDistance then
			nearestDistance = distance
			nearest = dummy
		end
	end

	if not nearest then
		return nil, "no_target"
	end
	if nearestDistance > CAST_RANGE then
		return nil, "too_far"
	end
	return nearest, nil
end

function CombatService:Init() end

function CombatService:Start()
	if started then
		return
	end
	started = true

	registerDefaultDummy()

	Players.PlayerRemoving:Connect(function(player: Player)
		playerStates[player] = nil
	end)

	local folder = ReplicatedStorage:FindFirstChild(Net.FolderName)
	if not folder then
		return
	end

	local requestCast = folder:FindFirstChild("RequestCast")
	if requestCast and requestCast:IsA("RemoteFunction") then
		requestCast.OnServerInvoke = function(player: Player, abilityId: any, targetId: any): ActionResult
			if typeof(abilityId) ~= "string" then
				return { ok = false, error = "bad_module" }
			end
			if targetId ~= nil and typeof(targetId) ~= "string" then
				return { ok = false, error = "no_target" }
			end
			return CombatService:RequestCast(player, abilityId, targetId)
		end
	end
end

function CombatService:OnPlayerReady(player: Player)
	ensurePlayerState(player, os.clock())
end

function CombatService:GetFocus(player: Player): number
	local state = playerStates[player]
	if not state then
		return 0
	end
	return recomputeFocus(state, os.clock())
end

function CombatService:GetDummyHealth(dummyId: string): (number?, number?)
	local dummy = dummies[dummyId]
	if not dummy then
		return nil, nil
	end
	return dummy.health, dummy.maxHealth
end

function CombatService:RequestCast(player: Player, abilityId: string, targetId: string?): ActionResult
	local profile = PlayerDataService:GetProfile(player)
	if not profile then
		return { ok = false, error = "not_ready" }
	end

	if typeof(abilityId) ~= "string" or abilityId ~= SUPPORTED_ABILITY_ID then
		return { ok = false, error = "bad_module" }
	end
	local def = Modules[abilityId]
	if not def then
		return { ok = false, error = "bad_module" }
	end

	if not ModuleService:HasModule(player, abilityId) then
		return { ok = false, error = "not_unlocked" }
	end
	if getLoadoutSlot(profile.loadout, def.slot) ~= abilityId then
		return { ok = false, error = "not_equipped" }
	end

	local character = player.Character
	if not character then
		return { ok = false, error = "not_ready" }
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not rootPart or not rootPart:IsA("BasePart") then
		return { ok = false, error = "not_ready" }
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health <= 0 then
		return { ok = false, error = "not_ready" }
	end

	local dummy, targetErr = resolveTargetDummy(rootPart.Position, targetId)
	if not dummy then
		return { ok = false, error = targetErr or "no_target" }
	end

	local now = os.clock()
	local state = ensurePlayerState(player, now)
	local cooldownUntil = state.cooldowns[abilityId] or 0
	if cooldownUntil > now then
		return { ok = false, error = "on_cooldown" }
	end

	local focus = recomputeFocus(state, now)
	if focus < def.focusCost then
		return { ok = false, error = "no_focus" }
	end

	state.focus = focus - def.focusCost
	state.lastFocusAt = now
	state.cooldowns[abilityId] = now + def.cooldown

	local damage = def.effect.damage or 0
	local applied = math.min(dummy.health, math.max(0, damage))
	dummy.health -= applied
	syncDummyAttributes(dummy)
	CombatService.DamageDealt:Fire(player, dummy.id, applied, def.effect.element)

	if dummy.health <= 0 then
		CombatService.EnemyDefeated:Fire(player, dummy.id)
		dummy.health = dummy.maxHealth
		syncDummyAttributes(dummy)
	end

	return { ok = true }
end

return CombatService
