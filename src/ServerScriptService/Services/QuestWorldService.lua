--!strict

--[[
	World-based quest sources (docs/QUEST_SYSTEM.md section 3): "reach" and "inspect".
	  reach:   the server checks the player's position against the named areas of Config/Areas.lua every 0.5 s,
	           only for areas that a quest objective is waiting for right now (QuestEngine.PendingTargets).
	  inspect: a ProximityPrompt on the object (Config/Inspectables.lua). The server checks the object, the
	           distance and that the player is alive; the quest engine only counts it when an active quest is
	           waiting for exactly this object, and an inspect objective has count 1, so repeating it adds nothing.
	The client never reports arrival or inspection: there is no remote for it. Progress is stored in the
	player's quest record, so the state of an object is individual for each player.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Areas = require(ReplicatedStorage.Shared.Config.Areas)
local Inspectables = require(ReplicatedStorage.Shared.Config.Inspectables)
local Quests = require(ReplicatedStorage.Shared.Config.Quests)
local Refuge = require(ReplicatedStorage.Shared.Config.Refuge)
local QuestEngine = require(ReplicatedStorage.Shared.QuestEngine)
local PlayerDataService = require(script.Parent.PlayerDataService)
local QuestService = require(script.Parent.QuestService)

local POLL_INTERVAL = 0.5
local REQUEST_COOLDOWN = 0.5

local QuestWorldService = {
	Name = "QuestWorldService",
}

local started = false
local pendingReach: { [Player]: { [string]: boolean } } = {}
local lastInspectAt: { [Player]: number } = {}
local anchors: { [string]: BasePart } = {}

local function playerRoot(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function isAlive(player: Player): boolean
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	return humanoid ~= nil and humanoid.Health > 0
end

-- Which areas does an active quest wait for right now? Recomputed after every quest state change.
local function refreshPending(player: Player)
	local profile = PlayerDataService:GetProfile(player)
	if not profile then
		pendingReach[player] = nil
		return
	end
	local targets = QuestEngine.PendingTargets(profile, Quests, "reach")
	pendingReach[player] = if next(targets) ~= nil then targets else nil
end

local function pollReach()
	for _, player in Players:GetPlayers() do
		local targets = pendingReach[player]
		local root = if targets then playerRoot(player) else nil
		if targets and root and isAlive(player) then
			for areaId in targets do
				if Areas.IsInside(areaId, root.Position) then
					-- Reporting changes the quest state, which refreshes the pending set (the area drops out).
					QuestService:ReportEvent(player, "reach", areaId, 1)
				end
			end
		end
	end
end

local function rateLimited(player: Player): boolean
	local now = os.clock()
	local last = lastInspectAt[player]
	if last ~= nil and now - last < REQUEST_COOLDOWN then
		return true
	end
	lastInspectAt[player] = now
	return false
end

local function inspect(player: Player, inspectableId: string)
	local def = Inspectables.defs[inspectableId]
	local anchor = anchors[inspectableId]
	if def == nil or anchor == nil or not anchor.Parent then
		return
	end
	if rateLimited(player) or not isAlive(player) then
		return
	end
	local root = playerRoot(player)
	if root == nil or (root.Position - anchor.Position).Magnitude > Inspectables.serverMaxDistance then
		return
	end
	QuestService:ReportEvent(player, "inspect", inspectableId, 1)
end

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, options: { shape: Enum.PartType?, neon: boolean?, transparency: number?, collide: boolean? }?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Anchored = true
	p.CanCollide = if options and options.collide ~= nil then options.collide else false
	p.Material = if options and options.neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.Color = color
	if options and options.shape then
		p.Shape = options.shape
	end
	if options and options.transparency then
		p.Transparency = options.transparency
	end
	p.Parent = parent
	return p
end

-- Greybox sigil: a dim disc on the floor with a thin light column. Replaced by real art later; the prompt stays on the disc.
local function buildSigil(def: Inspectables.InspectableDef, parent: Instance): BasePart
	local model = Instance.new("Model")
	model.Name = "Inspectable_" .. def.id
	model.Parent = parent
	local base = CFrame.new(def.position.X, Refuge.groundTopY + 0.15, def.position.Z)
	local violet = Color3.fromRGB(150, 110, 220)
	local disc = part(model, "Anchor", Vector3.new(0.3, 12, 12), base * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(46, 38, 62), { shape = Enum.PartType.Cylinder })
	part(model, "Ring", Vector3.new(0.35, 9, 9), base * CFrame.new(0, 0.05, 0) * CFrame.Angles(0, 0, math.pi / 2), violet, { shape = Enum.PartType.Cylinder, neon = true, transparency = 0.5 })
	part(model, "Core", Vector3.new(0.4, 3, 3), base * CFrame.new(0, 0.1, 0) * CFrame.Angles(0, 0, math.pi / 2), violet, { shape = Enum.PartType.Cylinder, neon = true, transparency = 0.2 })
	part(model, "Column", Vector3.new(0.8, 9, 0.8), base * CFrame.new(0, 4.5, 0), violet, { neon = true, transparency = 0.65 })
	return disc
end

function QuestWorldService:Init() end

function QuestWorldService:Start()
	if started then
		return
	end
	started = true

	local folder = Instance.new("Folder")
	folder.Name = "Inspectables"
	folder.Parent = Workspace

	for inspectableId, def in Inspectables.defs do
		local anchor = buildSigil(def, folder)
		anchors[inspectableId] = anchor
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "InspectPrompt"
		prompt.ActionText = def.actionText
		prompt.ObjectText = def.name
		prompt.HoldDuration = 0.4
		prompt.MaxActivationDistance = Inspectables.interactDistance
		prompt.RequiresLineOfSight = false
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.Parent = anchor
		prompt.Triggered:Connect(function(player: Player)
			inspect(player, inspectableId)
		end)
	end

	QuestService.StateChanged:Connect(function(player: Player)
		refreshPending(player)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		pendingReach[player] = nil
		lastInspectAt[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(POLL_INTERVAL)
			local ok, err = pcall(pollReach)
			if not ok then
				warn(string.format("[QuestWorldService] reach poll failed: %s", tostring(err)))
			end
		end
	end)
end

function QuestWorldService:OnPlayerReady(player: Player)
	refreshPending(player)
end

return QuestWorldService
