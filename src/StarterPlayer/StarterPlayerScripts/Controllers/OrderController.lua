--!strict

--[[
	Order Envoy Dialogue UI (CHAPTER1_SCRIPT quest 11 "Выбор").
	Opened ONLY by interacting (E) with one of the three Order representative NPCs on the plaza
	(kai_ember, laris_veil, orm_dolmen) during active quest 11 after completing quest 10.
	There is NO main-menu button for choosing an Order.
	Never joins automatically on first click: requires [Я хочу вступить] -> [Подтвердить].
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local sharedFolder = ReplicatedStorage:WaitForChild("Shared")
sharedFolder:WaitForChild("Types")
local configFolder = sharedFolder:WaitForChild("Config")

local Types = require(ReplicatedStorage.Shared.Types)
local Orders = require(configFolder:WaitForChild("Orders") :: ModuleScript)
local Npcs = require(configFolder:WaitForChild("Npcs") :: ModuleScript)

type ActionResult = Types.ActionResult
type OrderDef = Orders.OrderDef

local UiTheme = require(script.Parent.UiTheme)

local COLORS = {
	panelBg = Color3.fromRGB(22, 18, 32),
	headerBg = Color3.fromRGB(48, 37, 62),
	btnInfo = Color3.fromRGB(48, 40, 68),
	btnJoin = Color3.fromRGB(46, 128, 84),
	btnConfirm = Color3.fromRGB(168, 92, 36),
	btnOther = Color3.fromRGB(42, 36, 56),
	titleText = Color3.fromRGB(252, 228, 160),
	textPrimary = Color3.fromRGB(240, 238, 244),
	textSecondary = Color3.fromRGB(204, 196, 216),
	textMuted = Color3.fromRGB(152, 144, 168),
	validGreen = Color3.fromRGB(128, 228, 152),
	errorRed = Color3.fromRGB(246, 108, 108),
	closeBtn = Color3.fromRGB(116, 46, 50),
}

type DialogueStep = "intro" | "info" | "confirm" | "done"

local OrderController = {}

local visibilityCallbacks: { (boolean) -> () } = {}
local isOpenState = false
local closeImpl: (() -> ())? = nil

function OrderController.IsOpen(): boolean
	return isOpenState
end

function OrderController.SetOpen(open: boolean)
	if not open and closeImpl then
		closeImpl()
	end
end

function OrderController.Toggle()
	if isOpenState and closeImpl then
		closeImpl()
	end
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
	for _, child in parent:GetChildren() do
		child:Destroy()
	end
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
	local envoyOpenRemote = remotes:WaitForChild("OrderEnvoyOpen") :: RemoteEvent
	local chooseOrderRemote = remotes:WaitForChild("ChooseOrder") :: RemoteFunction

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "OrderEnvoyGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = false
	screenGui.DisplayOrder = 12
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local panel = Instance.new("Frame")
	panel.Name = "EnvoyPanel"
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -34)
	panel.Size = UDim2.fromOffset(620, 260)
	panel.BackgroundColor3 = COLORS.panelBg
	panel.BackgroundTransparency = 0.04
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.Parent = screenGui
	UiTheme.skin(panel, 12, 0.08)
	UiTheme.cornerDiamonds(panel, 9, UiTheme.C.gold)

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 10)
	pad.PaddingBottom = UDim.new(0, 10)
	pad.PaddingLeft = UDim.new(0, 14)
	pad.PaddingRight = UDim.new(0, 14)
	pad.Parent = panel

	-- Header
	local header = Instance.new("Frame")
	header.Size = UDim2.new(1, 0, 0, 44)
	header.BackgroundColor3 = COLORS.headerBg
	header.BackgroundTransparency = 0.15
	header.BorderSizePixel = 0
	header.Parent = panel
	addCorner(header, 8)
	addStroke(header, Color3.fromRGB(92, 68, 50), 1, 0.35)

	local orbHolder = Instance.new("Frame")
	orbHolder.Size = UDim2.fromOffset(32, 32)
	orbHolder.Position = UDim2.fromOffset(8, 6)
	orbHolder.BackgroundTransparency = 1
	orbHolder.Parent = header

	local npcNameLabel = Instance.new("TextLabel")
	npcNameLabel.Size = UDim2.new(1, -84, 0, 20)
	npcNameLabel.Position = UDim2.fromOffset(48, 4)
	npcNameLabel.BackgroundTransparency = 1
	npcNameLabel.Font = Enum.Font.GothamBold
	npcNameLabel.TextSize = 15
	npcNameLabel.TextColor3 = COLORS.titleText
	npcNameLabel.TextXAlignment = Enum.TextXAlignment.Left
	npcNameLabel.Text = ""
	npcNameLabel.Parent = header

	local orderNameLabel = Instance.new("TextLabel")
	orderNameLabel.Size = UDim2.new(1, -84, 0, 16)
	orderNameLabel.Position = UDim2.fromOffset(48, 24)
	orderNameLabel.BackgroundTransparency = 1
	orderNameLabel.Font = Enum.Font.GothamBold
	orderNameLabel.TextSize = 12
	orderNameLabel.TextColor3 = COLORS.textSecondary
	orderNameLabel.TextXAlignment = Enum.TextXAlignment.Left
	orderNameLabel.Text = ""
	orderNameLabel.Parent = header

	local closeButton = Instance.new("TextButton")
	closeButton.Size = UDim2.fromOffset(28, 26)
	closeButton.Position = UDim2.new(1, -36, 0.5, -13)
	closeButton.BackgroundColor3 = COLORS.closeBtn
	closeButton.BorderSizePixel = 0
	closeButton.Font = Enum.Font.GothamBold
	closeButton.TextSize = 13
	closeButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	closeButton.Text = "X"
	closeButton.Parent = header
	addCorner(closeButton, 6)

	-- Speech body
	local bodyLabel = Instance.new("TextLabel")
	bodyLabel.Size = UDim2.new(1, 0, 0, 118)
	bodyLabel.Position = UDim2.fromOffset(0, 54)
	bodyLabel.BackgroundTransparency = 1
	bodyLabel.Font = Enum.Font.Gotham
	bodyLabel.TextSize = 14
	bodyLabel.TextWrapped = true
	bodyLabel.TextYAlignment = Enum.TextYAlignment.Top
	bodyLabel.TextXAlignment = Enum.TextXAlignment.Left
	bodyLabel.TextColor3 = COLORS.textPrimary
	bodyLabel.Text = ""
	bodyLabel.Parent = panel

	-- Action buttons row
	local buttonsRow = Instance.new("Frame")
	buttonsRow.Size = UDim2.new(1, 0, 0, 38)
	buttonsRow.Position = UDim2.new(0, 0, 1, -38)
	buttonsRow.BackgroundTransparency = 1
	buttonsRow.Parent = panel

	local buttonsLayout = Instance.new("UIListLayout")
	buttonsLayout.FillDirection = Enum.FillDirection.Horizontal
	buttonsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	buttonsLayout.Padding = UDim.new(0, 8)
	buttonsLayout.Parent = buttonsRow

	local function makeBtn(text: string, bg: Color3, order: number, widthScale: number): TextButton
		local btn = Instance.new("TextButton")
		btn.LayoutOrder = order
		btn.Size = UDim2.new(widthScale, -6, 1, 0)
		btn.BackgroundColor3 = bg
		btn.BorderSizePixel = 0
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 12
		btn.TextWrapped = true
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.Text = text
		btn.Parent = buttonsRow
		addCorner(btn, 7)
		return btn
	end

	local function clearButtons()
		for _, child in buttonsRow:GetChildren() do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end
	end

	local function updateResponsiveSize()
		local camera = workspace.CurrentCamera
		local vx = if camera then camera.ViewportSize.X else 1280
		local w = math.clamp(vx - 24, 300, 640)
		local h = if vx < 560 then 290 else 258
		panel.Size = UDim2.fromOffset(w, h)
		bodyLabel.Size = UDim2.new(1, 0, 0, h - 134)
	end
	updateResponsiveSize()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveSize)
	end

	-- State
	local activeOrder: OrderDef? = nil
	local activeAnchorPos: Vector3? = nil
	local step: DialogueStep = "intro"
	local busy = false

	local function close()
		isOpenState = false
		activeOrder = nil
		activeAnchorPos = nil
		busy = false
		panel.Visible = false
		for _, cb in visibilityCallbacks do
			cb(false)
		end
	end
	closeImpl = close

	local render: () -> ()
	render = function()
		local def = activeOrder
		if not def then
			close()
			return
		end
		clearButtons()

		if step == "intro" then
			bodyLabel.TextColor3 = COLORS.textPrimary
			bodyLabel.Text = string.format(
				"%s\n\n«Ты хочешь узнать больше о %s?»",
				def.envoySpeech,
				def.name
			)
			local infoBtn = makeBtn("Расскажи об Ордене", COLORS.btnInfo, 1, 0.34)
			local joinBtn = makeBtn("Я хочу вступить", COLORS.btnJoin, 2, 0.32)
			local otherBtn = makeBtn("Посмотреть другие", COLORS.btnOther, 3, 0.34)
			infoBtn.MouseButton1Click:Connect(function()
				step = "info"
				render()
			end)
			joinBtn.MouseButton1Click:Connect(function()
				step = "confirm"
				render()
			end)
			otherBtn.MouseButton1Click:Connect(close)
		elseif step == "info" then
			bodyLabel.TextColor3 = COLORS.textPrimary
			local lines = { def.description, "" }
			for _, hl in def.highlights do
				table.insert(lines, "• " .. hl)
			end
			bodyLabel.Text = table.concat(lines, "\n")
			local joinBtn = makeBtn("Я хочу вступить", COLORS.btnJoin, 1, 0.5)
			local otherBtn = makeBtn("Посмотреть другие Ордены", COLORS.btnOther, 2, 0.5)
			joinBtn.MouseButton1Click:Connect(function()
				step = "confirm"
				render()
			end)
			otherBtn.MouseButton1Click:Connect(close)
		elseif step == "confirm" then
			bodyLabel.TextColor3 = COLORS.titleText
			bodyLabel.Text = string.format(
				"«Ты уверен, что хочешь вступить в %s? Этот выбор определит дальнейший путь твоего персонажа.»",
				def.name
			)
			local confirmBtn = makeBtn(if busy then "Сохраняем..." else "Подтвердить", COLORS.btnConfirm, 1, 0.5)
			local cancelBtn = makeBtn("Отмена", COLORS.btnOther, 2, 0.5)
			confirmBtn.Active = not busy
			confirmBtn.MouseButton1Click:Connect(function()
				if busy then
					return
				end
				busy = true
				render()
				task.spawn(function()
					local ok, result = pcall(function(): ActionResult
						return chooseOrderRemote:InvokeServer(def.id)
					end)
					busy = false
					if ok and result.ok then
						step = "done"
						bodyLabel.TextColor3 = COLORS.validGreen
						bodyLabel.Text = string.format(
							"Добро пожаловать в %s! Стихия и фирменный модуль Ордена открыты. Вернись к Талье, чтобы завершить церемонию.",
							def.name
						)
						clearButtons()
						local okBtn = makeBtn("Хорошо", COLORS.btnJoin, 1, 1)
						okBtn.MouseButton1Click:Connect(close)
					else
						local errText = if ok then tostring(result.error) else "network_error"
						bodyLabel.TextColor3 = COLORS.errorRed
						bodyLabel.Text = "Не удалось вступить: " .. errText
						clearButtons()
						local backBtn = makeBtn("Назад", COLORS.btnOther, 1, 1)
						backBtn.MouseButton1Click:Connect(function()
							step = "intro"
							render()
						end)
					end
				end)
			end)
			cancelBtn.MouseButton1Click:Connect(function()
				step = "intro"
				render()
			end)
		end
	end

	closeButton.MouseButton1Click:Connect(close)

	envoyOpenRemote.OnClientEvent:Connect(function(payload: any)
		if typeof(payload) ~= "table" then
			return
		end
		local def = Orders.Get(payload.orderId)
		if not def then
			return
		end
		activeOrder = def
		activeAnchorPos = if typeof(payload.position) == "Vector3" then payload.position else nil
		step = "intro"
		busy = false
		npcNameLabel.Text = tostring(payload.name or def.name)
		orderNameLabel.Text = def.name .. " · " .. def.role
		orderNameLabel.TextColor3 = def.accent
		drawOrderOrb(orbHolder, def.accent)

		isOpenState = true
		panel.Visible = true
		UiTheme.pop(panel)
		render()
		for _, cb in visibilityCallbacks do
			cb(true)
		end
	end)

	-- Auto-close if player walks away from the envoy NPC.
	task.spawn(function()
		while true do
			task.wait(0.4)
			if isOpenState and activeAnchorPos then
				local char = player.Character
				local root = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
				if not root or (root.Position - activeAnchorPos).Magnitude > Npcs.serverMaxDistance then
					close()
				end
			end
		end
	end)
end

return OrderController
