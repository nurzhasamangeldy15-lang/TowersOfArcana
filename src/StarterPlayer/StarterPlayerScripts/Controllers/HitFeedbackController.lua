--!strict

local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

type ActiveFeedback = {
	kind: "number" | "flash",
	step: (now: number) -> boolean,
	cleanup: () -> (),
}

local DAMAGE_NUMBER_DURATION = 0.95 -- Within 0.75-1.5s requirement
local FLASH_DURATION = 0.11 -- Within 0.05-0.15s requirement
local MAX_RENDER_DISTANCE = 260
local MAX_ACTIVE_NUMBERS = 48
local MAX_ACTIVE_FLASHES = 20

local NORMAL_COLOR = Color3.fromRGB(255, 255, 255)
local CRIT_COLOR = Color3.fromRGB(255, 224, 64)
local STROKE_COLOR = Color3.fromRGB(16, 12, 20)

local HitFeedbackController = {}

local targetModels: { [string]: Model } = {}
local activeEffects: { ActiveFeedback } = {}
local activeFlashByModel: { [Model]: ActiveFeedback } = {}
local renderConn: RBXScriptConnection? = nil
local feedbackFolder: Folder? = nil
local recentStackIndex = 0
local lastSpawnAt = 0

local function getFeedbackFolder(): Folder
	if feedbackFolder and feedbackFolder.Parent == Workspace then
		return feedbackFolder
	end
	local existing = Workspace:FindFirstChild("CombatHitFeedback")
	if existing and existing:IsA("Folder") then
		feedbackFolder = existing
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "CombatHitFeedback"
	folder.Parent = Workspace
	feedbackFolder = folder
	return folder
end

local function isWithinRenderDistance(position: Vector3): boolean
	local camera = Workspace.CurrentCamera
	if not camera then
		return true
	end
	return (camera.CFrame.Position - position).Magnitude <= MAX_RENDER_DISTANCE
end

local function indexModel(instance: Instance)
	if not instance:IsA("Model") then
		return
	end
	local function sync()
		local targetId = instance:GetAttribute("TargetId")
		if typeof(targetId) == "string" and targetId ~= "" then
			targetModels[targetId] = instance
		end
	end
	sync()
	instance:GetAttributeChangedSignal("TargetId"):Connect(sync)
end

local function unindexModel(instance: Instance)
	if not instance:IsA("Model") then
		return
	end
	local targetId = instance:GetAttribute("TargetId")
	if typeof(targetId) == "string" and targetModels[targetId] == instance then
		targetModels[targetId] = nil
	end
	activeFlashByModel[instance] = nil
end

local function resolveTargetModel(targetId: string): Model?
	if targetId == "" then
		return nil
	end
	local cached = targetModels[targetId]
	if cached and cached.Parent == Workspace and cached:GetAttribute("TargetId") == targetId then
		return cached
	end
	for _, child in Workspace:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("TargetId") == targetId then
			targetModels[targetId] = child
			return child
		end
	end
	return nil
end

local function stepEffects()
	local now = os.clock()
	local index = 1
	while index <= #activeEffects do
		local entry = activeEffects[index]
		local keep = entry.step(now)
		if keep then
			index += 1
		else
			entry.cleanup()
			local last = #activeEffects
			activeEffects[index] = activeEffects[last]
			activeEffects[last] = nil
		end
	end
	if #activeEffects == 0 and renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end
end

local function enforceCap(kind: "number" | "flash", limit: number)
	local count = 0
	for _, entry in activeEffects do
		if entry.kind == kind then
			count += 1
		end
	end
	if count < limit then
		return
	end
	for idx, entry in activeEffects do
		if entry.kind == kind then
			entry.cleanup()
			table.remove(activeEffects, idx)
			return
		end
	end
end

local function addEffect(entry: ActiveFeedback)
	enforceCap(entry.kind, if entry.kind == "number" then MAX_ACTIVE_NUMBERS else MAX_ACTIVE_FLASHES)
	table.insert(activeEffects, entry)
	if not renderConn then
		renderConn = RunService.RenderStepped:Connect(stepEffects)
	end
end

function HitFeedbackController.FlashEnemy(targetId: string, outlineColor: Color3?)
	local model = resolveTargetModel(targetId)
	if not model or not model.Parent then
		return
	end

	local prev = activeFlashByModel[model]
	if prev then
		prev.cleanup()
	end
	local existing = model:FindFirstChild("CombatHitFlash")
	if existing then
		existing:Destroy()
	end

	local highlight = Instance.new("Highlight")
	highlight.Name = "CombatHitFlash"
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.OutlineColor = outlineColor or Color3.fromRGB(255, 224, 160)
	highlight.FillTransparency = 0.15
	highlight.OutlineTransparency = 0.05
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Adornee = model
	highlight.Parent = model
	Debris:AddItem(highlight, FLASH_DURATION + 0.1)

	local startedAt = os.clock()
	local cleaned = false
	local entry: ActiveFeedback
	entry = {
		kind = "flash",
		step = function(now: number): boolean
			if cleaned or not highlight.Parent or not model.Parent then
				return false
			end
			local alpha = math.clamp((now - startedAt) / FLASH_DURATION, 0, 1)
			highlight.FillTransparency = 0.15 + 0.85 * alpha
			highlight.OutlineTransparency = 0.05 + 0.95 * alpha
			return alpha < 1
		end,
		cleanup = function()
			if cleaned then
				return
			end
			cleaned = true
			if activeFlashByModel[model] == entry then
				activeFlashByModel[model] = nil
			end
			if highlight.Parent then
				highlight:Destroy()
			end
		end,
	}

	activeFlashByModel[model] = entry
	addEffect(entry)
end

function HitFeedbackController.SpawnDamageNumber(position: Vector3, damage: number, isCrit: boolean?)
	if damage <= 0 or not isWithinRenderDistance(position) then
		return
	end

	local now = os.clock()
	if now - lastSpawnAt <= 0.18 then
		recentStackIndex = (recentStackIndex + 1) % 6
	else
		recentStackIndex = 0
	end
	lastSpawnAt = now

	local spreadX = ((recentStackIndex % 3) - 1) * 0.7 + (math.random(-5, 5) * 0.06)
	local spreadY = 2.3 + math.floor(recentStackIndex / 3) * 0.65
	local spreadZ = math.random(-6, 6) * 0.06
	local startPos = position + Vector3.new(spreadX, spreadY, spreadZ)

	local anchor = Instance.new("Part")
	anchor.Name = "DamageNumberAnchor"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.CFrame = CFrame.new(startPos)
	anchor.Parent = getFeedbackFolder()
	Debris:AddItem(anchor, DAMAGE_NUMBER_DURATION + 0.2)

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(104, 36)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 140
	billboard.Adornee = anchor
	billboard.Parent = anchor

	local crit = isCrit == true
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = if crit then 21 else 16
	label.TextColor3 = if crit then CRIT_COLOR else NORMAL_COLOR
	label.TextStrokeColor3 = STROKE_COLOR
	label.TextStrokeTransparency = 0.2
	local rounded = math.floor(damage + 0.5)
	label.Text = if crit then (tostring(rounded) .. "!") else tostring(rounded)
	label.Parent = billboard

	local startedAt = now
	local cleaned = false
	addEffect({
		kind = "number",
		step = function(frameNow: number): boolean
			if cleaned or not anchor.Parent then
				return false
			end
			local alpha = math.clamp((frameNow - startedAt) / DAMAGE_NUMBER_DURATION, 0, 1)
			local eased = 1 - (1 - alpha) * (1 - alpha)
			anchor.CFrame = CFrame.new(startPos + Vector3.new(0, 2.3 * eased, 0))
			local fade = math.clamp((alpha - 0.3) / 0.7, 0, 1)
			label.TextTransparency = fade
			label.TextStrokeTransparency = 0.2 + 0.8 * fade
			return alpha < 1
		end,
		cleanup = function()
			if cleaned then
				return
			end
			cleaned = true
			if anchor.Parent then
				anchor:Destroy()
			end
		end,
	})
end

function HitFeedbackController.TriggerHit(
	targetId: string,
	position: Vector3,
	damage: number,
	isCrit: boolean?,
	outlineColor: Color3?
)
	HitFeedbackController.FlashEnemy(targetId, outlineColor)
	HitFeedbackController.SpawnDamageNumber(position, damage, isCrit)
end

function HitFeedbackController.Start(_remotes: Folder)
	for _, child in Workspace:GetChildren() do
		indexModel(child)
	end
	Workspace.ChildAdded:Connect(indexModel)
	Workspace.ChildRemoved:Connect(unindexModel)
end

return HitFeedbackController
