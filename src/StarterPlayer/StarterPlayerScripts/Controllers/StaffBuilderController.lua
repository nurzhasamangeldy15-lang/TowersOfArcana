--!strict

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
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
local SlotAccess = require(sharedFolder:WaitForChild("SlotAccess") :: ModuleScript)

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

local function addStroke(inst: GuiObject, color: Color3, thickness: number, transparency: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency or 0
	stroke.Parent = inst
	return stroke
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
		return string.format("Цепочка слишком длинная: %d / %d.", count, capacity)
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
	local recipe: SpellRecipe? = nil
	if slot == "defense" then
		recipe = profile.spells.defense
	elseif slot == "slot3" then
		recipe = profile.spells.slot3
	else
		recipe = profile.spells.primary
	end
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

-- ---------- Noita-style editor: icon strip of the cast chain on top, icon palette below ----------

local C = UiTheme.C

local ELEMENT_OF_MODULE = {
	elem_ember = "ember",
	elem_stone = "stone",
	elem_wind = "gale",
} :: { [string]: string }

local ROLE_HINT = {
	delivery = "Носитель: задаёт форму полёта. Нужен один, дальше идут усиления и нагрузка.",
	element = "Стихия: добавляет урон и эффект стихии.",
	augment = "Усиление: меняет то, что делает заклинание при попадании.",
} :: { [string]: string }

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

-- Draws a simple icon for a module into a square container (children use scale, so any size works).
local function drawModuleIcon(box: Instance, def: ModuleDefEntry)
	local anyDef = def :: any
	local id: string = tostring(anyDef.id)
	local moduleId: string = tostring(anyDef.moduleId)
	local kind: string = tostring(anyDef.kind)
	local _, roleColor = getRoleLabelAndColor(kind)

	if kind == "element" then
		local elementId = ELEMENT_OF_MODULE[moduleId] or (anyDef.element :: string?)
		local color = UiTheme.elementColor(elementId)
		local glow = shape(box, color, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), 0, 1000)
		glow.BackgroundTransparency = 0.8
		local orb = shape(box, color, UDim2.fromScale(0.68, 0.68), UDim2.fromScale(0.5, 0.5), 0, 1000)
		gradient(orb, tint(color, 0.5), shade(color, 0.45))
		local hl = shape(box, Color3.fromRGB(255, 255, 255), UDim2.fromScale(0.26, 0.14), UDim2.fromScale(0.4, 0.34), -30, 1000)
		hl.BackgroundTransparency = 0.4
	elseif kind == "delivery" then
		if id == "beam" then
			local glow = shape(box, roleColor, UDim2.fromScale(0.96, 0.34), UDim2.fromScale(0.5, 0.5), -35, 1000)
			glow.BackgroundTransparency = 0.78
			local bar = shape(box, roleColor, UDim2.fromScale(0.9, 0.14), UDim2.fromScale(0.5, 0.5), -35, 1000)
			gradient(bar, tint(roleColor, 0.7), roleColor)
		elseif id == "ward" then
			local body = shape(box, roleColor, UDim2.fromScale(0.62, 0.74), UDim2.fromScale(0.5, 0.48), 0, 10)
			gradient(body, tint(roleColor, 0.35), shade(roleColor, 0.4))
			shape(box, tint(roleColor, 0.8), UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.5, 0.46), 45, 2)
		else
			-- projectile and any other carrier: a bolt with a tail
			for i = 1, 3 do
				local tail = shape(box, roleColor, UDim2.fromScale(0.2 - i * 0.04, 0.2 - i * 0.04), UDim2.fromScale(0.3 - i * 0.08, 0.7 + i * 0.08 - 0.2), 0, 1000)
				tail.BackgroundTransparency = 0.35 + i * 0.15
			end
			local head = shape(box, roleColor, UDim2.fromScale(0.42, 0.42), UDim2.fromScale(0.62, 0.38), 0, 1000)
			gradient(head, tint(roleColor, 0.6), shade(roleColor, 0.25))
		end
	else
		-- augments
		if id == "explosion" then
			shape(box, roleColor, UDim2.fromScale(0.52, 0.52), UDim2.fromScale(0.5, 0.5), 0, 4)
			shape(box, tint(roleColor, 0.5), UDim2.fromScale(0.52, 0.52), UDim2.fromScale(0.5, 0.5), 45, 4)
			shape(box, Color3.fromRGB(255, 255, 255), UDim2.fromScale(0.2, 0.2), UDim2.fromScale(0.5, 0.5), 0, 1000)
		elseif id == "split" then
			for _, p in { { 0.5, 0.26 }, { 0.26, 0.7 }, { 0.74, 0.7 } } do
				local orb = shape(box, roleColor, UDim2.fromScale(0.3, 0.3), UDim2.fromScale(p[1], p[2]), 0, 1000)
				gradient(orb, tint(roleColor, 0.5), shade(roleColor, 0.2))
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
				shape(box, tint(roleColor, 0.5), UDim2.fromScale(0.2, 0.2), UDim2.fromScale(p[1], p[2]), 0, 1000)
			end
		else
			local outer = shape(box, roleColor, UDim2.fromScale(0.6, 0.6), UDim2.fromScale(0.5, 0.5), 45, 3)
			outer.BackgroundTransparency = 1
			addStroke(outer, roleColor, 2, 0)
			shape(box, tint(roleColor, 0.4), UDim2.fromScale(0.26, 0.26), UDim2.fromScale(0.5, 0.5), 45, 2)
		end
	end
end

local function moduleStats(def: ModuleDefEntry): string
	local comp = (def :: any).component
	if typeof(comp) ~= "table" then
		return ""
	end
	local parts: { string } = {}
	if typeof(comp.baseDamage) == "number" and comp.baseDamage > 0 then
		table.insert(parts, string.format("Урон %d", comp.baseDamage))
	end
	if typeof(comp.damageMultiplier) == "number" and comp.damageMultiplier ~= 1 then
		table.insert(parts, string.format("Урон ×%.2f", comp.damageMultiplier))
	end
	if typeof(comp.focusCostDelta) == "number" and comp.focusCostDelta ~= 0 then
		table.insert(parts, string.format("Focus %+d", comp.focusCostDelta))
	end
	if typeof(comp.cooldownDelta) == "number" and comp.cooldownDelta ~= 0 then
		table.insert(parts, string.format("Перезарядка %+.1fс", comp.cooldownDelta))
	end
	return table.concat(parts, "   ·   ")
end

function StaffBuilderController.Start(remotes: Folder)
	local snapshot = remotes:WaitForChild("ProfileSnapshot") :: RemoteEvent
	local requestSetSpellSequence = remotes:WaitForChild("RequestSetSpellSequence") :: RemoteFunction
	local requestBuySlot3 = remotes:WaitForChild("RequestBuySlot3") :: RemoteFunction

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
	modal.Size = UDim2.fromScale(0.97, 0.96)
	modal.BackgroundColor3 = COLORS.modalBg
	modal.BorderSizePixel = 0
	modal.Parent = backdrop
	addCorner(modal, 10)
	UiTheme.skin(modal, 12, 0.1)
	UiTheme.cornerDiamonds(modal, 9, C.gold)

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(320, 400)
	sizeConstraint.MaxSize = Vector2.new(1120, 740)
	sizeConstraint.Parent = modal

	-- Header
	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(1, -80, 0, 24)
	titleLabel.Position = UDim2.fromOffset(16, 8)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.GothamBlack
	titleLabel.TextSize = 18
	titleLabel.TextColor3 = COLORS.titleText
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.Text = "КОНСТРУКТОР ЗАКЛИНАНИЙ"
	titleLabel.Parent = modal
	UiTheme.goldText(titleLabel)

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(32, 32)
	closeBtn.Position = UDim2.new(1, -42, 0, 6)
	closeBtn.BackgroundColor3 = COLORS.clearBg
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 16
	closeBtn.TextColor3 = COLORS.textPrimary
	closeBtn.Text = "X"
	closeBtn.Parent = modal
	addCorner(closeBtn, 8)
	UiTheme.hover(closeBtn, COLORS.clearBg, Color3.fromRGB(110, 60, 66))

	local content = Instance.new("Frame")
	content.BackgroundTransparency = 1
	content.Position = UDim2.fromOffset(10, 44)
	content.Size = UDim2.new(1, -20, 1, -54)
	content.Parent = modal

	local function padded(label: TextLabel, v: number, h: number)
		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0, v)
		pad.PaddingBottom = UDim.new(0, v)
		pad.PaddingLeft = UDim.new(0, h)
		pad.PaddingRight = UDim.new(0, h)
		pad.Parent = label
	end

	local leftCol = Instance.new("Frame")
	leftCol.BackgroundTransparency = 1
	leftCol.Size = UDim2.new(0.63, -5, 1, 0)
	leftCol.Parent = content

	local rightCol = Instance.new("Frame")
	rightCol.Size = UDim2.new(0.37, -5, 1, 0)
	rightCol.Position = UDim2.new(0.63, 5, 0, 0)
	rightCol.BackgroundColor3 = COLORS.sectionBg
	rightCol.BorderSizePixel = 0
	rightCol.Parent = content
	addCorner(rightCol, 10)
	addStroke(rightCol, COLORS.cardStroke, 1, 0.3)

	-- Cast chain (left, top)
	local stripCard = Instance.new("Frame")
	stripCard.Size = UDim2.new(1, 0, 0, 128)
	stripCard.BackgroundColor3 = COLORS.sectionBg
	stripCard.BorderSizePixel = 0
	stripCard.Parent = leftCol
	addCorner(stripCard, 10)
	addStroke(stripCard, COLORS.cardStroke, 1, 0.3)

	local stripTitle = Instance.new("TextLabel")
	stripTitle.Position = UDim2.fromOffset(12, 4)
	stripTitle.Size = UDim2.new(0.74, 0, 0, 18)
	stripTitle.TextTruncate = Enum.TextTruncate.AtEnd
	stripTitle.BackgroundTransparency = 1
	stripTitle.Font = Enum.Font.GothamBold
	stripTitle.TextSize = 11
	stripTitle.TextColor3 = C.gold
	stripTitle.TextXAlignment = Enum.TextXAlignment.Left
	stripTitle.Text = "ЦЕПОЧКА КАСТА: перетаскивай слоты, чтобы поменять порядок; вынеси за рамку, чтобы убрать"
	stripTitle.Parent = stripCard

	local capacityLabel = Instance.new("TextLabel")
	capacityLabel.AnchorPoint = Vector2.new(1, 0)
	capacityLabel.Position = UDim2.new(1, -12, 0, 4)
	capacityLabel.Size = UDim2.new(0.24, 0, 0, 18)
	capacityLabel.BackgroundTransparency = 1
	capacityLabel.Font = Enum.Font.GothamBold
	capacityLabel.TextSize = 11
	capacityLabel.TextColor3 = COLORS.textSecondary
	capacityLabel.TextXAlignment = Enum.TextXAlignment.Right
	capacityLabel.Parent = stripCard

	local slotsScroll = Instance.new("ScrollingFrame")
	slotsScroll.Position = UDim2.fromOffset(8, 22)
	slotsScroll.Size = UDim2.new(1, -16, 0, 72)
	slotsScroll.BackgroundTransparency = 1
	slotsScroll.BorderSizePixel = 0
	slotsScroll.ScrollingDirection = Enum.ScrollingDirection.X
	slotsScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	slotsScroll.CanvasSize = UDim2.fromScale(0, 0)
	slotsScroll.ScrollBarThickness = 3
	slotsScroll.Parent = stripCard
	local slotsLayout = Instance.new("UIListLayout")
	slotsLayout.FillDirection = Enum.FillDirection.Horizontal
	slotsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	slotsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	slotsLayout.Padding = UDim.new(0, 3)
	slotsLayout.Parent = slotsScroll
	local slotsPad = Instance.new("UIPadding")
	slotsPad.PaddingLeft = UDim.new(0, 4)
	slotsPad.Parent = slotsScroll

	local toolbar = Instance.new("Frame")
	toolbar.Position = UDim2.new(0, 10, 1, -32)
	toolbar.Size = UDim2.new(1, -20, 0, 28)
	toolbar.BackgroundTransparency = 1
	toolbar.Parent = stripCard
	local toolbarLayout = Instance.new("UIListLayout")
	toolbarLayout.FillDirection = Enum.FillDirection.Horizontal
	toolbarLayout.SortOrder = Enum.SortOrder.LayoutOrder
	toolbarLayout.Padding = UDim.new(0, 6)
	toolbarLayout.Parent = toolbar

	local function makeToolButton(text: string, order: number, width: number): TextButton
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.fromOffset(width, 28)
		btn.LayoutOrder = order
		btn.BackgroundColor3 = COLORS.cardAltBg
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 12
		btn.TextColor3 = COLORS.textPrimary
		btn.Text = text
		btn.AutoButtonColor = false
		btn.Parent = toolbar
		addCorner(btn, 7)
		return btn
	end
	local leftBtn = makeToolButton("< Левее", 1, 80)
	local rightBtn = makeToolButton("Правее >", 2, 80)
	local removeBtn = makeToolButton("Убрать", 3, 70)
	local clearBtn = makeToolButton("Очистить всё", 4, 104)

	-- Module palette: ALL modules in one grid (left, below the chain)
	local paletteCard = Instance.new("Frame")
	paletteCard.Position = UDim2.fromOffset(0, 136)
	paletteCard.Size = UDim2.new(1, 0, 1, -136)
	paletteCard.BackgroundColor3 = COLORS.sectionBg
	paletteCard.BorderSizePixel = 0
	paletteCard.Parent = leftCol
	addCorner(paletteCard, 10)
	addStroke(paletteCard, COLORS.cardStroke, 1, 0.3)

	local palTitle = Instance.new("TextLabel")
	palTitle.Position = UDim2.fromOffset(12, 4)
	palTitle.Size = UDim2.new(1, -24, 0, 18)
	palTitle.BackgroundTransparency = 1
	palTitle.Font = Enum.Font.GothamBold
	palTitle.TextSize = 11
	palTitle.TextColor3 = C.gold
	palTitle.TextXAlignment = Enum.TextXAlignment.Left
	palTitle.Text = "МОДУЛИ: нажми или перетащи в цепочку   оранжевый: носитель   красный: стихия   голубой: усиление"
	palTitle.TextTruncate = Enum.TextTruncate.AtEnd
	palTitle.Parent = paletteCard

	local palScroll = Instance.new("ScrollingFrame")
	palScroll.Position = UDim2.fromOffset(8, 24)
	palScroll.Size = UDim2.new(1, -16, 1, -80)
	palScroll.BackgroundTransparency = 1
	palScroll.BorderSizePixel = 0
	palScroll.ScrollBarThickness = 4
	palScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	palScroll.CanvasSize = UDim2.fromScale(0, 0)
	palScroll.ScrollingDirection = Enum.ScrollingDirection.Y
	palScroll.Parent = paletteCard
	local palGrid = Instance.new("UIGridLayout")
	palGrid.CellSize = UDim2.fromOffset(66, 72)
	palGrid.CellPadding = UDim2.fromOffset(7, 7)
	palGrid.SortOrder = Enum.SortOrder.LayoutOrder
	palGrid.Parent = palScroll
	local palPad = Instance.new("UIPadding")
	palPad.PaddingTop = UDim.new(0, 3)
	palPad.PaddingLeft = UDim.new(0, 3)
	palPad.Parent = palScroll

	local infoBar = Instance.new("Frame")
	infoBar.AnchorPoint = Vector2.new(0, 1)
	infoBar.Position = UDim2.new(0, 8, 1, -6)
	infoBar.Size = UDim2.new(1, -16, 0, 46)
	infoBar.BackgroundColor3 = COLORS.cardBg
	infoBar.BorderSizePixel = 0
	infoBar.Parent = paletteCard
	addCorner(infoBar, 8)
	local infoTitle = Instance.new("TextLabel")
	infoTitle.Position = UDim2.fromOffset(10, 3)
	infoTitle.Size = UDim2.new(1, -20, 0, 16)
	infoTitle.BackgroundTransparency = 1
	infoTitle.Font = Enum.Font.GothamBold
	infoTitle.TextSize = 12
	infoTitle.TextColor3 = C.goldBright
	infoTitle.TextXAlignment = Enum.TextXAlignment.Left
	infoTitle.Text = "Наведи на модуль, чтобы узнать, что он делает"
	infoTitle.Parent = infoBar
	local infoText = Instance.new("TextLabel")
	infoText.Position = UDim2.fromOffset(10, 19)
	infoText.Size = UDim2.new(1, -20, 0, 24)
	infoText.BackgroundTransparency = 1
	infoText.Font = Enum.Font.Gotham
	infoText.TextSize = 11
	infoText.TextColor3 = COLORS.textSecondary
	infoText.TextWrapped = true
	infoText.TextXAlignment = Enum.TextXAlignment.Left
	infoText.TextYAlignment = Enum.TextYAlignment.Top
	infoText.Text = ""
	infoText.Parent = infoBar

	-- Right column: staff tabs, spell description, save
	local function makeTab(xScale: number, xOffset: number): TextButton
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(1 / 3, -9, 0, 32)
		btn.Position = UDim2.new(xScale, xOffset, 0, 8)
		btn.BackgroundColor3 = COLORS.cardBg
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 11
		btn.TextColor3 = COLORS.textSecondary
		btn.AutoButtonColor = false
		btn.Parent = rightCol
		addCorner(btn, 8)
		return btn
	end
	local primarySlotBtn = makeTab(0, 8)
	local defenseSlotBtn = makeTab(1 / 3, 4)
	local slot3Btn = makeTab(2 / 3, 1)
	local primaryStroke = addStroke(primarySlotBtn, COLORS.cardStroke, 1.5, 0.3)
	local defenseStroke = addStroke(defenseSlotBtn, COLORS.cardStroke, 1.5, 0.3)
	local slot3Stroke = addStroke(slot3Btn, COLORS.cardStroke, 1.5, 0.3)

	local previewScroll = Instance.new("ScrollingFrame")
	previewScroll.Position = UDim2.fromOffset(8, 48)
	previewScroll.Size = UDim2.new(1, -16, 1, -120)
	previewScroll.BackgroundTransparency = 1
	previewScroll.BorderSizePixel = 0
	previewScroll.ScrollBarThickness = 3
	previewScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	previewScroll.CanvasSize = UDim2.fromScale(0, 0)
	previewScroll.Parent = rightCol
	local previewLayout = Instance.new("UIListLayout")
	previewLayout.SortOrder = Enum.SortOrder.LayoutOrder
	previewLayout.Padding = UDim.new(0, 6)
	previewLayout.Parent = previewScroll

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
	treeDescLabel.LayoutOrder = 1
	treeDescLabel.Parent = previewScroll
	addCorner(treeDescLabel, 8)
	padded(treeDescLabel, 8, 10)

	local chipsRow = Instance.new("Frame")
	chipsRow.Size = UDim2.new(1, 0, 0, 28)
	chipsRow.BackgroundTransparency = 1
	chipsRow.LayoutOrder = 2
	chipsRow.Parent = previewScroll
	local chipsLayout = Instance.new("UIListLayout")
	chipsLayout.FillDirection = Enum.FillDirection.Horizontal
	chipsLayout.Padding = UDim.new(0, 6)
	chipsLayout.Parent = chipsRow
	local function makeChip(color: Color3): TextLabel
		local chip = Instance.new("TextLabel")
		chip.Size = UDim2.fromOffset(0, 26)
		chip.AutomaticSize = Enum.AutomaticSize.X
		chip.BackgroundColor3 = shade(color, 0.7)
		chip.Font = Enum.Font.GothamBold
		chip.TextSize = 12
		chip.TextColor3 = tint(color, 0.3)
		chip.Parent = chipsRow
		addCorner(chip, 13)
		addStroke(chip, color, 1, 0.45)
		padded(chip, 0, 10)
		return chip
	end
	local focusChip = makeChip(C.focus)
	local cooldownChip = makeChip(C.gold)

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
	payloadNotice.LayoutOrder = 3
	payloadNotice.Parent = previewScroll
	addCorner(payloadNotice, 6)
	padded(payloadNotice, 5, 8)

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

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Size = UDim2.new(1, -16, 0, 18)
	statusLabel.Position = UDim2.new(0, 8, 1, -66)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Font = Enum.Font.GothamMedium
	statusLabel.TextSize = 11
	statusLabel.TextColor3 = COLORS.textSecondary
	statusLabel.TextXAlignment = Enum.TextXAlignment.Left
	statusLabel.TextTruncate = Enum.TextTruncate.AtEnd
	statusLabel.Text = ""
	statusLabel.Parent = rightCol

	local saveBtn = Instance.new("TextButton")
	saveBtn.AnchorPoint = Vector2.new(0, 1)
	saveBtn.Size = UDim2.new(1, -16, 0, 40)
	saveBtn.Position = UDim2.new(0, 8, 1, -8)
	saveBtn.BackgroundColor3 = COLORS.saveBg
	saveBtn.Font = Enum.Font.GothamBold
	saveBtn.TextSize = 15
	saveBtn.TextColor3 = COLORS.textPrimary
	saveBtn.Text = "Сохранить заклинание"
	saveBtn.AutoButtonColor = false
	saveBtn.Parent = rightCol
	addCorner(saveBtn, 10)
	UiTheme.hover(saveBtn, COLORS.saveBg, Color3.fromRGB(62, 160, 106))

	-- State
	local latestProfile: Profile? = nil
	local selectedSlot: SpellSlotId = "primary"
	local workingSequence: { string } = {}
	local selectedIndex: number? = nil -- selected chain slot (filled)
	local hasLoadedInitialSlot = false
	local isSaving = false
	local slotButtons: { [number]: TextButton } = {}
	local lastSavedKey = ""

	local function sequenceKey(): string
		return table.concat(workingSequence, ",")
	end

	local function setStatus(text: string, color: Color3?)
		statusLabel.Text = text
		statusLabel.TextColor3 = color or COLORS.textSecondary
	end

	local function isSlotUnlocked(profile: Profile?, slotName: SpellSlotId): boolean
		if ModuleRegistry.IsDevUnlockAll() then
			return true
		end
		if not profile then
			return slotName == "primary"
		end
		return SlotAccess.IsUnlocked(profile.flags, slotName, false)
	end

	local function styleTab(btn: TextButton, stroke: UIStroke, text: string, active: boolean, locked: boolean)
		btn.Text = text
		btn.BackgroundColor3 = if locked then COLORS.slotLockedBg elseif active then COLORS.slotActiveBg else COLORS.cardBg
		btn.TextColor3 = if locked then COLORS.textMuted elseif active then COLORS.textPrimary else COLORS.textSecondary
		stroke.Color = if active and not locked then COLORS.slotActiveStroke else COLORS.cardStroke
	end

	local function refreshSlotButtons()
		local defenseOpen = isSlotUnlocked(latestProfile, "defense")
		local slot3Open = isSlotUnlocked(latestProfile, "slot3")
		styleTab(primarySlotBtn, primaryStroke, "Слот Q", selectedSlot == "primary", false)
		local defenseText = if defenseOpen then "Слот E" else "Слот E · квест"
		styleTab(defenseSlotBtn, defenseStroke, defenseText, selectedSlot == "defense", not defenseOpen)
		local slot3Text = if slot3Open then "Слот R" else "Слот R · Robux"
		styleTab(slot3Btn, slot3Stroke, slot3Text, selectedSlot == "slot3", not slot3Open)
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
		padded(badge, 5, 8)
	end

	local function refreshPreview()
		clearChildrenOfClass(warningsContainer, true)

		local capacity = StaffData.CapacityForSlot(selectedSlot)
		local count = #workingSequence
		capacityLabel.Text = string.format("занято %d из %d", count, capacity)
		capacityLabel.TextColor3 = if count > capacity then COLORS.warnRedText else COLORS.textSecondary
		focusChip.Visible = false
		cooldownChip.Visible = false

		if not latestProfile then
			payloadNotice.Visible = false
			treeDescLabel.Text = "Загрузка профиля..."
			treeDescLabel.TextColor3 = COLORS.textMuted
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
			treeDescLabel.Text = if desc ~= "" then desc else "Пусто"
			treeDescLabel.TextColor3 = COLORS.textPrimary

			focusChip.Text = string.format("Focus  %d", compileRes.focusCost or 0)
			cooldownChip.Text = string.format("Перезарядка  %.1f с", compileRes.cooldown or 0)
			focusChip.Visible = true
			cooldownChip.Visible = true

			if compileRes.warnings then
				for idx, warningCode in compileRes.warnings do
					if warningCode == "hits_caster" then
						addWarningBadge("Внимание: заклинание заденет вас!", COLORS.warnRedBg, COLORS.warnRedText, idx)
					elseif warningCode == "no_effect" then
						addWarningBadge("Внимание: ничего не произойдёт", COLORS.warnYellowBg, COLORS.warnYellowText, idx)
					end
				end
			end
		else
			payloadNotice.Visible = false
			treeDescLabel.Text = formatCompilerError(compileRes.error, count, capacity)
			treeDescLabel.TextColor3 = COLORS.warnRedText
		end
	end

	local refreshStrip: () -> ()

	local function showInfo(def: ModuleDefEntry)
		local roleText, roleColor = getRoleLabelAndColor(def.kind)
		infoTitle.Text = def.name .. "  ·  " .. roleText
		infoTitle.TextColor3 = tint(roleColor, 0.25)
		local stats = moduleStats(def)
		local hint = ROLE_HINT[def.kind] or ""
		infoText.Text = if stats ~= "" then stats .. "\n" .. hint else hint
	end

	local function insertModule(moduleId: string)
		local at = if selectedIndex ~= nil then selectedIndex + 1 else #workingSequence + 1
		table.insert(workingSequence, at, moduleId)
		selectedIndex = at
		setStatus("", nil)
		refreshStrip()
	end

	local function containsPoint(gui: GuiObject, p: Vector2): boolean
		local pos, size = gui.AbsolutePosition, gui.AbsoluteSize
		return p.X >= pos.X and p.X <= pos.X + size.X and p.Y >= pos.Y and p.Y <= pos.Y + size.Y
	end

	-- Unified press handler for palette tiles (fromIndex == nil) and filled chain slots.
	-- A short press is a click; moving past the threshold starts a drag with a ghost icon.
	local function beginDrag(def: ModuleDefEntry, fromIndex: number?, startInput: InputObject)
		local startPos = Vector2.new(startInput.Position.X, startInput.Position.Y)
		local dragging = false
		local ghost: Frame? = nil
		local hoverBtn: TextButton? = nil
		local hoverColor: Color3? = nil
		local moveConn: RBXScriptConnection? = nil
		local endConn: RBXScriptConnection? = nil

		local function pointerOf(input: InputObject): Vector2
			return Vector2.new(input.Position.X, input.Position.Y)
		end

		local function slotAt(p: Vector2): number?
			for index, btn in slotButtons do
				if btn.Parent ~= nil and containsPoint(btn, p) then
					return index
				end
			end
			return nil
		end

		local function setHover(index: number?)
			local btn = if index then slotButtons[index] else nil
			if btn == hoverBtn then
				return
			end
			if hoverBtn and hoverBtn.Parent and hoverColor then
				hoverBtn.BackgroundColor3 = hoverColor
			end
			hoverBtn = btn
			if btn then
				hoverColor = btn.BackgroundColor3
				btn.BackgroundColor3 = C.goldDim
			end
		end

		local function finish(p: Vector2)
			if moveConn then
				moveConn:Disconnect()
			end
			if endConn then
				endConn:Disconnect()
			end
			setHover(nil)
			if ghost then
				ghost:Destroy()
			end

			if not dragging then
				-- plain click
				showInfo(def)
				if fromIndex == nil then
					insertModule(def.moduleId)
				else
					selectedIndex = if selectedIndex == fromIndex then nil else fromIndex
					refreshStrip()
				end
				return
			end

			local target = slotAt(p)
			local inChain = containsPoint(stripCard, p)
			if fromIndex == nil then
				if target ~= nil then
					local at = math.min(target, #workingSequence + 1)
					table.insert(workingSequence, at, def.moduleId)
					selectedIndex = at
				elseif inChain then
					table.insert(workingSequence, def.moduleId)
					selectedIndex = #workingSequence
				else
					return
				end
			else
				if target ~= nil then
					local to = math.min(target, #workingSequence)
					if to ~= fromIndex then
						local moved = table.remove(workingSequence, fromIndex) :: string
						table.insert(workingSequence, to, moved)
					end
					selectedIndex = to
				elseif not inChain then
					table.remove(workingSequence, fromIndex)
					selectedIndex = nil
				else
					return
				end
			end
			setStatus("", nil)
			refreshStrip()
		end

		moveConn = UserInputService.InputChanged:Connect(function(input: InputObject)
			if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then
				return
			end
			local p = pointerOf(input)
			if not dragging and (p - startPos).Magnitude > 8 then
				dragging = true
				local g = Instance.new("Frame")
				g.AnchorPoint = Vector2.new(0.5, 0.5)
				g.Size = UDim2.fromOffset(44, 44)
				g.BackgroundTransparency = 1
				g.Parent = screenGui
				drawModuleIcon(g, def)
				ghost = g
			end
			if dragging then
				if ghost then
					ghost.Position = UDim2.fromOffset(p.X, p.Y)
				end
				setHover(slotAt(p))
			end
		end)
		endConn = UserInputService.InputEnded:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				finish(pointerOf(input))
			end
		end)
	end

	local function makeSlot(index: number, moduleId: string?, overCapacity: boolean): Frame
		local def = if moduleId then ModuleRegistry.Get(moduleId) else nil
		local roleColor = if def then select(2, getRoleLabelAndColor(def.kind)) else COLORS.cardStroke
		local isSelected = selectedIndex == index and moduleId ~= nil

		local btn = Instance.new("TextButton")
		btn.Size = UDim2.fromOffset(58, 68)
		btn.LayoutOrder = index * 2 - 1
		btn.AutoButtonColor = false
		btn.Text = ""
		btn.BackgroundColor3 = if moduleId then COLORS.cardAltBg else COLORS.cardBg
		btn.BackgroundTransparency = if moduleId then 0 else 0.4
		btn.BorderSizePixel = 0
		btn.Parent = slotsScroll
		slotButtons[index] = btn
		addCorner(btn, 9)
		local stroke = addStroke(btn, if overCapacity then COLORS.warnRedText elseif isSelected then C.goldBright else roleColor, if isSelected then 2.5 else 1.5, if moduleId then 0.1 else 0.6)
		if moduleId == nil then
			stroke.Transparency = 0.7
		end

		local number = Instance.new("TextLabel")
		number.Position = UDim2.fromOffset(5, 2)
		number.Size = UDim2.fromOffset(16, 14)
		number.BackgroundTransparency = 1
		number.Font = Enum.Font.GothamBold
		number.TextSize = 11
		number.TextColor3 = C.goldDim
		number.TextXAlignment = Enum.TextXAlignment.Left
		number.Text = tostring(index)
		number.Parent = btn

		if def then
			local iconBox = Instance.new("Frame")
			iconBox.BackgroundTransparency = 1
			iconBox.AnchorPoint = Vector2.new(0.5, 0)
			iconBox.Position = UDim2.new(0.5, 0, 0, 6)
			iconBox.Size = UDim2.fromOffset(34, 34)
			iconBox.Parent = btn
			drawModuleIcon(iconBox, def)

			local nameLabel = Instance.new("TextLabel")
			nameLabel.AnchorPoint = Vector2.new(0, 1)
			nameLabel.Position = UDim2.new(0, 2, 1, -3)
			nameLabel.Size = UDim2.new(1, -4, 0, 24)
			nameLabel.BackgroundTransparency = 1
			nameLabel.Font = Enum.Font.GothamBold
			nameLabel.TextSize = 11
			nameLabel.TextColor3 = COLORS.textPrimary
			nameLabel.TextWrapped = true
			nameLabel.Text = def.name
			nameLabel.Parent = btn
		else
			local plus = Instance.new("TextLabel")
			plus.Size = UDim2.fromScale(1, 1)
			plus.BackgroundTransparency = 1
			plus.Font = Enum.Font.GothamBold
			plus.TextSize = 28
			plus.TextColor3 = COLORS.textMuted
			plus.Text = "+"
			plus.Parent = btn
		end

		if def then
			btn.InputBegan:Connect(function(input: InputObject)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					beginDrag(def, index, input)
				end
			end)
		else
			btn.MouseButton1Click:Connect(function()
				selectedIndex = nil
				refreshStrip()
			end)
		end
		return btn
	end

	local function refreshToolbar()
		local selected = selectedIndex
		local has = selected ~= nil
		local function setEnabled(btn: TextButton, enabled: boolean)
			btn.Active = enabled
			btn.TextColor3 = if enabled then COLORS.textPrimary else COLORS.textMuted
			btn.BackgroundColor3 = if enabled then COLORS.cardAltBg else COLORS.btnDisabledBg
		end
		setEnabled(leftBtn, has and (selected :: number) > 1)
		setEnabled(rightBtn, has and (selected :: number) < #workingSequence)
		setEnabled(removeBtn, has)
		setEnabled(clearBtn, #workingSequence > 0)
	end

	refreshStrip = function()
		table.clear(slotButtons)
		for _, child in slotsScroll:GetChildren() do
			if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
				child:Destroy()
			end
		end
		if selectedIndex ~= nil and selectedIndex > #workingSequence then
			selectedIndex = if #workingSequence > 0 then #workingSequence else nil
		end
		local capacity = StaffData.CapacityForSlot(selectedSlot)
		local total = math.max(capacity, #workingSequence)
		for index = 1, total do
			makeSlot(index, workingSequence[index], index > capacity)
			if index < total then
				local link = Instance.new("Frame")
				link.LayoutOrder = index * 2
				link.Size = UDim2.fromOffset(10, 3)
				link.BackgroundColor3 = C.goldDim
				link.BackgroundTransparency = if workingSequence[index + 1] ~= nil then 0.1 else 0.7
				link.BorderSizePixel = 0
				link.Parent = slotsScroll
				addCorner(link, 2)
			end
		end
		refreshToolbar()
		refreshPreview()
	end

	local function refreshPalette()
		clearChildrenOfClass(palScroll, true)
		if not latestProfile then
			return
		end

		local order = 0
		for _, bucket in ModuleRegistry.BucketOrder do
			for _, def in ModuleRegistry.GetAll() do
				if (def :: any).bucket == bucket and ModuleRegistry.IsUsableInProfile(latestProfile, def.id) then
					order += 1
					local _, roleColor = getRoleLabelAndColor(def.kind)
					local tile = Instance.new("TextButton")
					tile.LayoutOrder = order
					tile.AutoButtonColor = false
					tile.Text = ""
					tile.BackgroundColor3 = COLORS.cardBg
					tile.BorderSizePixel = 0
					tile.Parent = palScroll
					addCorner(tile, 9)
					addStroke(tile, roleColor, 1.5, 0.35)
					UiTheme.hover(tile, COLORS.cardBg, COLORS.cardAltBg)

					local iconBox = Instance.new("Frame")
					iconBox.BackgroundTransparency = 1
					iconBox.AnchorPoint = Vector2.new(0.5, 0)
					iconBox.Position = UDim2.new(0.5, 0, 0, 6)
					iconBox.Size = UDim2.fromOffset(36, 36)
					iconBox.Parent = tile
					drawModuleIcon(iconBox, def)

					local nameLabel = Instance.new("TextLabel")
					nameLabel.AnchorPoint = Vector2.new(0, 1)
					nameLabel.Position = UDim2.new(0, 1, 1, -3)
					nameLabel.Size = UDim2.new(1, -2, 0, 22)
					nameLabel.BackgroundTransparency = 1
					nameLabel.Font = Enum.Font.GothamBold
					nameLabel.TextSize = 11
					nameLabel.TextColor3 = COLORS.textPrimary
					nameLabel.TextWrapped = true
					nameLabel.Text = def.name
					nameLabel.Parent = tile

					tile.MouseEnter:Connect(function()
						showInfo(def)
					end)
					tile.InputBegan:Connect(function(input: InputObject)
						if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
							beginDrag(def, nil, input)
						end
					end)
				end
			end
		end
	end

	local function loadSlotSequence(slot: SpellSlotId)
		selectedSlot = slot
		workingSequence = extractSequenceFromSlot(latestProfile, slot)
		lastSavedKey = sequenceKey()
		selectedIndex = nil
		setStatus("", nil)
		refreshSlotButtons()
		refreshStrip()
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
		if not isSlotUnlocked(latestProfile, "defense") then
			setStatus("Слот E открывается за квест: " .. SlotAccess.QuestHint .. ".", COLORS.warnYellowText)
			return
		end
		loadSlotSequence("defense")
	end)

	slot3Btn.MouseButton1Click:Connect(function()
		if not isSlotUnlocked(latestProfile, "slot3") then
			setStatus("Открываем покупку 3-го слота...", COLORS.warnYellowText)
			task.spawn(function()
				local ok, res = pcall(function(): ActionResult
					return requestBuySlot3:InvokeServer()
				end)
				if not ok then
					setStatus("Нет связи с сервером.", COLORS.warnRedText)
				elseif not res.ok then
					setStatus("Слот R откроется за Robux (настройте GamePassId).", COLORS.warnYellowText)
				else
					setStatus("Слот R открыт!", COLORS.titleText)
				end
			end)
			return
		end
		loadSlotSequence("slot3")
	end)

	local function swap(a: number, b: number)
		local tmp = workingSequence[a]
		workingSequence[a] = workingSequence[b]
		workingSequence[b] = tmp
	end

	leftBtn.MouseButton1Click:Connect(function()
		local i = selectedIndex
		if i ~= nil and i > 1 then
			swap(i, i - 1)
			selectedIndex = i - 1
			setStatus("", nil)
			refreshStrip()
		end
	end)
	rightBtn.MouseButton1Click:Connect(function()
		local i = selectedIndex
		if i ~= nil and i < #workingSequence then
			swap(i, i + 1)
			selectedIndex = i + 1
			setStatus("", nil)
			refreshStrip()
		end
	end)
	removeBtn.MouseButton1Click:Connect(function()
		local i = selectedIndex
		if i ~= nil then
			table.remove(workingSequence, i)
			selectedIndex = if #workingSequence > 0 then math.min(i, #workingSequence) else nil
			setStatus("", nil)
			refreshStrip()
		end
	end)
	clearBtn.MouseButton1Click:Connect(function()
		workingSequence = {}
		selectedIndex = nil
		setStatus("", nil)
		refreshStrip()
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
		saveBtn.Text = "Сохранить заклинание"

		if not okCall or typeof(result) ~= "table" then
			setStatus("Ошибка связи с сервером.", COLORS.warnRedText)
			return
		end
		if result.ok then
			lastSavedKey = sequenceKey()
			setStatus("Сохранено! Достань посох (1) и жми Q или E.", Color3.fromRGB(134, 234, 160))
		else
			setStatus(formatCompilerError(result.error, #workingSequence, StaffData.CapacityForSlot(selectedSlot)), COLORS.warnRedText)
		end
	end)

	-- Keyboard: Left / Right pick a slot of the chain, Delete removes the picked one.
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or not isOpen or #workingSequence == 0 then
			return
		end
		local key = input.KeyCode
		local i = selectedIndex
		if key == Enum.KeyCode.Left then
			selectedIndex = if i == nil then #workingSequence else math.max(1, i - 1)
			refreshStrip()
		elseif key == Enum.KeyCode.Right then
			selectedIndex = if i == nil then 1 else math.min(#workingSequence, i + 1)
			refreshStrip()
		elseif (key == Enum.KeyCode.Delete or key == Enum.KeyCode.Backspace) and i ~= nil then
			table.remove(workingSequence, i)
			selectedIndex = if #workingSequence > 0 then math.min(i, #workingSequence) else nil
			setStatus("", nil)
			refreshStrip()
		end
	end)

	snapshot.OnClientEvent:Connect(function(profile: Profile)
		latestProfile = profile
		if not hasLoadedInitialSlot then
			hasLoadedInitialSlot = true
			workingSequence = extractSequenceFromSlot(profile, selectedSlot)
			lastSavedKey = sequenceKey()
		end
		if isOpen then
			refreshSlotButtons()
			refreshPalette()
			refreshPreview()
		end
	end)
end

return StaffBuilderController
