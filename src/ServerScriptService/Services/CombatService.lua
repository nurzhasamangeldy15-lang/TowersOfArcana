--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Signal = require(script.Parent.Parent.Internal.Signal)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ModuleService = require(script.Parent.ModuleService)
local Types = require(ReplicatedStorage.Shared.Types)
local CharacterData = require(ReplicatedStorage.Shared.CharacterData)
local Net = require(ReplicatedStorage.Shared.Net)
local SpellCompiler = require(ReplicatedStorage.Shared.SpellCompiler)
local SpellCompilerV2 = require(ReplicatedStorage.Shared.SpellCompilerV2)
local CastLimits = require(ReplicatedStorage.Shared.Config.CastLimits)
local WardPayload = require(ReplicatedStorage.Shared.WardPayload)
local TrialAccess = require(script.Parent.TrialAccess)
local InteractionRules = require(ReplicatedStorage.Shared.InteractionRules)
local AreaSelfHit = require(ReplicatedStorage.Shared.AreaSelfHit)
local StaffData = require(ReplicatedStorage.Shared.StaffData)
local SlotAccess = require(ReplicatedStorage.Shared.SlotAccess)
local ModuleRegistry = require(ReplicatedStorage.Shared.ModuleRegistry)
local Modules = require(ReplicatedStorage.Shared.Config.Modules)
local Mastery = require(ReplicatedStorage.Shared.Config.Mastery)
local Statuses = require(ReplicatedStorage.Shared.Config.Statuses)
local Enemies = require(ReplicatedStorage.Shared.Config.Enemies)
local TrainingYard = require(ReplicatedStorage.Shared.Config.TrainingYard)
local Refuge = require(ReplicatedStorage.Shared.Config.Refuge)
local SpawnZones = require(ReplicatedStorage.Shared.Config.SpawnZones)
local Contribution = require(ReplicatedStorage.Shared.Contribution)

type ActionResult = Types.ActionResult
type BossSnapshot = Types.BossSnapshot
type CombatSnapshot = Types.CombatSnapshot
type CompiledSpell = Types.CompiledSpell
type ErrorCode = Types.ErrorCode
type MasteryCategoryId = Types.MasteryCategoryId
type Profile = Types.Profile
type SpellCompileV2Result = Types.SpellCompileV2Result
type SpellNode = Types.SpellNode
type SpellRecipe = Types.SpellRecipe
type SpellSlotId = Types.SpellSlotId
type SpellVfxHit = Types.SpellVfxHit
type SpellVfxLink = Types.SpellVfxLink
type SpellVfxPayload = Types.SpellVfxPayload

type PlayerCombatState = {
	health: number,
	maxHealth: number,
	dead: boolean,
	lastDamagedAt: number,
	lastHealthAt: number,
	focus: number,
	lastFocusAt: number,
	shieldAmount: number,
	shieldExpiresAt: number,
	shieldLastXpAt: number,
	shieldXpRemainder: number,
	wardPayload: SpellNode?,
	wardPayloadNextAt: number,
	burnUntil: number?,
	nextBurnTickAt: number?,
	cooldowns: { [string]: number },
}

type CombatTarget = {
	id: string,
	kind: "dummy" | "enemy",
	defId: string?,
	name: string,
	isBoss: boolean,
	phase: number,
	maxHealth: number,
	health: number,
	damage: number,
	attackInterval: number,
	phase2Threshold: number?,
	phase2Damage: number?,
	phase2AttackInterval: number?,
	xpReward: number,
	alive: boolean,
	noRespawn: boolean,
	countsForProgress: boolean,
	respawnSeconds: number,
	contributors: { [Player]: Contribution.Entry }, -- who dealt damage (Shared/Contribution.lua)
	lastAttackAt: number,
	staggeredUntil: number?,
	invulnerableUntil: number?,
	burnUntil: number?,
	nextBurnTickAt: number?,
	burnOwner: Player?,
	ownerUserId: number?,
	defaultPosition: Vector3,
	model: Model?,
}

local IS_STUDIO = RunService:IsStudio()
local ContributionDefault = Contribution.Default

local VALID_SPELL_SLOTS: { [string]: boolean } = {
	primary = true,
	defense = true,
	slot3 = true,
}

local STUDIO_DEBUG_ABILITIES: { [string]: boolean } = if IS_STUDIO
	then {
		arcane_delete = true,
	}
	else {}

local SANCTUM_SAFE_MIN = Vector3.new(-52, -16, -62)
local SANCTUM_SAFE_MAX = Vector3.new(52, 48, 42)

local ENEMY_APPEARANCES: { [string]: { size: Vector3, color: Color3 } } = {
	ember_wisp = { size = Vector3.new(3, 3, 3), color = Color3.fromRGB(235, 96, 36) },
	ash_crawler = { size = Vector3.new(4.2, 2.4, 4.2), color = Color3.fromRGB(92, 86, 98) },
	fire_imp = { size = Vector3.new(3.5, 5, 3.5), color = Color3.fromRGB(196, 48, 36) },
	cindermote = { size = Vector3.new(5.5, 6.5, 5.5), color = Color3.fromRGB(235, 52, 24) },
	shadow = { size = Vector3.new(3, 4.2, 3), color = Color3.fromRGB(46, 30, 66) },
	defiled = { size = Vector3.new(3, 5, 3), color = Color3.fromRGB(74, 60, 52) },
	breacher = { size = Vector3.new(3.2, 4.4, 3.2), color = Color3.fromRGB(96, 40, 40) },
	rift_commander = { size = Vector3.new(5.5, 8.5, 5.5), color = Color3.fromRGB(132, 34, 62) },
	training_dummy = { size = Vector3.new(3, 4.5, 3), color = Color3.fromRGB(168, 132, 92) },
}

local DEFAULT_ENEMY_POSITION = Vector3.new(0, 2.8, -18)
local ENEMY_RESPAWN_SECONDS = 5

local BASE_MAX_HEALTH = 100
local HEALTH_PER_LEVEL = 10
local HEALTH_REGEN_PER_SECOND = 2
local HEALTH_REGEN_DELAY_SECONDS = 5
local HEALTH_REGEN_TICK_SECONDS = 0.5
local RESPAWN_SECONDS = 3
local MAX_FOCUS = 100
local FOCUS_REGEN_PER_SECOND = 10
local CAST_RANGE = 45
local ENEMY_ATTACK_RANGE = 20
local ENEMY_ATTACK_INTERVAL = 1.5
local ENEMY_TICK_SECONDS = 0.2
local DEFAULT_SHIELD_AMOUNT = 40
local DEFAULT_SHIELD_DURATION = 6

local playerStates: { [Player]: PlayerCombatState } = {}
local targets: { [string]: CombatTarget } = {}
local nextEnemyIndex = 0
local lastDamageSeq = 0
local started = false

local castGate: ((Player) -> ActionResult)? = nil

local CombatService = {
	Name = "CombatService",
	DamageDealt = Signal.new(),
	EnemyDefeated = Signal.new(),
	-- Fired after a recipe spell cast fully succeeded (zone, cooldown and Focus checks passed):
	-- (player, spellSlot, recipe, hitTrainingDummy). hitTrainingDummy is true when the cast damaged a training dummy.
	SpellCast = Signal.new(),
	BossUpdated = Signal.new(),
	PlayerDamaged = Signal.new(),
	PlayerDied = Signal.new(),
}

local function computeMaxHealth(player: Player): number
	local profile = PlayerDataService:GetProfile(player)
	local level = if profile then profile.level else 1
	return BASE_MAX_HEALTH + math.max(0, level - 1) * HEALTH_PER_LEVEL
end

local function syncCharacterHumanoid(player: Player, state: PlayerCombatState)
	local character = player.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	if humanoid.MaxHealth ~= state.maxHealth then
		humanoid.MaxHealth = state.maxHealth
	end
	if humanoid.Health ~= state.health then
		humanoid.Health = state.health
	end
end

local function ensurePlayerState(player: Player, now: number): PlayerCombatState
	local state = playerStates[player]
	if not state then
		local maxHealth = computeMaxHealth(player)
		state = {
			health = maxHealth,
			maxHealth = maxHealth,
			dead = false,
			lastDamagedAt = 0,
			lastHealthAt = now,
			focus = MAX_FOCUS,
			lastFocusAt = now,
			shieldAmount = 0,
			shieldExpiresAt = 0,
			shieldLastXpAt = 0,
			shieldXpRemainder = 0,
			wardPayload = nil,
			wardPayloadNextAt = 0,
			cooldowns = {},
		}
		playerStates[player] = state
	end
	return state
end

local function recomputeHealth(state: PlayerCombatState, now: number): boolean
	if state.dead or state.health <= 0 or state.health >= state.maxHealth then
		state.lastHealthAt = now
		return false
	end

	local regenStartAt = state.lastDamagedAt + HEALTH_REGEN_DELAY_SECONDS
	local effectiveStart = math.max(state.lastHealthAt, regenStartAt)
	if now <= effectiveStart then
		state.lastHealthAt = now
		return false
	end

	local elapsed = now - effectiveStart
	local previousHealth = state.health
	local nextHealth = math.min(state.maxHealth, state.health + elapsed * HEALTH_REGEN_PER_SECOND)
	if state.maxHealth - nextHealth <= 1e-4 then
		nextHealth = state.maxHealth
	end
	state.health = nextHealth
	state.lastHealthAt = now
	return state.health ~= previousHealth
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
		state.wardPayload = nil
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

	if recomputeHealth(state, now) then
		syncCharacterHumanoid(player, state)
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
		health = state.health,
		maxHealth = state.maxHealth,
		focus = focus,
		maxFocus = MAX_FOCUS,
		focusRegen = FOCUS_REGEN_PER_SECOND,
		shield = shield,
		shieldRemaining = shieldRemaining,
		cooldowns = cooldowns,
	}
	remote:FireClient(player, snapshot)
end

local function emitSpellVfx(payload: SpellVfxPayload)
	local folder = ReplicatedStorage:FindFirstChild(Net.FolderName)
	if not folder then
		return
	end
	local remote = folder:FindFirstChild("SpellVfx")
	if remote and remote:IsA("RemoteEvent") then
		remote:FireAllClients(payload)
	end
end

local function emitCombatRecoil(player: Player, velocity: Vector3)
	local folder = ReplicatedStorage:FindFirstChild(Net.FolderName)
	if not folder then
		return
	end
	local remote = folder:FindFirstChild("CombatRecoil")
	if remote and remote:IsA("RemoteEvent") then
		remote:FireClient(player, velocity)
	end
end

local function setBurnFx(model: Model?, active: boolean)
	if not model or not model.Parent then
		return
	end
	model:SetAttribute("Burning", active)
	local root = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Body")
	if active then
		if root and root:IsA("BasePart") and not root:FindFirstChild("BurnFx") then
			local fire = Instance.new("Fire")
			fire.Name = "BurnFx"
			fire.Size = 3
			fire.Heat = 6
			fire.Parent = root
		end
	else
		local existing = if root then root:FindFirstChild("BurnFx") else model:FindFirstChild("BurnFx", true)
		if existing then
			existing:Destroy()
		end
	end
end

local function applyBurnToTarget(owner: Player, target: CombatTarget, now: number)
	if not target.alive then
		return
	end
	local alreadyBurning = target.burnUntil ~= nil and target.burnUntil > now
	target.burnUntil = now + Statuses.burn.duration
	target.burnOwner = owner
	if not alreadyBurning then
		target.nextBurnTickAt = now + Statuses.burn.tickInterval
	end
	setBurnFx(target.model, true)
end

local function applyBurnToPlayer(state: PlayerCombatState, character: Model?, now: number)
	if state.dead then
		return
	end
	local alreadyBurning = state.burnUntil ~= nil and state.burnUntil > now
	state.burnUntil = now + Statuses.burn.duration
	if not alreadyBurning then
		state.nextBurnTickAt = now + Statuses.burn.tickInterval
	end
	setBurnFx(character, true)
end

local function applyWindRecoil(player: Player, rootPart: BasePart)
	local flatLook = Vector3.new(rootPart.CFrame.LookVector.X, 0, rootPart.CFrame.LookVector.Z)
	local backDir = if flatLook.Magnitude > 1e-4 then -flatLook.Unit else Vector3.new(0, 0, 1)
	local recoilVelocity = backDir * Statuses.windRecoilSpeed + Vector3.new(0, Statuses.windRecoilLift, 0)

	local okOwner, owner = pcall(function()
		return rootPart:GetNetworkOwner()
	end)
	if okOwner and owner == nil then
		rootPart:ApplyImpulse(recoilVelocity * rootPart.AssemblyMass)
	else
		emitCombatRecoil(player, recoilVelocity)
	end
end

local function bindCharacter(player: Player, character: Model)
	local now = os.clock()
	local state = ensurePlayerState(player, now)
	local maxHealth = computeMaxHealth(player)
	state.maxHealth = maxHealth
	state.health = maxHealth
	state.dead = false
	state.lastDamagedAt = 0
	state.lastHealthAt = now
	state.focus = MAX_FOCUS
	state.lastFocusAt = now
	state.shieldAmount = 0
	state.shieldExpiresAt = 0
	state.shieldLastXpAt = 0
	state.shieldXpRemainder = 0
	state.wardPayload = nil
	state.wardPayloadNextAt = 0
	state.burnUntil = nil
	state.nextBurnTickAt = nil
	setBurnFx(character, false)

	local humanoid = character:WaitForChild("Humanoid", 5)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.MaxHealth = state.maxHealth
		humanoid.Health = state.health
		humanoid.Died:Connect(function()
			state.burnUntil = nil
			state.nextBurnTickAt = nil
			setBurnFx(character, false)
			if not state.dead then
				state.dead = true
				state.health = 0
				CombatService.PlayerDied:Fire(player)
				pushCombatState(player, state, os.clock())
			end
		end)
	end
	if PlayerDataService:IsReady(player) then
		pushCombatState(player, state, now)
	end
end

local function attachPlayerLifecycle(player: Player)
	player.CharacterAdded:Connect(function(character: Model)
		bindCharacter(player, character)
	end)
	if player.Character then
		task.spawn(bindCharacter, player, player.Character)
	end
end

local function getBossPhaseName(phase: number): string
	if phase >= 2 then
		return "Phase 2: Enraged"
	end
	return "Phase 1: Basic Assault"
end

local function makeBossSnapshot(target: CombatTarget): BossSnapshot
	return {
		active = target.alive and target.health > 0,
		bossId = target.defId,
		name = target.name,
		health = target.health,
		maxHealth = target.maxHealth,
		phase = target.phase,
		phaseName = getBossPhaseName(target.phase),
		damage = target.damage,
		attackInterval = target.attackInterval,
	}
end

local function updateBossModelPhaseVisual(target: CombatTarget)
	local model = target.model
	if not model or not model.Parent then
		return
	end
	local body = model.PrimaryPart or model:FindFirstChild("Body")
	if body and body:IsA("BasePart") then
		if target.phase >= 2 then
			body.Color = Color3.fromRGB(255, 102, 24)
			body.Material = Enum.Material.Neon
		end
	end
end

local function syncTargetAttributes(target: CombatTarget)
	local model = target.model
	if not model or not model.Parent then
		return
	end
	model:SetAttribute("TargetId", target.id)
	model:SetAttribute("IsBoss", target.isBoss)
	model:SetAttribute("Phase", target.phase)
	if target.kind == "dummy" then
		model:SetAttribute("DummyId", target.id)
	elseif target.defId then
		model:SetAttribute("EnemyId", target.defId)
	end
	model:SetAttribute("Name", target.name)
	model:SetAttribute("Health", target.health)
	model:SetAttribute("MaxHealth", target.maxHealth)
	model:SetAttribute("Damage", target.damage)
	model:SetAttribute("AttackInterval", target.attackInterval)
	model:SetAttribute("XpReward", target.xpReward)
end

local function getTargetPosition(target: CombatTarget): Vector3
	local model = target.model
	if model and model.Parent then
		if model.PrimaryPart then
			return model.PrimaryPart.Position
		end
		return model:GetPivot().Position
	end
	return target.defaultPosition
end

local function createEnemyModel(enemyId: string, name: string, position: Vector3): Model
	local appearance = ENEMY_APPEARANCES[enemyId]
	local model = Instance.new("Model")
	model.Name = name

	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = if appearance then appearance.size else Vector3.new(3, 3, 3)
	body.Color = if appearance then appearance.color else Color3.fromRGB(235, 96, 36)
	body.Position = position
	body.Anchored = true
	body.CanCollide = true
	body.Parent = model

	model.PrimaryPart = body
	model.Parent = Workspace
	return model
end

local function resolvePrimaryTarget(origin: Vector3, targetId: string?, maxRange: number?): (CombatTarget?, Types.ErrorCode?)
	local effectiveRange = maxRange or CAST_RANGE
	if targetId ~= nil then
		if targetId == "" then
			return nil, "no_target"
		end
		local target = targets[targetId]
		if not target or not target.alive then
			return nil, "no_target"
		end
		if (getTargetPosition(target) - origin).Magnitude > effectiveRange then
			return nil, "too_far"
		end
		return target, nil
	end

	local nearest: CombatTarget? = nil
	local nearestDistance = math.huge
	for _, target in targets do
		if target.alive then
			if target.ownerUserId ~= nil and target.ownerUserId ~= casterUserId then
				continue
			end
			local distance = (getTargetPosition(target) - origin).Magnitude
			if distance < nearestDistance then
				nearestDistance = distance
				nearest = target
			end
		end
	end

	if not nearest then
		return nil, "no_target"
	end
	if nearestDistance > effectiveRange then
		return nil, "too_far"
	end
	return nearest, nil
end

local function appendUniqueAdditionalNearestTargets(
	origin: Vector3,
	seedTargets: { CombatTarget },
	maxExtra: number,
	maxRange: number
): { CombatTarget }
	if maxExtra <= 0 then
		return seedTargets
	end
	local hitSet: { [string]: boolean } = {}
	local resolved: { CombatTarget } = {}
	for _, entry in seedTargets do
		hitSet[entry.id] = true
		table.insert(resolved, entry)
	end

	local candidates: { { target: CombatTarget, distance: number } } = {}
	for _, target in targets do
		if target.alive and not hitSet[target.id] then
			if target.ownerUserId ~= nil and target.ownerUserId ~= casterUserId then
				continue
			end
			local distance = (getTargetPosition(target) - origin).Magnitude
			if distance <= maxRange then
				table.insert(candidates, { target = target, distance = distance })
			end
		end
	end
	table.sort(candidates, function(a, b)
		return a.distance < b.distance
	end)

	local added = 0
	for _, entry in candidates do
		if added >= maxExtra then
			break
		end
		table.insert(resolved, entry.target)
		added += 1
	end
	return resolved
end

local function collectLineTargets(
	origin: Vector3,
	primary: CombatTarget,
	range: number,
	halfWidth: number
): { CombatTarget }
	local primaryPos = getTargetPosition(primary)
	local flatDelta = Vector3.new(primaryPos.X - origin.X, 0, primaryPos.Z - origin.Z)
	if flatDelta.Magnitude <= 1e-4 then
		return { primary }
	end
	local dir = flatDelta.Unit

	local hits: { { target: CombatTarget, proj: number } } = {}
	local hasPrimary = false
	for _, candidate in targets do
		if candidate.alive then
			local pos = getTargetPosition(candidate)
			local offset = Vector3.new(pos.X - origin.X, 0, pos.Z - origin.Z)
			local proj = offset:Dot(dir)
			if proj >= 0 and proj <= range then
				local perpDist = (offset - dir * proj).Magnitude
				if perpDist <= halfWidth or candidate.id == primary.id then
					table.insert(hits, { target = candidate, proj = proj })
					if candidate.id == primary.id then
						hasPrimary = true
					end
				end
			end
		end
	end

	if not hasPrimary then
		table.insert(hits, { target = primary, proj = flatDelta.Magnitude })
	end
	table.sort(hits, function(a, b)
		return a.proj < b.proj
	end)

	local resolved: { CombatTarget } = {}
	for _, entry in hits do
		table.insert(resolved, entry.target)
	end
	return resolved
end

local function collectChainTargets(
	seedTargets: { CombatTarget },
	maxHops: number,
	hopRange: number
): { CombatTarget }
	if maxHops <= 0 or hopRange <= 0 or #seedTargets == 0 then
		return seedTargets
	end

	local hitSet: { [string]: boolean } = {}
	local resolved: { CombatTarget } = {}
	for _, entry in seedTargets do
		hitSet[entry.id] = true
		table.insert(resolved, entry)
	end

	local anchor = resolved[#resolved]
	for _ = 1, maxHops do
		local anchorPos = getTargetPosition(anchor)
		local nextTarget: CombatTarget? = nil
		local nextDist = hopRange
		for _, candidate in targets do
			if candidate.alive and not hitSet[candidate.id] then
				local dist = (getTargetPosition(candidate) - anchorPos).Magnitude
				if dist <= nextDist then
					nextDist = dist
					nextTarget = candidate
				end
			end
		end
		if not nextTarget then
			break
		end
		hitSet[nextTarget.id] = true
		table.insert(resolved, nextTarget)
		anchor = nextTarget
	end

	return resolved
end

local function expandAreaTargets(epicenters: { CombatTarget }, radius: number): { CombatTarget }
	local positions: { Vector3 } = {}
	for _, centerTarget in epicenters do
		table.insert(positions, getTargetPosition(centerTarget))
	end

	local hitSet: { [string]: boolean } = {}
	local resolved: { CombatTarget } = {}
	for _, centerTarget in epicenters do
		hitSet[centerTarget.id] = true
		table.insert(resolved, centerTarget)
	end

	if radius <= 0 then
		return resolved
	end

	for _, candidate in targets do
		if candidate.alive and not hitSet[candidate.id] then
			local candidatePos = getTargetPosition(candidate)
			for _, centerPos in positions do
				if (candidatePos - centerPos).Magnitude <= radius then
					hitSet[candidate.id] = true
					table.insert(resolved, candidate)
					break
				end
			end
		end
	end
	return resolved
end

type ResolvedSpellHit = {
	target: CombatTarget,
	damage: number,
	isChainHop: boolean,
	isDirect: boolean?,
}

local function resolveTargetsForCompiledSpell(
	casterUserId: number,
	origin: Vector3,
	targetId: string?,
	compiled: CompiledSpell,
	lookVector: Vector3?
): ({ ResolvedSpellHit }?, ErrorCode?, SpellVfxPayload?)
	if compiled.bare then
		local bare = compiled.bare
		if not bare.hasEffect then
			return {}, nil, nil
		end

		local dir = if lookVector and lookVector.Magnitude > 1e-4 then lookVector.Unit else Vector3.new(0, 0, -1)
		local hitEntries: { ResolvedSpellHit } = {}
		local addedIds: { [string]: boolean } = {}
		local chainLinks: { SpellVfxLink }? = nil

		if bare.mode == "throw" then
			local flatForward = Vector3.new(dir.X, 0, dir.Z)
			local coneDir = if flatForward.Magnitude > 1e-4 then flatForward.Unit else dir
			local cosThreshold = math.cos(math.rad(Statuses.stoneThrowHalfAngleDegrees))
			local throwTarget: CombatTarget? = nil
			local nearestDist = Statuses.stoneThrowRange

			for _, candidate in targets do
				if candidate.alive then
					if candidate.ownerUserId ~= nil and candidate.ownerUserId ~= casterUserId then
						continue
					end
					local delta = getTargetPosition(candidate) - origin
					local dist = delta.Magnitude
					if dist <= nearestDist then
						if dist <= 1e-4 then
							nearestDist = dist
							throwTarget = candidate
						else
							local flatDelta = Vector3.new(delta.X, 0, delta.Z)
							local candDir = if flatDelta.Magnitude > 1e-4 then flatDelta.Unit else delta.Unit
							if candDir:Dot(coneDir) >= cosThreshold then
								nearestDist = dist
								throwTarget = candidate
							end
						end
					end
				end
			end

			local throwLandingPos = origin + coneDir * Statuses.stoneThrowRange
			if throwTarget then
				throwLandingPos = getTargetPosition(throwTarget)
				if bare.chain and compiled.chainCount > 0 then
					local hopRange = if compiled.chainRange > 0 then compiled.chainRange else 20
					local chained = collectChainTargets({ throwTarget }, compiled.chainCount, hopRange)
					if #chained > 1 then
						local links: { SpellVfxLink } = {}
						for index = 1, #chained - 1 do
							table.insert(links, {
								from = getTargetPosition(chained[index]),
								to = getTargetPosition(chained[index + 1]),
							})
						end
						chainLinks = links
					end
					local falloff = compiled.chainFalloff
					for hopIndex, entry in chained do
						local hopDamage = bare.damage
						if falloff and bare.damage > 0 then
							local mult = falloff[hopIndex] or falloff[#falloff] or 1
							hopDamage = math.max(1, math.floor(bare.damage * mult + 0.5))
						end
						addedIds[entry.id] = true
						table.insert(hitEntries, {
							target = entry,
							damage = hopDamage,
							isChainHop = hopIndex > 1,
						})
					end
				else
					addedIds[throwTarget.id] = true
					table.insert(hitEntries, {
						target = throwTarget,
						damage = bare.damage,
						isChainHop = false,
					})
				end
			end

			local vfxPayload: SpellVfxPayload = {
				casterUserId = casterUserId,
				deliveryMode = "single",
				element = compiled.element,
				origin = origin,
				directTargets = { throwLandingPos },
				projectileSpeed = compiled.projectileSpeed,
				aoeRadius = nil,
				chainLinks = chainLinks,
			}
			return hitEntries, nil, vfxPayload
		end

		local burstPoint = origin + dir * bare.offset

		if bare.chain then
			local hopRange = if compiled.chainRange > 0 then compiled.chainRange else 20
			local firstEnemy: CombatTarget? = nil
			local nearestDist = hopRange
			for _, candidate in targets do
				if candidate.alive then
					local dist = (getTargetPosition(candidate) - origin).Magnitude
					if dist <= nearestDist then
						nearestDist = dist
						firstEnemy = candidate
					end
				end
			end

			if firstEnemy then
				local chained = collectChainTargets(
					{ firstEnemy },
					compiled.chainCount,
					hopRange
				)
				local links: { SpellVfxLink } = {
					{
						from = origin,
						to = getTargetPosition(chained[1]),
					},
				}
				for index = 1, #chained - 1 do
					table.insert(links, {
						from = getTargetPosition(chained[index]),
						to = getTargetPosition(chained[index + 1]),
					})
				end
				chainLinks = links

				local falloff = compiled.chainFalloff
				for hopIndex, entry in chained do
					local hopDamage = bare.damage
					if falloff and bare.damage > 0 then
						local mult = falloff[hopIndex] or falloff[#falloff] or 1
						hopDamage = math.max(1, math.floor(bare.damage * mult + 0.5))
					end
					addedIds[entry.id] = true
					table.insert(hitEntries, {
						target = entry,
						damage = hopDamage,
						isChainHop = hopIndex > 1,
					})
				end

				if compiled.aoeRadius > 0 then
					local expanded = expandAreaTargets(chained, compiled.aoeRadius)
					for _, entry in expanded do
						if not addedIds[entry.id] then
							addedIds[entry.id] = true
							table.insert(hitEntries, {
								target = entry,
								damage = bare.damage,
								isChainHop = false,
							})
						end
					end
				end
			end
		end

		local burstEnabled = (compiled.element ~= "neutral") or (compiled.aoeRadius > 0)
		if burstEnabled then
			for _, candidate in targets do
				if candidate.alive and not addedIds[candidate.id] then
					if (getTargetPosition(candidate) - burstPoint).Magnitude <= bare.radius then
						addedIds[candidate.id] = true
						table.insert(hitEntries, {
							target = candidate,
							damage = bare.damage,
							isChainHop = false,
						})
					end
				end
			end
		end

		local vfxPayload: SpellVfxPayload = {
			casterUserId = casterUserId,
			deliveryMode = "single",
			element = compiled.element,
			origin = origin,
			directTargets = { burstPoint },
			projectileSpeed = 600,
			aoeRadius = if burstEnabled then bare.radius else nil,
			chainLinks = chainLinks,
		}
		return hitEntries, nil, vfxPayload
	end

	if compiled.deliveryMode == "self" or compiled.targeting == "self" then
		if compiled.shield and compiled.shield > 0 then
			return {}, nil, {
				casterUserId = casterUserId,
				deliveryMode = "self",
				element = compiled.element,
				origin = origin,
				wardDuration = compiled.duration or DEFAULT_SHIELD_DURATION,
				wardRadius = compiled.wardRadius or 6,
			}
		end
		return {}, nil, nil
	end

	local castRange = if compiled.range > 0 then compiled.range else CAST_RANGE
	local primary, targetErr = resolvePrimaryTarget(origin, targetId, castRange)
	if not primary then
		return nil, targetErr or "no_target", nil
	end

	local primaryPos = getTargetPosition(primary)
	local lineEnd: Vector3? = nil
	local lineHits: { Vector3 } = {}
	local resolved: { CombatTarget }
	if compiled.deliveryMode == "line" then
		local halfWidth = math.max(3, compiled.lineWidth * 0.75)
		resolved = collectLineTargets(origin, primary, castRange, halfWidth)
		for _, entry in resolved do
			table.insert(lineHits, getTargetPosition(entry))
		end
		local flatDelta = Vector3.new(primaryPos.X - origin.X, 0, primaryPos.Z - origin.Z)
		if flatDelta.Magnitude > 1e-4 then
			lineEnd = Vector3.new(origin.X, primaryPos.Y, origin.Z) + flatDelta.Unit * castRange
		else
			lineEnd = primaryPos
		end
	else
		resolved = { primary }
	end

	local beforeSplitCount = #resolved
	if compiled.targetCount > 1 then
		resolved = appendUniqueAdditionalNearestTargets(origin, resolved, compiled.targetCount - 1, castRange)
		if #resolved < compiled.targetCount and #resolved > 0 then
			local baseLen = #resolved
			for extraIndex = 1, compiled.targetCount - baseLen do
				table.insert(resolved, resolved[((extraIndex - 1) % baseLen) + 1])
			end
		end
	end

	local directTargets: { Vector3 } = {}
	if compiled.deliveryMode == "line" then
		for index = beforeSplitCount + 1, #resolved do
			table.insert(directTargets, getTargetPosition(resolved[index]))
		end
	else
		for _, entry in resolved do
			table.insert(directTargets, getTargetPosition(entry))
		end
	end

	local preChainCount = #resolved
	local chainLinks: { SpellVfxLink }? = nil
	if compiled.chainCount > 0 then
		resolved = collectChainTargets(resolved, compiled.chainCount, compiled.chainRange)
		if #resolved > preChainCount then
			local links: { SpellVfxLink } = {}
			for index = preChainCount, #resolved - 1 do
				table.insert(links, {
					from = getTargetPosition(resolved[index]),
					to = getTargetPosition(resolved[index + 1]),
				})
			end
			chainLinks = links
		end
	end

	local preAreaCount = #resolved
	if compiled.aoeRadius > 0 then
		resolved = expandAreaTargets(resolved, compiled.aoeRadius)
	end

	local hitEntries: { ResolvedSpellHit } = {}
	local falloff = compiled.chainFalloff
	for index, entry in resolved do
		local hitDamage = compiled.damage
		local isChainHop = index > preChainCount and index <= preAreaCount
		if isChainHop and falloff and compiled.damage > 0 then
			local hopIndex = index - preChainCount
			local mult = falloff[hopIndex + 1] or falloff[#falloff] or 1
			hitDamage = math.max(1, math.floor(compiled.damage * mult + 0.5))
		end
		table.insert(hitEntries, {
			target = entry,
			damage = hitDamage,
			isChainHop = isChainHop,
			-- Direct = the carrier itself hit it (not a chain hop, not area splash). Payloads fire on these.
			isDirect = index <= preChainCount,
		})
	end

	local vfxPayload: SpellVfxPayload = {
		casterUserId = casterUserId,
		deliveryMode = compiled.deliveryMode,
		element = compiled.element,
		origin = origin,
		lineEnd = lineEnd,
		lineHits = if #lineHits > 0 then lineHits else nil,
		directTargets = if #directTargets > 0 then directTargets else nil,
		projectileSpeed = compiled.projectileSpeed,
		aoeRadius = if compiled.aoeRadius > 0 then compiled.aoeRadius else nil,
		chainLinks = chainLinks,
	}

	return hitEntries, nil, vfxPayload
end

-- Everyone who really took part in the fight shares the kill (quest progress, XP): the killer always
-- (if they dealt damage), the others only with recent, meaningful damage and near the enemy.
-- A player with no damage on this enemy never gets credit.
local function creditedPlayers(killer: Player, target: CombatTarget): { Player }
	local keys = Contribution.Qualified(target.contributors :: any, target.maxHealth, os.clock(), killer, ContributionDefault)
	local origin = getTargetPosition(target)
	local result: { Player } = {}
	for _, key in keys do
		local candidate = key :: Player
		if candidate.Parent ~= Players then
			continue
		end
		if candidate ~= killer then
			local character = candidate.Character
			local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
			if not (root and root:IsA("BasePart")) or (root.Position - origin).Magnitude > ContributionDefault.maxDistance then
				continue
			end
		end
		table.insert(result, candidate)
	end
	if #result == 0 then
		table.insert(result, killer) -- keeps the old single-player behavior for any odd case
	end
	return result
end

local function handleTargetDeath(player: Player, target: CombatTarget)
	local credited: { Player } = if target.countsForProgress then creditedPlayers(player, target) else {}
	target.contributors = {}
	for _, creditedPlayer in credited do
		CombatService.EnemyDefeated:Fire(creditedPlayer, target.id, target.defId)
	end
	target.burnUntil = nil
	target.nextBurnTickAt = nil
	target.burnOwner = nil
	target.staggeredUntil = nil
	setBurnFx(target.model, false)
	if target.model and target.model.Parent then
		target.model:SetAttribute("Staggered", false)
	end

	if target.kind == "dummy" then
		target.health = target.maxHealth
		syncTargetAttributes(target)
		return
	end

	target.alive = false
	targets[target.id] = nil
	if target.model then
		target.model:Destroy()
		target.model = nil
	end
	if target.xpReward > 0 then
		for _, creditedPlayer in credited do
			PlayerDataService:AddXP(creditedPlayer, target.xpReward, "enemy_defeat")
		end
	end
	if not target.noRespawn and target.defId then
		local defId = target.defId
		local respawnPos = target.defaultPosition
		task.delay(target.respawnSeconds, function()
			if started then
				CombatService:SpawnEnemy(defId, respawnPos)
			end
		end)
	end
end

-- Interaction "spreadBurn": ignite up to maxTargets other living enemies near the source.
local function spreadBurnFrom(owner: Player, source: CombatTarget, radius: number, maxTargets: number, now: number)
	local origin = getTargetPosition(source)
	local spread = 0
	for _, candidate in targets do
		if spread >= maxTargets then
			break
		end
		if candidate ~= source and candidate.alive then
			local alreadyBurning = candidate.burnUntil ~= nil and candidate.burnUntil > now
			if not alreadyBurning and (getTargetPosition(candidate) - origin).Magnitude <= radius then
				applyBurnToTarget(owner, candidate, now)
				spread += 1
			end
		end
	end
end

local function applyDamageToTarget(
	player: Player,
	target: CombatTarget,
	damage: number,
	element: Types.ElementId?,
	staggerSeconds: number?
): (number, boolean)
	if not target or not target.alive then
		return 0, false
	end
	if target.invulnerableUntil and os.clock() < target.invulnerableUntil then
		return 0, false
	end
	-- Interaction rules (V2-5): read the target's statuses at the moment of impact.
	local interactionNow = os.clock()
	local foundRules = InteractionRules.Find(element, {
		burning = target.burnUntil ~= nil and target.burnUntil > interactionNow,
		staggered = target.staggeredUntil ~= nil and target.staggeredUntil > interactionNow,
	})
	if #foundRules > 0 then
		damage = damage * InteractionRules.DamageMultiplier(foundRules)
	end

	local applied = math.min(target.health, math.max(0, damage))
	local isCrit = false
	target.health -= applied
	if applied > 0 and target.health > 0 then
		local effectiveStagger = staggerSeconds or (if element == "stone" then 0.85 else nil)
		if effectiveStagger and effectiveStagger > 0 then
			target.staggeredUntil = math.max(target.staggeredUntil or 0, os.clock() + effectiveStagger)
			if target.model and target.model.Parent then
				target.model:SetAttribute("Staggered", true)
			end
		end
	end

	if applied > 0 and target.model and target.model.Parent then
		lastDamageSeq += 1
		target.model:SetAttribute("LastDamage", applied)
		target.model:SetAttribute("LastDamageSeq", lastDamageSeq)
	end

	if target.isBoss and target.health > 0 and target.phase == 1 then
		local thresholdRatio = target.phase2Threshold or 0.5
		if target.health <= target.maxHealth * thresholdRatio then
			target.phase = 2
			if target.phase2Damage then
				target.damage = target.phase2Damage
			end
			if target.phase2AttackInterval then
				target.attackInterval = target.phase2AttackInterval
			end
			updateBossModelPhaseVisual(target)
		end
	end

	if applied > 0 then
		Contribution.Record(target.contributors :: any, player, applied, os.clock())
	end

	syncTargetAttributes(target)
	if target.isBoss then
		CombatService.BossUpdated:Fire(target.id, makeBossSnapshot(target))
	end
	CombatService.DamageDealt:Fire(player, target.id, applied, element)

	if applied > 0 then
		for _, rule in foundRules do
			if rule.kind == "spreadBurn" then
				spreadBurnFrom(player, target, rule.radius or 12, rule.maxTargets or 3, interactionNow)
			end
		end
	end

	if target.health <= 0 then
		handleTargetDeath(player, target)
	end
	return applied, isCrit
end

-- Bare payload executor (V2-4a Ward, V2-4b Projectile/Beam): runs the nodes that stand AFTER a carrier.
-- center  = event point (Ward: shield owner; Projectile/Beam: the hit position).
-- primary = event target (Ward: the attacker; Projectile/Beam: the target that was hit).
-- origin  = where the visual starts. Only the first payload level runs for now.
-- TODO: nested payloads, Split inside a payload, mastery XP for payload damage.
local function executeBarePayload(owner: Player, node: SpellNode, center: Vector3, primary: CombatTarget?, origin: Vector3)
	local state = playerStates[owner]
	if not state or state.dead then
		return
	end
	local character = owner.Character
	local rootPart = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not rootPart or not rootPart:IsA("BasePart") then
		return
	end
	local stats = node.stats
	local bare = stats.bare
	if not bare or not bare.hasEffect then
		return
	end

	local now = os.clock()
	local ownerPos = rootPart.Position
	local hasExplosion = stats.aoeRadius > 0

	-- 1. Primary target; Chain jumps from it to nearby enemies.
	local resolved: { CombatTarget } = {}
	if primary and primary.alive then
		table.insert(resolved, primary)
	end
	local chainLinks: { SpellVfxLink }? = nil
	if bare.chain and stats.chainCount > 0 then
		local hopRange = if stats.chainRange > 0 then stats.chainRange else 20
		if #resolved == 0 then
			-- The primary target is already dead: start the chain from the nearest living enemy to the event point.
			local nearest: CombatTarget? = nil
			local nearestDist = hopRange
			for _, candidate in targets do
				if candidate.alive then
					local dist = (getTargetPosition(candidate) - center).Magnitude
					if dist <= nearestDist then
						nearestDist = dist
						nearest = candidate
					end
				end
			end
			if nearest then
				table.insert(resolved, nearest)
			end
		end
		if #resolved > 0 then
			local maxHops = math.min(stats.chainCount, CastLimits.maxChainJumps)
			resolved = collectChainTargets(resolved, maxHops, hopRange)
			if #resolved > 1 then
				local links: { SpellVfxLink } = {}
				for index = 1, #resolved - 1 do
					table.insert(links, {
						from = getTargetPosition(resolved[index]),
						to = getTargetPosition(resolved[index + 1]),
					})
				end
				chainLinks = links
			end
		end
	end

	local hitEntries: { ResolvedSpellHit } = {}
	local hitSet: { [string]: boolean } = {}
	local falloff = stats.chainFalloff
	for index, entry in resolved do
		local hitDamage = bare.damage
		if falloff and bare.damage > 0 then
			local mult = falloff[index] or falloff[#falloff] or 1
			hitDamage = math.max(1, math.floor(bare.damage * mult + 0.5))
		end
		hitSet[entry.id] = true
		table.insert(hitEntries, { target = entry, damage = hitDamage, isChainHop = index > 1 })
	end

	-- Visual arc from the event point to the primary target (for example from the shield to the attacker).
	if not hasExplosion and primary and primary.alive then
		local primaryPos = getTargetPosition(primary)
		if (primaryPos - center).Magnitude > 3 then
			local links: { SpellVfxLink } = {}
			table.insert(links, { from = center, to = primaryPos })
			if chainLinks then
				for _, link in chainLinks do
					table.insert(links, link)
				end
			end
			chainLinks = links
		end
	end

	-- 2. Explosion: area around the event point, hits every enemy in radius.
	if hasExplosion then
		for _, candidate in targets do
			if candidate.alive and not hitSet[candidate.id] then
				if (getTargetPosition(candidate) - center).Magnitude <= bare.radius then
					hitSet[candidate.id] = true
					table.insert(hitEntries, { target = candidate, damage = bare.damage, isChainHop = false })
				end
			end
		end
	end

	-- 3. Apply damage to enemies.
	local hitFeedback: { SpellVfxHit } = {}
	for _, hitEntry in hitEntries do
		local hitPos = getTargetPosition(hitEntry.target)
		local applied, isCrit =
			applyDamageToTarget(owner, hitEntry.target, hitEntry.damage, stats.element, stats.staggerDuration)
		if applied > 0 then
			if stats.igniteChance and stats.igniteChance > 0 and hitEntry.target.alive then
				if math.random() < stats.igniteChance then
					applyBurnToTarget(owner, hitEntry.target, now)
				end
			end
			table.insert(hitFeedback, {
				targetId = hitEntry.target.id,
				position = hitPos,
				damage = applied,
				isCrit = isCrit,
			})
		end
	end

	-- 4. VFX. An explosion is drawn at the event point, other payloads at the primary target.
	local vfxPoint = center
	if not hasExplosion and primary then
		vfxPoint = getTargetPosition(primary)
	end
	emitSpellVfx({
		casterUserId = owner.UserId,
		deliveryMode = "single",
		element = stats.element,
		origin = origin,
		directTargets = { vfxPoint },
		projectileSpeed = 600,
		aoeRadius = if hasExplosion then bare.radius else nil,
		chainLinks = chainLinks,
		hits = if #hitFeedback > 0 then hitFeedback else nil,
		skipProjectile = true,
	})

	-- 5. Self damage: the explosion reaches the owner if the owner stands inside the radius.
	-- Source "self_spell" never re-triggers a Ward payload.
	if hasExplosion and not state.dead and (ownerPos - center).Magnitude <= bare.radius then
		CombatService:DamagePlayer(owner, bare.damage, "self_spell")
	end
end

-- Ward: event point is the shield owner, event target is the attacker.
local function executeWardPayload(owner: Player, node: SpellNode, attacker: CombatTarget)
	if not attacker.alive then
		return
	end
	local character = owner.Character
	local rootPart = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not rootPart or not rootPart:IsA("BasePart") then
		return
	end
	executeBarePayload(owner, node, rootPart.Position, attacker, rootPart.Position)
end

local function collectWardDurationXP(state: PlayerCombatState, now: number, forceFlush: boolean?): number
	if state.shieldLastXpAt <= 0 or state.shieldExpiresAt <= 0 then
		return 0
	end
	local effectiveEnd = math.min(now, state.shieldExpiresAt)
	local totalSeconds = math.max(0, effectiveEnd - state.shieldLastXpAt) + state.shieldXpRemainder
	local expired = now >= state.shieldExpiresAt or state.shieldAmount <= 0
	if expired or forceFlush then
		local whole = math.floor(totalSeconds + 0.25)
		state.shieldLastXpAt = 0
		state.shieldXpRemainder = 0
		return math.max(0, whole * 2)
	end
	local whole = math.floor(totalSeconds)
	if whole >= 2 then
		state.shieldLastXpAt = effectiveEnd
		state.shieldXpRemainder = totalSeconds - whole
		return whole * 2
	end
	return 0
end

local function applyShieldValues(player: Player, state: PlayerCombatState, now: number, amount: number, duration: number)
	local leftoverXp = collectWardDurationXP(state, now, true)
	if leftoverXp > 0 then
		PlayerDataService:AddMasteryXPBatch(player, { ward = leftoverXp })
	end
	state.shieldAmount = amount
	state.shieldExpiresAt = now + duration
	state.shieldLastXpAt = now
	state.shieldXpRemainder = 0
	-- A new Ward always replaces the previous payload. RequestCast sets the new one afterwards.
	state.wardPayload = nil
	state.wardPayloadNextAt = 0
end

local function mapSpellCompileError(err: string?): ErrorCode
	if err == "locked_element" then
		return "locked_floor"
	elseif err == "invalid_delivery" or err == "invalid_element" or err == "invalid_augment" then
		return "bad_module"
	elseif err == "over_capacity" or err == "too_deep" or err == "too_many_shots" or err == "too_many_chains" then
		return err :: ErrorCode
	end
	return "invalid_recipe"
end

local function resolveRecipeForSlot(profile: Profile, spellSlot: SpellSlotId): SpellRecipe?
	local spells = CharacterData.GetSpells(profile)
	if not spells then
		return nil
	end
	if spellSlot == "defense" then
		return spells.defense
	elseif spellSlot == "slot3" then
		return spells.slot3
	end
	return spells.primary
end

local function compileEquippedSpell(
	player: Player,
	profile: Profile,
	spellSlot: SpellSlotId
): (CompiledSpell?, ErrorCode?, SpellCompileV2Result?)
	-- A trial spell (quest encounter) is server-made and temporary: it skips the ownership checks.
	local trialRecipe = TrialAccess.GetRecipe(player, spellSlot)
	if trialRecipe == nil and spellSlot == "slot3" and not SlotAccess.IsUnlocked(profile.flags, spellSlot, ModuleRegistry.IsDevUnlockAll()) then
		return nil, "not_unlocked"
	end
	local recipe = trialRecipe or resolveRecipeForSlot(profile, spellSlot)
	if not recipe then
		return nil, "not_equipped"
	end

	if recipe.sequence ~= nil and #recipe.sequence > 0 then
		for _, moduleId in recipe.sequence do
			if typeof(moduleId) ~= "string" or Modules[moduleId] == nil then
				return nil, "bad_module"
			end
			if trialRecipe == nil then
				if not ModuleService:HasModule(player, moduleId) then
					return nil, "not_unlocked"
				end
				if not ModuleService:IsUsable(player, moduleId) then
					return nil, "not_usable"
				end
			end
		end

		local v2Res = SpellCompilerV2.Compile(recipe.sequence, {
			playerLevel = profile.level,
			mastery = CharacterData.GetMasteryBook(profile),
			ignoreProgression = ModuleRegistry.IsDevUnlockAll() or trialRecipe ~= nil,
			capacity = StaffData.EffectiveCapacity(spellSlot, #recipe.sequence),
		})
		if not v2Res.ok or not v2Res.root then
			return nil, mapSpellCompileError(v2Res.error)
		end

		-- Ward payload is executed (V2-4a). Projectile/Beam payloads come in V2-4b.
		return v2Res.root.stats, nil, v2Res
	end

	local hasDelivery = recipe.delivery ~= nil and recipe.delivery ~= ""
	if hasDelivery then
		local deliveryId = recipe.delivery :: string
		if not ModuleService:HasModule(player, deliveryId) then
			return nil, "not_unlocked"
		end
		if not ModuleService:IsUsable(player, deliveryId) then
			return nil, "not_usable"
		end
	elseif recipe.delivery ~= nil and typeof(recipe.delivery) ~= "string" then
		return nil, "bad_module"
	end

	local hasElement = recipe.element ~= nil and recipe.element ~= ""
	if hasElement then
		local elementModuleId = recipe.element :: string
		if not ModuleService:HasModule(player, elementModuleId) then
			return nil, "not_unlocked"
		end
		if not ModuleService:IsUsable(player, elementModuleId) then
			return nil, "not_usable"
		end
	elseif recipe.element ~= nil and typeof(recipe.element) ~= "string" then
		return nil, "bad_module"
	end

	local hasAugment = recipe.augments ~= nil and #recipe.augments > 0
	if not hasDelivery and not hasElement and not hasAugment then
		return nil, "invalid_recipe"
	end

	if recipe.augments then
		for _, augId in recipe.augments do
			if not ModuleService:HasModule(player, augId) then
				return nil, "not_unlocked"
			end
			if not ModuleService:IsUsable(player, augId) then
				return nil, "not_usable"
			end
		end
	end

	local compiledRes = SpellCompiler.Compile(recipe, {
		playerLevel = profile.level,
		mastery = CharacterData.GetMasteryBook(profile),
		ignoreProgression = ModuleRegistry.IsDevUnlockAll(),
	})
	if not compiledRes.ok or not compiledRes.spell then
		return nil, mapSpellCompileError(compiledRes.error)
	end
	return compiledRes.spell, nil
end

function CombatService:Init() end

function CombatService:IsInSafeZone(position: Vector3): boolean
	-- The Refuge: safe inside the walls except the training courtyard (Config/Refuge.lua).
	if Refuge.IsInTraining(position) then
		return false
	end
	if Refuge.IsInSafeZone(position) then
		return true
	end
	if TrainingYard.IsInBounds(position) then
		return false
	end
	return position.X >= SANCTUM_SAFE_MIN.X
		and position.X <= SANCTUM_SAFE_MAX.X
		and position.Y >= SANCTUM_SAFE_MIN.Y
		and position.Y <= SANCTUM_SAFE_MAX.Y
		and position.Z >= SANCTUM_SAFE_MIN.Z
		and position.Z <= SANCTUM_SAFE_MAX.Z
end

function CombatService:CanCastAt(position: Vector3): ActionResult
	if CombatService:IsInSafeZone(position) then
		return { ok = false, error = "safe_zone" }
	end
	return { ok = true }
end

function CombatService:SpawnEnemy(enemyId: string, position: Vector3?, noRespawn: boolean?, ownerUserId: number?): string?
	local def = Enemies[enemyId]
	if not def then
		return nil
	end
	local maxHealth = def.maxHealth or 1
	local spawnPosition = position or DEFAULT_ENEMY_POSITION
	if CombatService:IsInSafeZone(spawnPosition) then
		return nil
	end
	nextEnemyIndex += 1
	local targetId = enemyId .. "_" .. tostring(nextEnemyIndex)
	local model = createEnemyModel(enemyId, string.gsub(def.name, "%s+", ""), spawnPosition)

	local enemy: CombatTarget = {
		id = targetId,
		kind = def.kind or "enemy",
		defId = enemyId,
		name = def.name,
		isBoss = def.boss,
		phase = 1,
		maxHealth = maxHealth,
		health = maxHealth,
		damage = def.damage or 0,
		attackInterval = def.attackInterval or ENEMY_ATTACK_INTERVAL,
		phase2Threshold = def.phase2Threshold,
		phase2Damage = def.phase2Damage,
		phase2AttackInterval = def.phase2AttackInterval,
		xpReward = def.xpReward or 0,
		alive = true,
		noRespawn = noRespawn == true,
		countsForProgress = def.countsForProgress ~= false,
		respawnSeconds = def.respawnSeconds or ENEMY_RESPAWN_SECONDS,
		contributors = {},
		lastAttackAt = 0,
		ownerUserId = ownerUserId,
		defaultPosition = spawnPosition,
		model = model,
	}
	targets[targetId] = enemy
	syncTargetAttributes(enemy)
	return targetId
end

function CombatService:GetBossSnapshot(targetId: string): BossSnapshot?
	local target = targets[targetId]
	if not target or not target.isBoss then
		return nil
	end
	return makeBossSnapshot(target)
end

function CombatService:SetTargetInvulnerable(targetId: string, duration: number)
	local target = targets[targetId]
	if not target or not target.alive then
		return
	end
	target.invulnerableUntil = os.clock() + math.max(0, duration)
	if target.model and target.model.Parent then
		target.model:SetAttribute("Invulnerable", duration > 0)
		if duration > 0 then
			task.delay(duration, function()
				if target.model and target.model.Parent and (not target.invulnerableUntil or os.clock() >= target.invulnerableUntil) then
					target.model:SetAttribute("Invulnerable", false)
				end
			end)
		end
	end
end

function CombatService:DespawnTarget(targetId: string)
	local target = targets[targetId]
	if not target then
		return
	end
	target.burnUntil = nil
	target.nextBurnTickAt = nil
	target.burnOwner = nil
	setBurnFx(target.model, false)
	target.alive = false
	targets[targetId] = nil
	if target.model then
		target.model:Destroy()
		target.model = nil
	end
end

function CombatService:DamagePlayer(player: Player, amount: number, sourceId: string?): number
	if amount <= 0 then
		return 0
	end
	local state = playerStates[player]
	if not state or state.dead then
		return 0
	end
	local character = player.Character
	local rootPart = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not character or not rootPart then
		return 0
	end
	if rootPart:IsA("BasePart") and CombatService:IsInSafeZone(rootPart.Position) then
		return 0
	end

	local now = os.clock()
	recomputeHealth(state, now)
	local wardDurationXp = collectWardDurationXP(state, now, false)
	local shield = recomputeShield(state, now)
	-- Read the payload BEFORE damage is applied: the hit that breaks the shield still triggers it once.
	local payloadToFire: SpellNode? = if shield > 0 then state.wardPayload else nil
	local payloadSource: CombatTarget? = if sourceId ~= nil then targets[sourceId] else nil
	local wardAbsorbXp = 0
	local remainingDamage = amount
	if shield > 0 then
		local absorbed = math.min(shield, remainingDamage)
		state.shieldAmount -= absorbed
		remainingDamage -= absorbed
		if absorbed > 0 then
			wardAbsorbXp = math.max(1, math.floor(absorbed / 4))
		end
		if state.shieldAmount <= 0 then
			state.shieldExpiresAt = 0
			state.wardPayload = nil
			wardDurationXp += collectWardDurationXP(state, now, true)
		end
	elseif wardDurationXp == 0 then
		wardDurationXp += collectWardDurationXP(state, now, true)
	end

	local totalWardXp = wardDurationXp + wardAbsorbXp
	if totalWardXp > 0 then
		PlayerDataService:AddMasteryXPBatch(player, { ward = totalWardXp })
	end

	local applied = math.min(state.health, math.max(0, remainingDamage))
	state.health -= applied
	if applied > 0 then
		state.lastDamagedAt = now
		state.lastHealthAt = now
	end
	if state.health <= 0 then
		state.health = 0
		state.dead = true
	end

	syncCharacterHumanoid(player, state)
	CombatService.PlayerDamaged:Fire(player, applied, sourceId)
	if state.dead then
		CombatService.PlayerDied:Fire(player)
	end
	pushCombatState(player, state, now)

	if payloadToFire and not state.dead then
		local sourceInfo: WardPayload.SourceInfo? = if payloadSource
			then { kind = payloadSource.kind, alive = payloadSource.alive }
			else nil
		if WardPayload.ShouldTrigger(true, sourceInfo, now, state.wardPayloadNextAt) and payloadSource then
			state.wardPayloadNextAt = WardPayload.NextAllowedAt(now)
			-- Deferred: the payload can kill enemies and touch `targets` while the caller iterates it.
			task.defer(executeWardPayload, player, payloadToFire, payloadSource)
		end
	end
	return applied
end

local function stepTargetBurns(now: number)
	local burning: { CombatTarget } = {}
	for _, target in targets do
		if target.burnUntil ~= nil then
			table.insert(burning, target)
		end
	end

	for _, target in burning do
		local burnUntil = target.burnUntil
		if not burnUntil or not target.alive or now >= burnUntil then
			target.burnUntil = nil
			target.nextBurnTickAt = nil
			target.burnOwner = nil
			setBurnFx(target.model, false)
			continue
		end

		if target.nextBurnTickAt and now + 0.02 >= target.nextBurnTickAt then
			target.nextBurnTickAt += Statuses.burn.tickInterval
			local owner = target.burnOwner
			if owner and owner.Parent == Players then
				applyDamageToTarget(owner, target, Statuses.burn.tickDamage, "ember")
			else
				target.burnUntil = nil
				target.nextBurnTickAt = nil
				target.burnOwner = nil
				setBurnFx(target.model, false)
				continue
			end
		end

		if not target.alive or (target.burnUntil and now >= target.burnUntil) then
			target.burnUntil = nil
			target.nextBurnTickAt = nil
			target.burnOwner = nil
			setBurnFx(target.model, false)
		end
	end
end

local function stepEnemyAttacks()
	local now = os.clock()
	stepTargetBurns(now)
	for _, target in targets do
		if target.staggeredUntil and now >= target.staggeredUntil then
			target.staggeredUntil = nil
			if target.model and target.model.Parent then
				target.model:SetAttribute("Staggered", false)
			end
		end
		if target.kind ~= "enemy" or not target.alive or target.damage <= 0 then
			continue
		end
		if target.staggeredUntil and now < target.staggeredUntil then
			continue
		end
		if now - target.lastAttackAt < target.attackInterval then
			continue
		end
		local enemyPos = getTargetPosition(target)
		local victim: Player? = nil
		local closestDistance = ENEMY_ATTACK_RANGE

		if target.ownerUserId ~= nil then
			local owner = Players:GetPlayerByUserId(target.ownerUserId)
			if owner then
				local state = playerStates[owner]
				if state and not state.dead then
					local character = owner.Character
					local rootPart = if character then character:FindFirstChild("HumanoidRootPart") else nil
					if rootPart and rootPart:IsA("BasePart") then
						local distance = (rootPart.Position - enemyPos).Magnitude
						if distance <= closestDistance then
							victim = owner
						end
					end
				end
			end
		else
			for _, player in Players:GetPlayers() do
				local state = playerStates[player]
				if not state or state.dead then
					continue
				end
				local character = player.Character
				local rootPart = if character then character:FindFirstChild("HumanoidRootPart") else nil
				if rootPart and rootPart:IsA("BasePart") then
					local distance = (rootPart.Position - enemyPos).Magnitude
					if distance <= closestDistance then
						closestDistance = distance
						victim = player
					end
				end
			end
		end
		if victim then
			target.lastAttackAt = now
			CombatService:DamagePlayer(victim, target.damage, target.id)
		end
	end
end

local function stepPlayerRegen()
	local now = os.clock()
	for player, state in playerStates do
		if state.dead or state.health <= 0 then
			if state.burnUntil ~= nil then
				state.burnUntil = nil
				state.nextBurnTickAt = nil
				setBurnFx(player.Character, false)
			end
			continue
		end

		if state.burnUntil ~= nil then
			if now >= state.burnUntil then
				state.burnUntil = nil
				state.nextBurnTickAt = nil
				setBurnFx(player.Character, false)
			elseif state.nextBurnTickAt and now + 0.02 >= state.nextBurnTickAt then
				state.nextBurnTickAt += Statuses.burn.tickInterval
				CombatService:DamagePlayer(player, Statuses.burn.tickDamage, "burn")
				if state.dead or (state.burnUntil and now >= state.burnUntil) then
					state.burnUntil = nil
					state.nextBurnTickAt = nil
					setBurnFx(player.Character, false)
				end
				if state.dead or state.health <= 0 then
					continue
				end
			end
		end

		local wardXp = collectWardDurationXP(state, now, false)
		if wardXp > 0 and PlayerDataService:IsReady(player) then
			PlayerDataService:AddMasteryXPBatch(player, { ward = wardXp })
		end
		local hadShield = state.shieldAmount > 0
		local shieldAfter = recomputeShield(state, now)
		local changed = recomputeHealth(state, now) or (hadShield and shieldAfter <= 0)
		syncCharacterHumanoid(player, state)
		if changed and PlayerDataService:IsReady(player) then
			pushCombatState(player, state, now)
		end
	end
end

function CombatService:Start()
	if started then
		return
	end
	started = true

	Players.RespawnTime = RESPAWN_SECONDS

	Players.PlayerAdded:Connect(attachPlayerLifecycle)
	for _, player in Players:GetPlayers() do
		attachPlayerLifecycle(player)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		playerStates[player] = nil
	end)

	for _, dummyPos in TrainingYard.dummyPositions do
		CombatService:SpawnEnemy("training_dummy", dummyPos, true)
	end
	for _, dummyPos in Refuge.ToWorldList(Refuge.training.dummies) do
		CombatService:SpawnEnemy("training_dummy", dummyPos, true)
	end

	-- Shared spawn zones (Config/SpawnZones.lua): enemies stand in the world for everyone and respawn.
	for _, zone in SpawnZones.defs do
		for _, position in zone.positions do
			CombatService:SpawnEnemy(zone.enemyId, position)
		end
	end

	task.spawn(function()
		while started do
			task.wait(ENEMY_TICK_SECONDS)
			stepEnemyAttacks()
		end
	end)

	task.spawn(function()
		while started do
			task.wait(HEALTH_REGEN_TICK_SECONDS)
			stepPlayerRegen()
		end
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
	local maxHealth = computeMaxHealth(player)
	state.maxHealth = maxHealth
	if state.health > maxHealth or (not state.dead and state.health == BASE_MAX_HEALTH and maxHealth > BASE_MAX_HEALTH) then
		state.health = maxHealth
	end
	syncCharacterHumanoid(player, state)
	pushCombatState(player, state, now)
end

function CombatService:GetHealth(player: Player): (number, number)
	local state = playerStates[player]
	if not state then
		return 0, 0
	end
	recomputeHealth(state, os.clock())
	return state.health, state.maxHealth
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

function CombatService:GetTargetHealth(targetId: string): (number?, number?)
	local target = targets[targetId]
	if not target then
		return nil, nil
	end
	return target.health, target.maxHealth
end

function CombatService:GetDummyHealth(dummyId: string): (number?, number?)
	return CombatService:GetTargetHealth(dummyId)
end

-- Set once by StaffService: returns { ok = false, error = "no_staff" } when the player may not cast.
function CombatService:SetCastGate(gate: (Player) -> ActionResult)
	castGate = gate
end

function CombatService:RequestCast(player: Player, abilityId: string, targetId: string?): ActionResult
	local profile = PlayerDataService:GetProfile(player)
	if not profile then
		return { ok = false, error = "not_ready" }
	end
	if typeof(abilityId) ~= "string" then
		return { ok = false, error = "bad_module" }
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
	local zoneCheck = CombatService:CanCastAt(rootPart.Position)
	if not zoneCheck.ok then
		return zoneCheck
	end
	-- A mage needs a staff (StaffService decides; it also draws a stowed staff). Checked on the server only.
	if castGate then
		local gateResult = castGate(player)
		if not gateResult.ok then
			return gateResult
		end
	end

	local now = os.clock()
	local state = ensurePlayerState(player, now)

	-- Recipe-driven spell execution ("primary" or "defense")
	if VALID_SPELL_SLOTS[abilityId] then
		local spellSlot = abilityId :: SpellSlotId
		local compiled, compileErr, v2Res = compileEquippedSpell(player, profile, spellSlot)
		if not compiled then
			return { ok = false, error = compileErr or "invalid_recipe" }
		end

		local cooldownUntil = state.cooldowns[spellSlot] or 0
		if cooldownUntil > now then
			return { ok = false, error = "on_cooldown" }
		end

		local hitTargets, targetErr, vfxPayload = resolveTargetsForCompiledSpell(
			player.UserId,
			rootPart.Position,
			targetId,
			compiled,
			rootPart.CFrame.LookVector
		)
		if not hitTargets then
			return { ok = false, error = targetErr or "no_target" }
		end

		-- A carrier with an executed payload pays for the whole sequence (matches the Focus/cooldown shown in the UI).
		-- Ward stores the payload on the shield; Projectile/Beam fire it right after the hit.
		local wardPayloadNode: SpellNode? = nil
		local hitPayloadNode: SpellNode? = nil
		if v2Res and v2Res.root and not compiled.bare and WardPayload.CanExecute(v2Res.root) then
			if compiled.targeting == "self" then
				wardPayloadNode = v2Res.root.payload
			else
				hitPayloadNode = v2Res.root.payload
			end
		end
		local castFocusCost = compiled.focusCost
		local castCooldown = compiled.cooldown
		if (wardPayloadNode or hitPayloadNode) and v2Res then
			castFocusCost = v2Res.focusCost or castFocusCost
			castCooldown = v2Res.cooldown or castCooldown
		end

		if recomputeHealth(state, now) then
			syncCharacterHumanoid(player, state)
		end
		local focus = recomputeFocus(state, now)
		if focus < castFocusCost then
			return { ok = false, error = "no_focus" }
		end

		local casterVelocity = rootPart.AssemblyLinearVelocity
		state.focus = focus - castFocusCost
		state.lastFocusAt = now
		state.cooldowns[spellSlot] = now + castCooldown

		local hitFeedback: { SpellVfxHit } = {}
		local hitTrainingDummy = false
		if compiled.targeting == "self" and not compiled.bare then
			if compiled.shield and compiled.shield > 0 then
				applyShieldValues(
					player,
					state,
					now,
					compiled.shield,
					compiled.duration or DEFAULT_SHIELD_DURATION
				)
				state.wardPayload = wardPayloadNode
				state.wardPayloadNextAt = 0
			end
		else
			local hitCount = 0
			local totalDamage = 0
			local kills = 0
			local chainHits = 0
			local directHits: { { target: CombatTarget, pos: Vector3 } } = {}
			local areaEpicenters: { Vector3 } = {}
			for _, hitEntry in hitTargets do
				local hitPos = getTargetPosition(hitEntry.target)
				if hitEntry.isDirect or hitEntry.isChainHop then
					table.insert(areaEpicenters, hitPos)
				end
				if hitEntry.isDirect then
					table.insert(directHits, { target = hitEntry.target, pos = hitPos })
				end
				local wasAlive = hitEntry.target.alive
				local applied, isCrit =
					applyDamageToTarget(player, hitEntry.target, hitEntry.damage, compiled.element, compiled.staggerDuration)
				if applied > 0 then
					if hitEntry.target.kind == "dummy" then
						hitTrainingDummy = true
					end
					if hitEntry.target.countsForProgress then
						hitCount += 1
						totalDamage += applied
						if hitEntry.isChainHop then
							chainHits += 1
						end
						if wasAlive and not hitEntry.target.alive then
							kills += 1
						end
					end
					if compiled.igniteChance and compiled.igniteChance > 0 and hitEntry.target.alive then
						if math.random() < compiled.igniteChance then
							applyBurnToTarget(player, hitEntry.target, now)
						end
					end
					table.insert(hitFeedback, {
						targetId = hitEntry.target.id,
						position = hitPos,
						damage = applied,
						isCrit = isCrit,
					})
				end
			end

			-- Explosion also reaches the caster if they stand inside the area (V2-4c).
			if
				compiled.aoeRadius > 0
				and not state.dead
				and AreaSelfHit.Reaches(rootPart.Position, areaEpicenters, compiled.aoeRadius)
			then
				CombatService:DamagePlayer(player, compiled.damage, "self_spell")
			end

			if totalDamage > 0 or hitCount > 0 then
				local masteryAwards: { [MasteryCategoryId]: number } = {}
				local deliveryCat = Mastery.ModuleToCategory[compiled.delivery]
				local elementCat = Mastery.ModuleToCategory[compiled.elementModule]
				local damageXp = math.max(1, math.floor(totalDamage / 5))

				if deliveryCat == "projectile" then
					masteryAwards.projectile = hitCount * 3 + damageXp + kills * 10
				elseif deliveryCat == "beam" then
					masteryAwards.beam = damageXp + kills * 12
				end

				if elementCat == "ember" then
					masteryAwards.ember = damageXp + kills * 10
				elseif elementCat == "wind" then
					masteryAwards.wind = damageXp + kills * 10 + chainHits * 4
				end

				if next(masteryAwards) ~= nil then
					PlayerDataService:AddMasteryXPBatch(player, masteryAwards)
				end
			end

			-- Payload that fires when the carrier hits (V2-4b). Projectile: at every direct hit.
			-- Beam: once, on the first target hit.
			if hitPayloadNode then
				if compiled.deliveryMode == "line" then
					local first = directHits[1]
					if first then
						executeBarePayload(player, hitPayloadNode, first.pos, first.target, first.pos)
					end
				else
					for _, direct in directHits do
						executeBarePayload(player, hitPayloadNode, direct.pos, direct.target, direct.pos)
					end
				end
			end

			if compiled.bare and compiled.bare.hasEffect and compiled.bare.hitsCaster then
				CombatService:DamagePlayer(player, compiled.bare.damage, "self_spell")
			end

			if compiled.bare and compiled.bare.hasEffect and compiled.element == "ember" and not state.dead then
				local horizSpeed = Vector3.new(casterVelocity.X, 0, casterVelocity.Z).Magnitude
				if horizSpeed > Statuses.burn.movingSpeedThreshold and math.random() < Statuses.burn.selfIgniteChanceWhileMoving then
					applyBurnToPlayer(state, character, now)
				end
			end

			if compiled.bare and compiled.bare.hasEffect and compiled.element == "gale" and not state.dead then
				applyWindRecoil(player, rootPart)
			end
		end

		pushCombatState(player, state, now)
		if vfxPayload then
			if #hitFeedback > 0 then
				vfxPayload.hits = hitFeedback
			end
			emitSpellVfx(vfxPayload)
		end
		CombatService.SpellCast:Fire(player, spellSlot, resolveRecipeForSlot(profile, spellSlot), hitTrainingDummy)
		return { ok = true }
	end

	-- Studio-only debug spell path (arcane_delete)
	if not (IS_STUDIO and STUDIO_DEBUG_ABILITIES[abilityId] == true) then
		return { ok = false, error = "bad_module" }
	end
	local def = Modules[abilityId]
	if not def then
		return { ok = false, error = "bad_module" }
	end
	if not ModuleService:HasModule(player, abilityId) then
		return { ok = false, error = "not_unlocked" }
	end

	local target, targetErr = resolvePrimaryTarget(rootPart.Position, targetId)
	if not target then
		return { ok = false, error = targetErr or "no_target" }
	end

	local cooldownUntil = state.cooldowns[abilityId] or 0
	if cooldownUntil > now then
		return { ok = false, error = "on_cooldown" }
	end

	if recomputeHealth(state, now) then
		syncCharacterHumanoid(player, state)
	end
	local focus = recomputeFocus(state, now)
	if focus < def.focusCost then
		return { ok = false, error = "no_focus" }
	end

	state.focus = focus - def.focusCost
	state.lastFocusAt = now
	state.cooldowns[abilityId] = now + def.cooldown

	local targetPos = getTargetPosition(target)
	local applied, isCrit = applyDamageToTarget(player, target, def.effect.damage or 0, def.effect.element)
	pushCombatState(player, state, now)
	local hits: { SpellVfxHit }? = if applied > 0
		then {
			{
				targetId = target.id,
				position = targetPos,
				damage = applied,
				isCrit = isCrit,
			},
		}
		else nil
	emitSpellVfx({
		casterUserId = player.UserId,
		deliveryMode = "single",
		element = def.effect.element or "arcane",
		origin = rootPart.Position,
		directTargets = { targetPos },
		hits = hits,
	})

	return { ok = true }
end

return CombatService
