--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Signal = require(script.Parent.Parent.Internal.Signal)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ModuleService = require(script.Parent.ModuleService)
local CombatService = require(script.Parent.CombatService)
local Types = require(ReplicatedStorage.Shared.Types)
local Net = require(ReplicatedStorage.Shared.Net)
local Towers = require(ReplicatedStorage.Shared.Config.Towers)
local Modules = require(ReplicatedStorage.Shared.Config.Modules)
local Levels = require(ReplicatedStorage.Shared.Config.Levels)
local Enemies = require(ReplicatedStorage.Shared.Config.Enemies)

type ActionResult = Types.ActionResult
type BossSnapshot = Types.BossSnapshot
type FloorDef = Types.FloorDef
type TowerRewardSummary = Types.TowerRewardSummary
type TowerSnapshot = Types.TowerSnapshot

type RunState = {
	player: Player,
	towerId: string,
	floorIndex: number,
	activeTargets: { [string]: boolean },
	bossTargetId: string?,
	remaining: number,
	total: number,
	arenaFolder: Folder,
	arenaOrigin: Vector3,
	awaitingNext: boolean,
	completed: boolean,
	diedConn: RBXScriptConnection?,
}

local HUB_RETURN_CFRAME = CFrame.lookAt(Vector3.new(0, 3.5, 24), Vector3.new(0, 3.5, -44))
local ARENA_BASE_OFFSET = Vector3.new(140, -0.45, -22)
local ARENA_SLOT_SPACING = 110
local ARENA_SIZE = Vector3.new(56, 1, 56)

local FLOOR_SPAWN_OFFSETS: { [number]: { Vector3 } } = {
	[1] = { Vector3.new(0, 0, -8) },
	[2] = { Vector3.new(-7, 0, -8), Vector3.new(7, 0, -8) },
	[3] = { Vector3.new(-9, 0, -6), Vector3.new(9, 0, -6), Vector3.new(0, 0, -14) },
}

local ENEMY_HEIGHT_OFFSETS: { [string]: number } = {
	ember_wisp = 2.8,
	ash_crawler = 1.25,
	fire_imp = 2.55,
	cindermote = 3.3,
}

local activeRuns: { [Player]: RunState } = {}
local targetToRun: { [string]: RunState } = {}
local nextArenaSlot = 0
local started = false

local TowerService = {
	Name = "TowerService",
	FloorCleared = Signal.new(),
}

local function getRequiredElementLevel(element: string): number
	for _, gate in Levels.gates do
		if gate.element == element then
			return gate.level
		end
	end
	return 1
end

local function teleportPlayer(player: Player, targetCFrame: CFrame)
	local character = player.Character
	if not character then
		return
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if rootPart and rootPart:IsA("BasePart") then
		rootPart.AssemblyLinearVelocity = Vector3.zero
		rootPart.CFrame = targetCFrame
	end
end

local function buildRunArena(slotNumber: number): (Folder, Vector3)
	local origin = ARENA_BASE_OFFSET + Vector3.new((slotNumber - 1) * ARENA_SLOT_SPACING, 0, 0)
	local arena = Instance.new("Folder")
	arena.Name = "TowerArena_" .. tostring(slotNumber)
	arena.Parent = Workspace

	local floor = Instance.new("Part")
	floor.Name = "Floor"
	floor.Size = ARENA_SIZE
	floor.Position = origin
	floor.Anchored = true
	floor.CanCollide = true
	floor.Material = Enum.Material.Slate
	floor.Color = Color3.fromRGB(36, 28, 32)
	floor.Parent = arena

	local halfX = ARENA_SIZE.X / 2
	local halfZ = ARENA_SIZE.Z / 2
	local wallHeight = 3
	local wallThickness = 2
	local wallY = origin.Y + ARENA_SIZE.Y / 2 + wallHeight / 2

	local walls = {
		{
			name = "NorthWall",
			size = Vector3.new(ARENA_SIZE.X, wallHeight, wallThickness),
			pos = Vector3.new(origin.X, wallY, origin.Z - halfZ + wallThickness / 2),
		},
		{
			name = "SouthWall",
			size = Vector3.new(ARENA_SIZE.X, wallHeight, wallThickness),
			pos = Vector3.new(origin.X, wallY, origin.Z + halfZ - wallThickness / 2),
		},
		{
			name = "WestWall",
			size = Vector3.new(wallThickness, wallHeight, ARENA_SIZE.Z - wallThickness * 2),
			pos = Vector3.new(origin.X - halfX + wallThickness / 2, wallY, origin.Z),
		},
		{
			name = "EastWall",
			size = Vector3.new(wallThickness, wallHeight, ARENA_SIZE.Z - wallThickness * 2),
			pos = Vector3.new(origin.X + halfX - wallThickness / 2, wallY, origin.Z),
		},
	}

	for _, spec in walls do
		local wall = Instance.new("Part")
		wall.Name = spec.name
		wall.Size = spec.size
		wall.Position = spec.pos
		wall.Anchored = true
		wall.CanCollide = true
		wall.Material = Enum.Material.Slate
		wall.Color = Color3.fromRGB(64, 42, 46)
		wall.Parent = arena
	end

	return arena, origin
end

local function pushTowerState(player: Player, snapshot: TowerSnapshot)
	local folder = ReplicatedStorage:FindFirstChild(Net.FolderName)
	if not folder then
		return
	end
	local remote = folder:FindFirstChild("TowerState")
	if remote and remote:IsA("RemoteEvent") then
		remote:FireClient(player, snapshot)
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

local function pushBossState(player: Player, snapshot: BossSnapshot)
	local folder = ReplicatedStorage:FindFirstChild(Net.FolderName)
	if not folder then
		return
	end
	local remote = folder:FindFirstChild("BossState")
	if remote and remote:IsA("RemoteEvent") then
		remote:FireClient(player, snapshot)
	end
end

local function makeActiveSnapshot(
	run: RunState,
	status: "in_floor" | "floor_cleared" | "tower_cleared",
	rewardText: string?,
	clearRewards: TowerRewardSummary?
): TowerSnapshot
	local towerDef = Towers[run.towerId]
	local totalFloors = if towerDef then #towerDef.floors else 0
	local floorDef = if towerDef then towerDef.floors[run.floorIndex] else nil
	local nextIndex: number? = nil
	local nextId: string? = nil
	if status == "floor_cleared" and towerDef and run.floorIndex < totalFloors then
		nextIndex = run.floorIndex + 1
		local nextFloor = towerDef.floors[nextIndex]
		if nextFloor then
			nextId = nextFloor.id
		end
	end
	return {
		active = true,
		towerId = run.towerId,
		towerName = if towerDef then towerDef.name else run.towerId,
		floorIndex = run.floorIndex,
		totalFloors = totalFloors,
		floorKind = if floorDef then floorDef.kind else nil,
		enemiesRemaining = run.remaining,
		enemiesTotal = run.total,
		status = status,
		lastRewardText = rewardText,
		clearRewards = clearRewards,
		nextFloorId = nextId,
		nextFloorIndex = nextIndex,
	}
end

local function cleanupRun(player: Player, teleportBack: boolean)
	local run = activeRuns[player]
	if not run then
		return
	end
	local hadBoss = run.bossTargetId ~= nil
	run.bossTargetId = nil
	activeRuns[player] = nil
	if run.diedConn then
		run.diedConn:Disconnect()
		run.diedConn = nil
	end
	for targetId in run.activeTargets do
		targetToRun[targetId] = nil
		CombatService:DespawnTarget(targetId)
	end
	table.clear(run.activeTargets)
	if run.arenaFolder.Parent then
		run.arenaFolder:Destroy()
	end
	if hadBoss and player.Parent then
		pushBossState(player, makeInactiveBossSnapshot())
	end
	if teleportBack and player.Parent then
		teleportPlayer(player, HUB_RETURN_CFRAME)
	end
end

local function endRun(player: Player, status: "tower_cleared" | "failed" | "left", rewardText: string?)
	local run = activeRuns[player]
	if not run then
		return
	end
	local towerDef = Towers[run.towerId]
	local floorIndex = run.floorIndex
	local towerId = run.towerId
	cleanupRun(player, status ~= "failed")
	if player.Parent then
		pushTowerState(player, {
			active = false,
			towerId = towerId,
			towerName = if towerDef then towerDef.name else towerId,
			floorIndex = floorIndex,
			totalFloors = if towerDef then #towerDef.floors else 0,
			floorKind = nil,
			enemiesRemaining = 0,
			enemiesTotal = 0,
			status = status,
			lastRewardText = rewardText,
		})
	end
end

local function getFloorEnemyIds(floorDef: FloorDef): { string }
	local list: { string } = {}
	if floorDef.kind == "boss" then
		if floorDef.boss then
			table.insert(list, floorDef.boss)
		end
	elseif floorDef.enemies then
		for _, enemyId in floorDef.enemies do
			table.insert(list, enemyId)
		end
	end
	return list
end

local function spawnFloor(run: RunState)
	local towerDef = Towers[run.towerId]
	if not towerDef then
		return
	end
	local floorDef = towerDef.floors[run.floorIndex]
	if not floorDef then
		return
	end

	local enemyIds = getFloorEnemyIds(floorDef)
	local count = #enemyIds
	local offsets = FLOOR_SPAWN_OFFSETS[count] or FLOOR_SPAWN_OFFSETS[1]

	run.remaining = 0
	run.total = 0
	run.bossTargetId = nil
	table.clear(run.activeTargets)

	for index, enemyId in enemyIds do
		local offset = offsets[index] or Vector3.new((index - 1) * 8 - 8, 0, -10)
		local yOffset = ENEMY_HEIGHT_OFFSETS[enemyId] or 2.8
		local spawnPos = Vector3.new(run.arenaOrigin.X + offset.X, yOffset, run.arenaOrigin.Z + offset.Z)
		local targetId = CombatService:SpawnEnemy(enemyId, spawnPos, true)
		if targetId then
			run.activeTargets[targetId] = true
			targetToRun[targetId] = run
			run.remaining += 1
			run.total += 1
			if floorDef.kind == "boss" then
				run.bossTargetId = targetId
			end
		end
	end

	if run.bossTargetId then
		local bossSnapshot = CombatService:GetBossSnapshot(run.bossTargetId)
		if bossSnapshot then
			pushBossState(run.player, bossSnapshot)
		end
	else
		pushBossState(run.player, makeInactiveBossSnapshot())
	end

	pushTowerState(run.player, makeActiveSnapshot(run, "in_floor", nil, nil))
end

local function grantFloorRewards(run: RunState, floorDef: FloorDef): (string, TowerRewardSummary)
	local towerDef = Towers[run.towerId]
	local rewards = floorDef.rewards
	local grantReason: Types.GrantReason = if floorDef.kind == "boss" then "boss_defeat" else "floor_clear"
	local parts: { string } = {}
	local summary: TowerRewardSummary = {
		arcana = 0,
		shards = 0,
		xp = 0,
		bossXp = if floorDef.kind == "boss" and floorDef.boss and Enemies[floorDef.boss]
			then Enemies[floorDef.boss].xpReward
			else nil,
		moduleName = nil,
	}

	if rewards then
		if rewards.arcana and rewards.arcana > 0 then
			local res = PlayerDataService:AddArcana(run.player, rewards.arcana, grantReason)
			if res.ok then
				summary.arcana = rewards.arcana
				table.insert(parts, "+" .. tostring(rewards.arcana) .. " Arcana")
			end
		end
		if rewards.shards and rewards.shards > 0 and towerDef then
			local res = PlayerDataService:AddShards(run.player, towerDef.element, rewards.shards, grantReason)
			if res.ok then
				summary.shards = rewards.shards
				table.insert(parts, "+" .. tostring(rewards.shards) .. " Shards")
			end
		end
		if rewards.xp and rewards.xp > 0 then
			local res = PlayerDataService:AddXP(run.player, rewards.xp, grantReason)
			if res.ok then
				summary.xp = rewards.xp
				table.insert(parts, "+" .. tostring(rewards.xp) .. " XP")
			end
		end
		if rewards.moduleId then
			local unlockRes = ModuleService:Unlock(run.player, rewards.moduleId, grantReason)
			if unlockRes.ok then
				local def = Modules[rewards.moduleId]
				local modName = if def then def.name else rewards.moduleId
				summary.moduleName = modName
				table.insert(parts, "Unlocked " .. modName)
			end
		end
	end

	PlayerDataService:RecordTowerClear(run.player, run.towerId, run.floorIndex, floorDef.id)
	TowerService.FloorCleared:Fire(run.player, run.towerId, floorDef.id, run.floorIndex)

	if #parts == 0 then
		return "Floor " .. tostring(run.floorIndex) .. " cleared", summary
	end
	return table.concat(parts, ", "), summary
end

local function onEnemyDefeated(_killer: Player, targetId: string, _defId: string?)
	local run = targetToRun[targetId]
	if not run then
		return
	end
	targetToRun[targetId] = nil
	if not run.activeTargets[targetId] then
		return
	end
	run.activeTargets[targetId] = nil
	if run.bossTargetId == targetId then
		run.bossTargetId = nil
		pushBossState(run.player, makeInactiveBossSnapshot())
	end
	run.remaining = math.max(0, run.remaining - 1)

	if run.remaining > 0 or run.awaitingNext or run.completed then
		pushTowerState(run.player, makeActiveSnapshot(run, "in_floor", nil, nil))
		return
	end

	local towerDef = Towers[run.towerId]
	local floorDef = if towerDef then towerDef.floors[run.floorIndex] else nil
	if not towerDef or not floorDef then
		endRun(run.player, "failed", nil)
		return
	end

	local rewardText, clearRewards = grantFloorRewards(run, floorDef)
	if run.floorIndex < #towerDef.floors then
		run.awaitingNext = true
		pushTowerState(run.player, makeActiveSnapshot(run, "floor_cleared", rewardText, nil))
	else
		run.completed = true
		pushTowerState(run.player, makeActiveSnapshot(run, "tower_cleared", rewardText, clearRewards))
	end
end

function TowerService:Init() end

function TowerService:Start()
	if started then
		return
	end
	started = true

	CombatService.EnemyDefeated:Connect(onEnemyDefeated)
	CombatService.BossUpdated:Connect(function(targetId: string, bossSnapshot: BossSnapshot)
		local run = targetToRun[targetId]
		if run and run.bossTargetId == targetId and run.player.Parent then
			pushBossState(run.player, bossSnapshot)
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		cleanupRun(player, false)
	end)

	local folder = ReplicatedStorage:FindFirstChild(Net.FolderName)
	if not folder then
		return
	end

	local requestStart = folder:FindFirstChild("RequestTowerStart")
	if requestStart and requestStart:IsA("RemoteFunction") then
		requestStart.OnServerInvoke = function(player: Player, towerId: any, floorId: any): ActionResult
			if typeof(towerId) ~= "string" then
				return { ok = false, error = "bad_item" }
			end
			if floorId ~= nil and typeof(floorId) ~= "string" then
				return { ok = false, error = "bad_item" }
			end
			return TowerService:StartRun(player, towerId, floorId)
		end
	end

	local requestLeave = folder:FindFirstChild("RequestTowerLeave")
	if requestLeave and requestLeave:IsA("RemoteFunction") then
		requestLeave.OnServerInvoke = function(player: Player): ActionResult
			return TowerService:Leave(player)
		end
	end
end

function TowerService:OnPlayerReady(player: Player)
	pushBossState(player, makeInactiveBossSnapshot())
	pushTowerState(player, {
		active = false,
		towerId = nil,
		towerName = nil,
		floorIndex = 0,
		totalFloors = 0,
		floorKind = nil,
		enemiesRemaining = 0,
		enemiesTotal = 0,
		status = "idle",
		lastRewardText = nil,
	})
end

function TowerService:StartRun(player: Player, towerId: string, floorId: string?): ActionResult
	local profile = PlayerDataService:GetProfile(player)
	if not profile then
		return { ok = false, error = "not_ready" }
	end
	if typeof(towerId) ~= "string" then
		return { ok = false, error = "bad_item" }
	end

	local towerDef = Towers[towerId]
	if not towerDef then
		return { ok = false, error = "bad_item" }
	end
	if #towerDef.floors == 0 then
		return { ok = false, error = "not_implemented" }
	end
	if profile.level < getRequiredElementLevel(towerDef.element) then
		return { ok = false, error = "locked_floor" }
	end

	local existingRun = activeRuns[player]
	local startIndex = 1
	if floorId ~= nil and floorId ~= "" then
		local foundIndex: number? = nil
		for index, floorDef in towerDef.floors do
			if floorDef.id == floorId then
				foundIndex = index
				break
			end
		end
		if not foundIndex then
			return { ok = false, error = "bad_item" }
		end
		local record = profile.towers[towerId]
		local bestFloor = if record then record.bestFloor else 0
		if foundIndex > 1 and bestFloor < foundIndex - 1 then
			return { ok = false, error = "locked_floor" }
		end
		startIndex = foundIndex
	elseif existingRun and existingRun.awaitingNext then
		startIndex = existingRun.floorIndex + 1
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

	if existingRun then
		if existingRun.towerId ~= towerId or not existingRun.awaitingNext or existingRun.completed then
			return { ok = false, error = "in_run" }
		end
		if startIndex > #towerDef.floors then
			return { ok = false, error = "bad_item" }
		end
		existingRun.floorIndex = startIndex
		existingRun.awaitingNext = false
		teleportPlayer(player, CFrame.new(existingRun.arenaOrigin.X, 3.5, existingRun.arenaOrigin.Z + 18))
		spawnFloor(existingRun)
		return { ok = true }
	end

	nextArenaSlot += 1
	local arenaFolder, arenaOrigin = buildRunArena(nextArenaSlot)

	local run: RunState = {
		player = player,
		towerId = towerId,
		floorIndex = startIndex,
		activeTargets = {},
		bossTargetId = nil,
		remaining = 0,
		total = 0,
		arenaFolder = arenaFolder,
		arenaOrigin = arenaOrigin,
		awaitingNext = false,
		completed = false,
		diedConn = nil,
	}

	run.diedConn = humanoid.Died:Connect(function()
		if activeRuns[player] == run then
			endRun(player, "failed", nil)
		end
	end)

	activeRuns[player] = run
	teleportPlayer(player, CFrame.new(arenaOrigin.X, 3.5, arenaOrigin.Z + 18))
	spawnFloor(run)

	return { ok = true }
end

function TowerService:Leave(player: Player): ActionResult
	local run = activeRuns[player]
	if not run then
		return { ok = false, error = "not_in_run" }
	end
	local endStatus: "tower_cleared" | "left" = if run.completed then "tower_cleared" else "left"
	endRun(player, endStatus, nil)
	return { ok = true }
end

return TowerService
