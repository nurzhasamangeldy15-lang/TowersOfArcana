--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Signal = require(script.Parent.Parent.Internal.Signal)
local PlayerDataService = require(script.Parent.PlayerDataService)
local CombatService = require(script.Parent.CombatService)
local QuestService = require(script.Parent.QuestService)
local CutsceneService = require(script.Parent.CutsceneService)
local Types = require(ReplicatedStorage.Shared.Types)
local Net = require(ReplicatedStorage.Shared.Net)
local Refuge = require(ReplicatedStorage.Shared.Config.Refuge)
local RefugeSiege = require(ReplicatedStorage.Shared.Config.RefugeSiege)

type ActionResult = Types.ActionResult
type SiegeSnapshot = Types.SiegeSnapshot

type SiegeRun = {
	player: Player,
	slot: number,
	phase: number,
	currentWave: number,
	totalWaves: number,
	remaining: number,
	activeTargets: { [string]: boolean },
	arenaFolder: Folder,
	arenaOrigin: Vector3,
	diedConn: RBXScriptConnection?,
	atmosphericConn: RBXScriptConnection?,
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

	-- North, West, East perimeter walls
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

	-- South Wall with broken center breach (main gate)
	local gateW = RefugeSiege.GATE_WIDTH
	local sideW = (size.X - gateW) / 2
	local southWest = Instance.new("Part")
	southWest.Name = "SouthWall_West"
	southWest.Size = Vector3.new(sideW, wallH, wallT)
	southWest.Position = Vector3.new(origin.X - halfX + sideW / 2, wallY, origin.Z + halfZ - wallT / 2)
	southWest.Anchored = true
	southWest.CanCollide = true
	southWest.Material = Enum.Material.Slate
	southWest.Color = Color3.fromRGB(42, 34, 46)
	southWest.Parent = arena

	local southEast = Instance.new("Part")
	southEast.Name = "SouthWall_East"
	southEast.Size = Vector3.new(sideW, wallH, wallT)
	southEast.Position = Vector3.new(origin.X + halfX - sideW / 2, wallY, origin.Z + halfZ - wallT / 2)
	southEast.Anchored = true
	southEast.CanCollide = true
	southEast.Material = Enum.Material.Slate
	southEast.Color = Color3.fromRGB(42, 34, 46)
	southEast.Parent = arena

	-- Broken barrier rubble and violet embers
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
	end

	-- Atmospheric defender figures
	for index, defOffset in RefugeSiege.DEFENDER_POSITIONS do
		local defender = Instance.new("Part")
		defender.Name = "RefugeDefender_" .. tostring(index)
		defender.Size = Vector3.new(2, 5, 2)
		defender.Position = origin + defOffset + Vector3.new(0, 2.5, 0)
		defender.Anchored = true
		defender.CanCollide = false
		defender.Material = Enum.Material.SmoothPlastic
		defender.Color = Color3.fromRGB(96, 140, 200)
		defender.Parent = arena
	end

	return arena, origin
end

local function cleanupSiege(player: Player, teleportBack: boolean)
	local run = activeSieges[player]
	if not run then
		return
	end
	activeSieges[player] = nil

	if run.diedConn then
		run.diedConn:Disconnect()
		run.diedConn = nil
	end
	if run.atmosphericConn then
		run.atmosphericConn:Disconnect()
		run.atmosphericConn = nil
	end

	for targetId in run.activeTargets do
		targetToSiege[targetId] = nil
		CombatService:DespawnTarget(targetId)
	end
	table.clear(run.activeTargets)

	if run.arenaFolder.Parent then
		run.arenaFolder:Destroy()
	end

	if player.Parent then
		pushSiegeState(player, makeInactiveSnapshot())
		if teleportBack then
			teleportPlayer(player, RefugeSiege.HUB_RETURN_CFRAME)
		end
	end
end

local function spawnPhase1Wave(run: SiegeRun)
	local waveDef = RefugeSiege.PHASE1_WAVES[run.currentWave]
	if not waveDef then
		return
	end

	table.clear(run.activeTargets)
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
		-- Phase 1 cleared! Checkpoint 1 reached!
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
			message = "Прогресс сохранён. Демон-командир приближается к площади!",
		})

		run.phase = 2
		RefugeSiegeService.SiegePhaseChanged:Fire(run.player, 2)
	end
end

function RefugeSiegeService:Init(remotes: Folder?)
	local folder = remotes or ReplicatedStorage:WaitForChild(Net.FolderName)
	local remote = folder:WaitForChild("SiegeState")
	if remote:IsA("RemoteEvent") then
		siegeRemote = remote
	end
end

function RefugeSiegeService:Start()
	if started then
		return
	end
	started = true

	CombatService.EnemyDefeated:Connect(onEnemyDefeated)

	Players.PlayerRemoving:Connect(function(player: Player)
		cleanupSiege(player, false)
	end)

	-- Transition from Quest 9 turn-in
	QuestService.QuestTurnedIn:Connect(function(player: Player, questId: string)
		if questId == "novice_trial" then
			-- Quest 9 completed & saved. Play assault intro cutscene then launch siege.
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

	-- Auto-accept quest 10 if not already active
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
		arenaFolder = arenaFolder,
		arenaOrigin = arenaOrigin,
		diedConn = nil,
		atmosphericConn = nil,
	}

	run.diedConn = humanoid.Died:Connect(function()
		if activeSieges[player] == run then
			task.delay(3, function()
				if activeSieges[player] == run and player.Character then
					teleportPlayer(player, CFrame.new(arenaOrigin + RefugeSiege.PLAYER_SPAWN_OFFSET))
					if run.phase == 1 then
						run.currentWave = 1
						spawnPhase1Wave(run)
					else
						-- Resume Phase 2 (Boss) directly without restarting Phase 1
						pushSiegeState(player, {
							active = true,
							phase = 2,
							wave = run.totalWaves,
							totalWaves = run.totalWaves,
							enemiesRemaining = 1,
							status = "boss_fight",
							title = "Фаза 2: Демон-командир",
							message = "Контрольная точка 2: бой с командиром возобновлён!",
						})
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
		pushSiegeState(player, {
			active = true,
			phase = 2,
			wave = run.totalWaves,
			totalWaves = run.totalWaves,
			enemiesRemaining = 1,
			status = "boss_fight",
			title = "Фаза 2: Демон-командир",
			message = "Контрольная точка 2: победите командира!",
		})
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
