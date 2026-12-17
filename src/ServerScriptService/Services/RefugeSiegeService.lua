--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Signal = require(script.Parent.Parent.Internal.Signal)
local RefugeModelBuilder = require(script.Parent.Parent.Internal.RefugeModelBuilder)
local CharacterModelBuilder = require(script.Parent.Parent.Internal.CharacterModelBuilder)
local PlayerDataService = require(script.Parent.PlayerDataService)
local CombatService = require(script.Parent.CombatService)
local QuestService = require(script.Parent.QuestService)
local CutsceneService = require(script.Parent.CutsceneService)
local Types = require(ReplicatedStorage.Shared.Types)
local Net = require(ReplicatedStorage.Shared.Net)
local Refuge = require(ReplicatedStorage.Shared.Config.Refuge)
local RefugeSiege = require(ReplicatedStorage.Shared.Config.RefugeSiege)

type ActionResult = Types.ActionResult
type BossSnapshot = Types.BossSnapshot
type SiegeSnapshot = Types.SiegeSnapshot

type SiegeRun = {
	player: Player,
	slot: number,
	phase: number,
	currentWave: number,
	totalWaves: number,
	remaining: number,
	activeTargets: { [string]: boolean },
	bossTargetId: string?,
	bossCycleToken: number,
	bossPhase66Triggered: boolean,
	bossPhase33Triggered: boolean,
	nextAttackIndex: number,
	telegraphParts: { BasePart },
	arenaFolder: Folder,
	arenaOrigin: Vector3,
	diedConn: RBXScriptConnection?,
}

local RefugeSiegeService = {
	Name = "RefugeSiegeService",
	SiegePhaseChanged = Signal.new(),
	SiegeCompleted = Signal.new(),
}

local activeSieges: { [Player]: SiegeRun } = {}
local targetToSiege: { [string]: SiegeRun } = {}
local nextSiegeSlot = 0
local siegeRemote: RemoteEvent? = nil
local bossRemote: RemoteEvent? = nil
local started = false

local function pushSiegeState(player: Player, snapshot: SiegeSnapshot)
	if not siegeRemote then
		local folder = ReplicatedStorage:FindFirstChild(Net.FolderName)
		if folder then
			local remote = folder:FindFirstChild("SiegeState")
			if remote and remote:IsA("RemoteEvent") then
				siegeRemote = remote
			end
		end
	end
	if siegeRemote then
		siegeRemote:FireClient(player, snapshot)
	end
end

local function pushBossState(player: Player, snapshot: BossSnapshot)
	if not bossRemote then
		local folder = ReplicatedStorage:FindFirstChild(Net.FolderName)
		if folder then
			local remote = folder:FindFirstChild("BossState")
			if remote and remote:IsA("RemoteEvent") then
				bossRemote = remote
			end
		end
	end
	if bossRemote then
		bossRemote:FireClient(player, snapshot)
	end
end

local function makeInactiveBossSnapshot(): BossSnapshot
	return {
		active = false,
		bossId = nil,
		name = nil,
		health = 0,
		maxHealth = 0,
		phase = 0,
		phaseName = nil,
		damage = 0,
		attackInterval = 0,
	}
end

local function makeInactiveSnapshot(): SiegeSnapshot
	return {
		active = false,
		phase = 0,
		wave = 0,
		totalWaves = 0,
		enemiesRemaining = 0,
		status = "idle",
		title = nil,
		message = nil,
	}
end

local function teleportPlayer(player: Player, targetCFrame: CFrame)
	local character = player.Character
	if not character then
		return
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if rootPart and rootPart:IsA("BasePart") then
		rootPart.CFrame = targetCFrame
	end
end

local function getPlayerPosition(player: Player): Vector3?
	local character = player.Character
	if not character then
		return nil
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if rootPart and rootPart:IsA("BasePart") then
		return rootPart.Position
	end
	return nil
end

local function clearTelegraphs(run: SiegeRun)
	for _, part in run.telegraphParts do
		if part.Parent then
			part:Destroy()
		end
	end
	table.clear(run.telegraphParts)
end

local function clearActiveTargets(run: SiegeRun)
	run.bossTargetId = nil
	for targetId in run.activeTargets do
		targetToSiege[targetId] = nil
		CombatService:DespawnTarget(targetId)
	end
	table.clear(run.activeTargets)
	clearTelegraphs(run)
end

local function buildSiegeArena(slot: number): (Folder, Vector3)
	local origin = Refuge.origin + Vector3.new(0, 0, 1200 + slot * 250)

	local arena = Instance.new("Folder")
	arena.Name = "RefugeSiege_Slot_" .. tostring(slot)
	arena.Parent = Workspace

	local size = RefugeSiege.ARENA_SIZE
	local floor = Instance.new("Part")
	floor.Name = "PlazaGround"
	floor.Size = size
	floor.Position = Vector3.new(origin.X, origin.Y - size.Y / 2, origin.Z)
	floor.Anchored = true
	floor.CanCollide = true
	floor.Material = Enum.Material.Cobblestone
	floor.Color = Color3.fromRGB(48, 42, 54)
	floor.Parent = arena

	local wallH = RefugeSiege.WALL_HEIGHT
	local wallT = RefugeSiege.WALL_THICKNESS
	local halfX = size.X / 2
	local halfZ = size.Z / 2
	local wallY = origin.Y + wallH / 2

	local wallSpecs = {
		{ name = "NorthWall", size = Vector3.new(size.X, wallH, wallT), pos = Vector3.new(origin.X, wallY, origin.Z - halfZ + wallT / 2) },
		{ name = "WestWall", size = Vector3.new(wallT, wallH, size.Z), pos = Vector3.new(origin.X - halfX + wallT / 2, wallY, origin.Z) },
		{ name = "EastWall", size = Vector3.new(wallT, wallH, size.Z), pos = Vector3.new(origin.X + halfX - wallT / 2, wallY, origin.Z) },
	}

	for _, spec in wallSpecs do
		local wall = Instance.new("Part")
		wall.Name = spec.name
		wall.Size = spec.size
		wall.Position = spec.pos
		wall.Anchored = true
		wall.CanCollide = true
		wall.Material = Enum.Material.Slate
		wall.Color = Color3.fromRGB(42, 34, 46)
		wall.Parent = arena
	end

	local gateW = RefugeSiege.GATE_WIDTH
	local sideW = (size.X - gateW) / 2
	local swModel = Instance.new("Model")
	swModel.Name = "SouthPalisade_W"
	swModel.Parent = arena
	RefugeModelBuilder.BuildPalisadeSegment(swModel, Vector3.new(origin.X - halfX + sideW / 2, origin.Y, origin.Z + halfZ - wallT / 2), 0, sideW, wallH, wallT, true)

	local seModel = Instance.new("Model")
	seModel.Name = "SouthPalisade_E"
	seModel.Parent = arena
	RefugeModelBuilder.BuildPalisadeSegment(seModel, Vector3.new(origin.X + halfX - sideW / 2, origin.Y, origin.Z + halfZ - wallT / 2), 0, sideW, wallH, wallT, true)

	local gateModel = Instance.new("Model")
	gateModel.Name = "BreachedGateArch"
	gateModel.Parent = arena
	RefugeModelBuilder.BuildGateArchComplex(gateModel, Vector3.new(origin.X, origin.Y, origin.Z + halfZ - wallT / 2), 0, gateW, 1)

	for i = -2, 2 do
		local rubble = Instance.new("Part")
		rubble.Name = "BarrierRubble_" .. tostring(i)
		rubble.Size = Vector3.new(4, 2 + math.abs(i), 4)
		rubble.Position = Vector3.new(origin.X + i * 5, origin.Y + 1, origin.Z + halfZ - wallT - 2)
		rubble.Anchored = true
		rubble.CanCollide = true
		rubble.Material = Enum.Material.Glass
		rubble.Color = Color3.fromRGB(138, 48, 176)
		rubble.Transparency = 0.35
		rubble.Parent = arena
		if i == 0 then
			local smoke = Instance.new("ParticleEmitter")
			smoke.Color = ColorSequence.new(Color3.fromRGB(70, 32, 92), Color3.fromRGB(28, 22, 34))
			smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 9) })
			smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
			smoke.Lifetime = NumberRange.new(1.5, 2.8)
			smoke.Speed = NumberRange.new(4, 8)
			smoke.Rate = 18
			smoke.Parent = rubble
		end
	end

	for index, defOffset in RefugeSiege.DEFENDER_POSITIONS do
		local defPos = origin + defOffset
		local defCf = CFrame.lookAt(defPos, origin + Vector3.new(0, 0, halfZ))
		CharacterModelBuilder.BuildNpcModel("defender_" .. tostring(index), "Боевой маг", "Защитник Убежища", defCf, arena)
	end

	return arena, origin
end

local function cleanupSiege(player: Player, teleportBack: boolean)
	local run = activeSieges[player]
	if not run then
		return
	end
	run.bossCycleToken += 1
	activeSieges[player] = nil

	if run.diedConn then
		run.diedConn:Disconnect()
		run.diedConn = nil
	end

	clearActiveTargets(run)

	if run.arenaFolder.Parent then
		run.arenaFolder:Destroy()
	end

	if player.Parent then
		pushBossState(player, makeInactiveBossSnapshot())
		pushSiegeState(player, makeInactiveSnapshot())
		if teleportBack then
			teleportPlayer(player, RefugeSiege.HUB_RETURN_CFRAME)
		end
	end
end

local function spawnAddForBoss(run: SiegeRun, enemyId: string, offset: Vector3)
	local spawnPos = Vector3.new(run.arenaOrigin.X + offset.X, run.arenaOrigin.Y + 2.8, run.arenaOrigin.Z + offset.Z)
	local targetId = CombatService:SpawnEnemy(enemyId, spawnPos, true, run.player.UserId)
	if targetId then
		run.activeTargets[targetId] = true
		targetToSiege[targetId] = run
	end
end

local function createTelegraphPart(run: SiegeRun, size: Vector3, cframe: CFrame, shape: Enum.PartType?, color: Color3): BasePart
	local part = Instance.new("Part")
	part.Name = "BossTelegraph"
	part.Size = size
	part.CFrame = cframe
	if shape then
		part.Shape = shape
	end
	part.Anchored = true
	part.CanCollide = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = 0.55
	part.Parent = run.arenaFolder
	table.insert(run.telegraphParts, part)
	return part
end

local function removeTelegraphPart(run: SiegeRun, part: BasePart)
	for idx, p in run.telegraphParts do
		if p == part then
			table.remove(run.telegraphParts, idx)
			break
		end
	end
	if part.Parent then
		part:Destroy()
	end
end

local function executeCircleAttack(run: SiegeRun, token: number)
	local playerPos = getPlayerPosition(run.player)
	if not playerPos then
		return
	end
	local center = Vector3.new(playerPos.X, run.arenaOrigin.Y + 0.25, playerPos.Z)
	local radius = RefugeSiege.BOSS_CIRCLE_RADIUS
	local part = createTelegraphPart(
		run,
		Vector3.new(0.4, radius * 2, radius * 2),
		CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90)),
		Enum.PartType.Cylinder,
		Color3.fromRGB(220, 56, 72)
	)

	task.delay(RefugeSiege.BOSS_CIRCLE_TELEGRAPH, function()
		removeTelegraphPart(run, part)
		if activeSieges[run.player] ~= run or run.bossCycleToken ~= token or not run.bossTargetId then
			return
		end
		local posNow = getPlayerPosition(run.player)
		if posNow then
			local flatDist = Vector3.new(posNow.X - center.X, 0, posNow.Z - center.Z).Magnitude
			if flatDist <= radius then
				CombatService:DamagePlayer(run.player, RefugeSiege.BOSS_CIRCLE_DAMAGE, run.bossTargetId)
			end
		end
	end)
end

local function executeLineAttack(run: SiegeRun, token: number)
	local playerPos = getPlayerPosition(run.player)
	if not playerPos then
		return
	end
	local bossPos = run.arenaOrigin + RefugeSiege.BOSS_SPAWN_OFFSET
	local flatDir = Vector3.new(playerPos.X - bossPos.X, 0, playerPos.Z - bossPos.Z)
	if flatDir.Magnitude < 1e-3 then
		flatDir = Vector3.new(0, 0, -1)
	else
		flatDir = flatDir.Unit
	end

	local len = RefugeSiege.BOSS_LINE_LENGTH
	local width = RefugeSiege.BOSS_LINE_WIDTH
	local midPoint = Vector3.new(bossPos.X, run.arenaOrigin.Y + 0.25, bossPos.Z) + flatDir * (len / 2)
	local lineCf = CFrame.lookAt(midPoint, midPoint + flatDir)

	local part = createTelegraphPart(
		run,
		Vector3.new(width, 0.4, len),
		lineCf,
		Enum.PartType.Block,
		Color3.fromRGB(196, 68, 224)
	)

	task.delay(RefugeSiege.BOSS_LINE_TELEGRAPH, function()
		removeTelegraphPart(run, part)
		if activeSieges[run.player] ~= run or run.bossCycleToken ~= token or not run.bossTargetId then
			return
		end
		local posNow = getPlayerPosition(run.player)
		if posNow then
			local localPos = lineCf:PointToObjectSpace(posNow)
			if math.abs(localPos.X) <= width / 2 and math.abs(localPos.Z) <= len / 2 then
				CombatService:DamagePlayer(run.player, RefugeSiege.BOSS_LINE_DAMAGE, run.bossTargetId)
			end
		end
	end)
end

local function executeSummonAttack(run: SiegeRun)
	spawnAddForBoss(run, "shadow", Vector3.new(-10, 0, 22))
	spawnAddForBoss(run, "shadow", Vector3.new(10, 0, 22))
end

local function startBossAttackLoop(run: SiegeRun)
	run.bossCycleToken += 1
	local token = run.bossCycleToken

	task.spawn(function()
		while activeSieges[run.player] == run and run.bossCycleToken == token and run.bossTargetId ~= nil do
			task.wait(RefugeSiege.BOSS_ATTACK_INTERVAL)
			if activeSieges[run.player] ~= run or run.bossCycleToken ~= token or run.bossTargetId == nil then
				break
			end
			local atk = run.nextAttackIndex
			run.nextAttackIndex = (atk % 3) + 1
			if atk == 1 then
				executeCircleAttack(run, token)
			elseif atk == 2 then
				executeLineAttack(run, token)
			else
				executeSummonAttack(run)
			end
		end
	end)
end

local function spawnBossPhase2(run: SiegeRun)
	clearActiveTargets(run)
	run.phase = 2
	run.bossPhase66Triggered = false
	run.bossPhase33Triggered = false
	run.nextAttackIndex = 1
	run.remaining = 1

	local bossPos = run.arenaOrigin + RefugeSiege.BOSS_SPAWN_OFFSET
	local bossId = CombatService:SpawnEnemy(RefugeSiege.BOSS_ID, bossPos, true, run.player.UserId)
	if not bossId then
		return
	end

	run.bossTargetId = bossId
	run.activeTargets[bossId] = true
	targetToSiege[bossId] = run

	local bossSnapshot = CombatService:GetBossSnapshot(bossId)
	if bossSnapshot then
		pushBossState(run.player, bossSnapshot)
	end

	pushSiegeState(run.player, {
		active = true,
		phase = 2,
		wave = run.totalWaves,
		totalWaves = run.totalWaves,
		enemiesRemaining = 1,
		status = "boss_fight",
		title = "Фаза 2: Мал'Казар, Вестник Разорения",
		message = "Уклоняйтесь от атак и победите Демона-командира!",
	})

	startBossAttackLoop(run)
end

local function spawnPhase1Wave(run: SiegeRun)
	local waveDef = RefugeSiege.PHASE1_WAVES[run.currentWave]
	if not waveDef then
		return
	end

	clearActiveTargets(run)
	run.remaining = 0

	for index, enemyId in waveDef.enemies do
		local offset = waveDef.offsets[index] or Vector3.new((index - 1) * 6 - 8, 0, 35)
		local spawnPos = Vector3.new(run.arenaOrigin.X + offset.X, run.arenaOrigin.Y + 2.8, run.arenaOrigin.Z + offset.Z)
		local targetId = CombatService:SpawnEnemy(enemyId, spawnPos, true, run.player.UserId)
		if targetId then
			run.activeTargets[targetId] = true
			targetToSiege[targetId] = run
			run.remaining += 1
		end
	end

	pushSiegeState(run.player, {
		active = true,
		phase = 1,
		wave = run.currentWave,
		totalWaves = run.totalWaves,
		enemiesRemaining = run.remaining,
		status = "phase1_wave",
		title = "Фаза 1: Защита Убежища",
		message = string.format("Волна %d из %d: отразите демонов у ворот!", run.currentWave, run.totalWaves),
	})
end

local function handleBossVictory(run: SiegeRun)
	local player = run.player
	run.bossCycleToken += 1
	clearActiveTargets(run)
	pushBossState(player, makeInactiveBossSnapshot())

	PlayerDataService:Transact(player, function(profile)
		profile.flags.siege_commander_done = true
		return true
	end)

	pushSiegeState(player, {
		active = true,
		phase = 3,
		wave = run.totalWaves,
		totalWaves = run.totalWaves,
		enemiesRemaining = 0,
		status = "completed",
		title = "Фаза 3: Убежище спасено!",
		message = "Мал'Казар повержен, оставшиеся демоны отступают!",
	})

	task.delay(2.5, function()
		if activeSieges[player] ~= run then
			return
		end
		RefugeSiegeService:EndSiege(player, true)

		QuestService:TurnIn(player, "rift_commander")
		QuestService:Accept(player, "order_choice")

		CutsceneService:Play(player, "order_envoys_approach", Refuge.origin, true)
	end)
end

local function onEnemyDefeated(_killer: Player, targetId: string, _defId: string?)
	local run = targetToSiege[targetId]
	if not run then
		return
	end
	targetToSiege[targetId] = nil
	if not run.activeTargets[targetId] then
		return
	end
	run.activeTargets[targetId] = nil

	if run.phase == 2 then
		if run.bossTargetId == targetId then
			run.bossTargetId = nil
			handleBossVictory(run)
		end
		return
	end

	run.remaining = math.max(0, run.remaining - 1)
	if run.remaining > 0 then
		pushSiegeState(run.player, {
			active = true,
			phase = 1,
			wave = run.currentWave,
			totalWaves = run.totalWaves,
			enemiesRemaining = run.remaining,
			status = "phase1_wave",
			title = "Фаза 1: Защита Убежища",
			message = string.format("Волна %d: осталось демонов: %d", run.currentWave, run.remaining),
		})
		return
	end

	if run.currentWave < run.totalWaves then
		run.currentWave += 1
		pushSiegeState(run.player, {
			active = true,
			phase = 1,
			wave = run.currentWave,
			totalWaves = run.totalWaves,
			enemiesRemaining = 0,
			status = "phase1_wave",
			title = "Волна отбита!",
			message = "Следующая группа демонов прорывается...",
		})
		task.delay(1.5, function()
			if activeSieges[run.player] == run then
				spawnPhase1Wave(run)
			end
		end)
	else
		PlayerDataService:Transact(run.player, function(profile)
			profile.flags.siege_phase1_done = true
			return true
		end)

		pushSiegeState(run.player, {
			active = true,
			phase = 2,
			wave = run.totalWaves,
			totalWaves = run.totalWaves,
			enemiesRemaining = 0,
			status = "phase1_cleared",
			title = "Контрольная точка 1: Натиск отражён!",
			message = "Мал'Казар, Вестник Разорения выходит на площадь!",
		})

		run.phase = 2
		RefugeSiegeService.SiegePhaseChanged:Fire(run.player, 2)

		task.delay(2.0, function()
			if activeSieges[run.player] == run and run.phase == 2 then
				spawnBossPhase2(run)
			end
		end)
	end
end

function RefugeSiegeService:Init(remotes: Folder?)
	local folder = remotes or ReplicatedStorage:WaitForChild(Net.FolderName)
	local remote = folder:WaitForChild("SiegeState")
	if remote:IsA("RemoteEvent") then
		siegeRemote = remote
	end
	local bRemote = folder:WaitForChild("BossState")
	if bRemote:IsA("RemoteEvent") then
		bossRemote = bRemote
	end
end

function RefugeSiegeService:Start()
	if started then
		return
	end
	started = true

	CombatService.EnemyDefeated:Connect(onEnemyDefeated)

	CombatService.BossUpdated:Connect(function(targetId: string, bossSnapshot: BossSnapshot)
		local run = targetToSiege[targetId]
		if not run or run.bossTargetId ~= targetId or not run.player.Parent then
			return
		end
		pushBossState(run.player, bossSnapshot)

		if bossSnapshot.maxHealth > 0 and bossSnapshot.health > 0 then
			local ratio = bossSnapshot.health / bossSnapshot.maxHealth
			if ratio <= 0.66 and not run.bossPhase66Triggered then
				run.bossPhase66Triggered = true
				CombatService:SetTargetInvulnerable(targetId, RefugeSiege.BOSS_PHASE_INVULN_SECONDS)
				spawnAddForBoss(run, "shadow", Vector3.new(-10, 0, 22))
				spawnAddForBoss(run, "shadow", Vector3.new(10, 0, 22))
				pushSiegeState(run.player, {
					active = true,
					phase = 2,
					wave = run.totalWaves,
					totalWaves = run.totalWaves,
					enemiesRemaining = 1,
					status = "boss_fight",
					title = "Мал'Казар: «Этот запах магии...»",
					message = "«Ты один из тех, кто уцелел в ту ночь?» (Призвано подкрепление)",
				})
			elseif ratio <= 0.33 and not run.bossPhase33Triggered then
				run.bossPhase33Triggered = true
				CombatService:SetTargetInvulnerable(targetId, RefugeSiege.BOSS_PHASE_INVULN_SECONDS)
				spawnAddForBoss(run, "defiled", Vector3.new(-12, 0, 22))
				spawnAddForBoss(run, "defiled", Vector3.new(12, 0, 22))
				pushSiegeState(run.player, {
					active = true,
					phase = 2,
					wave = run.totalWaves,
					totalWaves = run.totalWaves,
					enemiesRemaining = 1,
					status = "boss_fight",
					title = "Мал'Казар: «Значит, я исправлю ошибку!»",
					message = "Командир в ярости! Пробейте защиту после спада щита!",
				})
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		cleanupSiege(player, false)
	end)

	QuestService.QuestTurnedIn:Connect(function(player: Player, questId: string)
		if questId == "novice_trial" then
			task.spawn(function()
				local played = CutsceneService:Play(player, "refuge_assault_intro", Refuge.origin, true)
				if played then
					local conn: RBXScriptConnection? = nil
					conn = CutsceneService.CutsceneCompleted:Connect(function(donePlayer: Player, cutId: string)
						if donePlayer == player and cutId == "refuge_assault_intro" then
							if conn then
								conn:Disconnect()
							end
							RefugeSiegeService:StartSiege(player)
						end
					end)
				else
					RefugeSiegeService:StartSiege(player)
				end
			end)
		end
	end)
end

function RefugeSiegeService:OnPlayerReady(player: Player)
	pushBossState(player, makeInactiveBossSnapshot())
	pushSiegeState(player, makeInactiveSnapshot())
end

function RefugeSiegeService:IsActive(player: Player): boolean
	return activeSieges[player] ~= nil
end

function RefugeSiegeService:GetSiegeState(player: Player): SiegeRun?
	return activeSieges[player]
end

function RefugeSiegeService:StartSiege(player: Player): ActionResult
	local profile = PlayerDataService:GetProfile(player)
	if not profile then
		return { ok = false, error = "not_ready" }
	end

	if activeSieges[player] then
		return { ok = false, error = "in_run" }
	end

	local character = player.Character
	if not character then
		return { ok = false, error = "not_ready" }
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not rootPart or not rootPart:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return { ok = false, error = "not_ready" }
	end

	local q10 = profile.quests.rift_commander
	if not q10 or q10.state == "locked" or q10.state == "available" then
		QuestService:Accept(player, "rift_commander")
	end

	nextSiegeSlot += 1
	local arenaFolder, arenaOrigin = buildSiegeArena(nextSiegeSlot)

	local startPhase = if profile.flags.siege_phase1_done == true then 2 else 1
	local run: SiegeRun = {
		player = player,
		slot = nextSiegeSlot,
		phase = startPhase,
		currentWave = 1,
		totalWaves = #RefugeSiege.PHASE1_WAVES,
		remaining = 0,
		activeTargets = {},
		bossTargetId = nil,
		bossCycleToken = 0,
		bossPhase66Triggered = false,
		bossPhase33Triggered = false,
		nextAttackIndex = 1,
		telegraphParts = {},
		arenaFolder = arenaFolder,
		arenaOrigin = arenaOrigin,
		diedConn = nil,
	}

	run.diedConn = humanoid.Died:Connect(function()
		if activeSieges[player] == run then
			run.bossCycleToken += 1
			clearActiveTargets(run)
			pushBossState(player, makeInactiveBossSnapshot())
			task.delay(3.5, function()
				if activeSieges[player] == run and player.Character then
					teleportPlayer(player, CFrame.new(arenaOrigin + RefugeSiege.PLAYER_SPAWN_OFFSET))
					if run.phase == 1 then
						run.currentWave = 1
						spawnPhase1Wave(run)
					else
						spawnBossPhase2(run)
					end
				end
			end)
		end
	end)

	activeSieges[player] = run
	teleportPlayer(player, CFrame.new(arenaOrigin + RefugeSiege.PLAYER_SPAWN_OFFSET))

	if startPhase == 1 then
		spawnPhase1Wave(run)
	else
		spawnBossPhase2(run)
		RefugeSiegeService.SiegePhaseChanged:Fire(player, 2)
	end

	return { ok = true }
end

function RefugeSiegeService:EndSiege(player: Player, victory: boolean): ActionResult
	local run = activeSieges[player]
	if not run then
		return { ok = false, error = "not_in_run" }
	end

	cleanupSiege(player, true)

	if victory then
		RefugeSiegeService.SiegeCompleted:Fire(player)
	end

	return { ok = true }
end

return RefugeSiegeService
