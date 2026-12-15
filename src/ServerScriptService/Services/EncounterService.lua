--!strict

--[[
	Quest encounters (docs/QUEST_SYSTEM.md section 7, quest 5 "Fire Guardian").
	A player whose quest is active steps on the trial pad: the boss appears and the player receives a
	trial spell (TrialAccess, never saved). The fight ends, and the trial spell is removed, when:
	  - the boss dies (victory: every participant gets a defeatBoss event),
	  - the player dies,
	  - the player walks too far from the boss, or leaves the game.
	Leaving or dying removes the boss; the player can step on the pad again for a fresh fight.
	Rules live in Shared/EncounterRules.lua (pure, unit tested).
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Encounters = require(ReplicatedStorage.Shared.Config.Encounters)
local EncounterRules = require(ReplicatedStorage.Shared.EncounterRules)
local CombatService = require(script.Parent.CombatService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local QuestService = require(script.Parent.QuestService)
local TrialAccess = require(script.Parent.TrialAccess)
local WorldLabelTag = require(script.Parent.WorldLabelTag)

type EncounterDef = Encounters.EncounterDef

type Active = {
	defId: string,
	player: Player,
	bossTargetId: string,
	finishing: boolean,
}

local POLL_INTERVAL = 0.5

local EncounterService = {
	Name = "EncounterService",
}

local started = false
local activeByPlayer: { [Player]: Active } = {}
local activeByDef: { [string]: Active } = {}
local activeByBoss: { [string]: Active } = {}

local function endEncounter(player: Player, despawnBoss: boolean)
	local active = activeByPlayer[player]
	if not active then
		return
	end
	activeByPlayer[player] = nil
	if activeByDef[active.defId] == active then
		activeByDef[active.defId] = nil
	end
	activeByBoss[active.bossTargetId] = nil
	if despawnBoss then
		CombatService:DespawnTarget(active.bossTargetId)
	end
	TrialAccess.Revoke(player)
end

local function startEncounter(player: Player, def: EncounterDef)
	local bossTargetId = CombatService:SpawnEnemy(def.bossId, def.bossPosition, true)
	if not bossTargetId then
		warn("[EncounterService] could not spawn boss for " .. def.id)
		return
	end
	local active: Active = { defId = def.id, player = player, bossTargetId = bossTargetId, finishing = false }
	activeByPlayer[player] = active
	activeByDef[def.id] = active
	activeByBoss[bossTargetId] = active
	if def.trialSlot and def.trialSequence then
		TrialAccess.Grant(player, def.trialSlot, def.trialSequence)
	end
end

local function playerPosition(player: Player): (Vector3?, boolean)
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local alive = humanoid ~= nil and humanoid.Health > 0
	if root and root:IsA("BasePart") then
		return root.Position, alive
	end
	return nil, false
end

local function pollPlayer(player: Player)
	local position, alive = playerPosition(player)
	local active = activeByPlayer[player]

	if active then
		local def = Encounters.defs[active.defId]
		if not alive or position == nil or (def ~= nil and EncounterRules.HasLeft(def, position)) then
			endEncounter(player, true)
		end
		return
	end

	if position == nil or not alive then
		return
	end
	for defId, def in Encounters.defs do
		if EncounterRules.IsOnPad(def, position) then
			-- Read the profile only for a player who really stands on a pad.
			local profile = PlayerDataService:GetProfile(player)
			local record = if profile then profile.quests[def.questId] else nil
			local state = if record then record.state else nil
			if EncounterRules.ShouldStart(state, true, false, activeByDef[defId] ~= nil) then
				startEncounter(player, def)
				return
			end
		end
	end
end

-- Visible placeholder for the trigger pad (server-owned part, same for everyone).
local function buildPads()
	local folder = Instance.new("Folder")
	folder.Name = "Encounters"
	folder.Parent = Workspace
	for _, def in Encounters.defs do
		local pad = Instance.new("Part")
		pad.Name = "Pad_" .. def.id
		pad.Shape = Enum.PartType.Cylinder
		pad.Size = Vector3.new(0.4, def.padRadius * 2, def.padRadius * 2)
		pad.CFrame = CFrame.new(def.padPosition) * CFrame.Angles(0, 0, math.rad(90))
		pad.Anchored = true
		pad.CanCollide = false
		pad.CanQuery = false
		pad.CastShadow = false
		pad.Material = Enum.Material.Neon
		pad.Color = Color3.fromRGB(232, 120, 48)
		pad.Transparency = 0.55
		pad.Parent = folder

		local billboard = Instance.new("BillboardGui")
		billboard.Size = UDim2.fromOffset(220, 28)
		billboard.StudsOffset = Vector3.new(0, 4, 0)
		billboard.Adornee = pad
		billboard.Parent = pad
		WorldLabelTag.Tag(billboard, "marker")
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextSize = 14
		label.TextColor3 = Color3.fromRGB(255, 214, 168)
		label.TextStrokeTransparency = 0.3
		label.Text = def.label
		label.Parent = billboard
	end
end

function EncounterService:Init() end

-- Bootstrap calls OnPlayerReady on every registered service; this one has nothing to do per player.
function EncounterService:OnPlayerReady(_player: Player) end

function EncounterService:Start()
	if started then
		return
	end
	started = true

	TrialAccess.Install()
	buildPads()

	CombatService.EnemyDefeated:Connect(function(participant: Player, targetId: string, defId: string?)
		local active = activeByBoss[targetId]
		if not active then
			return
		end
		-- Every participant of the fight is credited (the signal fires once per participant).
		QuestService:ReportEvent(participant, "defeatBoss", defId or "unknown", 1)
		if not active.finishing then
			active.finishing = true
			-- Deferred so the remaining participants of this same kill are still credited.
			task.defer(endEncounter, active.player, false)
		end
	end)

	CombatService.PlayerDied:Connect(function(player: Player)
		endEncounter(player, true)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		endEncounter(player, true)
	end)

	task.spawn(function()
		while true do
			task.wait(POLL_INTERVAL)
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(pollPlayer, player)
				if not ok then
					warn("[EncounterService] poll failed: " .. tostring(err))
				end
			end
		end
	end)
end

return EncounterService
