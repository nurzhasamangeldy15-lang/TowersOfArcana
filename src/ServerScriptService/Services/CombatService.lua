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
type CombatSnapshot = Types.CombatSnapshot
type EffectKind = Types.EffectKind
type Loadout = Types.Loadout
type ModuleDef = Types.ModuleDef

type PlayerCombatState = {
	focus: number,
	lastFocusAt: number,
	shieldAmount: number,
	shieldExpiresAt: number,
	cooldowns: { [string]: number },
}

type TrainingDummy = {
	id: string,
	maxHealth: number,
	health: number,
	defaultPosition: Vector3,
	model: Model?,
}

type CastContext = {
	player: Player,
	state: PlayerCombatState,
	def: ModuleDef,
	now: number,
	dummy: TrainingDummy?,
}

local SUPPORTED_ABILITIES: { [string]: boolean } = {
	cinder_spark = true,
	ash_lance = true,
	kiln_ward = true,
}

local TARGETED_EFFECTS: { [string]: boolean } = {
	projectile = true,
	line = true,
}

local DEFAULT_DUMMY_ID = "training_dummy"
local DEFAULT_DUMMY_NAME = "TrainingDummy"
local DEFAULT_DUMMY_MAX_HEALTH = 100
local DEFAULT_DUMMY_POSITION = Vector3.new(0, 3, -15)

local MAX_FOCUS = 100
local FOCUS_REGEN_PER_SECOND = 10
local CAST_RANGE = 45
local DEFAULT_SHIELD_AMOUNT = 40
local DEFAULT_SHIELD_DURATION = 6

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
			shieldAmount = 0,
			shieldExpiresAt = 0,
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

local function recomputeShield(state: PlayerCombatState, now: number): (number, number)
	if state.shieldExpiresAt <= now or state.shieldAmount <= 0 then
		state.shieldAmount = 0
		state.shieldExpiresAt = 0
		return 0, 0
	end
	return state.shieldAmount, state.shieldExpiresAt - now
end

local function pushCombatState(player: Player, state: PlayerCombatState, now: number)
	local folder = ReplicatedStorage:FindFirstChild(Net.FolderName)
	if not folder then
		return
	end
	local remote = folder:FindFirstChild("CombatState")
	if not remote or not remote:IsA("RemoteEvent") then
		return
	end

	local focus = recomputeFocus(state, now)
	local shield, shieldRemaining = recomputeShield(state, now)
	local cooldowns: { [string]: number } = {}
	for abilityId, expiresAt in state.cooldowns do
		local remaining = expiresAt - now
		if remaining > 0 then
			cooldowns[abilityId] = remaining
		end
	end

	local snapshot: CombatSnapshot = {
		focus = focus,
		maxFocus = MAX_FOCUS,
		focusRegen = FOCUS_REGEN_PER_SECOND,
		shield = shield,
		shieldRemaining = shieldRemaining,
		cooldowns = cooldowns,
	}
	remote:FireClient(player, snapshot)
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

local function applyDummyDamage(context: CastContext)
	local dummy = context.dummy
	if not dummy then
		return
	end
	local damage = context.def.effect.damage or 0
	local applied = math.min(dummy.health, math.max(0, damage))
	dummy.health -= applied
	syncDummyAttributes(dummy)
	CombatService.DamageDealt:Fire(context.player, dummy.id, applied, context.def.effect.element)

	if dummy.health <= 0 then
		CombatService.EnemyDefeated:Fire(context.player, dummy.id)
		dummy.health = dummy.maxHealth
		syncDummyAttributes(dummy)
	end
end

local function applySelfShield(context: CastContext)
	local effect = context.def.effect
	local amount = effect.shield or DEFAULT_SHIELD_AMOUNT
	local duration = effect.duration or DEFAULT_SHIELD_DURATION
	context.state.shieldAmount = amount
	context.state.shieldExpiresAt = context.now + duration
end

local EFFECT_HANDLERS: { [EffectKind]: (CastContext) -> () } = {
	projectile = applyDummyDamage,
	line = applyDummyDamage,
	shield = applySelfShield,
}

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
	local now = os.clock()
	local state = ensurePlayerState(player, now)
	pushCombatState(player, state, now)
end

function CombatService:GetFocus(player: Player): number
	local state = playerStates[player]
	if not state then
		return 0
	end
	return recomputeFocus(state, os.clock())
end

function CombatService:GetShield(player: Player): number
	local state = playerStates[player]
	if not state then
		return 0
	end
	local amount = recomputeShield(state, os.clock())
	return amount
end

function CombatService:GetCooldownRemaining(player: Player, abilityId: string): number
	local state = playerStates[player]
	if not state then
		return 0
	end
	local expiresAt = state.cooldowns[abilityId]
	if not expiresAt then
		return 0
	end
	return math.max(0, expiresAt - os.clock())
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

	if typeof(abilityId) ~= "string" or not SUPPORTED_ABILITIES[abilityId] then
		return { ok = false, error = "bad_module" }
	end
	local def = Modules[abilityId]
	if not def then
		return { ok = false, error = "bad_module" }
	end
	local handler = EFFECT_HANDLERS[def.effect.kind]
	if not handler then
		return { ok = false, error = "not_implemented" }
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

	local dummy: TrainingDummy? = nil
	if TARGETED_EFFECTS[def.effect.kind] then
		local resolved, targetErr = resolveTargetDummy(rootPart.Position, targetId)
		if not resolved then
			return { ok = false, error = targetErr or "no_target" }
		end
		dummy = resolved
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

	handler({
		player = player,
		state = state,
		def = def,
		now = now,
		dummy = dummy,
	})
	pushCombatState(player, state, now)

	return { ok = true }
end

return CombatService
