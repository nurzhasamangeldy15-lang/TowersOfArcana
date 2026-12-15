--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local sharedFolder = ReplicatedStorage:WaitForChild("Shared")
sharedFolder:WaitForChild("Types")
local configFolder = sharedFolder:WaitForChild("Config")

local Types = require(ReplicatedStorage.Shared.Types)
local CharacterData = require(sharedFolder:WaitForChild("CharacterData") :: ModuleScript)
local ModuleRegistry = require(sharedFolder:WaitForChild("ModuleRegistry") :: ModuleScript)
local SpellCompilerV2 = require(sharedFolder:WaitForChild("SpellCompilerV2") :: ModuleScript)
local SpellTreeDescribe = require(sharedFolder:WaitForChild("SpellTreeDescribe") :: ModuleScript)
local CastLimits = require(configFolder:WaitForChild("CastLimits") :: ModuleScript)
local StaffData = require(sharedFolder:WaitForChild("StaffData") :: ModuleScript)
local WardPayload = require(sharedFolder:WaitForChild("WardPayload") :: ModuleScript)
local Levels = require(configFolder:WaitForChild("Levels") :: ModuleScript)

type ActionResult = Types.ActionResult
type ModuleDefEntry = ModuleRegistry.ModuleDefEntry
type Profile = Types.Profile
type SpellRecipe = Types.SpellRecipe
type SpellSlotId = Types.SpellSlotId

local StaffBuilderController = {}

local UiTheme = require(script.Parent.UiTheme)

local COLORS = {
	backdrop = Color3.fromRGB(8, 6, 14),
	modalBg = Color3.fromRGB(22, 18, 32),
	modalStroke = Color3.fromRGB(204, 164, 92),
	headerBg = Color3.fromRGB(48, 37, 62),
	sectionBg = Color3.fromRGB(30, 25, 43),
	cardBg = Color3.fromRGB(38, 32, 54),
	cardAltBg = Color3.fromRGB(48, 40, 66),
	cardStroke = Color3.fromRGB(112, 94, 76),
	titleText = Color3.fromRGB(252, 228, 160),
	textPrimary = Color3.fromRGB(240, 238, 244),
	textSecondary = Color3.fromRGB(204, 196, 216),
	textMuted = Color3.fromRGB(152, 144, 168),
	slotActiveBg = Color3.fromRGB(118, 68, 32),
	slotActiveStroke = Color3.fromRGB(255, 178, 96),
	slotLockedBg = Color3.fromRGB(28, 24, 34),
	saveBg = Color3.fromRGB(46, 128, 84),
	clearBg = Color3.fromRGB(68, 50, 56),
	btnDisabledBg = Color3.fromRGB(42, 38, 54),
	warnRedBg = Color3.fromRGB(92, 30, 34),
	warnRedText = Color3.fromRGB(255, 168, 168),
	warnYellowBg = Color3.fromRGB(86, 68, 26),
	warnYellowText = Color3.fromRGB(255, 224, 130),
	payloadBg = Color3.fromRGB(78, 52, 24),
	payloadText = Color3.fromRGB(255, 204, 132),
	roleDelivery = Color3.fromRGB(238, 174, 88),
	roleElement = Color3.fromRGB(255, 124, 68),
	roleAugment = Color3.fromRGB(122, 224, 255),
}

local isOpen = false
local visibilityListeners: { (boolean) -> () } = {}
local setOpenImpl: ((boolean) -> ())? = nil

local function addCorner(inst: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = inst
end

local function addStroke(inst: GuiObject, color: Color3, thickness: number, transparency: number?)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency or 0
	stroke.Parent = inst
end

local function getDefenseRequiredLevel(): number
	if typeof(Levels.slots) == "table" then
		for _, entry in Levels.slots do
			if entry.slot == "defense" and typeof(entry.level) == "number" then
				return entry.level
			end
		end
	end
	return 5
end

local function getRoleLabelAndColor(kind: string): (string, Color3)
	if kind == "delivery" then
		return "Носитель", COLORS.roleDelivery
	elseif kind == "element" then
		return "Стихия", COLORS.roleElement
	end
	return "Усилитель", COLORS.roleAugment
end

local function formatCompilerError(err: string?, count: number, capacity: number): string
	if err == "invalid_recipe" then
		if count == 0 then
			return "Добавьте хотя бы один модуль из палитры ниже."
		end
		return "Неверный состав заклинания."
	elseif err == "over_capacity" then
		return string.format("Превышена вместимость посоха: %d / %d.", count, capacity)
	elseif err == "too_deep" then
		return string.format("Слишком глубокая нагрузка (макс. %d).", CastLimits.maxPayloadDepth)
	elseif err == "too_many_shots" then
		return string.format("Слишком много снарядов за каст (макс. %d).", CastLimits.maxTotalShots)
	elseif err == "too_many_chains" then
		return string.format("Слишком много перескоков цепи (макс. %d).", CastLimits.maxChainJumps)
	elseif err == "locked_element" then
		return "Выбранная стихия ещё не открыта по уровню."
	elseif err == "incompatible_component" then
		return "Несовместимая комбинация модулей."
	elseif err == "bad_module" then
		return "Неизвестный модуль."
	elseif err == "not_unlocked" then
		return "Модуль не открыт."
	elseif err == "not_usable" then
		return "Модуль недоступен на текущем уровне."
	elseif err == "bad_slot" then
		return "Слот недоступен."
	elseif err == "not_ready" then
		return "Профиль ещё загружается."
	end
	return "Ошибка: " .. tostring(err or "unknown")
end

local function extractSequenceFromSlot(profile: Profile?, slot: SpellSlotId): { string }
	if not profile or not profile.spells then
		return {}
	end
	local recipe: SpellRecipe? = if slot == "defense" then profile.spells.defense else profile.spells.primary
	if not recipe then
		return {}
	end
	if recipe.sequence and #recipe.sequence > 0 then
		local copy: { string } = {}
		for _, id in recipe.sequence do
			table.insert(copy, id)
		end
		return copy
	end
	return SpellCompilerV2.FromLegacyRecipe(recipe)
end

local function clearChildrenOfClass(parent: Instance, excludeLayout: boolean)
	for _, child in parent:GetChildren() do
		if not excludeLayout or (not child:IsA("UIListLayout") and not child:IsA("UIPadding") and not child:IsA("UIGridLayout")) then
			child:Destroy()
		end
	end
end

function StaffBuilderController.IsOpen(): boolean
	return isOpen
end

function StaffBuilderController.SetOpen(open: boolean)
	if setOpenImpl then
		setOpenImpl(open)
	else
		isOpen = open
	end
end

function StaffBuilderController.Toggle()
	StaffBuilderController.SetOpen(not isOpen)
end

function StaffBuilderController.OnVisibilityChanged(listener: (boolean) -> ())
	table.insert(visibilityListeners, listener)
end

function StaffBuilderController.Start(remotes: Folder)
	local snapshot = remotes:WaitForChild("ProfileSnapshot") :: RemoteEvent
	local requestSetSpellSequence = remotes:WaitForChild("RequestSetSpellSequence") :: RemoteFunction

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "StaffBuilderGui"
	screenGui.ResetOnSpawn = false
	screenGui.DisplayOrder = 16
	screenGui.Enabled = false
	screenGui.Parent = playerGui

	local backdrop = Instance.new("Frame")
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = COLORS.backdrop
	backdrop.BackgroundTransparency = 0.35
	backdrop.BorderSizePixel = 0
	backdrop.Parent = screenGui

	local modal = Instance.new("Frame")
	modal.Name = "StaffModal"
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.fromScale(0.5, 0.5)
	modal.Size = UDim2.fromScale(0.94, 0.9)
	modal.BackgroundColor3 = COLORS.modalBg
	modal.BorderSizePixel = 0
	modal.Parent = backdrop
	addCorner(modal, 10)
	addStroke(modal, COLORS.modalStroke, 1.5, 0.1)
	UiTheme.skin(modal, 12, 0.1)
	UiTheme.cornerDiamonds(modal, 9, UiTheme.C.gold)

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(320, 380)
	sizeConstraint.MaxSize = Vector2.new(940, 640)
	sizeConstraint.Parent = modal

	-- Header
	local header = Instance.new("Frame")
	header.Size = UDim2.new(1, 0, 0, 56)
	header.BackgroundColor3 = COLORS.headerBg
	header.BorderSizePixel = 0
	header.Parent = modal
	addCorner(header, 10)

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(1, -68, 0, 24)
	titleLabel.Position = UDim2.fromOffset(14, 6)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = UiTheme.TITLE_FONT
	titleLabel.TextSize = 23
	titleLabel.TextColor3 = COLORS.titleText
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.Text = "STAFF EDITOR"
	titleLabel.Parent = header
	UiTheme.goldText(titleLabel)

	local subtitleLabel = Instance.new("TextLabel")
	subtitleLabel.Size = UDim2.new(1, -68, 0, 18)
	subtitleLabel.Position = UDim2.fromOffset(14, 30)
	subtitleLabel.BackgroundTransparency = 1
	subtitleLabel.Font = Enum.Font.Gotham
	subtitleLabel.TextSize = 12
	subtitleLabel.TextColor3 = COLORS.textSecondary
	subtitleLabel.TextXAlignment = Enum.TextXAlignment.Left
	subtitleLabel.Text = "Arrange modules in cast order"
	subtitleLabel.Parent = header

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(44, 44)
	closeBtn.Position = UDim2.new(1, -50, 0, 6)
	closeBtn.BackgroundColor3 = COLORS.clearBg
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 18
	closeBtn.TextColor3 = COLORS.textPrimary
	closeBtn.Text = "✕"
	closeBtn.AutoButtonColor = true
	closeBtn.Parent = header
	addCorner(closeBtn, 8)

	-- Slot Selector Bar (44px buttons)
	local slotBar = Instance.new("Frame")
	slotBar.Size = UDim2.new(1, -24, 0, 44)
	slotBar.Position = UDim2.fromOffset(12, 64)
	slotBar.BackgroundTransparency = 1
	slotBar.Parent = modal

	local primarySlotBtn = Instance.new("TextButton")
	primarySlotBtn.Size = UDim2.new(0.5, -4, 1, 0)
	primarySlotBtn.Position = UDim2.fromOffset(0, 0)
	primarySlotBtn.BackgroundColor3 = COLORS.slotActiveBg
	primarySlotBtn.Font = Enum.Font.GothamBold
	primarySlotBtn.TextSize = 14
	primarySlotBtn.TextColor3 = COLORS.textPrimary
	primarySlotBtn.Text = "Staff 1"
	primarySlotBtn.Parent = slotBar
	addCorner(primarySlotBtn, 8)
	addStroke(primarySlotBtn, COLORS.slotActiveStroke, 1.5, 0.2)

	local defenseSlotBtn = Instance.new("TextButton")
	defenseSlotBtn.Size = UDim2.new(0.5, -4, 1, 0)
	defenseSlotBtn.Position = UDim2.new(0.5, 4, 0, 0)
	defenseSlotBtn.BackgroundColor3 = COLORS.cardBg
	defenseSlotBtn.Font = Enum.Font.GothamBold
	defenseSlotBtn.TextSize = 14
	defenseSlotBtn.TextColor3 = COLORS.textSecondary
	defenseSlotBtn.Text = "Staff 2"
	defenseSlotBtn.Parent = slotBar
	addCorner(defenseSlotBtn, 8)
	local defenseStroke = Instance.new("UIStroke")
	defenseStroke.Color = COLORS.cardStroke
	defenseStroke.Thickness = 1.5
	defenseStroke.Transparency = 0.3
	defenseStroke.Parent = defenseSlotBtn

	local primaryStroke = primarySlotBtn:FindFirstChildOfClass("UIStroke")

	-- Main Body (Left: Sequence + Palette, Right: Preview + Actions)
	local body = Instance.new("Frame")
	body.Size = UDim2.new(1, -24, 1, -120)
	body.Position = UDim2.fromOffset(12, 114)
	body.BackgroundTransparency = 1
	body.Parent = modal

	local leftCol = Instance.new("Frame")
	leftCol.Size = UDim2.new(0.56, -6, 1, 0)
	leftCol.Position = UDim2.fromOffset(0, 0)
	leftCol.BackgroundTransparency = 1
	leftCol.Parent = body

	local rightCol = Instance.new("Frame")
	rightCol.Size = UDim2.new(0.44, -6, 1, 0)
	rightCol.Position = UDim2.new(0.56, 6, 0, 0)
	rightCol.BackgroundColor3 = COLORS.sectionBg
	rightCol.BorderSizePixel = 0
	rightCol.Parent = body
	addCorner(rightCol, 8)
	addStroke(rightCol, COLORS.cardStroke, 1, 0.35)

	-- Sequence Section (Top Half of Left Column)
	local seqSection = Instance.new("Frame")
	seqSection.Size = UDim2.new(1, 0, 0.52, -4)
	seqSection.Position = UDim2.fromOffset(0, 0)
	seqSection.BackgroundColor3 = COLORS.sectionBg
	seqSection.BorderSizePixel = 0
	seqSection.Parent = leftCol
	addCorner(seqSection, 8)
	addStroke(seqSection, COLORS.cardStroke, 1, 0.35)

	local seqHeader = Instance.new("Frame")
	seqHeader.Size = UDim2.new(1, -16, 0, 26)
	seqHeader.Position = UDim2.fromOffset(8, 6)
	seqHeader.BackgroundTransparency = 1
	seqHeader.Parent = seqSection

	local seqTitle = Instance.new("TextLabel")
	seqTitle.Size = UDim2.new(0.65, 0, 1, 0)
	seqTitle.BackgroundTransparency = 1
	seqTitle.Font = Enum.Font.GothamBold
	seqTitle.TextSize = 13
	seqTitle.TextColor3 = COLORS.titleText
	seqTitle.TextXAlignment = Enum.TextXAlignment.Left
	seqTitle.Text = "SEQUENCE"
	seqTitle.Parent = seqHeader

	local capacityLabel = Instance.new("TextLabel")
	capacityLabel.Size = UDim2.new(0.35, 0, 1, 0)
	capacityLabel.Position = UDim2.new(0.65, 0, 0, 0)
	capacityLabel.BackgroundTransparency = 1
	capacityLabel.Font = Enum.Font.GothamBold
	capacityLabel.TextSize = 13
	capacityLabel.TextColor3 = COLORS.textSecondary
	capacityLabel.TextXAlignment = Enum.TextXAlignment.Right
	capacityLabel.Text = string.format("0 / %d", StaffData.CapacityForSlot("primary"))
	capacityLabel.Parent = seqHeader

	local seqScroll = Instance.new("ScrollingFrame")
	seqScroll.Size = UDim2.new(1, -12, 1, -38)
	seqScroll.Position = UDim2.fromOffset(6, 32)
	seqScroll.BackgroundTransparency = 1
	seqScroll.BorderSizePixel = 0
	seqScroll.ScrollBarThickness = 6
	seqScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	seqScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	seqScroll.Parent = seqSection

	local seqLayout = Instance.new("UIListLayout")
	seqLayout.SortOrder = Enum.SortOrder.LayoutOrder
	seqLayout.Padding = UDim.new(0, 6)
	seqLayout.Parent = seqScroll

	-- Palette Section (Bottom Half of Left Column)
	local palSection = Instance.new("Frame")
	palSection.Size = UDim2.new(1, 0, 0.48, -4)
	palSection.Position = UDim2.new(0, 0, 0.52, 4)
	palSection.BackgroundColor3 = COLORS.sectionBg
	palSection.BorderSizePixel = 0
	palSection.Parent = leftCol
	addCorner(palSection, 8)
	addStroke(palSection, COLORS.cardStroke, 1, 0.35)

	local palTitle = Instance.new("TextLabel")
	palTitle.Size = UDim2.new(1, -16, 0, 26)
	palTitle.Position = UDim2.fromOffset(8, 6)
	palTitle.BackgroundTransparency = 1
	palTitle.Font = Enum.Font.GothamBold
	palTitle.TextSize = 13
	palTitle.TextColor3 = COLORS.titleText
	palTitle.TextXAlignment = Enum.TextXAlignment.Left
	palTitle.Text = "PALETTE (Tap to append)"
	palTitle.Parent = palSection

	local palScroll = Instance.new("ScrollingFrame")
	palScroll.Size = UDim2.new(1, -12, 1, -38)
	palScroll.Position = UDim2.fromOffset(6, 32)
	palScroll.BackgroundTransparency = 1
	palScroll.BorderSizePixel = 0
	palScroll.ScrollBarThickness = 6
	palScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	palScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	palScroll.Parent = palSection

	local palLayout = Instance.new("UIListLayout")
	palLayout.SortOrder = Enum.SortOrder.LayoutOrder
	palLayout.Padding = UDim.new(0, 6)
	palLayout.Parent = palScroll

	-- Right Column: Preview Scroll + Action Buttons
	local previewTitle = Instance.new("TextLabel")
	previewTitle.Size = UDim2.new(1, -16, 0, 26)
	previewTitle.Position = UDim2.fromOffset(10, 6)
	previewTitle.BackgroundTransparency = 1
	previewTitle.Font = Enum.Font.GothamBold
	previewTitle.TextSize = 13
	previewTitle.TextColor3 = COLORS.titleText
	previewTitle.TextXAlignment = Enum.TextXAlignment.Left
	previewTitle.Text = "LIVE PREVIEW"
	previewTitle.Parent = rightCol

	local previewScroll = Instance.new("ScrollingFrame")
	previewScroll.Size = UDim2.new(1, -16, 1, -138)
	previewScroll.Position = UDim2.fromOffset(8, 34)
	previewScroll.BackgroundTransparency = 1
	previewScroll.BorderSizePixel = 0
	previewScroll.ScrollBarThickness = 6
	previewScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	previewScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	previewScroll.Parent = rightCol

	local previewLayout = Instance.new("UIListLayout")
	previewLayout.SortOrder = Enum.SortOrder.LayoutOrder
	previewLayout.Padding = UDim.new(0, 8)
	previewLayout.Parent = previewScroll

	local payloadNotice = Instance.new("TextLabel")
	payloadNotice.Size = UDim2.new(1, 0, 0, 0)
	payloadNotice.AutomaticSize = Enum.AutomaticSize.Y
	payloadNotice.BackgroundColor3 = COLORS.payloadBg
	payloadNotice.Font = Enum.Font.GothamBold
	payloadNotice.TextSize = 12
	payloadNotice.TextColor3 = COLORS.payloadText
	payloadNotice.TextWrapped = true
	payloadNotice.TextXAlignment = Enum.TextXAlignment.Left
	payloadNotice.Text = "Нагрузка пока не работает в бою"
	payloadNotice.Visible = false
	payloadNotice.LayoutOrder = 1
	payloadNotice.Parent = previewScroll
	addCorner(payloadNotice, 6)
	local payloadPad = Instance.new("UIPadding")
	payloadPad.PaddingTop = UDim.new(0, 6)
	payloadPad.PaddingBottom = UDim.new(0, 6)
	payloadPad.PaddingLeft = UDim.new(0, 8)
	payloadPad.PaddingRight = UDim.new(0, 8)
	payloadPad.Parent = payloadNotice

	local treeDescLabel = Instance.new("TextLabel")
	treeDescLabel.Size = UDim2.new(1, 0, 0, 0)
	treeDescLabel.AutomaticSize = Enum.AutomaticSize.Y
	treeDescLabel.BackgroundColor3 = COLORS.cardBg
	treeDescLabel.Font = Enum.Font.GothamMedium
	treeDescLabel.TextSize = 14
	treeDescLabel.TextColor3 = COLORS.textPrimary
	treeDescLabel.TextWrapped = true
	treeDescLabel.TextXAlignment = Enum.TextXAlignment.Left
	treeDescLabel.Text = ""
	treeDescLabel.LayoutOrder = 2
	treeDescLabel.Parent = previewScroll
	addCorner(treeDescLabel, 6)
	local treePad = Instance.new("UIPadding")
	treePad.PaddingTop = UDim.new(0, 8)
	treePad.PaddingBottom = UDim.new(0, 8)
	treePad.PaddingLeft = UDim.new(0, 8)
	treePad.PaddingRight = UDim.new(0, 8)
	treePad.Parent = treeDescLabel

	local statsLabel = Instance.new("TextLabel")
	statsLabel.Size = UDim2.new(1, 0, 0, 0)
	statsLabel.AutomaticSize = Enum.AutomaticSize.Y
	statsLabel.BackgroundTransparency = 1
	statsLabel.Font = Enum.Font.GothamBold
	statsLabel.TextSize = 13
	statsLabel.TextColor3 = COLORS.textSecondary
	statsLabel.TextWrapped = true
	statsLabel.TextXAlignment = Enum.TextXAlignment.Left
	statsLabel.Text = ""
	statsLabel.LayoutOrder = 3
	statsLabel.Parent = previewScroll

	local warningsContainer = Instance.new("Frame")
	warningsContainer.Size = UDim2.new(1, 0, 0, 0)
	warningsContainer.AutomaticSize = Enum.AutomaticSize.Y
	warningsContainer.BackgroundTransparency = 1
	warningsContainer.LayoutOrder = 4
	warningsContainer.Parent = previewScroll

	local warningsLayout = Instance.new("UIListLayout")
	warningsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	warningsLayout.Padding = UDim.new(0, 4)
	warningsLayout.Parent = warningsContainer

	-- Status + Save / Clear Footer (44px buttons)
	local statusLabel = Instance.new("TextLabel")
	statusLabel.Size = UDim2.new(1, -16, 0, 24)
	statusLabel.Position = UDim2.new(0, 8, 1, -80)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Font = Enum.Font.GothamMedium
	statusLabel.TextSize = 12
	statusLabel.TextColor3 = COLORS.textSecondary
	statusLabel.TextXAlignment = Enum.TextXAlignment.Left
	statusLabel.TextTruncate = Enum.TextTruncate.AtEnd
	statusLabel.Text = ""
	statusLabel.Parent = rightCol

	local actionsRow = Instance.new("Frame")
	actionsRow.Size = UDim2.new(1, -16, 0, 44)
	actionsRow.Position = UDim2.new(0, 8, 1, -52)
	actionsRow.BackgroundTransparency = 1
	actionsRow.Parent = rightCol

	local saveBtn = Instance.new("TextButton")
	saveBtn.Size = UDim2.new(0.62, -4, 1, 0)
	saveBtn.Position = UDim2.fromOffset(0, 0)
	saveBtn.BackgroundColor3 = COLORS.saveBg
	saveBtn.Font = Enum.Font.GothamBold
	saveBtn.TextSize = 15
	saveBtn.TextColor3 = COLORS.textPrimary
	saveBtn.Text = "Сохранить"
	saveBtn.Parent = actionsRow
	addCorner(saveBtn, 8)

	local clearBtn = Instance.new("TextButton")
	clearBtn.Size = UDim2.new(0.38, -4, 1, 0)
	clearBtn.Position = UDim2.new(0.62, 4, 0, 0)
	clearBtn.BackgroundColor3 = COLORS.clearBg
	clearBtn.Font = Enum.Font.GothamBold
	clearBtn.TextSize = 14
	clearBtn.TextColor3 = COLORS.textPrimary
	clearBtn.Text = "Очистить"
	clearBtn.Parent = actionsRow
	addCorner(clearBtn, 8)

	-- State
	local latestProfile: Profile? = nil
	local selectedSlot: SpellSlotId = "primary"
	local workingSequence: { string } = {}
	local hasLoadedInitialSlot = false
	local isSaving = false

	local function setStatus(text: string, color: Color3?)
		statusLabel.Text = text
		statusLabel.TextColor3 = color or COLORS.textSecondary
	end

	local function isDefenseUnlocked(profile: Profile?): boolean
		if ModuleRegistry.IsDevUnlockAll() then
			return true
		end
		if not profile then
			return false
		end
		local level = if typeof(profile.level) == "number" then profile.level else 1
		return level >= getDefenseRequiredLevel()
	end

	local function refreshSlotButtons()
		local defenseOpen = isDefenseUnlocked(latestProfile)
		local defenseReq = getDefenseRequiredLevel()

		if selectedSlot == "primary" then
			primarySlotBtn.BackgroundColor3 = COLORS.slotActiveBg
			primarySlotBtn.TextColor3 = COLORS.textPrimary
			if primaryStroke then
				primaryStroke.Color = COLORS.slotActiveStroke
			end
		else
			primarySlotBtn.BackgroundColor3 = COLORS.cardBg
			primarySlotBtn.TextColor3 = COLORS.textSecondary
			if primaryStroke then
				primaryStroke.Color = COLORS.cardStroke
			end
		end

		if not defenseOpen then
			defenseSlotBtn.Text = string.format("Staff 2 (Lv %d)", defenseReq)
			defenseSlotBtn.BackgroundColor3 = COLORS.slotLockedBg
			defenseSlotBtn.TextColor3 = COLORS.textMuted
			defenseStroke.Color = COLORS.cardStroke
		elseif selectedSlot == "defense" then
			defenseSlotBtn.Text = "Staff 2"
			defenseSlotBtn.BackgroundColor3 = COLORS.slotActiveBg
			defenseSlotBtn.TextColor3 = COLORS.textPrimary
			defenseStroke.Color = COLORS.slotActiveStroke
		else
			defenseSlotBtn.Text = "Staff 2"
			defenseSlotBtn.BackgroundColor3 = COLORS.cardBg
			defenseSlotBtn.TextColor3 = COLORS.textSecondary
			defenseStroke.Color = COLORS.cardStroke
		end
	end

	local function addWarningBadge(text: string, bgColor: Color3, textColor: Color3, order: number)
		local badge = Instance.new("TextLabel")
		badge.Size = UDim2.new(1, 0, 0, 0)
		badge.AutomaticSize = Enum.AutomaticSize.Y
		badge.BackgroundColor3 = bgColor
		badge.Font = Enum.Font.GothamBold
		badge.TextSize = 12
		badge.TextColor3 = textColor
		badge.TextWrapped = true
		badge.TextXAlignment = Enum.TextXAlignment.Left
		badge.Text = text
		badge.LayoutOrder = order
		badge.Parent = warningsContainer
		addCorner(badge, 6)

		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0, 5)
		pad.PaddingBottom = UDim.new(0, 5)
		pad.PaddingLeft = UDim.new(0, 8)
		pad.PaddingRight = UDim.new(0, 8)
		pad.Parent = badge
	end

	local function refreshPreview()
		clearChildrenOfClass(warningsContainer, true)

		local capacity = StaffData.CapacityForSlot(selectedSlot)
		local count = #workingSequence
		capacityLabel.Text = string.format("%d / %d", count, capacity)
		capacityLabel.TextColor3 = if count > capacity then COLORS.warnRedText else COLORS.textSecondary

		if not latestProfile then
			payloadNotice.Visible = false
			treeDescLabel.Text = "Waiting for profile..."
			treeDescLabel.TextColor3 = COLORS.textMuted
			statsLabel.Text = ""
			return
		end

		local playerLevel = if typeof(latestProfile.level) == "number" then latestProfile.level else 1
		local compileRes = SpellCompilerV2.Compile(workingSequence, {
			playerLevel = playerLevel,
			mastery = CharacterData.GetMasteryBook(latestProfile),
			ignoreProgression = ModuleRegistry.IsDevUnlockAll(),
			capacity = capacity,
		})

		if compileRes.ok and compileRes.root then
			local hasPayload = compileRes.root.payload ~= nil
			payloadNotice.Visible = hasPayload and not WardPayload.IsFullyExecuted(compileRes.root)

			local desc = SpellTreeDescribe.Describe(compileRes.root)
			treeDescLabel.Text = if desc ~= "" then desc else "Empty"
			treeDescLabel.TextColor3 = COLORS.textPrimary

			local focusCost = compileRes.focusCost or 0
			local cooldown = compileRes.cooldown or 0
			statsLabel.Text = string.format("Focus: %d   •   Cooldown: %.2fs", focusCost, cooldown)

			if compileRes.warnings then
				for idx, warningCode in compileRes.warnings do
					if warningCode == "hits_caster" then
						addWarningBadge("⚠ Заденет вас!", COLORS.warnRedBg, COLORS.warnRedText, idx)
					elseif warningCode == "no_effect" then
						addWarningBadge("⚠ Ничего не произойдёт", COLORS.warnYellowBg, COLORS.warnYellowText, idx)
					end
				end
			end
		else
			payloadNotice.Visible = false
			treeDescLabel.Text = formatCompilerError(compileRes.error, count, capacity)
			treeDescLabel.TextColor3 = COLORS.warnRedText
			statsLabel.Text = ""
		end
	end

	local refreshSequenceList: () -> ()

	local function makeSeqButton(parent: Instance, text: string, xPos: number, bgColor: Color3, enabled: boolean): TextButton
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.fromOffset(44, 44)
		btn.Position = UDim2.new(1, xPos, 0.5, -22)
		btn.BackgroundColor3 = if enabled then bgColor else COLORS.btnDisabledBg
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 15
		btn.TextColor3 = if enabled then COLORS.textPrimary else COLORS.textMuted
		btn.Text = text
		btn.AutoButtonColor = enabled
		btn.Active = enabled
		btn.Parent = parent
		addCorner(btn, 6)
		return btn
	end

	refreshSequenceList = function()
		clearChildrenOfClass(seqScroll, true)

		if #workingSequence == 0 then
			local emptyLabel = Instance.new("TextLabel")
			emptyLabel.Size = UDim2.new(1, 0, 0, 48)
			emptyLabel.BackgroundTransparency = 1
			emptyLabel.Font = Enum.Font.Gotham
			emptyLabel.TextSize = 13
			emptyLabel.TextColor3 = COLORS.textMuted
			emptyLabel.TextWrapped = true
			emptyLabel.Text = "Последовательность пуста. Нажмите на модуль в палитре ниже."
			emptyLabel.Parent = seqScroll
			refreshPreview()
			return
		end

		local total = #workingSequence
		for index, moduleId in workingSequence do
			local def = ModuleRegistry.Get(moduleId)
			local displayName = if def then def.name else moduleId
			local roleText, roleColor = getRoleLabelAndColor(if def then def.kind else "augment")

			local card = Instance.new("Frame")
			card.Size = UDim2.new(1, -4, 0, 52)
			card.BackgroundColor3 = COLORS.cardBg
			card.BorderSizePixel = 0
			card.LayoutOrder = index
			card.Parent = seqScroll
			addCorner(card, 8)
			addStroke(card, COLORS.cardStroke, 1, 0.3)

			local posBadge = Instance.new("TextLabel")
			posBadge.Size = UDim2.fromOffset(30, 30)
			posBadge.Position = UDim2.new(0, 8, 0.5, -15)
			posBadge.BackgroundColor3 = COLORS.cardAltBg
			posBadge.Font = Enum.Font.GothamBold
			posBadge.TextSize = 13
			posBadge.TextColor3 = COLORS.titleText
			posBadge.Text = tostring(index)
			posBadge.Parent = card
			addCorner(posBadge, 6)

			local nameLabel = Instance.new("TextLabel")
			nameLabel.Size = UDim2.new(1, -192, 0, 22)
			nameLabel.Position = UDim2.fromOffset(46, 6)
			nameLabel.BackgroundTransparency = 1
			nameLabel.Font = Enum.Font.GothamBold
			nameLabel.TextSize = 14
			nameLabel.TextColor3 = COLORS.textPrimary
			nameLabel.TextXAlignment = Enum.TextXAlignment.Left
			nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
			nameLabel.Text = displayName
			nameLabel.Parent = card

			local roleLabel = Instance.new("TextLabel")
			roleLabel.Size = UDim2.new(1, -192, 0, 16)
			roleLabel.Position = UDim2.fromOffset(46, 28)
			roleLabel.BackgroundTransparency = 1
			roleLabel.Font = Enum.Font.GothamMedium
			roleLabel.TextSize = 12
			roleLabel.TextColor3 = roleColor
			roleLabel.TextXAlignment = Enum.TextXAlignment.Left
			roleLabel.Text = roleText
			roleLabel.Parent = card

			local canUp = index > 1
			local canDown = index < total
			local upBtn = makeSeqButton(card, "▲", -144, COLORS.cardAltBg, canUp)
			local downBtn = makeSeqButton(card, "▼", -96, COLORS.cardAltBg, canDown)
			local removeBtn = makeSeqButton(card, "✕", -48, COLORS.clearBg, true)

			if canUp then
				upBtn.MouseButton1Click:Connect(function()
					local tmp = workingSequence[index - 1]
					workingSequence[index - 1] = workingSequence[index]
					workingSequence[index] = tmp
					setStatus("", nil)
					refreshSequenceList()
				end)
			end
			if canDown then
				downBtn.MouseButton1Click:Connect(function()
					local tmp = workingSequence[index + 1]
					workingSequence[index + 1] = workingSequence[index]
					workingSequence[index] = tmp
					setStatus("", nil)
					refreshSequenceList()
				end)
			end
			removeBtn.MouseButton1Click:Connect(function()
				table.remove(workingSequence, index)
				setStatus("", nil)
				refreshSequenceList()
			end)
		end

		refreshPreview()
	end

	local function refreshPalette()
		clearChildrenOfClass(palScroll, true)

		if not latestProfile then
			return
		end

		local allDefs = ModuleRegistry.GetAll()
		local usableDefs: { ModuleDefEntry } = {}
		for _, def in allDefs do
			if ModuleRegistry.IsUsableInProfile(latestProfile, def.id) then
				table.insert(usableDefs, def)
			end
		end

		if #usableDefs == 0 then
			local noneLabel = Instance.new("TextLabel")
			noneLabel.Size = UDim2.new(1, 0, 0, 44)
			noneLabel.BackgroundTransparency = 1
			noneLabel.Font = Enum.Font.Gotham
			noneLabel.TextSize = 13
			noneLabel.TextColor3 = COLORS.textMuted
			noneLabel.Text = "Нет доступных модулей."
			noneLabel.Parent = palScroll
			return
		end

		for orderIndex, def in usableDefs do
			local roleText, roleColor = getRoleLabelAndColor(def.kind)

			local btn = Instance.new("TextButton")
			btn.Size = UDim2.new(1, -4, 0, 46)
			btn.BackgroundColor3 = COLORS.cardBg
			btn.BorderSizePixel = 0
			btn.Text = ""
			btn.LayoutOrder = orderIndex
			btn.AutoButtonColor = true
			btn.Parent = palScroll
			addCorner(btn, 8)
			addStroke(btn, COLORS.cardStroke, 1, 0.3)

			local strip = Instance.new("Frame")
			strip.Size = UDim2.new(0, 4, 1, -12)
			strip.Position = UDim2.fromOffset(6, 6)
			strip.BackgroundColor3 = roleColor
			strip.BorderSizePixel = 0
			strip.Parent = btn
			addCorner(strip, 2)

			local nameLabel = Instance.new("TextLabel")
			nameLabel.Size = UDim2.new(0.6, -16, 1, 0)
			nameLabel.Position = UDim2.fromOffset(18, 0)
			nameLabel.BackgroundTransparency = 1
			nameLabel.Font = Enum.Font.GothamBold
			nameLabel.TextSize = 14
			nameLabel.TextColor3 = COLORS.textPrimary
			nameLabel.TextXAlignment = Enum.TextXAlignment.Left
			nameLabel.Text = def.name
			nameLabel.Parent = btn

			local roleLabel = Instance.new("TextLabel")
			roleLabel.Size = UDim2.new(0.4, -12, 1, 0)
			roleLabel.Position = UDim2.new(0.6, 0, 0, 0)
			roleLabel.BackgroundTransparency = 1
			roleLabel.Font = Enum.Font.GothamMedium
			roleLabel.TextSize = 12
			roleLabel.TextColor3 = roleColor
			roleLabel.TextXAlignment = Enum.TextXAlignment.Right
			roleLabel.Text = "+ " .. roleText
			roleLabel.Parent = btn

			btn.MouseButton1Click:Connect(function()
				table.insert(workingSequence, def.moduleId)
				setStatus("", nil)
				refreshSequenceList()
			end)
		end
	end

	local function loadSlotSequence(slot: SpellSlotId)
		selectedSlot = slot
		workingSequence = extractSequenceFromSlot(latestProfile, slot)
		setStatus("", nil)
		refreshSlotButtons()
		refreshSequenceList()
	end

	setOpenImpl = function(open: boolean)
		if isOpen == open then
			return
		end
		isOpen = open
		screenGui.Enabled = open
		if open then
			loadSlotSequence(selectedSlot)
			refreshPalette()
			UiTheme.pop(modal)
		end
		for _, listener in visibilityListeners do
			listener(open)
		end
	end

	closeBtn.MouseButton1Click:Connect(function()
		StaffBuilderController.SetOpen(false)
	end)

	primarySlotBtn.MouseButton1Click:Connect(function()
		loadSlotSequence("primary")
	end)

	defenseSlotBtn.MouseButton1Click:Connect(function()
		if not isDefenseUnlocked(latestProfile) then
			setStatus(string.format("Посох 2 открывается на %d уровне.", getDefenseRequiredLevel()), COLORS.warnYellowText)
			return
		end
		loadSlotSequence("defense")
	end)

	clearBtn.MouseButton1Click:Connect(function()
		workingSequence = {}
		setStatus("", nil)
		refreshSequenceList()
	end)

	saveBtn.MouseButton1Click:Connect(function()
		if isSaving then
			return
		end
		if not latestProfile then
			setStatus("Профиль ещё не загружен.", COLORS.warnRedText)
			return
		end
		isSaving = true
		saveBtn.Text = "Сохранение..."
		setStatus("", nil)

		local okCall, result = pcall(function()
			return requestSetSpellSequence:InvokeServer(selectedSlot, workingSequence) :: ActionResult
		end)

		isSaving = false
		saveBtn.Text = "Сохранить"

		if not okCall or typeof(result) ~= "table" then
			setStatus("Ошибка связи с сервером.", COLORS.warnRedText)
			return
		end
		if result.ok then
			setStatus("Сохранено!", Color3.fromRGB(134, 234, 160))
		else
			setStatus(formatCompilerError(result.error, #workingSequence, StaffData.CapacityForSlot(selectedSlot)), COLORS.warnRedText)
		end
	end)

	snapshot.OnClientEvent:Connect(function(profile: Profile)
		latestProfile = profile
		if not hasLoadedInitialSlot then
			hasLoadedInitialSlot = true
			workingSequence = extractSequenceFromSlot(profile, selectedSlot)
		end
		if isOpen then
			refreshSlotButtons()
			refreshPalette()
			refreshPreview()
		end
	end)
end

return StaffBuilderController
