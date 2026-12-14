--!strict

--[[
	World labels (UI redesign, stage 1). Server-built BillboardGuis tagged "WorldLabel" (WorldLabelTag) are
	managed here, client-side and visual only (interaction prompts and quests are not touched):
	  - shown only inside the distance of their kind (Config/UiVisibility), fading out near the limit,
	  - hidden behind walls (line-of-sight ray from the camera),
	  - NPCs that matter for an active quest are visible a bit farther and win overlaps,
	  - labels that would overlap on screen: the higher priority one stays, the other fades,
	  - an object with its own ProximityPrompt hands its name over to the prompt once the prompt is in range.
	Not per frame: targets are recomputed ~8 times a second; only labels that are still fading are animated.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Quests = require(ReplicatedStorage.Shared.Config.Quests)
local UiVisibility = require(ReplicatedStorage.Shared.Config.UiVisibility)

local QuestController = require(script.Parent.QuestController)

local TAG = "WorldLabel"
local UPDATE_INTERVAL = 0.12
local FADE_SPEED = 5 -- alpha per second

type Entry = {
	gui: BillboardGui,
	kind: string,
	npcId: string?,
	hasPrompt: boolean,
	base: { [Instance]: { [string]: number } }, -- original transparencies
	alpha: number,
	target: number,
}

local entries: { [BillboardGui]: Entry } = {}
local emphasized: { [string]: boolean } = {}
local animating: { [BillboardGui]: boolean } = {}

local WorldLabelController = {}

local TRANSPARENCY_PROPS = {
	TextLabel = { "TextTransparency", "TextStrokeTransparency", "BackgroundTransparency" },
	Frame = { "BackgroundTransparency" },
	UIStroke = { "Transparency" },
	ImageLabel = { "ImageTransparency", "BackgroundTransparency" },
}

local function captureBase(entry: Entry)
	entry.base = {}
	local function capture(inst: Instance)
		local props = TRANSPARENCY_PROPS[inst.ClassName]
		if props then
			local saved: { [string]: number } = {}
			for _, prop in props do
				saved[prop] = (inst :: any)[prop]
			end
			entry.base[inst] = saved
		end
	end
	for _, descendant in entry.gui:GetDescendants() do
		capture(descendant)
	end
end

local function applyAlpha(entry: Entry)
	local alpha = entry.alpha
	entry.gui.Enabled = alpha > 0.01
	for inst, saved in entry.base do
		for prop, original in saved do
			(inst :: any)[prop] = 1 - (1 - original) * alpha
		end
	end
end

local function register(gui: Instance)
	if not gui:IsA("BillboardGui") or entries[gui] ~= nil then
		return
	end
	local entry: Entry = {
		gui = gui,
		kind = tostring(gui:GetAttribute("UiLabelKind") or "building"),
		npcId = gui:GetAttribute("UiNpcId") :: string?,
		hasPrompt = gui:GetAttribute("UiHasPrompt") == true,
		base = {},
		alpha = 0,
		target = 0,
	}
	captureBase(entry)
	-- Our own distance logic replaces the hard cut. Start invisible; the first update fades it in.
	gui.MaxDistance = math.huge
	entries[gui] = entry
	applyAlpha(entry)
end

local function unregister(gui: Instance)
	entries[gui :: BillboardGui] = nil
	animating[gui :: BillboardGui] = nil
end

local function adorneePosition(gui: BillboardGui): Vector3?
	local adornee = gui.Adornee
	if adornee and adornee:IsA("BasePart") then
		return adornee.Position + gui.StudsOffset
	end
	return nil
end

local function isVisibleFromCamera(entry: Entry, camera: Camera, character: Model?, target: Vector3): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local ignore: { Instance } = {}
	if character then
		table.insert(ignore, character)
	end
	params.FilterDescendantsInstances = ignore
	local origin = camera.CFrame.Position
	local result = Workspace:Raycast(origin, target - origin, params)
	if result == nil then
		return true
	end
	if (result.Position - target).Magnitude < 5 then
		return true
	end
	local adornee = entry.gui.Adornee
	if adornee then
		local model = adornee:FindFirstAncestorOfClass("Model")
		if model ~= nil and entry.kind == "npc" and result.Instance:IsDescendantOf(model) then
			return true
		end
		if result.Instance == adornee then
			return true
		end
	end
	return false
end

local function update()
	local player = Players.LocalPlayer
	local camera = Workspace.CurrentCamera
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if camera == nil or root == nil or not root:IsA("BasePart") then
		return
	end
	local candidates: { UiVisibility.Candidate } = {}
	local candidateEntry: { [string]: Entry } = {}
	local counter = 0

	for gui, entry in entries do
		local position = adorneePosition(gui)
		entry.target = 0
		if position ~= nil then
			local isEmphasized = entry.npcId ~= nil and emphasized[entry.npcId] == true
			local distance = (root.Position - position).Magnitude
			local maxDistance = UiVisibility.MaxDistance(entry.kind, isEmphasized)
			local alpha = UiVisibility.Alpha(distance, maxDistance)
			-- The prompt shows the name when it is in range.
			if entry.hasPrompt and distance <= UiVisibility.promptDistance + 2 then
				alpha = 0
			end
			if alpha > 0 then
				local screen, onScreen = camera:WorldToViewportPoint(position)
				if onScreen and isVisibleFromCamera(entry, camera, character, position) then
					entry.target = alpha
					counter += 1
					local id = tostring(counter)
					candidateEntry[id] = entry
					table.insert(candidates, {
						id = id,
						priority = UiVisibility.Priority(entry.kind, isEmphasized),
						distance = distance,
						x = screen.X,
						y = screen.Y,
						w = gui.Size.X.Offset,
						h = gui.Size.Y.Offset,
					})
				end
			end
		end
	end

	if #candidates > 1 then
		for id in UiVisibility.ResolveOverlaps(candidates) do
			candidateEntry[id].target = 0
		end
	end

	for gui, entry in entries do
		if math.abs(entry.alpha - entry.target) > 0.001 then
			animating[gui] = true
		end
	end
end

local function animate(dt: number)
	for gui in animating do
		local entry = entries[gui]
		if entry == nil then
			animating[gui] = nil
		else
			local step = FADE_SPEED * dt
			if entry.alpha < entry.target then
				entry.alpha = math.min(entry.target, entry.alpha + step)
			else
				entry.alpha = math.max(entry.target, entry.alpha - step)
			end
			applyAlpha(entry)
			if entry.alpha == entry.target then
				animating[gui] = nil
			end
		end
	end
end

local function setQuests(quests: any)
	if typeof(quests) == "table" then
		emphasized = UiVisibility.EmphasizedNpcs(quests, Quests :: any)
	end
end

function WorldLabelController.Start(remotes: Folder)
	for _, gui in CollectionService:GetTagged(TAG) do
		register(gui)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(register)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(unregister)

	if typeof(QuestController.Latest) == "table" then
		setQuests(QuestController.Latest.quests)
	end
	local state = remotes:WaitForChild("QuestState") :: RemoteEvent
	state.OnClientEvent:Connect(function(payload: any)
		if typeof(payload) == "table" then
			setQuests(payload.quests)
		end
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed >= UPDATE_INTERVAL then
			elapsed = 0
			update()
		end
		if next(animating) ~= nil then
			animate(dt)
		end
	end)
end

return WorldLabelController
