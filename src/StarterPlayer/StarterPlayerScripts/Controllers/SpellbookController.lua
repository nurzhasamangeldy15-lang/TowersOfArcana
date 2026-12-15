--!strict

--[[
	Spellbook UI (Stage B): Russian localization, unified module grid matching the Spell Constructor style,
	module detail panel, and an integrated Mastery tab (using RequestMasteryRankUp).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local sharedFolder = ReplicatedStorage:WaitForChild("Shared")
sharedFolder:WaitForChild("Types")
local configFolder = sharedFolder:WaitForChild("Config")

local Types = require(ReplicatedStorage.Shared.Types)
local CharacterData = require(sharedFolder:WaitForChild("CharacterData") :: ModuleScript)
local ModuleDefinition = require(sharedFolder:WaitForChild("ModuleDefinition") :: ModuleScript)
local ModuleRegistry = require(sharedFolder:WaitForChild("ModuleRegistry") :: ModuleScript)
local Mastery = require(configFolder:WaitForChild("Mastery") :: ModuleScript)

type ActionResult = Types.ActionResult
type MasteryCategoryId = Types.MasteryCategoryId
type ModuleBucketKey = ModuleDefinition.ModuleBucketKey
type ModuleDefEntry = ModuleRegistry.ModuleDefEntry
type Profile = Types.Profile

local UiTheme = require(script.Parent.UiTheme)

local COLORS = {
	backdrop = Color3.fromRGB(8, 6, 14),
	modalBg = Color3.fromRGB(22, 18, 32),
	modalStroke = Color3.fromRGB(204, 164, 92),
	headerBg = Color3.fromRGB(48, 37, 62),
	sectionBg = Color3.fromRGB(30, 25, 43),
	cardBg = Color3.fromRGB(38, 32, 54),
	lockedCardBg = Color3.fromRGB(24, 20, 34),
	selectedStroke = UiTheme.C.goldBright,
	tabActiveBg = Color3.fromRGB(96, 62, 34),
	tabInactiveBg = Color3.fromRGB(34, 28, 48),
	titleText = Color3.fromRGB(252, 228, 160),
	textPrimary = Color3.fromRGB(240, 238, 244),
	textSecondary = Color3.fromRGB(204, 196, 216),
	textMuted = Color3.fromRGB(152, 144, 168),
	unlockedBg = Color3.fromRGB(32, 68, 46),
	unlockedText = Color3.fromRGB(134, 234, 160),
	ownedPendingBg = Color3.fromRGB(48, 46, 62),
	ownedPendingText = Color3.fromRGB(204, 200, 218),
	lockedBg = Color3.fromRGB(52, 34, 38),
	lockedText = Color3.fromRGB(224, 138, 132),
	devBadgeBg = Color3.fromRGB(56, 44, 88),
	devBadgeText = Color3.fromRGB(204, 178, 255),
	unlockBtn = Color3.fromRGB(46, 128, 84),
	maxBadge = Color3.fromRGB(168, 132, 54),
	disabledBtn = Color3.fromRGB(42, 38, 54),
	validGreen = Color3.fromRGB(128, 228, 152),
	errorRed = Color3.fromRGB(246, 108, 108),
	closeBtn = Color3.fromRGB(116, 46, 50),
	scrollBar = Color3.fromRGB(168, 134, 84),
	roleDelivery = Color3.fromRGB(238, 174, 88),
	roleElement = Color3.fromRGB(255, 124, 68),
	roleAugment = Color3.fromRGB(122, 224, 255),
	trackBg = Color3.fromRGB(16, 13, 24),
}

local ELEMENT_OF_MODULE: { [string]: string } = {
	elem_ember = "ember",
	elem_stone = "stone",
	elem_wind = "gale",
}

local MASTERY_NAMES_RU: { [string]: string } = {
	projectile = "Снаряд",
	beam = "Луч",
	ward = "Щит",
	ember = "Огонь",
	wind = "Ветер",
}

local MASTERY_SOURCES_RU: { [string]: string } = {
	projectile = "Попадания, урон и победы",
	beam = "Нанесённый урон и победы",
	ward = "Поглощённый урон и длительность",
	ember = "Урон и поджоги огнём",
	wind = "Урон и эффекты ветра",
}

local CATEGORY_ACCENTS: { [string]: Color3 } = {
	projectile = Color3.fromRGB(238, 174, 88),
	beam = Color3.fromRGB(246, 128, 72),
	ward = Color3.fromRGB(118, 206, 152),
	ember = Color3.fromRGB(255, 108, 40),
	wind = Color3.fromRGB(78, 214, 255),
}

local BUCKET_ORDER: { ModuleBucketKey } = { "deliveries", "elements", "augments" }

local SpellbookController = {}

local visibilityCallbacks: { (boolean) -> () } = {}
local setOpenImpl: ((boolean) -> ())? = nil
local isOpenState = false

function SpellbookController.IsOpen(): boolean
	return isOpenState
end

function SpellbookController.SetOpen(open: boolean)
	if setOpenImpl then
		setOpenImpl(open)
	end
end

function SpellbookController.Toggle()
	SpellbookController.SetOpen(not isOpenState)
end

function SpellbookController.OnVisibilityChanged(callback: (boolean) -> ())
	table.insert(visibilityCallbacks, callback)
end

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

local function clearChildren(container: Instance)
	for _, child in container:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") and not child:IsA("UIGridLayout") then
			child:Destroy()
		end
	end
end

local function getRoleLabelAndColor(kind: string): (string, Color3)
	if kind == "delivery" then
		return "Носитель", COLORS.roleDelivery
	elseif kind == "element" then
		return "Стихия", COLORS.roleElement
	end
	return "Усилитель", COLORS.roleAugment
end

local function shape(parent: Instance, color: Color3, size: UDim2, position: UDim2, rotation: number?, round: number?): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Size = size
	f.Position = position
	f.Rotation = rotation or 0
	f.Parent = parent
	if round ~= nil then
		addCorner(f, round)
	end
	return f
end

local function tint(color: Color3, amount: number): Color3
	return color:Lerp(Color3.fromRGB(255, 255, 255), amount)
end

local function shade(color: Color3, amount: number): Color3
	return color:Lerp(Color3.fromRGB(0, 0, 0), amount)
end

local function gradient(inst: Instance, top: Color3, bottom: Color3)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(top, bottom)
	g.Rotation = 90
	g.Parent = inst
end

local function drawModuleIcon(box: Instance, def: ModuleDefEntry, dimmed: boolean)
	local anyDef = def :: any
	local id: string = tostring(anyDef.id)
	local moduleId: string = tostring(anyDef.moduleId)
	local kind: string = tostring(anyDef.kind)
	local _, baseRoleColor = getRoleLabelAndColor(kind)
	local roleColor = if dimmed then shade(baseRoleColor, 0.45) else baseRoleColor

	if kind == "element" then
		local elementId = ELEMENT_OF_MODULE[moduleId] or (anyDef.element :: string?)
		local baseColor = UiTheme.elementColor(elementId)
		local color = if dimmed then shade(baseColor, 0.45) else baseColor
		local glow = shape(box, color, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), 0, 1000)
		glow.BackgroundTransparency = if dimmed then 0.9 else 0.8
		local orb = shape(box, color, UDim2.fromScale(0.68, 0.68), UDim2.fromScale(0.5, 0.5), 0, 1000)
		gradient(orb, tint(color, 0.45), shade(color, 0.45))
		local hl = shape(box, Color3.fromRGB(255, 255, 255), UDim2.fromScale(0.26, 0.14), UDim2.fromScale(0.4, 0.34), -30, 1000)
		hl.BackgroundTransparency = if dimmed then 0.7 else 0.4
	elseif kind == "delivery" then
		if id == "beam" then
			local glow = shape(box, roleColor, UDim2.fromScale(0.96, 0.34), UDim2.fromScale(0.5, 0.5), -35, 1000)
			glow.BackgroundTransparency = 0.78
			local bar = shape(box, roleColor, UDim2.fromScale(0.9, 0.14), UDim2.fromScale(0.5, 0.5), -35, 1000)
			gradient(bar, tint(roleColor, 0.6), roleColor)
		elseif id == "ward" then
			local body = shape(box, roleColor, UDim2.fromScale(0.62, 0.74), UDim2.fromScale(0.5, 0.48), 0, 10)
			gradient(body, tint(roleColor, 0.35), shade(roleColor, 0.4))
			shape(box, tint(roleColor, 0.75), UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.5, 0.46), 45, 2)
		else
			for i = 1, 3 do
				local tail = shape(box, roleColor, UDim2.fromScale(0.2 - i * 0.04, 0.2 - i * 0.04), UDim2.fromScale(0.3 - i * 0.08, 0.7 + i * 0.08 - 0.2), 0, 1000)
				tail.BackgroundTransparency = 0.35 + i * 0.15
			end
			local head = shape(box, roleColor, UDim2.fromScale(0.42, 0.42), UDim2.fromScale(0.62, 0.38), 0, 1000)
			gradient(head, tint(roleColor, 0.55), shade(roleColor, 0.25))
		end
	else
		if id == "explosion" then
			shape(box, roleColor, UDim2.fromScale(0.52, 0.52), UDim2.fromScale(0.5, 0.5), 0, 4)
			shape(box, tint(roleColor, 0.45), UDim2.fromScale(0.52, 0.52), UDim2.fromScale(0.5, 0.5), 45, 4)
			shape(box, Color3.fromRGB(255, 255, 255), UDim2.fromScale(0.2, 0.2), UDim2.fromScale(0.5, 0.5), 0, 1000)
		elseif id == "split" then
			for _, p in { { 0.5, 0.26 }, { 0.26, 0.7 }, { 0.74, 0.7 } } do
				local orb = shape(box, roleColor, UDim2.fromScale(0.3, 0.3), UDim2.fromScale(p[1], p[2]), 0, 1000)
				gradient(orb, tint(roleColor, 0.45), shade(roleColor, 0.2))
			end
		elseif id == "chain" then
			local points = { { 0.2, 0.74 }, { 0.42, 0.3 }, { 0.62, 0.7 }, { 0.82, 0.26 } }
			for i = 1, #points - 1 do
				local a, b = points[i], points[i + 1]
				local dx, dy = b[1] - a[1], b[2] - a[2]
				local link = shape(box, roleColor, UDim2.fromScale(math.sqrt(dx * dx + dy * dy), 0.07), UDim2.fromScale((a[1] + b[1]) / 2, (a[2] + b[2]) / 2), math.deg(math.atan2(dy, dx)), 1000)
				link.BackgroundTransparency = 0.2
			end
			for _, p in points do
				shape(box, tint(roleColor, 0.45), UDim2.fromScale(0.2, 0.2), UDim2.fromScale(p[1], p[2]), 0, 1000)
			end
		else
			local outer = shape(box, roleColor, UDim2.fromScale(0.6, 0.6), UDim2.fromScale(0.5, 0.5), 45, 3)
			outer.BackgroundTransparency = 1
			addStroke(outer, roleColor, 2, 0)
			shape(box, tint(roleColor, 0.35), UDim2.fromScale(0.26, 0.26), UDim2.fromScale(0.5, 0.5), 45, 2)
		end
	end
end

local function formatModuleStats(def: ModuleDefEntry): string
	local anyDef = def :: any
	local parts: { string } = {}
	if typeof(anyDef.baseDamage) == "number" and anyDef.baseDamage > 0 then
		table.insert(parts, string.format("Урон: %d", anyDef.baseDamage))
	end
	if typeof(anyDef.damageMultiplier) == "number" and anyDef.damageMultiplier ~= 1 then
		table.insert(parts, string.format("Множ. урона: x%.2f", anyDef.damageMultiplier))
	end
	if typeof(anyDef.focusCost) == "number" and anyDef.focusCost > 0 then
		table.insert(parts, string.format("Focus: %d", anyDef.focusCost))
	end
	if typeof(anyDef.cooldown) == "number" and anyDef.cooldown > 0 then
		table.insert(parts, string.format("Перезарядка: %.1f с", anyDef.cooldown))
	end
	if #parts == 0 then
		return "Без дополнительных затрат"
	end
	return table.concat(parts, "  ·  ")
end

local function formatShardPoolRu(profile: Profile?): string
	if not profile or not profile.shards then
		return "Осколки: --"
	end
	local total = Mastery.GetTotalShards(profile.shards)
	local ember = profile.shards.ember or 0
	local gale = profile.shards.gale or 0
	if gale > 0 then
		return string.format("Осколки: %d (Огонь %d · Ветер %d)", total, ember, gale)
	end
	return string.format("Осколки: %d", total)
end

function SpellbookController.Start(remotes: Folder)
	local snapshotRemote = remotes:WaitForChild("ProfileSnapshot") :: RemoteEvent
	local requestRankUp = remotes:WaitForChild("RequestMasteryRankUp") :: RemoteFunction

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "SpellbookGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = false
	screenGui.DisplayOrder = 10
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = COLORS.backdrop
	backdrop.BackgroundTransparency = 0.45
	backdrop.BorderSizePixel = 0
	backdrop.Active = false
	backdrop.Visible = false
	backdrop.ZIndex = 1
	backdrop.Parent = screenGui

	local modal = Instance.new("Frame")
	modal.Name = "Panel"
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.fromScale(0.5, 0.5)
	modal.Size = UDim2.fromOffset(880, 600)
	modal.BackgroundColor3 = COLORS.modalBg
	modal.BackgroundTransparency = 0.04
	modal.BorderSizePixel = 0
	modal.Visible = false
	modal.ZIndex = 2
	modal.Parent = screenGui
	UiTheme.skin(modal, 12, 0.1)
	UiTheme.cornerDiamonds(modal, 9, UiTheme.C.gold)

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 10)
	pad.PaddingBottom = UDim.new(0, 10)
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 12)
	pad.Parent = modal

	-- Header
	local header = Instance.new("Frame")
	header.Size = UDim2.new(1, 0, 0, 36)
	header.BackgroundColor3 = COLORS.headerBg
	header.BackgroundTransparency = 0.1
	header.BorderSizePixel = 0
	header.Parent = modal
	addCorner(header, 7)
	addStroke(header, Color3.fromRGB(92, 68, 50), 1, 0.35)

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(0.45, -12, 1, 0)
	titleLabel.Position = UDim2.fromOffset(12, 0)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = UiTheme.TITLE_FONT
	titleLabel.TextSize = 19
	titleLabel.TextColor3 = COLORS.titleText
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.Text = "КНИГА ЗАКЛИНАНИЙ"
	titleLabel.Parent = header
	UiTheme.goldText(titleLabel)

	local headerInfoLabel = Instance.new("TextLabel")
	headerInfoLabel.Size = UDim2.new(0.55, -46, 1, 0)
	headerInfoLabel.Position = UDim2.new(0.45, 0, 0, 0)
	headerInfoLabel.BackgroundTransparency = 1
	headerInfoLabel.Font = Enum.Font.GothamBold
	headerInfoLabel.TextSize = 12
	headerInfoLabel.TextTruncate = Enum.TextTruncate.AtEnd
	headerInfoLabel.TextColor3 = COLORS.textSecondary
	headerInfoLabel.TextXAlignment = Enum.TextXAlignment.Right
	headerInfoLabel.Text = "Открыто: 0 / 0"
	headerInfoLabel.Parent = header

	local closeButton = Instance.new("TextButton")
	closeButton.Size = UDim2.fromOffset(28, 26)
	closeButton.Position = UDim2.new(1, -34, 0.5, -13)
	closeButton.BackgroundColor3 = COLORS.closeBtn
	closeButton.BorderSizePixel = 0
	closeButton.Font = Enum.Font.GothamBold
	closeButton.TextSize = 13
	closeButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	closeButton.Text = "X"
	closeButton.Parent = header
	addCorner(closeButton, 6)

	-- Tabs Row
	local tabsRow = Instance.new("Frame")
	tabsRow.Size = UDim2.new(1, 0, 0, 32)
	tabsRow.Position = UDim2.fromOffset(0, 44)
	tabsRow.BackgroundTransparency = 1
	tabsRow.Parent = modal

	local modulesTabBtn = Instance.new("TextButton")
	modulesTabBtn.Size = UDim2.fromOffset(140, 30)
	modulesTabBtn.Position = UDim2.fromOffset(0, 0)
	modulesTabBtn.BackgroundColor3 = COLORS.tabActiveBg
	modulesTabBtn.BorderSizePixel = 0
	modulesTabBtn.Font = Enum.Font.GothamBold
	modulesTabBtn.TextSize = 13
	modulesTabBtn.TextColor3 = COLORS.textPrimary
	modulesTabBtn.Text = "Модули"
	modulesTabBtn.Parent = tabsRow
	addCorner(modulesTabBtn, 7)
	local modulesTabStroke = addStroke(modulesTabBtn, COLORS.selectedStroke, 1.5, 0.15)

	local masteryTabBtn = Instance.new("TextButton")
	masteryTabBtn.Size = UDim2.fromOffset(140, 30)
	masteryTabBtn.Position = UDim2.fromOffset(148, 0)
	masteryTabBtn.BackgroundColor3 = COLORS.tabInactiveBg
	masteryTabBtn.BorderSizePixel = 0
	masteryTabBtn.Font = Enum.Font.GothamBold
	masteryTabBtn.TextSize = 13
	masteryTabBtn.TextColor3 = COLORS.textSecondary
	masteryTabBtn.Text = "Мастерство"
	masteryTabBtn.Parent = tabsRow
	addCorner(masteryTabBtn, 7)
	local masteryTabStroke = addStroke(masteryTabBtn, COLORS.modalStroke, 1, 0.55)

	local legendLabel = Instance.new("TextLabel")
	legendLabel.Size = UDim2.new(1, -296, 1, 0)
	legendLabel.Position = UDim2.fromOffset(296, 0)
	legendLabel.BackgroundTransparency = 1
	legendLabel.Font = Enum.Font.Gotham
	legendLabel.TextSize = 11
	legendLabel.TextTruncate = Enum.TextTruncate.AtEnd
	legendLabel.TextColor3 = COLORS.textMuted
	legendLabel.TextXAlignment = Enum.TextXAlignment.Right
	legendLabel.Text = "Носители · Стихии · Усилители"
	legendLabel.Parent = tabsRow

	-- Content area below tabs
	local contentArea = Instance.new("Frame")
	contentArea.Size = UDim2.new(1, 0, 1, -84)
	contentArea.Position = UDim2.fromOffset(0, 84)
	contentArea.BackgroundTransparency = 1
	contentArea.Parent = modal

	-- ---------- TAB 1: MODULES (Unified Grid + Detail Panel) ----------
	local modulesPage = Instance.new("Frame")
	modulesPage.Size = UDim2.fromScale(1, 1)
	modulesPage.BackgroundTransparency = 1
	modulesPage.Parent = contentArea

	local gridFrame = Instance.new("Frame")
	gridFrame.BackgroundColor3 = COLORS.sectionBg
	gridFrame.BackgroundTransparency = 0.25
	gridFrame.BorderSizePixel = 0
	gridFrame.Parent = modulesPage
	addCorner(gridFrame, 8)
	addStroke(gridFrame, Color3.fromRGB(76, 62, 54), 1, 0.45)

	local gridScroll = Instance.new("ScrollingFrame")
	gridScroll.Size = UDim2.fromScale(1, 1)
	gridScroll.CanvasSize = UDim2.fromOffset(0, 0)
	gridScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	gridScroll.ScrollingDirection = Enum.ScrollingDirection.Y
	gridScroll.ScrollBarThickness = 4
	gridScroll.ScrollBarImageColor3 = COLORS.scrollBar
	gridScroll.BackgroundTransparency = 1
	gridScroll.BorderSizePixel = 0
	gridScroll.Parent = gridFrame

	local gridPad = Instance.new("UIPadding")
	gridPad.PaddingTop = UDim.new(0, 8)
	gridPad.PaddingBottom = UDim.new(0, 8)
	gridPad.PaddingLeft = UDim.new(0, 8)
	gridPad.PaddingRight = UDim.new(0, 8)
	gridPad.Parent = gridScroll

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(82, 90)
	gridLayout.CellPadding = UDim2.fromOffset(8, 8)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = gridScroll

	local detailFrame = Instance.new("Frame")
	detailFrame.BackgroundColor3 = COLORS.sectionBg
	detailFrame.BackgroundTransparency = 0.15
	detailFrame.BorderSizePixel = 0
	detailFrame.Parent = modulesPage
	addCorner(detailFrame, 8)
	addStroke(detailFrame, Color3.fromRGB(92, 76, 60), 1, 0.35)

	local detailPad = Instance.new("UIPadding")
	detailPad.PaddingTop = UDim.new(0, 10)
	detailPad.PaddingBottom = UDim.new(0, 10)
	detailPad.PaddingLeft = UDim.new(0, 12)
	detailPad.PaddingRight = UDim.new(0, 12)
	detailPad.Parent = detailFrame

	local detailScroll = Instance.new("ScrollingFrame")
	detailScroll.Size = UDim2.new(1, 0, 1, -28)
	detailScroll.CanvasSize = UDim2.fromOffset(0, 0)
	detailScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	detailScroll.ScrollingDirection = Enum.ScrollingDirection.Y
	detailScroll.ScrollBarThickness = 3
	detailScroll.ScrollBarImageColor3 = COLORS.scrollBar
	detailScroll.BackgroundTransparency = 1
	detailScroll.BorderSizePixel = 0
	detailScroll.Parent = detailFrame

	local detailList = Instance.new("UIListLayout")
	detailList.SortOrder = Enum.SortOrder.LayoutOrder
	detailList.Padding = UDim.new(0, 8)
	detailList.Parent = detailScroll

	local detailTop = Instance.new("Frame")
	detailTop.Size = UDim2.new(1, 0, 0, 56)
	detailTop.BackgroundTransparency = 1
	detailTop.LayoutOrder = 1
	detailTop.Parent = detailScroll

	local detailIconBox = Instance.new("Frame")
	detailIconBox.Size = UDim2.fromOffset(52, 52)
	detailIconBox.Position = UDim2.fromOffset(0, 2)
	detailIconBox.BackgroundColor3 = COLORS.cardBg
	detailIconBox.BorderSizePixel = 0
	detailIconBox.Parent = detailTop
	addCorner(detailIconBox, 8)
	local detailIconStroke = addStroke(detailIconBox, COLORS.modalStroke, 1.5, 0.25)

	local detailNameLabel = Instance.new("TextLabel")
	detailNameLabel.Size = UDim2.new(1, -64, 0, 24)
	detailNameLabel.Position = UDim2.fromOffset(64, 2)
	detailNameLabel.BackgroundTransparency = 1
	detailNameLabel.Font = Enum.Font.GothamBold
	detailNameLabel.TextSize = 16
	detailNameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	detailNameLabel.TextColor3 = COLORS.titleText
	detailNameLabel.TextXAlignment = Enum.TextXAlignment.Left
	detailNameLabel.Text = "Выберите модуль"
	detailNameLabel.Parent = detailTop

	local detailRoleLabel = Instance.new("TextLabel")
	detailRoleLabel.Size = UDim2.new(1, -64, 0, 18)
	detailRoleLabel.Position = UDim2.fromOffset(64, 28)
	detailRoleLabel.BackgroundTransparency = 1
	detailRoleLabel.Font = Enum.Font.GothamBold
	detailRoleLabel.TextSize = 12
	detailRoleLabel.TextColor3 = COLORS.textSecondary
	detailRoleLabel.TextXAlignment = Enum.TextXAlignment.Left
	detailRoleLabel.Text = ""
	detailRoleLabel.Parent = detailTop

	local detailStatusBadge = Instance.new("TextLabel")
	detailStatusBadge.Size = UDim2.new(1, 0, 0, 24)
	detailStatusBadge.BackgroundColor3 = COLORS.unlockedBg
	detailStatusBadge.BorderSizePixel = 0
	detailStatusBadge.Font = Enum.Font.GothamBold
	detailStatusBadge.TextSize = 12
	detailStatusBadge.TextColor3 = COLORS.unlockedText
	detailStatusBadge.Text = ""
	detailStatusBadge.LayoutOrder = 2
	detailStatusBadge.Parent = detailScroll
	addCorner(detailStatusBadge, 5)

	local detailDescLabel = Instance.new("TextLabel")
	detailDescLabel.Size = UDim2.new(1, 0, 0, 0)
	detailDescLabel.AutomaticSize = Enum.AutomaticSize.Y
	detailDescLabel.BackgroundTransparency = 1
	detailDescLabel.Font = Enum.Font.Gotham
	detailDescLabel.TextSize = 13
	detailDescLabel.TextWrapped = true
	detailDescLabel.TextColor3 = COLORS.textPrimary
	detailDescLabel.TextXAlignment = Enum.TextXAlignment.Left
	detailDescLabel.Text = ""
	detailDescLabel.LayoutOrder = 3
	detailDescLabel.Parent = detailScroll

	local detailStatsLabel = Instance.new("TextLabel")
	detailStatsLabel.Size = UDim2.new(1, 0, 0, 0)
	detailStatsLabel.AutomaticSize = Enum.AutomaticSize.Y
	detailStatsLabel.BackgroundColor3 = COLORS.cardBg
	detailStatsLabel.BackgroundTransparency = 0.2
	detailStatsLabel.BorderSizePixel = 0
	detailStatsLabel.Font = Enum.Font.GothamBold
	detailStatsLabel.TextSize = 12
	detailStatsLabel.TextWrapped = true
	detailStatsLabel.TextColor3 = COLORS.textSecondary
	detailStatsLabel.TextXAlignment = Enum.TextXAlignment.Left
	detailStatsLabel.Text = ""
	detailStatsLabel.LayoutOrder = 4
	detailStatsLabel.Parent = detailScroll
	addCorner(detailStatsLabel, 6)
	local statsPad = Instance.new("UIPadding")
	statsPad.PaddingTop = UDim.new(0, 6)
	statsPad.PaddingBottom = UDim.new(0, 6)
	statsPad.PaddingLeft = UDim.new(0, 8)
	statsPad.PaddingRight = UDim.new(0, 8)
	statsPad.Parent = detailStatsLabel

	local detailHintLabel = Instance.new("TextLabel")
	detailHintLabel.Size = UDim2.new(1, 0, 0, 0)
	detailHintLabel.AutomaticSize = Enum.AutomaticSize.Y
	detailHintLabel.BackgroundTransparency = 1
	detailHintLabel.Font = Enum.Font.GothamBold
	detailHintLabel.TextSize = 12
	detailHintLabel.TextWrapped = true
	detailHintLabel.TextColor3 = COLORS.titleText
	detailHintLabel.TextXAlignment = Enum.TextXAlignment.Left
	detailHintLabel.Text = ""
	detailHintLabel.LayoutOrder = 5
	detailHintLabel.Parent = detailScroll

	local modulesFooterLabel = Instance.new("TextLabel")
	modulesFooterLabel.Size = UDim2.new(1, 0, 0, 22)
	modulesFooterLabel.Position = UDim2.new(0, 0, 1, -22)
	modulesFooterLabel.BackgroundTransparency = 1
	modulesFooterLabel.Font = Enum.Font.Gotham
	modulesFooterLabel.TextSize = 11
	modulesFooterLabel.TextTruncate = Enum.TextTruncate.AtEnd
	modulesFooterLabel.TextColor3 = COLORS.textMuted
	modulesFooterLabel.TextXAlignment = Enum.TextXAlignment.Left
	modulesFooterLabel.Text = "Найденные модули остаются с персонажем навсегда."
	modulesFooterLabel.Parent = detailFrame

	-- ---------- TAB 2: MASTERY ----------
	local masteryPage = Instance.new("Frame")
	masteryPage.Size = UDim2.fromScale(1, 1)
	masteryPage.BackgroundTransparency = 1
	masteryPage.Visible = false
	masteryPage.Parent = contentArea

	local masteryScroll = Instance.new("ScrollingFrame")
	masteryScroll.Size = UDim2.new(1, 0, 1, -30)
	masteryScroll.CanvasSize = UDim2.fromOffset(0, 0)
	masteryScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	masteryScroll.ScrollingDirection = Enum.ScrollingDirection.Y
	masteryScroll.ScrollBarThickness = 4
	masteryScroll.ScrollBarImageColor3 = COLORS.scrollBar
	masteryScroll.BackgroundTransparency = 1
	masteryScroll.BorderSizePixel = 0
	masteryScroll.Parent = masteryPage

	local masteryPad = Instance.new("UIPadding")
	masteryPad.PaddingTop = UDim.new(0, 2)
	masteryPad.PaddingBottom = UDim.new(0, 4)
	masteryPad.PaddingRight = UDim.new(0, 6)
	masteryPad.Parent = masteryScroll

	local masteryLayout = Instance.new("UIListLayout")
	masteryLayout.SortOrder = Enum.SortOrder.LayoutOrder
	masteryLayout.Padding = UDim.new(0, 8)
	masteryLayout.Parent = masteryScroll

	local masteryStatusLabel = Instance.new("TextLabel")
	masteryStatusLabel.Size = UDim2.new(1, 0, 0, 24)
	masteryStatusLabel.Position = UDim2.new(0, 0, 1, -24)
	masteryStatusLabel.BackgroundColor3 = COLORS.cardBg
	masteryStatusLabel.BackgroundTransparency = 0.2
	masteryStatusLabel.BorderSizePixel = 0
	masteryStatusLabel.Font = Enum.Font.GothamBold
	masteryStatusLabel.TextSize = 11
	masteryStatusLabel.TextColor3 = COLORS.textMuted
	masteryStatusLabel.Text = "Применяй заклинания в бою, чтобы получать XP мастерства"
	masteryStatusLabel.Parent = masteryPage
	addCorner(masteryStatusLabel, 5)

	-- Responsive layout
	local function updateResponsiveLayout()
		local camera = workspace.CurrentCamera
		local viewportX = if camera then camera.ViewportSize.X else 1920
		local viewportY = if camera then camera.ViewportSize.Y else 1080
		local width = math.clamp(viewportX - 24, 300, 900)
		local height = math.clamp(viewportY - 24, 340, 620)
		modal.Size = UDim2.fromOffset(width, height)

		if width < 620 then
			gridFrame.Size = UDim2.new(1, 0, 1, -178)
			gridFrame.Position = UDim2.fromOffset(0, 0)
			detailFrame.Size = UDim2.new(1, 0, 0, 170)
			detailFrame.Position = UDim2.new(0, 0, 1, -170)
			legendLabel.Visible = false
		else
			gridFrame.Size = UDim2.new(0.58, -6, 1, 0)
			gridFrame.Position = UDim2.fromOffset(0, 0)
			detailFrame.Size = UDim2.new(0.42, -6, 1, 0)
			detailFrame.Position = UDim2.new(0.58, 6, 0, 0)
			legendLabel.Visible = true
		end
	end
	updateResponsiveLayout()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveLayout)
	end
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		updateResponsiveLayout()
		if workspace.CurrentCamera then
			workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveLayout)
		end
	end)

	-- State
	type CardState = "usable" | "ownedPending" | "locked"
	type ModuleEntryState = {
		def: ModuleDefEntry,
		state: CardState,
		isOwned: boolean,
		hint: string?,
	}

	local latestProfile: Profile? = nil
	local activeTab: "modules" | "mastery" = "modules"
	local selectedModuleId: string? = nil
	local masteryBusy = false

	local function setMasteryStatus(text: string, color: Color3?)
		masteryStatusLabel.Text = text
		masteryStatusLabel.TextColor3 = color or COLORS.textMuted
	end

	local function updateDetailPanel(entry: ModuleEntryState?)
		clearChildren(detailIconBox)
		if entry == nil then
			detailNameLabel.Text = "Выберите модуль"
			detailRoleLabel.Text = ""
			detailStatusBadge.Visible = false
			detailDescLabel.Text = "Нажмите на любой значок слева, чтобы увидеть описание и способ получения."
			detailStatsLabel.Visible = false
			detailHintLabel.Visible = false
			return
		end

		local def = entry.def
		local isUsable = entry.state == "usable"
		local isOwnedPending = entry.state == "ownedPending"
		local isLocked = entry.state == "locked"
		local roleText, roleColor = getRoleLabelAndColor(def.kind)

		drawModuleIcon(detailIconBox, def, isLocked)
		detailIconStroke.Color = if isUsable then roleColor elseif isOwnedPending then COLORS.ownedPendingText else Color3.fromRGB(72, 66, 86)

		detailNameLabel.Text = def.name
		detailRoleLabel.Text = roleText
		detailRoleLabel.TextColor3 = roleColor

		detailStatusBadge.Visible = true
		if isUsable then
			detailStatusBadge.BackgroundColor3 = if entry.isOwned then COLORS.unlockedBg else COLORS.devBadgeBg
			detailStatusBadge.TextColor3 = if entry.isOwned then COLORS.unlockedText else COLORS.devBadgeText
			detailStatusBadge.Text = if entry.isOwned then "ОТКРЫТО" else "ОТКРЫТО (DEV)"
		elseif isOwnedPending then
			detailStatusBadge.BackgroundColor3 = COLORS.ownedPendingBg
			detailStatusBadge.TextColor3 = COLORS.ownedPendingText
			detailStatusBadge.Text = string.format("НАЙДЕНО · НУЖЕН УР. %d", def.requiredLevel or 1)
		else
			detailStatusBadge.BackgroundColor3 = COLORS.lockedBg
			detailStatusBadge.TextColor3 = COLORS.lockedText
			detailStatusBadge.Text = "ЗАКРЫТО"
		end

		detailDescLabel.Text = def.description
		detailStatsLabel.Visible = true
		detailStatsLabel.Text = formatModuleStats(def)

		if isOwnedPending then
			detailHintLabel.Visible = true
			detailHintLabel.Text = string.format("Полная сила откроется на %d уровне.", def.requiredLevel or 1)
			detailHintLabel.TextColor3 = COLORS.ownedPendingText
		elseif isLocked and entry.hint then
			detailHintLabel.Visible = true
			detailHintLabel.Text = "Как получить: " .. entry.hint
			detailHintLabel.TextColor3 = COLORS.titleText
		else
			detailHintLabel.Visible = false
		end
	end

	local function refreshModulesTab()
		local profile = latestProfile
		local devAll = ModuleRegistry.IsDevUnlockAll()
		local unlockedCount, _ = ModuleRegistry.CountUnlocked(profile)
		local ownedCount = 0
		local visibleEntries: { ModuleEntryState } = {}

		for _, bucket in BUCKET_ORDER do
			for _, def in ModuleRegistry.GetByBucket(bucket) do
				local isOwned = ModuleRegistry.IsUnlockedInProfile(profile, def.id, true)
				local isUnlocked = ModuleRegistry.IsUnlockedInProfile(profile, def.id)
				local isUsable = ModuleRegistry.IsUsableInProfile(profile, def.id)
				local displayHint = ModuleRegistry.GetDisplayHint(def)

				if isOwned then
					ownedCount += 1
				end

				if isOwned or isUnlocked or displayHint ~= nil then
					local state: CardState = if isUsable
						then "usable"
						elseif isOwned then "ownedPending"
						else "locked"
					table.insert(visibleEntries, {
						def = def,
						state = state,
						isOwned = isOwned,
						hint = displayHint,
					})
				end
			end
		end

		local visibleTotal = #visibleEntries
		if activeTab == "modules" then
			if devAll then
				headerInfoLabel.Text = string.format("Открыто: %d / %d (Dev: %d)", ownedCount, visibleTotal, unlockedCount)
			else
				headerInfoLabel.Text = string.format("Открыто: %d / %d", ownedCount, visibleTotal)
			end
		end

		if devAll then
			modulesFooterLabel.Text = "Режим разработчика: для тестов доступны все модули."
			modulesFooterLabel.TextColor3 = COLORS.devBadgeText
		else
			modulesFooterLabel.Text = "Модули остаются с персонажем навсегда. Собирай их в заданиях и башнях."
			modulesFooterLabel.TextColor3 = COLORS.textMuted
		end

		-- Ensure selectedModuleId is valid
		local selectedEntry: ModuleEntryState? = nil
		for _, entry in visibleEntries do
			if entry.def.id == selectedModuleId then
				selectedEntry = entry
				break
			end
		end
		if selectedEntry == nil and #visibleEntries > 0 then
			selectedEntry = visibleEntries[1]
			selectedModuleId = selectedEntry.def.id
		end

		clearChildren(gridScroll)

		for index, entry in visibleEntries do
			local def = entry.def
			local isUsable = entry.state == "usable"
			local isOwnedPending = entry.state == "ownedPending"
			local isLocked = entry.state == "locked"
			local isSelected = selectedModuleId == def.id
			local _, roleColor = getRoleLabelAndColor(def.kind)

			local tile = Instance.new("TextButton")
			tile.Name = "Module_" .. def.id
			tile.LayoutOrder = index
			tile.BackgroundColor3 = if isLocked then COLORS.lockedCardBg else COLORS.cardBg
			tile.BackgroundTransparency = if isLocked then 0.2 else 0.06
			tile.BorderSizePixel = 0
			tile.Text = ""
			tile.AutoButtonColor = false
			tile.Parent = gridScroll
			addCorner(tile, 8)

			local strokeColor = if isSelected
				then COLORS.selectedStroke
				elseif isUsable then roleColor
				elseif isOwnedPending then COLORS.ownedPendingText
				else Color3.fromRGB(68, 62, 82)
			local strokeThickness = if isSelected then 2 elseif isUsable then 1.25 else 1
			local strokeTrans = if isSelected then 0 elseif isUsable then 0.3 else 0.55
			addStroke(tile, strokeColor, strokeThickness, strokeTrans)

			local iconBox = Instance.new("Frame")
			iconBox.Size = UDim2.fromOffset(38, 38)
			iconBox.AnchorPoint = Vector2.new(0.5, 0)
			iconBox.Position = UDim2.new(0.5, 0, 0, 10)
			iconBox.BackgroundTransparency = 1
			iconBox.Parent = tile
			drawModuleIcon(iconBox, def, isLocked)

			local nameLabel = Instance.new("TextLabel")
			nameLabel.Size = UDim2.new(1, -8, 0, 28)
			nameLabel.Position = UDim2.new(0, 4, 1, -32)
			nameLabel.BackgroundTransparency = 1
			nameLabel.Font = Enum.Font.GothamBold
			nameLabel.TextSize = 11
			nameLabel.TextWrapped = true
			nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
			nameLabel.TextColor3 = if isLocked then COLORS.textMuted else COLORS.textPrimary
			nameLabel.Text = def.name
			nameLabel.Parent = tile

			if isOwnedPending then
				local lvBadge = Instance.new("TextLabel")
				lvBadge.Size = UDim2.fromOffset(32, 14)
				lvBadge.Position = UDim2.new(1, -34, 0, 3)
				lvBadge.BackgroundColor3 = COLORS.ownedPendingBg
				lvBadge.BorderSizePixel = 0
				lvBadge.Font = Enum.Font.GothamBold
				lvBadge.TextSize = 9
				lvBadge.TextColor3 = COLORS.ownedPendingText
				lvBadge.Text = "Ур." .. tostring(def.requiredLevel or 1)
				lvBadge.Parent = tile
				addCorner(lvBadge, 3)
			elseif isLocked then
				local lockBadge = Instance.new("TextLabel")
				lockBadge.Size = UDim2.fromOffset(18, 14)
				lockBadge.Position = UDim2.new(1, -21, 0, 3)
				lockBadge.BackgroundColor3 = COLORS.lockedBg
				lockBadge.BorderSizePixel = 0
				lockBadge.Font = Enum.Font.GothamBold
				lockBadge.TextSize = 9
				lockBadge.TextColor3 = COLORS.lockedText
				lockBadge.Text = "?"
				lockBadge.Parent = tile
				addCorner(lockBadge, 3)
			elseif not entry.isOwned then
				local devBadge = Instance.new("TextLabel")
				devBadge.Size = UDim2.fromOffset(26, 14)
				devBadge.Position = UDim2.new(1, -29, 0, 3)
				devBadge.BackgroundColor3 = COLORS.devBadgeBg
				devBadge.BorderSizePixel = 0
				devBadge.Font = Enum.Font.GothamBold
				devBadge.TextSize = 8
				devBadge.TextColor3 = COLORS.devBadgeText
				devBadge.Text = "DEV"
				devBadge.Parent = tile
				addCorner(devBadge, 3)
			end

			tile.MouseButton1Click:Connect(function()
				selectedModuleId = def.id
				refreshModulesTab()
			end)
		end

		updateDetailPanel(selectedEntry)
	end

	local function refreshMasteryTab()
		local profile = latestProfile
		if activeTab == "mastery" then
			headerInfoLabel.Text = formatShardPoolRu(profile)
		end

		clearChildren(masteryScroll)

		local totalShards = Mastery.GetTotalShards(if profile then profile.shards else nil)
		local masteryBook = CharacterData.GetMasteryBook(profile) or Mastery.CreateDefaultBook()

		for index, categoryId in Mastery.Order do
			local def = Mastery.Categories[categoryId]
			local record = masteryBook[categoryId] or { xp = 0, rank = 0 }
			local accent = CATEGORY_ACCENTS[categoryId] or COLORS.titleText
			local nextReq = Mastery.GetNextRequirement(record.rank)
			local currentBonus = Mastery.GetRankBonus(categoryId, record.rank)
			local nextBonus = if nextReq then Mastery.GetRankBonus(categoryId, nextReq.rank) else nil
			local displayName = MASTERY_NAMES_RU[categoryId] or def.name
			local sourceText = MASTERY_SOURCES_RU[categoryId] or def.xpSourcesText

			local card = Instance.new("Frame")
			card.Size = UDim2.new(1, 0, 0, 88)
			card.BackgroundColor3 = COLORS.cardBg
			card.BackgroundTransparency = 0.08
			card.BorderSizePixel = 0
			card.LayoutOrder = index
			card.Parent = masteryScroll
			addCorner(card, 7)
			addStroke(card, accent, if record.rank > 0 then 1.25 else 1, if record.rank > 0 then 0.25 else 0.65)

			local leftStrip = Instance.new("Frame")
			leftStrip.Size = UDim2.new(0, 4, 1, 0)
			leftStrip.BackgroundColor3 = accent
			leftStrip.BorderSizePixel = 0
			leftStrip.Parent = card
			addCorner(leftStrip, 3)

			local cardPad = Instance.new("UIPadding")
			cardPad.PaddingTop = UDim.new(0, 8)
			cardPad.PaddingBottom = UDim.new(0, 8)
			cardPad.PaddingLeft = UDim.new(0, 14)
			cardPad.PaddingRight = UDim.new(0, 10)
			cardPad.Parent = card

			local nameLabel = Instance.new("TextLabel")
			nameLabel.Size = UDim2.new(0.4, 0, 0, 18)
			nameLabel.BackgroundTransparency = 1
			nameLabel.Font = Enum.Font.GothamBold
			nameLabel.TextSize = 14
			nameLabel.TextColor3 = accent
			nameLabel.TextXAlignment = Enum.TextXAlignment.Left
			nameLabel.Text = string.upper(displayName)
			nameLabel.Parent = card

			local rankBadge = Instance.new("TextLabel")
			rankBadge.Size = UDim2.fromOffset(96, 18)
			rankBadge.Position = UDim2.new(0.4, 0, 0, 0)
			rankBadge.BackgroundColor3 = if record.rank >= Mastery.MaxRank
				then COLORS.maxBadge
				else Color3.fromRGB(40, 35, 50)
			rankBadge.BorderSizePixel = 0
			rankBadge.Font = Enum.Font.GothamBold
			rankBadge.TextSize = 10
			rankBadge.TextColor3 = if record.rank > 0 then COLORS.titleText else COLORS.textMuted
			rankBadge.Text = if record.rank >= Mastery.MaxRank
				then string.format("РАНГ %d / %d МАКС", record.rank, Mastery.MaxRank)
				else string.format("РАНГ %d / %d", record.rank, Mastery.MaxRank)
			rankBadge.Parent = card
			addCorner(rankBadge, 4)

			local sourceLabel = Instance.new("TextLabel")
			sourceLabel.Size = UDim2.new(0.4, 0, 0, 18)
			sourceLabel.Position = UDim2.new(0.6, 0, 0, 0)
			sourceLabel.BackgroundTransparency = 1
			sourceLabel.Font = Enum.Font.Gotham
			sourceLabel.TextSize = 10
			sourceLabel.TextColor3 = COLORS.textMuted
			sourceLabel.TextXAlignment = Enum.TextXAlignment.Right
			sourceLabel.TextTruncate = Enum.TextTruncate.AtEnd
			sourceLabel.Text = sourceText
			sourceLabel.Parent = card

			local xpTrack = Instance.new("Frame")
			xpTrack.Size = UDim2.new(0.62, -8, 0, 18)
			xpTrack.Position = UDim2.fromOffset(0, 24)
			xpTrack.BackgroundColor3 = COLORS.trackBg
			xpTrack.BorderSizePixel = 0
			xpTrack.ClipsDescendants = true
			xpTrack.Parent = card
			addCorner(xpTrack, 5)
			addStroke(xpTrack, Color3.fromRGB(64, 58, 78), 1, 0.5)

			local ratio = if nextReq and nextReq.xpRequired > 0
				then math.clamp(record.xp / nextReq.xpRequired, 0, 1)
				else 1
			local xpFill = Instance.new("Frame")
			xpFill.Size = UDim2.fromScale(ratio, 1)
			xpFill.BackgroundColor3 = accent
			xpFill.BackgroundTransparency = 0.25
			xpFill.BorderSizePixel = 0
			xpFill.ZIndex = 1
			xpFill.Parent = xpTrack
			addCorner(xpFill, 5)

			local xpText = Instance.new("TextLabel")
			xpText.Size = UDim2.fromScale(1, 1)
			xpText.BackgroundTransparency = 1
			xpText.Font = Enum.Font.GothamBold
			xpText.TextSize = 10
			xpText.TextColor3 = COLORS.textPrimary
			xpText.TextXAlignment = Enum.TextXAlignment.Left
			xpText.ZIndex = 2
			xpText.Text = if nextReq
				then string.format("  XP: %d / %d  (Ранг %d)", record.xp, nextReq.xpRequired, nextReq.rank)
				else string.format("  XP: %d  (МАКС. РАНГ)", record.xp)
			xpText.Parent = xpTrack

			local canUpgrade = profile ~= nil
				and not masteryBusy
				and nextReq ~= nil
				and record.xp >= nextReq.xpRequired
				and totalShards >= nextReq.shardCost

			local actionBtn = Instance.new("TextButton")
			actionBtn.Size = UDim2.new(0.38, 0, 0, 26)
			actionBtn.Position = UDim2.new(0.62, 0, 0, 24)
			actionBtn.BorderSizePixel = 0
			actionBtn.Font = Enum.Font.GothamBold
			actionBtn.TextSize = 11
			actionBtn.Active = canUpgrade
			actionBtn.AutoButtonColor = canUpgrade
			actionBtn.BackgroundColor3 = if canUpgrade
				then COLORS.unlockBtn
				elseif nextReq == nil then COLORS.maxBadge
				else COLORS.disabledBtn
			actionBtn.TextColor3 = if canUpgrade or nextReq == nil
				then Color3.fromRGB(255, 255, 255)
				else COLORS.textMuted
			if not nextReq then
				actionBtn.Text = "МАКС. РАНГ"
			elseif record.xp < nextReq.xpRequired then
				actionBtn.Text = string.format("Нужно %d XP", nextReq.xpRequired - record.xp)
			elseif totalShards < nextReq.shardCost then
				actionBtn.Text = string.format("Нужно %d оск.", nextReq.shardCost)
			else
				actionBtn.Text = string.format("Ранг %d (%d оск.)", nextReq.rank, nextReq.shardCost)
			end
			actionBtn.Parent = card
			addCorner(actionBtn, 6)

			if canUpgrade and nextReq then
				actionBtn.MouseButton1Click:Connect(function()
					if masteryBusy then
						return
					end
					masteryBusy = true
					setMasteryStatus("Повышаем мастерство: " .. displayName .. "...", COLORS.textMuted)
					refreshMasteryTab()
					task.spawn(function()
						local ok, result = pcall(function(): ActionResult
							return requestRankUp:InvokeServer(categoryId)
						end)
						masteryBusy = false
						if not ok then
							setMasteryStatus("Не удалось повысить ранг", COLORS.errorRed)
						elseif result.ok then
							setMasteryStatus(
								string.format("Мастерство «%s» достигло ранга %d!", displayName, nextReq.rank),
								COLORS.validGreen
							)
						else
							setMasteryStatus("Недоступно: " .. tostring(result.error), COLORS.errorRed)
						end
						refreshMasteryTab()
					end)
				end)
			end

			local bonusLabel = Instance.new("TextLabel")
			bonusLabel.Size = UDim2.new(1, 0, 0, 18)
			bonusLabel.Position = UDim2.fromOffset(0, 52)
			bonusLabel.BackgroundTransparency = 1
			bonusLabel.Font = Enum.Font.Gotham
			bonusLabel.TextSize = 11
			bonusLabel.TextXAlignment = Enum.TextXAlignment.Left
			bonusLabel.TextTruncate = Enum.TextTruncate.AtEnd
			if currentBonus and nextBonus and nextReq then
				bonusLabel.TextColor3 = COLORS.textSecondary
				bonusLabel.Text = string.format(
					"Активно: %s  |  След. (ранг %d): %s",
					Mastery.FormatBonus(currentBonus),
					nextReq.rank,
					Mastery.FormatBonus(nextBonus)
				)
			elseif currentBonus then
				bonusLabel.TextColor3 = COLORS.validGreen
				bonusLabel.Text = "Активный бонус: " .. Mastery.FormatBonus(currentBonus)
			elseif nextBonus and nextReq then
				bonusLabel.TextColor3 = COLORS.textMuted
				bonusLabel.Text = string.format(
					"Активно: нет  |  Ранг %d: %s (%d оск.)",
					nextReq.rank,
					Mastery.FormatBonus(nextBonus),
					nextReq.shardCost
				)
			else
				bonusLabel.TextColor3 = COLORS.textMuted
				bonusLabel.Text = "Активно: нет"
			end
			bonusLabel.Parent = card
		end
	end

	local function refreshAll()
		modulesPage.Visible = activeTab == "modules"
		masteryPage.Visible = activeTab == "mastery"

		modulesTabBtn.BackgroundColor3 = if activeTab == "modules" then COLORS.tabActiveBg else COLORS.tabInactiveBg
		modulesTabBtn.TextColor3 = if activeTab == "modules" then COLORS.textPrimary else COLORS.textSecondary
		modulesTabStroke.Color = if activeTab == "modules" then COLORS.selectedStroke else COLORS.modalStroke
		modulesTabStroke.Thickness = if activeTab == "modules" then 1.5 else 1
		modulesTabStroke.Transparency = if activeTab == "modules" then 0.15 else 0.55

		masteryTabBtn.BackgroundColor3 = if activeTab == "mastery" then COLORS.tabActiveBg else COLORS.tabInactiveBg
		masteryTabBtn.TextColor3 = if activeTab == "mastery" then COLORS.textPrimary else COLORS.textSecondary
		masteryTabStroke.Color = if activeTab == "mastery" then COLORS.selectedStroke else COLORS.modalStroke
		masteryTabStroke.Thickness = if activeTab == "mastery" then 1.5 else 1
		masteryTabStroke.Transparency = if activeTab == "mastery" then 0.15 else 0.55

		legendLabel.Text = if activeTab == "modules"
			then "Носители · Стихии · Усилители"
			else "Осколки тратятся на повышение ранга"

		if activeTab == "modules" then
			refreshModulesTab()
		else
			refreshMasteryTab()
		end
	end

	modulesTabBtn.MouseButton1Click:Connect(function()
		activeTab = "modules"
		refreshAll()
	end)

	masteryTabBtn.MouseButton1Click:Connect(function()
		activeTab = "mastery"
		refreshAll()
	end)

	local function applyOpenState(open: boolean)
		isOpenState = open
		backdrop.Visible = open
		modal.Visible = open
		if open then
			UiTheme.pop(modal)
			refreshAll()
		end
		for _, cb in visibilityCallbacks do
			cb(open)
		end
	end

	setOpenImpl = applyOpenState
	applyOpenState(false)

	closeButton.MouseButton1Click:Connect(function()
		applyOpenState(false)
	end)

	snapshotRemote.OnClientEvent:Connect(function(profile: Profile)
		latestProfile = profile
		if isOpenState then
			refreshAll()
		end
	end)

	refreshAll()
end

return SpellbookController
