--!strict

--[[
	Order Selection & Order Status UI ("Выбор Ордена" at level 10).
	Matches UiTheme ("ashen arcana"), supports desktop & mobile layouts, and uses a two-step confirmation
	so players never pick a permanent Order by accident.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local sharedFolder = ReplicatedStorage:WaitForChild("Shared")
sharedFolder:WaitForChild("Types")
local configFolder = sharedFolder:WaitForChild("Config")

local Types = require(ReplicatedStorage.Shared.Types)
local CharacterData = require(sharedFolder:WaitForChild("CharacterData") :: ModuleScript)
local Orders = require(configFolder:WaitForChild("Orders") :: ModuleScript)
local OrderRules = require(sharedFolder:WaitForChild("OrderRules") :: ModuleScript)

type ActionResult = Types.ActionResult
type OrderDef = Orders.OrderDef
type Profile = Types.Profile

local UiTheme = require(script.Parent.UiTheme)

local COLORS = {
	backdrop = Color3.fromRGB(8, 6, 14),
	modalBg = Color3.fromRGB(22, 18, 32),
	headerBg = Color3.fromRGB(48, 37, 62),
	cardBg = Color3.fromRGB(34, 28, 48),
	cardSelectedBg = Color3.fromRGB(46, 38, 64),
	titleText = Color3.fromRGB(252, 228, 160),
	textPrimary = Color3.fromRGB(240, 238, 244),
	textSecondary = Color3.fromRGB(204, 196, 216),
	textMuted = Color3.fromRGB(152, 144, 168),
	confirmBg = Color3.fromRGB(46, 128, 84),
	warnBg = Color3.fromRGB(168, 92, 36),
	disabledBg = Color3.fromRGB(42, 38, 54),
	closeBtn = Color3.fromRGB(116, 46, 50),
	validGreen = Color3.fromRGB(128, 228, 152),
	errorRed = Color3.fromRGB(246, 108, 108),
	scrollBar = Color3.fromRGB(168, 134, 84),
}

local OrderController = {}

local visibilityCallbacks: { (boolean) -> () } = {}
local setOpenImpl: ((boolean) -> ())? = nil
local isOpenState = false

function OrderController.IsOpen(): boolean
	return isOpenState
end

function OrderController.SetOpen(open: boolean)
	if setOpenImpl then
		setOpenImpl(open)
	end
end

function OrderController.Toggle()
	OrderController.SetOpen(not isOpenState)
end

function OrderController.OnVisibilityChanged(callback: (boolean) -> ())
	table.insert(visibilityCallbacks, callback)
end

local function addCorner(inst: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = inst
end

local function addStroke(inst: GuiObject, color: Color3, thickness: number, transparency: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transparency or 0
	s.Parent = inst
	return s
end

local function drawOrderOrb(parent: Instance, color: Color3)
	local glow = Instance.new("Frame")
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.Position = UDim2.fromScale(0.5, 0.5)
	glow.Size = UDim2.fromScale(1, 1)
	glow.BackgroundColor3 = color
	glow.BackgroundTransparency = 0.78
	glow.BorderSizePixel = 0
	glow.Parent = parent
	addCorner(glow, 1000)

	local orb = Instance.new("Frame")
	orb.AnchorPoint = Vector2.new(0.5, 0.5)
	orb.Position = UDim2.fromScale(0.5, 0.5)
	orb.Size = UDim2.fromScale(0.68, 0.68)
	orb.BackgroundColor3 = color
	orb.BorderSizePixel = 0
	orb.Parent = parent
	addCorner(orb, 1000)

	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(color:Lerp(Color3.fromRGB(255, 255, 255), 0.45), color:Lerp(Color3.fromRGB(0, 0, 0), 0.45))
	grad.Rotation = 90
	grad.Parent = orb

	local hl = Instance.new("Frame")
	hl.AnchorPoint = Vector2.new(0.5, 0.5)
	hl.Position = UDim2.fromScale(0.4, 0.34)
	hl.Size = UDim2.fromScale(0.24, 0.13)
	hl.Rotation = -28
	hl.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	hl.BackgroundTransparency = 0.35
	hl.BorderSizePixel = 0
	hl.Parent = parent
	addCorner(hl, 1000)
end

function OrderController.Start(remotes: Folder)
	local snapshotRemote = remotes:WaitForChild("ProfileSnapshot") :: RemoteEvent
	local chooseOrderRemote = remotes:WaitForChild("ChooseOrder") :: RemoteFunction

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "OrderGui"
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
	modal.Size = UDim2.fromOffset(880, 560)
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
	titleLabel.Size = UDim2.new(0.55, -12, 1, 0)
	titleLabel.Position = UDim2.fromOffset(12, 0)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = UiTheme.TITLE_FONT
	titleLabel.TextSize = 19
	titleLabel.TextColor3 = COLORS.titleText
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.Text = "ВЫБОР ОРДЕНА"
	titleLabel.Parent = header
	UiTheme.goldText(titleLabel)

	local levelLabel = Instance.new("TextLabel")
	levelLabel.Size = UDim2.new(0.45, -46, 1, 0)
	levelLabel.Position = UDim2.new(0.55, 0, 0, 0)
	levelLabel.BackgroundTransparency = 1
	levelLabel.Font = Enum.Font.GothamBold
	levelLabel.TextSize = 12
	levelLabel.TextColor3 = COLORS.textSecondary
	levelLabel.TextXAlignment = Enum.TextXAlignment.Right
	levelLabel.Text = "Уровень: 1 / 10"
	levelLabel.Parent = header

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

	local subLabel = Instance.new("TextLabel")
	subLabel.Size = UDim2.new(1, 0, 0, 24)
	subLabel.Position = UDim2.fromOffset(0, 42)
	subLabel.BackgroundTransparency = 1
	subLabel.Font = Enum.Font.Gotham
	subLabel.TextSize = 12
	subLabel.TextWrapped = true
	subLabel.TextColor3 = COLORS.textSecondary
	subLabel.TextXAlignment = Enum.TextXAlignment.Left
	subLabel.Text = "На 10 уровне маг выбирает один Орден: он открывает свою стихию и путь развития."
	subLabel.Parent = modal

	-- Cards container
	local cardsScroll = Instance.new("ScrollingFrame")
	cardsScroll.Size = UDim2.new(1, 0, 1, -124)
	cardsScroll.Position = UDim2.fromOffset(0, 72)
	cardsScroll.CanvasSize = UDim2.fromOffset(0, 0)
	cardsScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	cardsScroll.ScrollingDirection = Enum.ScrollingDirection.Y
	cardsScroll.ScrollBarThickness = 4
	cardsScroll.ScrollBarImageColor3 = COLORS.scrollBar
	cardsScroll.BackgroundTransparency = 1
	cardsScroll.BorderSizePixel = 0
	cardsScroll.Parent = modal

	local cardsLayout = Instance.new("UIListLayout")
	cardsLayout.FillDirection = Enum.FillDirection.Horizontal
	cardsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	cardsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cardsLayout.Padding = UDim.new(0, 10)
	cardsLayout.Parent = cardsScroll

	-- Footer action bar
	local footer = Instance.new("Frame")
	footer.Size = UDim2.new(1, 0, 0, 44)
	footer.Position = UDim2.new(0, 0, 1, -44)
	footer.BackgroundColor3 = COLORS.cardBg
	footer.BackgroundTransparency = 0.2
	footer.BorderSizePixel = 0
	footer.Parent = modal
	addCorner(footer, 8)
	addStroke(footer, Color3.fromRGB(76, 62, 54), 1, 0.45)

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Size = UDim2.new(1, -240, 1, 0)
	statusLabel.Position = UDim2.fromOffset(12, 0)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Font = Enum.Font.GothamBold
	statusLabel.TextSize = 12
	statusLabel.TextWrapped = true
	statusLabel.TextColor3 = COLORS.textSecondary
	statusLabel.TextXAlignment = Enum.TextXAlignment.Left
	statusLabel.Text = "Выберите Орден для просмотра."
	statusLabel.Parent = footer

	local actionButton = Instance.new("TextButton")
	actionButton.Size = UDim2.fromOffset(220, 32)
	actionButton.Position = UDim2.new(1, -228, 0.5, -16)
	actionButton.BackgroundColor3 = COLORS.disabledBg
	actionButton.BorderSizePixel = 0
	actionButton.Font = Enum.Font.GothamBold
	actionButton.TextSize = 12
	actionButton.TextColor3 = COLORS.textMuted
	actionButton.Text = "Выбрать Орден"
	actionButton.Parent = footer
	addCorner(actionButton, 7)

	local latestProfile: Profile? = nil
	local selectedOrderId: string = Orders.List[1]
	local confirming = false
	local busy = false
	local cardRefs: { [string]: { frame: TextButton, stroke: UIStroke, badge: TextLabel } } = {}

	local function updateResponsiveLayout()
		local camera = workspace.CurrentCamera
		local viewportX = if camera then camera.ViewportSize.X else 1920
		local viewportY = if camera then camera.ViewportSize.Y else 1080
		local width = math.clamp(viewportX - 24, 300, 900)
		local height = math.clamp(viewportY - 24, 360, 580)
		modal.Size = UDim2.fromOffset(width, height)

		local isNarrow = width < 660
		cardsLayout.FillDirection = if isNarrow then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal
		local cardW = if isNarrow then width - 32 else math.floor((width - 48) / 3)
		local cardH = if isNarrow then 220 else math.max(300, height - 134)
		for _, ref in cardRefs do
			ref.frame.Size = UDim2.fromOffset(cardW, cardH)
		end
	end

	-- Build the 3 Order cards once
	for index, orderId in Orders.List do
		local def: OrderDef = Orders.ById[orderId]

		local card = Instance.new("TextButton")
		card.Name = "Order_" .. orderId
		card.LayoutOrder = index
		card.Size = UDim2.fromOffset(270, 380)
		card.BackgroundColor3 = COLORS.cardBg
		card.BackgroundTransparency = 0.08
		card.BorderSizePixel = 0
		card.Text = ""
		card.AutoButtonColor = false
		card.Parent = cardsScroll
		addCorner(card, 10)
		local stroke = addStroke(card, def.accent, 1.25, 0.45)

		local cardPad = Instance.new("UIPadding")
		cardPad.PaddingTop = UDim.new(0, 12)
		cardPad.PaddingBottom = UDim.new(0, 12)
		cardPad.PaddingLeft = UDim.new(0, 12)
		cardPad.PaddingRight = UDim.new(0, 12)
		cardPad.Parent = card

		local cardList = Instance.new("UIListLayout")
		cardList.SortOrder = Enum.SortOrder.LayoutOrder
		cardList.HorizontalAlignment = Enum.HorizontalAlignment.Center
		cardList.Padding = UDim.new(0, 8)
		cardList.Parent = card

		local orbHolder = Instance.new("Frame")
		orbHolder.Size = UDim2.fromOffset(56, 56)
		orbHolder.BackgroundTransparency = 1
		orbHolder.LayoutOrder = 1
		orbHolder.Parent = card
		drawOrderOrb(orbHolder, def.accent)

		local nameLabel = Instance.new("TextLabel")
		nameLabel.Size = UDim2.new(1, 0, 0, 22)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Font = Enum.Font.GothamBold
		nameLabel.TextSize = 16
		nameLabel.TextColor3 = def.accent
		nameLabel.Text = def.name
		nameLabel.LayoutOrder = 2
		nameLabel.Parent = card

		local roleBadge = Instance.new("TextLabel")
		roleBadge.Size = UDim2.new(0.85, 0, 0, 22)
		roleBadge.BackgroundColor3 = Color3.fromRGB(24, 20, 34)
		roleBadge.BorderSizePixel = 0
		roleBadge.Font = Enum.Font.GothamBold
		roleBadge.TextSize = 11
		roleBadge.TextColor3 = COLORS.textPrimary
		roleBadge.Text = def.role
		roleBadge.LayoutOrder = 3
		roleBadge.Parent = card
		addCorner(roleBadge, 5)
		addStroke(roleBadge, def.accent, 1, 0.55)

		local descLabel = Instance.new("TextLabel")
		descLabel.Size = UDim2.new(1, 0, 0, 0)
		descLabel.AutomaticSize = Enum.AutomaticSize.Y
		descLabel.BackgroundTransparency = 1
		descLabel.Font = Enum.Font.Gotham
		descLabel.TextSize = 12
		descLabel.TextWrapped = true
		descLabel.TextColor3 = COLORS.textSecondary
		descLabel.TextXAlignment = Enum.TextXAlignment.Left
		descLabel.Text = def.description
		descLabel.LayoutOrder = 4
		descLabel.Parent = card

		local highlightsBox = Instance.new("Frame")
		highlightsBox.Size = UDim2.new(1, 0, 0, 0)
		highlightsBox.AutomaticSize = Enum.AutomaticSize.Y
		highlightsBox.BackgroundTransparency = 1
		highlightsBox.LayoutOrder = 5
		highlightsBox.Parent = card

		local hlLayout = Instance.new("UIListLayout")
		hlLayout.SortOrder = Enum.SortOrder.LayoutOrder
		hlLayout.Padding = UDim.new(0, 4)
		hlLayout.Parent = highlightsBox

		for hlIndex, text in def.highlights do
			local line = Instance.new("TextLabel")
			line.Size = UDim2.new(1, 0, 0, 0)
			line.AutomaticSize = Enum.AutomaticSize.Y
			line.BackgroundTransparency = 1
			line.Font = Enum.Font.GothamBold
			line.TextSize = 11
			line.TextWrapped = true
			line.TextColor3 = COLORS.textPrimary
			line.TextXAlignment = Enum.TextXAlignment.Left
			line.Text = "• " .. text
			line.LayoutOrder = hlIndex
			line.Parent = highlightsBox
		end

		cardRefs[orderId] = {
			frame = card,
			stroke = stroke,
			badge = roleBadge,
		}

		card.MouseButton1Click:Connect(function()
			if busy then
				return
			end
			if CharacterData.GetOrderId(latestProfile) ~= nil then
				return
			end
			selectedOrderId = orderId
			confirming = false
			-- Refresh visual state
			for id, ref in cardRefs do
				local o = Orders.ById[id]
				local isSel = id == selectedOrderId
				ref.frame.BackgroundColor3 = if isSel then COLORS.cardSelectedBg else COLORS.cardBg
				ref.stroke.Color = if isSel then UiTheme.C.goldBright else o.accent
				ref.stroke.Thickness = if isSel then 2 else 1.25
				ref.stroke.Transparency = if isSel then 0 else 0.45
			end
			local canChoose, err = OrderRules.CanChoose(latestProfile, selectedOrderId)
			if canChoose then
				actionButton.Text = "Выбрать: " .. def.shortName
				actionButton.BackgroundColor3 = COLORS.confirmBg
				actionButton.TextColor3 = Color3.fromRGB(255, 255, 255)
				actionButton.Active = true
				actionButton.AutoButtonColor = true
				statusLabel.Text = "Выбран: " .. def.name .. ". Нажмите «Выбрать», затем подтвердите."
				statusLabel.TextColor3 = COLORS.textSecondary
			elseif err == "level_too_low" then
				local lv = if latestProfile then latestProfile.level else 1
				actionButton.Text = string.format("Нужен ур. %d", Orders.RequiredLevel)
				actionButton.BackgroundColor3 = COLORS.disabledBg
				actionButton.TextColor3 = COLORS.textMuted
				actionButton.Active = false
				actionButton.AutoButtonColor = false
				statusLabel.Text = string.format("Выбор Ордена откроется на %d уровне (сейчас ур. %d).", Orders.RequiredLevel, lv)
				statusLabel.TextColor3 = COLORS.textMuted
			elseif err == "requirements_not_met" then
				actionButton.Text = "Нужен квест 10"
				actionButton.BackgroundColor3 = COLORS.disabledBg
				actionButton.TextColor3 = COLORS.textMuted
				actionButton.Active = false
				actionButton.AutoButtonColor = false
				statusLabel.Text = "Сначала пройди квест «Командир разлома» у Тальи."
				statusLabel.TextColor3 = COLORS.textMuted
			elseif err == "not_active" then
				actionButton.Text = "Квест «Выбор»"
				actionButton.BackgroundColor3 = COLORS.disabledBg
				actionButton.TextColor3 = COLORS.textMuted
				actionButton.Active = false
				actionButton.AutoButtonColor = false
				statusLabel.Text = "Прими квест «Выбор» у Тальи, чтобы выбрать Орден."
				statusLabel.TextColor3 = COLORS.textMuted
			end
		end)
	end

	local function refreshAll()
		local profile = latestProfile
		local currentOrderId = CharacterData.GetOrderId(profile)
		local lv = if profile then profile.level else 1

		levelLabel.Text = string.format("Уровень: %d / %d", lv, Orders.RequiredLevel)

		if currentOrderId ~= nil then
			selectedOrderId = currentOrderId
			local activeDef = Orders.Get(currentOrderId)
			titleLabel.Text = if activeDef then ("ОРДЕН · " .. string.upper(activeDef.name)) else "ОРДЕН"
			levelLabel.Text = "Орден выбран"
		else
			titleLabel.Text = "ВЫБОР ОРДЕНА"
		end

		for id, ref in cardRefs do
			local o = Orders.ById[id]
			local isSel = id == selectedOrderId
			ref.frame.BackgroundColor3 = if isSel then COLORS.cardSelectedBg else COLORS.cardBg
			ref.stroke.Color = if isSel then UiTheme.C.goldBright else o.accent
			ref.stroke.Thickness = if isSel then 2 else 1.25
			ref.stroke.Transparency = if isSel then 0 else 0.45
			if currentOrderId == id then
				ref.badge.Text = "ВАШ ОРДЕН"
			else
				ref.badge.Text = o.role
			end
		end

		if currentOrderId ~= nil then
			local activeDef = Orders.Get(currentOrderId)
			actionButton.Text = "Орден выбран"
			actionButton.BackgroundColor3 = COLORS.disabledBg
			actionButton.TextColor3 = COLORS.validGreen
			actionButton.Active = false
			actionButton.AutoButtonColor = false
			statusLabel.Text = if activeDef
				then ("Вы состоите в: " .. activeDef.name .. ". Стихия открыта в Конструкторе (M).")
				else "Орден выбран."
			statusLabel.TextColor3 = COLORS.validGreen
			return
		end

		local def = Orders.Get(selectedOrderId)
		local canChoose, err = OrderRules.CanChoose(profile, selectedOrderId)
		if busy then
			actionButton.Text = "Вступаем..."
			actionButton.BackgroundColor3 = COLORS.disabledBg
			actionButton.TextColor3 = COLORS.textMuted
			actionButton.Active = false
			actionButton.AutoButtonColor = false
		elseif canChoose and def then
			actionButton.Active = true
			actionButton.AutoButtonColor = true
			actionButton.TextColor3 = Color3.fromRGB(255, 255, 255)
			if confirming then
				actionButton.Text = "Подтвердить: " .. def.shortName .. "!"
				actionButton.BackgroundColor3 = COLORS.warnBg
				statusLabel.Text = "Выбор постоянный! Нажмите ещё раз для подтверждения."
				statusLabel.TextColor3 = COLORS.titleText
			else
				actionButton.Text = "Выбрать: " .. def.shortName
				actionButton.BackgroundColor3 = COLORS.confirmBg
				statusLabel.Text = "Выбран: " .. def.name .. ". Нажмите кнопку для вступления."
				statusLabel.TextColor3 = COLORS.textSecondary
			end
		else
			actionButton.Active = false
			actionButton.AutoButtonColor = false
			actionButton.BackgroundColor3 = COLORS.disabledBg
			actionButton.TextColor3 = COLORS.textMuted
			if err == "level_too_low" then
				actionButton.Text = string.format("Нужен ур. %d", Orders.RequiredLevel)
				statusLabel.Text = string.format("Выбор Ордена откроется на %d уровне (сейчас ур. %d).", Orders.RequiredLevel, lv)
				statusLabel.TextColor3 = COLORS.textMuted
			elseif err == "requirements_not_met" then
				actionButton.Text = "Нужен квест 10"
				statusLabel.Text = "Сначала пройди квест «Командир разлома» у Тальи."
				statusLabel.TextColor3 = COLORS.textMuted
			elseif err == "not_active" then
				actionButton.Text = "Квест «Выбор»"
				statusLabel.Text = "Прими квест «Выбор» у Тальи, чтобы выбрать Орден."
				statusLabel.TextColor3 = COLORS.textMuted
			else
				actionButton.Text = "Недоступно"
				statusLabel.Text = "Загрузка профиля..."
				statusLabel.TextColor3 = COLORS.textMuted
			end
		end
	end

	actionButton.MouseButton1Click:Connect(function()
		if busy then
			return
		end
		local canChoose, _ = OrderRules.CanChoose(latestProfile, selectedOrderId)
		if not canChoose then
			return
		end
		if not confirming then
			confirming = true
			refreshAll()
			return
		end

		busy = true
		confirming = false
		refreshAll()
		task.spawn(function()
			local ok, result = pcall(function(): ActionResult
				return chooseOrderRemote:InvokeServer(selectedOrderId)
			end)
			busy = false
			if not ok then
				statusLabel.Text = "Ошибка сети при выборе Ордена."
				statusLabel.TextColor3 = COLORS.errorRed
			elseif not result.ok then
				statusLabel.Text = "Не удалось выбрать Орден: " .. tostring(result.error)
				statusLabel.TextColor3 = COLORS.errorRed
			end
			refreshAll()
		end)
	end)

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

	local function applyOpenState(open: boolean)
		isOpenState = open
		confirming = false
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

return OrderController
