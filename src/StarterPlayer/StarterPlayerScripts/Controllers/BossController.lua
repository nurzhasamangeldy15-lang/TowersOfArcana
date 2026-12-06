--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local sharedFolder = ReplicatedStorage:WaitForChild("Shared")
sharedFolder:WaitForChild("Types")

local Types = require(ReplicatedStorage.Shared.Types)

type BossSnapshot = Types.BossSnapshot

local COLORS = {
	panelBg = Color3.fromRGB(20, 14, 18),
	phase1Stroke = Color3.fromRGB(218, 108, 48),
	phase2Stroke = Color3.fromRGB(255, 58, 48),
	titleText = Color3.fromRGB(255, 212, 142),
	phase1BadgeBg = Color3.fromRGB(92, 46, 22),
	phase1BadgeText = Color3.fromRGB(255, 212, 138),
	phase2BadgeBg = Color3.fromRGB(168, 28, 32),
	phase2BadgeText = Color3.fromRGB(255, 240, 216),
	hpTrack = Color3.fromRGB(38, 20, 24),
	phase1HpFill = Color3.fromRGB(216, 76, 38),
	phase2HpFill = Color3.fromRGB(246, 32, 46),
	thresholdTick = Color3.fromRGB(255, 222, 132),
	subTextPhase1 = Color3.fromRGB(204, 194, 198),
	subTextPhase2 = Color3.fromRGB(255, 168, 144),
	alertBg = Color3.fromRGB(34, 12, 14),
}

local BossController = {
	Latest = nil :: BossSnapshot?,
}

local function addCorner(instance: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local function addStroke(instance: GuiObject, color: Color3, thickness: number, transparency: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency or 0
	stroke.Parent = instance
	return stroke
end

function BossController.Start(remotes: Folder)
	local bossStateRemote = remotes:WaitForChild("BossState") :: RemoteEvent

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "BossHudGui"
	screenGui.ResetOnSpawn = false
	screenGui.Parent = playerGui

	local bossFrame = Instance.new("Frame")
	bossFrame.Name = "BossHealthBar"
	bossFrame.Size = UDim2.fromOffset(420, 0)
	bossFrame.AutomaticSize = Enum.AutomaticSize.Y
	bossFrame.Position = UDim2.new(0.5, -210, 0, 62)
	bossFrame.BackgroundColor3 = COLORS.panelBg
	bossFrame.BackgroundTransparency = 0.1
	bossFrame.BorderSizePixel = 0
	bossFrame.Visible = false
	bossFrame.Parent = screenGui
	addCorner(bossFrame, 8)
	local frameStroke = addStroke(bossFrame, COLORS.phase1Stroke, 1.5, 0.15)

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 7)
	pad.PaddingBottom = UDim.new(0, 7)
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = bossFrame

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 5)
	layout.Parent = bossFrame

	local headerRow = Instance.new("Frame")
	headerRow.Size = UDim2.new(1, 0, 0, 20)
	headerRow.BackgroundTransparency = 1
	headerRow.LayoutOrder = 1
	headerRow.Parent = bossFrame

	local bossNameLabel = Instance.new("TextLabel")
	bossNameLabel.Size = UDim2.new(1, -155, 1, 0)
	bossNameLabel.BackgroundTransparency = 1
	bossNameLabel.Font = Enum.Font.GothamBold
	bossNameLabel.TextSize = 14
	bossNameLabel.TextColor3 = COLORS.titleText
	bossNameLabel.TextXAlignment = Enum.TextXAlignment.Left
	bossNameLabel.Text = "BOSS  |  CINDERMOTE"
	bossNameLabel.Parent = headerRow

	local phaseBadge = Instance.new("TextLabel")
	phaseBadge.Size = UDim2.fromOffset(148, 20)
	phaseBadge.Position = UDim2.new(1, -148, 0, 0)
	phaseBadge.BackgroundColor3 = COLORS.phase1BadgeBg
	phaseBadge.BorderSizePixel = 0
	phaseBadge.Font = Enum.Font.GothamBold
	phaseBadge.TextSize = 11
	phaseBadge.TextColor3 = COLORS.phase1BadgeText
	phaseBadge.Text = "PHASE 1"
	phaseBadge.Parent = headerRow
	addCorner(phaseBadge, 5)

	local hpTrack = Instance.new("Frame")
	hpTrack.Size = UDim2.new(1, 0, 0, 20)
	hpTrack.BackgroundColor3 = COLORS.hpTrack
	hpTrack.BorderSizePixel = 0
	hpTrack.ClipsDescendants = true
	hpTrack.LayoutOrder = 2
	hpTrack.Parent = bossFrame
	addCorner(hpTrack, 5)

	local hpFill = Instance.new("Frame")
	hpFill.Size = UDim2.fromScale(1, 1)
	hpFill.BackgroundColor3 = COLORS.phase1HpFill
	hpFill.BorderSizePixel = 0
	hpFill.ZIndex = 1
	hpFill.Parent = hpTrack
	addCorner(hpFill, 5)

	local thresholdTick = Instance.new("Frame")
	thresholdTick.Name = "Phase2ThresholdMark"
	thresholdTick.Size = UDim2.new(0, 2, 1, 0)
	thresholdTick.Position = UDim2.new(0.5, -1, 0, 0)
	thresholdTick.BackgroundColor3 = COLORS.thresholdTick
	thresholdTick.BackgroundTransparency = 0.25
	thresholdTick.BorderSizePixel = 0
	thresholdTick.ZIndex = 2
	thresholdTick.Parent = hpTrack

	local hpText = Instance.new("TextLabel")
	hpText.Size = UDim2.fromScale(1, 1)
	hpText.BackgroundTransparency = 1
	hpText.Font = Enum.Font.GothamBold
	hpText.TextSize = 11
	hpText.TextColor3 = Color3.fromRGB(255, 255, 255)
	hpText.Text = "1500 / 1500"
	hpText.ZIndex = 3
	hpText.Parent = hpTrack

	local subInfoLabel = Instance.new("TextLabel")
	subInfoLabel.Size = UDim2.new(1, 0, 0, 15)
	subInfoLabel.BackgroundTransparency = 1
	subInfoLabel.Font = Enum.Font.Gotham
	subInfoLabel.TextSize = 11
	subInfoLabel.TextColor3 = COLORS.subTextPhase1
	subInfoLabel.TextXAlignment = Enum.TextXAlignment.Left
	subInfoLabel.Text = "Phase 1: Basic Assault"
	subInfoLabel.LayoutOrder = 3
	subInfoLabel.Parent = bossFrame

	local phaseAlert = Instance.new("Frame")
	phaseAlert.Name = "PhaseAlert"
	phaseAlert.Size = UDim2.fromOffset(360, 0)
	phaseAlert.AutomaticSize = Enum.AutomaticSize.Y
	phaseAlert.Position = UDim2.new(0.5, -180, 0, 140)
	phaseAlert.BackgroundColor3 = COLORS.alertBg
	phaseAlert.BackgroundTransparency = 0.1
	phaseAlert.BorderSizePixel = 0
	phaseAlert.Visible = false
	phaseAlert.Parent = screenGui
	addCorner(phaseAlert, 7)
	addStroke(phaseAlert, COLORS.phase2Stroke, 1.5, 0.1)

	local alertPad = Instance.new("UIPadding")
	alertPad.PaddingTop = UDim.new(0, 5)
	alertPad.PaddingBottom = UDim.new(0, 5)
	alertPad.PaddingLeft = UDim.new(0, 10)
	alertPad.PaddingRight = UDim.new(0, 10)
	alertPad.Parent = phaseAlert

	local alertLabel = Instance.new("TextLabel")
	alertLabel.Size = UDim2.new(1, 0, 0, 18)
	alertLabel.BackgroundTransparency = 1
	alertLabel.Font = Enum.Font.GothamBold
	alertLabel.TextSize = 12
	alertLabel.TextColor3 = COLORS.phase2BadgeText
	alertLabel.Text = "PHASE 2: ENRAGED!"
	alertLabel.Parent = phaseAlert

	local alertSerial = 0
	local lastBossId: string? = nil
	local lastPhase = 0

	local function showPhaseAlert(text: string)
		alertSerial += 1
		local current = alertSerial
		alertLabel.Text = text
		phaseAlert.Visible = true
		task.delay(4, function()
			if alertSerial == current and phaseAlert.Parent then
				phaseAlert.Visible = false
			end
		end)
	end

	local function render(payload: BossSnapshot?)
		if not payload or not payload.active or payload.maxHealth <= 0 then
			bossFrame.Visible = false
			phaseAlert.Visible = false
			lastBossId = nil
			lastPhase = 0
			return
		end

		local isPhase2 = payload.phase >= 2
		local bossDisplayName = string.upper(payload.name or "BOSS")
		bossNameLabel.Text = "BOSS  |  " .. bossDisplayName

		local ratio = math.clamp(payload.health / payload.maxHealth, 0, 1)
		local pct = math.floor(ratio * 100 + 0.5)
		hpFill.Size = UDim2.fromScale(ratio, 1)
		hpText.Text = string.format("%d / %d  (%d%%)", math.ceil(payload.health), payload.maxHealth, pct)

		if isPhase2 then
			frameStroke.Color = COLORS.phase2Stroke
			hpFill.BackgroundColor3 = COLORS.phase2HpFill
			phaseBadge.BackgroundColor3 = COLORS.phase2BadgeBg
			phaseBadge.TextColor3 = COLORS.phase2BadgeText
			phaseBadge.Text = "PHASE 2: ENRAGED"
			subInfoLabel.TextColor3 = COLORS.subTextPhase2
		else
			frameStroke.Color = COLORS.phase1Stroke
			hpFill.BackgroundColor3 = COLORS.phase1HpFill
			phaseBadge.BackgroundColor3 = COLORS.phase1BadgeBg
			phaseBadge.TextColor3 = COLORS.phase1BadgeText
			phaseBadge.Text = "PHASE 1"
			subInfoLabel.TextColor3 = COLORS.subTextPhase1
		end

		local phaseDesc = payload.phaseName or (if isPhase2 then "Phase 2: Enraged" else "Phase 1: Basic Assault")
		subInfoLabel.Text =
			string.format("%s  |  %d DMG  |  %.2fs Interval", phaseDesc, payload.damage, payload.attackInterval)

		if payload.bossId == lastBossId and lastPhase == 1 and payload.phase >= 2 then
			showPhaseAlert(
				string.format("%s ENRAGED! (%d DMG / %.2fs)", payload.name or "Boss", payload.damage, payload.attackInterval)
			)
		end

		lastBossId = payload.bossId
		lastPhase = payload.phase
		bossFrame.Visible = true
	end

	bossStateRemote.OnClientEvent:Connect(function(payload: BossSnapshot)
		BossController.Latest = payload
		render(payload)
	end)

	render(BossController.Latest)
end

return BossController
