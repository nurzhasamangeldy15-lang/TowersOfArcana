--!strict

--[[
	NPC service (docs/QUEST_SYSTEM.md stage 5): interactive NPCs, dialogue, quest hand-in.
	The client only displays what the server sends and asks for "accept", "turnin" or "close".
	For every request the server checks that the NPC exists, that the player stands next to it,
	and that the requested action is the one the quest state allows right now.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local Types = require(ReplicatedStorage.Shared.Types)
local Npcs = require(ReplicatedStorage.Shared.Config.Npcs)
local Orders = require(ReplicatedStorage.Shared.Config.Orders)
local OrderRules = require(ReplicatedStorage.Shared.OrderRules)
local Dialogues = require(ReplicatedStorage.Shared.Config.Dialogues)
local Quests = require(ReplicatedStorage.Shared.Config.Quests)
local DialogueRules = require(ReplicatedStorage.Shared.DialogueRules)
local QuestEngine = require(ReplicatedStorage.Shared.QuestEngine)
local StaffData = require(ReplicatedStorage.Shared.StaffData)
local PlayerDataService = require(script.Parent.PlayerDataService)
local WorldLabelTag = require(script.Parent.WorldLabelTag)
local CharacterModelBuilder = require(script.Parent.Parent.Internal.CharacterModelBuilder)
local QuestService = require(script.Parent.QuestService)
local OrderService = require(script.Parent.OrderService)

type ActionResult = Types.ActionResult

local REQUEST_COOLDOWN = 0.5
local started = false
local anchors: { [string]: BasePart } = {}
local lastRequestAt: { [Player]: number } = {}

local NpcService = {
	Name = "NpcService",
}

local function rateLimited(player: Player): boolean
	local now = os.clock()
	local last = lastRequestAt[player]
	if last ~= nil and now - last < REQUEST_COOLDOWN then
		return true
	end
	lastRequestAt[player] = now
	return false
end

local function makePart(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = true
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	if shape then
		part.Shape = shape
	end
	part.Parent = parent
	return part
end

local function attachNameplate(head: BasePart, npcId: string, name: string, title: string, color: Color3)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Nameplate"
	gui.Adornee = head
	gui.Size = UDim2.fromOffset(160, 36)
	gui.StudsOffset = Vector3.new(0, 2.2, 0)
	gui.Parent = head
	WorldLabelTag.Tag(gui, "npc", { npcId = npcId, hasPrompt = true })

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, 0, 0.55, 0)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 15
	nameLabel.TextColor3 = color
	nameLabel.TextStrokeTransparency = 0.4
	nameLabel.Text = name
	nameLabel.Parent = gui

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Position = UDim2.fromScale(0, 0.55)
	titleLabel.Size = UDim2.new(1, 0, 0.45, 0)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.Gotham
	titleLabel.TextSize = 11
	titleLabel.TextColor3 = Color3.fromRGB(210, 205, 198)
	titleLabel.TextStrokeTransparency = 0.5
	titleLabel.Text = title
	titleLabel.Parent = gui
end

-- Resolve exact standing ground/floor surface under NPC (ignoring upper floors, stairs, tables or convex hulls).
local function resolveFloorTop(pos: Vector3): number
	local refuge = Workspace:FindFirstChild("TheRefuge")
	if refuge then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { refuge }
		local hit = Workspace:Raycast(Vector3.new(pos.X, 3.2, pos.Z), Vector3.new(0, -10, 0), params)
		if hit and hit.Position.Y <= 0.85 then
			return hit.Position.Y
		end
	end
	return 0.12
end

-- Stylized R15-proportioned character model (automatically replaced if Studio Asset model exists).
local function buildFigure(def: Npcs.NpcDef, parent: Instance): BasePart
	local floorTop = resolveFloorTop(def.position)
	local facing = CFrame.lookAt(
		Vector3.new(def.position.X, floorTop, def.position.Z),
		Vector3.new(def.lookAt.X, floorTop, def.lookAt.Z)
	)
	local _model, body, head = CharacterModelBuilder.BuildNpcModel(def.id, def.name, def.title, facing, parent)
	attachNameplate(head, def.id, def.name, def.title, def.accentColor)
	return body
end

local function partHalfY(part: BasePart): number
	local cf = part.CFrame
	local sz = part.Size
	return (math.abs(cf.XVector.Y) * sz.X + math.abs(cf.YVector.Y) * sz.Y + math.abs(cf.ZVector.Y) * sz.Z) * 0.5
end

local function measureCharacterHeight(character: Model): number?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local head = character:FindFirstChild("Head")
	if not humanoid or not (head and head:IsA("BasePart")) then
		return nil
	end
	local soleY: number? = nil
	for _, footName in { "LeftFoot", "RightFoot", "Left Leg", "Right Leg" } do
		local limb = character:FindFirstChild(footName)
		if limb and limb:IsA("BasePart") then
			local y = limb.Position.Y - partHalfY(limb)
			if soleY == nil or y < soleY then
				soleY = y
			end
		end
	end
	if not soleY then
		local hrp = character:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			soleY = hrp.Position.Y - (hrp.Size.Y * 0.5 + humanoid.HipHeight)
		end
	end
	if not soleY then
		return nil
	end
	local h = (head.Position.Y + partHalfY(head)) - soleY
	if h < 4.0 or h > 9.0 then
		return nil
	end
	return math.clamp(h, 5.4, 7.4)
end

local calibratedHeight = false

local function calibrateNpcsToPlayerHeight(targetHeight: number)
	if calibratedHeight then
		return
	end
	local npcsFolder = Workspace:FindFirstChild("Npcs")
	if not npcsFolder then
		return
	end
	calibratedHeight = true
	for _, npcModel in npcsFolder:GetChildren() do
		if npcModel:IsA("Model") then
			local floorY, _, curHeight = CharacterModelBuilder.GetNpcHeightBounds(npcModel)
			if curHeight > 0.5 and math.abs(curHeight - targetHeight) > 0.08 then
				local factor = targetHeight / curHeight
				npcModel:ScaleTo(npcModel:GetScale() * factor)
				local newBottomY = CharacterModelBuilder.GetNpcHeightBounds(npcModel)
				if math.abs(floorY - newBottomY) > 0.005 then
					npcModel:PivotTo(npcModel:GetPivot() + Vector3.new(0, floorY - newBottomY, 0))
				end
				npcModel:SetAttribute("RigCalibrated", (npcModel:GetAttribute("RigCalibrated") or 0) + 1)
			end
		end
	end
end

local function findAnchor(path: { string }): BasePart?
	local node: Instance? = Workspace:FindFirstChild("CinderSanctum")
	for _, name in path do
		if node == nil then
			return nil
		end
		node = node:FindFirstChild(name)
	end
	if node and node:IsA("BasePart") then
		return node
	end
	return nil
end

local function playerRoot(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

function NpcService:IsNear(player: Player, npcId: string): boolean
	local anchor = anchors[npcId]
	local root = playerRoot(player)
	if not anchor or not anchor.Parent or not root then
		return false
	end
	return (root.Position - anchor.Position).Magnitude <= Npcs.serverMaxDistance
end

local function dialogRemote(): RemoteEvent?
	local folder = ReplicatedStorage:FindFirstChild(Net.FolderName)
	local remote = if folder then folder:FindFirstChild("DialogOpen") else nil
	if remote and remote:IsA("RemoteEvent") then
		return remote
	end
	return nil
end

-- Builds what the player should hear from this NPC right now, from the live quest state.
local function selectionFor(player: Player, npcId: string): DialogueRules.Selection?
	local profile = PlayerDataService:GetProfile(player)
	if not profile then
		return nil
	end
	local tokens = { capacity = tostring(StaffData.CapacityForSlot("primary")) }
	return DialogueRules.Select(npcId, function(questId: string): string
		local def = Quests[questId]
		if not def then
			return "locked"
		end
		return QuestEngine.Status(profile, questId, def, Quests)
	end, Quests, Dialogues.quests, Dialogues.idle, tokens, profile.flags, Dialogues.idleByFlag)
end

local function payloadFor(npcId: string, selection: DialogueRules.Selection): any
	local def = Npcs.defs[npcId]
	local anchor = anchors[npcId]
	return {
		npcId = npcId,
		name = def.name,
		title = def.title,
		position = if anchor then anchor.Position else def.position,
		kind = selection.kind,
		questId = selection.questId,
		lines = selection.lines,
		buttonLabel = selection.buttonLabel,
		action = selection.action,
	}
end

local function orderEnvoyRemote(): RemoteEvent?
	local folder = ReplicatedStorage:FindFirstChild(Net.FolderName)
	local remote = if folder then folder:FindFirstChild("OrderEnvoyOpen") else nil
	if remote and remote:IsA("RemoteEvent") then
		return remote
	end
	return nil
end

local function openDialog(player: Player, npcId: string)
	if rateLimited(player) or not NpcService:IsNear(player, npcId) then
		return
	end
	-- During quest 11 ("Выбор"), interacting with an Order envoy opens that Order's choice dialogue directly.
	local orderDef = Orders.GetByEnvoyId(npcId)
	if orderDef then
		local profile = PlayerDataService:GetProfile(player)
		if OrderRules.CanChoose(profile, orderDef.id) then
			local envoyRemote = orderEnvoyRemote()
			local npcDef = Npcs.defs[npcId]
			local anchor = anchors[npcId]
			if envoyRemote and npcDef then
				envoyRemote:FireClient(player, {
					orderId = orderDef.id,
					envoyId = npcId,
					name = npcDef.name,
					position = if anchor then anchor.Position else npcDef.position,
				})
				return
			end
		end
	end
	-- Talking to the NPC counts for "talk" objectives (a quest that is active and waits for this NPC).
	QuestService:ReportEvent(player, "talk", npcId, 1)
	local selection = selectionFor(player, npcId)
	local remote = dialogRemote()
	if selection and remote then
		remote:FireClient(player, payloadFor(npcId, selection))
	end
end

local function handleAction(player: Player, npcId: any, action: any, questId: any): { [string]: any }
	if typeof(npcId) ~= "string" or typeof(action) ~= "string" or Npcs.defs[npcId] == nil then
		return { ok = false, error = "no_npc" }
	end
	if action == "close" then
		return { ok = true }
	end
	if rateLimited(player) then
		return { ok = false, error = "rate_limited" }
	end
	if not NpcService:IsNear(player, npcId) then
		return { ok = false, error = "no_npc" }
	end
	local selection = selectionFor(player, npcId)
	if not selection or selection.action == nil or selection.action ~= action or selection.questId ~= questId then
		return { ok = false, error = "bad_action" }
	end

	local questToUse = selection.questId :: string
	if action == "accept" then
		local result = QuestService:Accept(player, questToUse)
		if not result.ok then
			return { ok = false, error = result.error }
		end
		-- The conversation itself is part of accepting: a "talk" objective for this NPC counts now.
		QuestService:ReportEvent(player, "talk", npcId, 1)
		local nextSelection = selectionFor(player, npcId)
		if nextSelection and nextSelection.kind ~= "idle" then
			return { ok = true, dialog = payloadFor(npcId, nextSelection) }
		end
		return { ok = true }
	elseif action == "turnin" then
		local result = QuestService:TurnIn(player, questToUse)
		if not result.ok then
			return { ok = false, error = result.error }
		end
		return { ok = true, turnedIn = questToUse }
	end
	return { ok = false, error = "bad_action" }
end

function NpcService:Init() end

function NpcService:Start()
	if started then
		return
	end
	started = true

	local folder = Instance.new("Folder")
	folder.Name = "Npcs"
	folder.Parent = Workspace

	for npcId, def in Npcs.defs do
		local anchor: BasePart? = if def.anchor then findAnchor(def.anchor) else nil
		if anchor == nil then
			anchor = buildFigure(def, folder)
		end
		local part = anchor :: BasePart
		anchors[npcId] = part

		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "TalkPrompt"
		prompt.ActionText = "Говорить"
		prompt.ObjectText = def.name
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = Npcs.interactDistance
		prompt.RequiresLineOfSight = false
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.Parent = part
		prompt.Triggered:Connect(function(player: Player)
			openDialog(player, npcId)
		end)
	end

	QuestService:SetNpcChecker(function(player: Player, npcId: string): boolean
		return NpcService:IsNear(player, npcId)
	end)
	OrderService:SetNpcChecker(function(player: Player, npcId: string): boolean
		return NpcService:IsNear(player, npcId)
	end)

	local function watchAppearance(player: Player)
		local function tryCalibrate(character: Model?)
			if calibratedHeight or not character or not character.Parent then
				return
			end
			task.delay(0.2, function()
				if not calibratedHeight and character.Parent then
					local h = measureCharacterHeight(character)
					if h then
						calibrateNpcsToPlayerHeight(h)
					end
				end
			end)
		end
		player.CharacterAppearanceLoaded:Connect(tryCalibrate)
		player.CharacterAdded:Connect(function(char: Model)
			task.delay(0.75, function()
				tryCalibrate(char)
			end)
		end)
		if player.Character then
			tryCalibrate(player.Character)
		end
	end
	Players.PlayerAdded:Connect(watchAppearance)
	for _, player in Players:GetPlayers() do
		watchAppearance(player)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		lastRequestAt[player] = nil
	end)

	local remotes = ReplicatedStorage:FindFirstChild(Net.FolderName)
	local requestAction = if remotes then remotes:FindFirstChild("RequestDialogAction") else nil
	if requestAction and requestAction:IsA("RemoteFunction") then
		requestAction.OnServerInvoke = function(player: Player, npcId: any, action: any, questId: any): any
			return handleAction(player, npcId, action, questId)
		end
	end
end

function NpcService:OnPlayerReady(_player: Player) end

return NpcService
