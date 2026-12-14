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
local Workspace = game:GetService("Workspace")

local Levels = require(ReplicatedStorage.Shared.Config.Levels)
local Types = require(ReplicatedStorage.Shared.Types)

type CombatSnapshot = Types.CombatSnapshot
type Profile = Types.Profile

local UiKit = require(script.Parent.UiKit)
local UiTheme = require(ReplicatedStorage.Shared.Config.UiTheme)

local C = UiTheme.colors
local FOCUS_STEP = 0.1

local HudController = {}

local hpBar: UiKit.Bar
local focusBar: UiKit.Bar
local xpBar: UiKit.Bar
local levelText: TextLabel
local shieldChip: TextLabel

local latestCombat: CombatSnapshot? = nil
local combatReceivedAt = 0

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "CompactHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 2
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local holder = Instance.new("Frame")
	holder.Name = "Holder"
	holder.Position = UDim2.fromOffset(12, 8)
	holder.Size = UDim2.fromOffset(272, 74)
	holder.BackgroundTransparency = 1
	holder.Parent = gui

	-- Phones: smaller HUD.
	local scale = Instance.new("UIScale")
	scale.Parent = holder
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

	-- Bars sit on an ornate plate; the level medallion overlaps its left edge.
	local plate = UiKit.panel(holder, 12, 0.12)
	plate.Position = UDim2.fromOffset(30, 6)
	plate.Size = UDim2.new(1, -30, 1, -12)

	local bars = Instance.new("Frame")
	bars.BackgroundTransparency = 1
	bars.Position = UDim2.fromOffset(32, 8)
	bars.Size = UDim2.new(1, -42, 1, -16)
	bars.Parent = plate
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = bars

	hpBar = UiKit.bar(bars, 20, C.hpTop, C.hpBottom, true)
	hpBar.track.LayoutOrder = 1
	focusBar = UiKit.bar(bars, 14, C.focusTop, C.focusBottom, true)
	focusBar.track.LayoutOrder = 2
	focusBar.label.TextSize = 10
	xpBar = UiKit.bar(bars, 6, C.xpTop, C.xpBottom, false)
	xpBar.track.LayoutOrder = 3
	xpBar.fill.Size = UDim2.fromScale(0, 1)

	shieldChip = UiKit.label(plate, "", 12, C.cyan)
	shieldChip.AnchorPoint = Vector2.new(1, 1)
	shieldChip.Position = UDim2.new(1, -8, 0, -2)
	shieldChip.Size = UDim2.fromOffset(150, 16)
	shieldChip.TextXAlignment = Enum.TextXAlignment.Right
	shieldChip.Visible = false

	-- Level medallion.
	local medallion = Instance.new("Frame")
	medallion.Name = "Medallion"
	medallion.Size = UDim2.fromOffset(54, 54)
	medallion.Position = UDim2.fromOffset(0, 10)
	medallion.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	medallion.BorderSizePixel = 0
	medallion.ZIndex = 4
	medallion.Parent = holder
	UiKit.corner(medallion, 1000)
	UiKit.gradient(medallion, Color3.fromRGB(58, 46, 70), Color3.fromRGB(18, 14, 24), 90)
	local ring = UiKit.stroke(medallion, C.gold, 2.5, 0)
	local ringGradient = Instance.new("UIGradient")
	ringGradient.Color = ColorSequence.new(C.gold, C.goldDark)
	ringGradient.Rotation = 90
	ringGradient.Parent = ring

	local caption = UiKit.label(medallion, "УР", 9, C.goldDark)
	caption.Position = UDim2.fromScale(0, 0.12)
	caption.Size = UDim2.fromScale(1, 0.25)
	caption.ZIndex = 5
	levelText = UiKit.label(medallion, "--", 22, C.gold, Enum.Font.GothamBlack)
	levelText.Position = UDim2.fromScale(0, 0.3)
	levelText.Size = UDim2.fromScale(1, 0.6)
	levelText.ZIndex = 5
end

local function refreshCombat()
	local state = latestCombat
	if state == nil then
		return
	end
	local hpRatio = if state.maxHealth > 0 then math.clamp(state.health / state.maxHealth, 0, 1) else 0
	UiKit.setBar(hpBar, hpRatio)
	local hpFillGradient = hpBar.fill:FindFirstChildOfClass("UIGradient")
	if hpFillGradient then
		hpFillGradient.Color = if hpRatio <= 0.35 then ColorSequence.new(C.danger, C.hpBottom) else ColorSequence.new(C.hpTop, C.hpBottom)
	end
	hpBar.label.Text = string.format("%d / %d", math.max(0, math.floor(state.health)), state.maxHealth)

	local elapsed = math.max(0, os.clock() - combatReceivedAt)
	local focus = math.min(state.maxFocus, state.focus + elapsed * state.focusRegen)
	UiKit.setBar(focusBar, if state.maxFocus > 0 then focus / state.maxFocus else 0)
	focusBar.label.Text = string.format("%d / %d", math.floor(focus), state.maxFocus)

	local shieldRemaining = math.max(0, state.shieldRemaining - elapsed)
	if state.shield > 0 and shieldRemaining > 0 then
		shieldChip.Visible = true
		shieldChip.Text = string.format("Щит %d · %.0fс", state.shield, shieldRemaining)
	else
		shieldChip.Visible = false
	end
end

local function refreshProfile(profile: Profile)
	levelText.Text = tostring(profile.level)
	if profile.level >= Levels.cap then
		UiKit.setBar(xpBar, 1)
	else
		UiKit.setBar(xpBar, if Levels.xpPerLevel > 0 then profile.xp / Levels.xpPerLevel else 0)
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
