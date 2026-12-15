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

local UiTheme = require(script.Parent:WaitForChild("UiTheme"))
local COLORS = UiTheme.C

local BAR_TWEEN = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local GHOST_TWEEN = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.35)
local FOCUS_STEP = 0.1
local LOW_HP = 0.3

local HudController = {}

local hpFill: Frame
local hpGhost: Frame
local hpText: TextLabel
local focusFill: Frame
local focusText: TextLabel
local xpFill: Frame
local levelText: TextLabel
local shieldChip: TextLabel
local shieldBar: Frame

local hpPulse: Tween? = nil
local latestCombat: CombatSnapshot? = nil
local combatReceivedAt = 0

local function corner(inst: GuiObject, radius: number)
	UiTheme.corner(inst, radius)
end

-- A bar: dark track with a thin gold-dim frame, a glossy fill and an optional centred number.
local function makeBar(parent: Instance, y: number, height: number, color: Color3, withText: boolean): (Frame, TextLabel, Frame)
	local track = Instance.new("Frame")
	track.Position = UDim2.fromOffset(72, y)
	track.Size = UDim2.fromOffset(186, height)
	track.BackgroundColor3 = COLORS.track
	track.BackgroundTransparency = 0.05
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Parent = parent
	corner(track, math.floor(height / 2))
	local trackStroke = Instance.new("UIStroke")
	trackStroke.Color = COLORS.goldDim
	trackStroke.Transparency = 0.55
	trackStroke.Thickness = 1
	trackStroke.Parent = track

	local ghost = Instance.new("Frame")
	ghost.Name = "Ghost"
	ghost.Size = UDim2.fromScale(1, 1)
	ghost.BackgroundColor3 = Color3.fromRGB(255, 226, 200)
	ghost.BackgroundTransparency = 0.45
	ghost.BorderSizePixel = 0
	ghost.Visible = false
	ghost.Parent = track
	corner(ghost, math.floor(height / 2))

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.ZIndex = 2
	fill.Parent = track
	corner(fill, math.floor(height / 2))
	UiTheme.gloss(fill)

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = UiTheme.BOLD_FONT
	label.TextSize = 11
	label.TextColor3 = COLORS.text
	label.TextStrokeTransparency = 0.45
	label.ZIndex = 5
	label.Visible = withText
	label.Parent = track
	return fill, label, ghost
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

	-- Fixed-size panel: the tower panel sits right under it (see TowerController), so the height must not change.
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.Position = UDim2.fromOffset(12, 8)
	panel.Size = UDim2.fromOffset(270, 78)
	panel.BackgroundTransparency = 0.12
	panel.BorderSizePixel = 0
	panel.Parent = gui
	UiTheme.skin(panel, 12, 0.2)
	UiTheme.cornerDiamonds(panel, 7, COLORS.gold)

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

	-- Level crest: a round badge with a gold ring.
	local crest = Instance.new("Frame")
	crest.Name = "Crest"
	crest.Position = UDim2.fromOffset(10, 12)
	crest.Size = UDim2.fromOffset(52, 52)
	crest.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	crest.BorderSizePixel = 0
	crest.Parent = panel
	corner(crest, 26)
	UiTheme.skin(crest, 26, 0)
	local crestFill = crest:FindFirstChild("SkinFill")
	if crestFill and crestFill:IsA("UIGradient") then
		crestFill.Color = ColorSequence.new(Color3.fromRGB(70, 52, 96), Color3.fromRGB(22, 17, 32))
	end

	local crestCaption = Instance.new("TextLabel")
	crestCaption.BackgroundTransparency = 1
	crestCaption.Position = UDim2.fromOffset(0, 8)
	crestCaption.Size = UDim2.new(1, 0, 0, 10)
	crestCaption.Font = UiTheme.BOLD_FONT
	crestCaption.TextSize = 9
	crestCaption.TextColor3 = COLORS.muted
	crestCaption.Text = "УР"
	crestCaption.Parent = crest

	levelText = Instance.new("TextLabel")
	levelText.BackgroundTransparency = 1
	levelText.Position = UDim2.fromOffset(0, 16)
	levelText.Size = UDim2.new(1, 0, 0, 28)
	levelText.Font = UiTheme.TITLE_FONT
	levelText.TextSize = 24
	levelText.Text = "-"
	levelText.Parent = crest
	UiTheme.goldText(levelText)

	local hpGhostFrame: Frame
	hpFill, hpText, hpGhostFrame = makeBar(panel, 13, 20, COLORS.hp, true)
	hpGhost = hpGhostFrame
	-- Quarter ticks on the HP bar.
	local hpTrack = hpFill.Parent :: Frame
	for _, fraction in { 0.25, 0.5, 0.75 } do
		local tick = Instance.new("Frame")
		tick.Position = UDim2.fromScale(fraction, 0.25)
		tick.Size = UDim2.new(0, 1, 0.5, 0)
		tick.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		tick.BackgroundTransparency = 0.82
		tick.BorderSizePixel = 0
		tick.ZIndex = 4
		tick.Parent = hpTrack
	end
	-- Shield: a thin ice bar along the top edge of the HP bar.
	shieldBar = Instance.new("Frame")
	shieldBar.Size = UDim2.new(0, 0, 0, 3)
	shieldBar.BackgroundColor3 = COLORS.shield
	shieldBar.BorderSizePixel = 0
	shieldBar.ZIndex = 6
	shieldBar.Visible = false
	shieldBar.Parent = hpTrack

	local focusTrackFill: Frame
	focusFill, focusText, focusTrackFill = makeBar(panel, 39, 15, COLORS.focus, true)
	focusTrackFill.Visible = false
	UiTheme.shimmer(focusFill.Parent :: Frame, 3.2, Color3.fromRGB(220, 250, 255))

	xpFill = (makeBar(panel, 60, 6, COLORS.xp, false))
	xpFill.Size = UDim2.fromScale(0, 1)

	-- The shield countdown hangs off the lower edge of the panel like a small tab.
	shieldChip = Instance.new("TextLabel")
	shieldChip.AnchorPoint = Vector2.new(1, 0)
	shieldChip.Position = UDim2.new(1, -14, 1, -3)
	shieldChip.Size = UDim2.fromOffset(104, 17)
	shieldChip.BackgroundColor3 = Color3.fromRGB(22, 46, 64)
	shieldChip.BackgroundTransparency = 0.05
	shieldChip.BorderSizePixel = 0
	shieldChip.Font = UiTheme.BOLD_FONT
	shieldChip.TextSize = 11
	shieldChip.TextColor3 = COLORS.shield
	shieldChip.Text = ""
	shieldChip.Visible = false
	shieldChip.ZIndex = 8
	shieldChip.Parent = panel
	corner(shieldChip, 8)
	local chipStroke = Instance.new("UIStroke")
	chipStroke.Color = COLORS.shield
	chipStroke.Transparency = 0.45
	chipStroke.Parent = shieldChip
end

local function setLowHealthPulse(on: boolean)
	if on and hpPulse == nil then
		hpPulse = UiTheme.breathe(hpFill, "BackgroundTransparency", 0, 0.4, 0.55)
	elseif not on and hpPulse ~= nil then
		hpPulse:Cancel()
		hpPulse = nil
		hpFill.BackgroundTransparency = 0
	end
end

local function refreshCombat()
	local state = latestCombat
	if state == nil then
		return
	end
	local hpRatio = if state.maxHealth > 0 then math.clamp(state.health / state.maxHealth, 0, 1) else 0
	local previousSize = hpFill.Size.X.Scale
	setFill(hpFill, hpRatio)
	-- The pale "ghost" bar trails behind when health drops, so a hit is easy to read.
	if hpRatio < previousSize - 0.005 then
		hpGhost.Visible = true
		hpGhost.Size = UDim2.fromScale(previousSize, 1)
		TweenService:Create(hpGhost, GHOST_TWEEN, { Size = UDim2.fromScale(hpRatio, 1) }):Play()
	elseif hpRatio >= previousSize then
		hpGhost.Visible = false
	end
	hpFill.BackgroundColor3 = if hpRatio <= LOW_HP then COLORS.hpLow else COLORS.hp
	setLowHealthPulse(hpRatio <= LOW_HP and state.health > 0)
	hpText.Text = string.format("%d / %d", math.max(0, math.floor(state.health)), state.maxHealth)

	local elapsed = math.max(0, os.clock() - combatReceivedAt)
	local focus = math.min(state.maxFocus, state.focus + elapsed * state.focusRegen)
	setFill(focusFill, if state.maxFocus > 0 then focus / state.maxFocus else 0)
	focusText.Text = string.format("%d / %d", math.floor(focus), state.maxFocus)

	local shieldRemaining = math.max(0, state.shieldRemaining - elapsed)
	if state.shield > 0 and shieldRemaining > 0 then
		shieldChip.Visible = true
		shieldChip.Text = string.format("Щит %d · %.0fс", state.shield, shieldRemaining)
		shieldBar.Visible = true
		shieldBar.Size = UDim2.new(math.clamp(state.shield / math.max(1, state.maxHealth), 0.05, 1), 0, 0, 3)
	else
		shieldChip.Visible = false
		shieldBar.Visible = false
	end
end

local function refreshProfile(profile: Profile)
	levelText.Text = tostring(profile.level)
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
