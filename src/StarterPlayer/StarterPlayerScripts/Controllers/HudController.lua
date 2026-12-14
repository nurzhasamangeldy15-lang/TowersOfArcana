--!strict

--[[
	Compact player HUD, upper left (UI redesign, stage 2): level, HP, Focus, shield, XP.
	Display only: the numbers come from the same ProfileSnapshot / CombatState events as before.
	Event-driven: bars are tweened when a new value arrives; between CombatState events only the Focus
	regeneration is extrapolated, ten times a second and only while Focus is not full.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Levels = require(ReplicatedStorage.Shared.Config.Levels)
local Types = require(ReplicatedStorage.Shared.Types)

type CombatSnapshot = Types.CombatSnapshot
type Profile = Types.Profile

local COLORS = {
	panel = Color3.fromRGB(22, 20, 24),
	stroke = Color3.fromRGB(196, 150, 70),
	track = Color3.fromRGB(12, 11, 14),
	gold = Color3.fromRGB(232, 200, 130),
	text = Color3.fromRGB(240, 234, 224),
	hp = Color3.fromRGB(196, 74, 52),
	hpLow = Color3.fromRGB(232, 56, 40),
	focus = Color3.fromRGB(70, 190, 224),
	xp = Color3.fromRGB(226, 176, 70),
	shield = Color3.fromRGB(134, 226, 255),
}

local BAR_TWEEN = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FOCUS_STEP = 0.1

local HudController = {}

local hpFill: Frame
local hpText: TextLabel
local focusFill: Frame
local focusText: TextLabel
local xpFill: Frame
local levelText: TextLabel
local shieldChip: TextLabel

local latestCombat: CombatSnapshot? = nil
local combatReceivedAt = 0

local function corner(inst: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = inst
end

local function makeBar(parent: Instance, order: number, height: number, color: Color3, withText: boolean): (Frame, TextLabel)
	local track = Instance.new("Frame")
	track.LayoutOrder = order
	track.Size = UDim2.new(1, 0, 0, height)
	track.BackgroundColor3 = COLORS.track
	track.BackgroundTransparency = 0.2
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Parent = parent
	corner(track, math.floor(height / 2))

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Parent = track
	corner(fill, math.floor(height / 2))

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 11
	label.TextColor3 = COLORS.text
	label.TextStrokeTransparency = 0.6
	label.ZIndex = 2
	label.Visible = withText
	label.Parent = track
	return fill, label
end

local function setFill(fill: Frame, ratio: number)
	TweenService:Create(fill, BAR_TWEEN, { Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1) }):Play()
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "CompactHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 2
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.Position = UDim2.fromOffset(12, 8)
	panel.Size = UDim2.fromOffset(230, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = COLORS.panel
	panel.BackgroundTransparency = 0.25
	panel.BorderSizePixel = 0
	panel.Parent = gui
	corner(panel, 10)

	local stroke = Instance.new("UIStroke")
	stroke.Color = COLORS.stroke
	stroke.Transparency = 0.6
	stroke.Thickness = 1
	stroke.Parent = panel

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 7)
	padding.PaddingBottom = UDim.new(0, 7)
	padding.PaddingLeft = UDim.new(0, 9)
	padding.PaddingRight = UDim.new(0, 9)
	padding.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = panel

	-- Phones: smaller HUD.
	local scale = Instance.new("UIScale")
	scale.Parent = panel
	local function updateScale()
		local camera = Workspace.CurrentCamera
		if camera then
			scale.Scale = if camera.ViewportSize.X < 700 then 0.82 else 1
		end
	end
	updateScale()
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end

	local top = Instance.new("Frame")
	top.LayoutOrder = 1
	top.Size = UDim2.new(1, 0, 0, 16)
	top.BackgroundTransparency = 1
	top.Parent = panel

	levelText = Instance.new("TextLabel")
	levelText.Size = UDim2.new(0.5, 0, 1, 0)
	levelText.BackgroundTransparency = 1
	levelText.Font = Enum.Font.GothamBold
	levelText.TextSize = 13
	levelText.TextColor3 = COLORS.gold
	levelText.TextXAlignment = Enum.TextXAlignment.Left
	levelText.Text = "Ур. --"
	levelText.Parent = top

	shieldChip = Instance.new("TextLabel")
	shieldChip.AnchorPoint = Vector2.new(1, 0)
	shieldChip.Position = UDim2.fromScale(1, 0)
	shieldChip.Size = UDim2.new(0.5, 0, 1, 0)
	shieldChip.BackgroundTransparency = 1
	shieldChip.Font = Enum.Font.GothamBold
	shieldChip.TextSize = 12
	shieldChip.TextColor3 = COLORS.shield
	shieldChip.TextXAlignment = Enum.TextXAlignment.Right
	shieldChip.Text = ""
	shieldChip.Visible = false
	shieldChip.Parent = top

	hpFill, hpText = makeBar(panel, 2, 16, COLORS.hp, true)
	focusFill, focusText = makeBar(panel, 3, 13, COLORS.focus, true)
	xpFill = makeBar(panel, 4, 5, COLORS.xp, false)
	xpFill.Size = UDim2.fromScale(0, 1)
end

local function refreshCombat()
	local state = latestCombat
	if state == nil then
		return
	end
	local hpRatio = if state.maxHealth > 0 then math.clamp(state.health / state.maxHealth, 0, 1) else 0
	setFill(hpFill, hpRatio)
	hpFill.BackgroundColor3 = if hpRatio <= 0.35 then COLORS.hpLow else COLORS.hp
	hpText.Text = string.format("%d / %d", math.max(0, math.floor(state.health)), state.maxHealth)

	local elapsed = math.max(0, os.clock() - combatReceivedAt)
	local focus = math.min(state.maxFocus, state.focus + elapsed * state.focusRegen)
	setFill(focusFill, if state.maxFocus > 0 then focus / state.maxFocus else 0)
	focusText.Text = string.format("%d / %d", math.floor(focus), state.maxFocus)

	local shieldRemaining = math.max(0, state.shieldRemaining - elapsed)
	if state.shield > 0 and shieldRemaining > 0 then
		shieldChip.Visible = true
		shieldChip.Text = string.format("Щит %d · %.0fс", state.shield, shieldRemaining)
	else
		shieldChip.Visible = false
	end
end

local function refreshProfile(profile: Profile)
	levelText.Text = string.format("Ур. %d", profile.level)
	if profile.level >= Levels.cap then
		setFill(xpFill, 1)
	else
		setFill(xpFill, if Levels.xpPerLevel > 0 then profile.xp / Levels.xpPerLevel else 0)
	end
end

function HudController.Start(remotes: Folder)
	build()

	local snapshot = remotes:WaitForChild("ProfileSnapshot") :: RemoteEvent
	local combatState = remotes:WaitForChild("CombatState") :: RemoteEvent

	snapshot.OnClientEvent:Connect(function(profile: Profile)
		refreshProfile(profile)
	end)
	combatState.OnClientEvent:Connect(function(state: CombatSnapshot)
		latestCombat = state
		combatReceivedAt = os.clock()
		refreshCombat()
	end)

	-- Focus regeneration and the shield countdown between server updates.
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed < FOCUS_STEP then
			return
		end
		elapsed = 0
		local state = latestCombat
		if state == nil then
			return
		end
		local sinceUpdate = os.clock() - combatReceivedAt
		if state.focus + sinceUpdate * state.focusRegen < state.maxFocus or state.shieldRemaining > sinceUpdate then
			refreshCombat()
		end
	end)
end

return HudController
