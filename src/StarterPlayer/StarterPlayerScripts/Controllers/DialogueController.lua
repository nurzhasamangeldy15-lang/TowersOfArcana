--!strict

--[[
	Dialogue window (docs/QUEST_SYSTEM.md stage 5). Shows what the server sends with DialogOpen and sends
	back only "accept", "turnin" or "close". Closing the window never completes a quest.
	UI is a placeholder: clear and usable on phones, polished before release.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

type Line = { s: string, t: string }

type Dialog = {
	npcId: string,
	name: string,
	title: string,
	position: Vector3,
	kind: string,
	questId: string?,
	lines: { Line },
	buttonLabel: string?,
	action: string?,
}

local CLOSE_DISTANCE = 20 -- the window closes by itself when the player walks away

local UiTheme = require(script.Parent.UiTheme)

local DialogueController = {}

local remoteAction: RemoteFunction? = nil
local typeTween: Tween? = nil
local screenGui: ScreenGui? = nil
local panel: Frame? = nil
local speakerLabel: TextLabel? = nil
local textLabel: TextLabel? = nil
local pageLabel: TextLabel? = nil
local errorLabel: TextLabel? = nil
local nextButton: TextButton? = nil
local actionButton: TextButton? = nil
local closeButton: TextButton? = nil

local current: Dialog? = nil
local pageIndex = 1
local busy = false

local NPC_COLOR = Color3.fromRGB(232, 194, 124)
local PLAYER_COLOR = Color3.fromRGB(150, 205, 255)

local function makeButton(parent: Instance, text: string, order: number): TextButton
	local button = Instance.new("TextButton")
	button.Size = UDim2.fromOffset(150, 44)
	button.LayoutOrder = order
	button.BackgroundColor3 = Color3.fromRGB(58, 48, 44)
	button.BorderSizePixel = 0
	button.AutoButtonColor = true
	button.Font = Enum.Font.GothamBold
	button.TextSize = 17
	button.TextColor3 = Color3.fromRGB(240, 232, 220)
	button.Text = text
	button.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = button
	return button
end

local function close()
	current = nil
	pageIndex = 1
	busy = false
	if panel then
		panel.Visible = false
	end
end

local function render()
	local dialog = current
	if not dialog or not panel or not speakerLabel or not textLabel or not pageLabel then
		return
	end
	local line = dialog.lines[pageIndex]
	if not line then
		close()
		return
	end
	local isNpc = line.s == "npc"
	speakerLabel.Text = if isNpc then dialog.name else "Ты"
	speakerLabel.TextColor3 = if isNpc then NPC_COLOR else PLAYER_COLOR
	textLabel.Text = line.t
	-- The line is written out letter by letter (an engine tween on the visible character count).
	if typeTween then
		typeTween:Cancel()
	end
	textLabel.MaxVisibleGraphemes = 0
	typeTween = TweenService:Create(
		textLabel,
		TweenInfo.new(math.clamp(#line.t * 0.012, 0.25, 1.6), Enum.EasingStyle.Linear),
		{ MaxVisibleGraphemes = utf8.len(line.t) or #line.t }
	)
	typeTween:Play()
	pageLabel.Text = string.format("%d / %d", pageIndex, #dialog.lines)

	local lastPage = pageIndex >= #dialog.lines
	if nextButton then
		nextButton.Visible = not lastPage
	end
	if actionButton then
		actionButton.Visible = lastPage and dialog.action ~= nil and dialog.buttonLabel ~= nil
		actionButton.Text = dialog.buttonLabel or ""
	end
	if closeButton then
		closeButton.Text = if lastPage then "Закрыть" else "Пропустить"
	end
	panel.Visible = true
	UiTheme.pop(panel)
end

local function show(dialog: Dialog)
	current = dialog
	pageIndex = 1
	busy = false
	if errorLabel then
		errorLabel.Text = ""
	end
	if #dialog.lines == 0 then
		close()
		return
	end
	render()
end

local function sendAction(action: string)
	local dialog = current
	local remote = remoteAction
	if busy or not dialog or not remote then
		return
	end
	busy = true
	local ok, result = pcall(function()
		return remote:InvokeServer(dialog.npcId, action, dialog.questId)
	end)
	busy = false
	if current ~= dialog then
		return -- closed or replaced while waiting
	end
	if not ok or typeof(result) ~= "table" then
		if errorLabel then
			errorLabel.Text = "Нет связи с сервером. Попробуй ещё раз."
		end
		return
	end
	if result.ok ~= true then
		if errorLabel then
			errorLabel.Text = "Не получилось: " .. tostring(result.error)
		end
		return
	end
	if typeof(result.dialog) == "table" then
		show(result.dialog :: Dialog)
	else
		close()
	end
end

local function build()
	if screenGui then
		return
	end
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "Dialogue"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	gui.IgnoreGuiInset = true
	gui.Parent = playerGui
	screenGui = gui

	local frame = Instance.new("Frame")
	frame.Name = "Panel"
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = UDim2.new(0.5, 0, 1, -24)
	frame.Size = UDim2.new(0.92, 0, 0, 230)
	frame.BackgroundColor3 = Color3.fromRGB(26, 22, 24)
	frame.BackgroundTransparency = 0.05
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = gui
	panel = frame
	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MaxSize = Vector2.new(720, 260)
	sizeLimit.MinSize = Vector2.new(280, 200)
	sizeLimit.Parent = frame
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(110, 88, 56)
	stroke.Thickness = 2
	stroke.Parent = frame
	UiTheme.skin(frame, 14, 0.12)
	UiTheme.cornerDiamonds(frame, 9, UiTheme.C.gold)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 16)
	padding.PaddingRight = UDim.new(0, 16)
	padding.PaddingTop = UDim.new(0, 10)
	padding.PaddingBottom = UDim.new(0, 10)
	padding.Parent = frame

	local speaker = Instance.new("TextLabel")
	speaker.Size = UDim2.new(1, -70, 0, 26)
	speaker.BackgroundTransparency = 1
	speaker.Font = UiTheme.TITLE_FONT
	speaker.TextSize = 25
	speaker.TextXAlignment = Enum.TextXAlignment.Left
	speaker.Text = ""
	speaker.Parent = frame
	speakerLabel = speaker

	local page = Instance.new("TextLabel")
	page.AnchorPoint = Vector2.new(1, 0)
	page.Position = UDim2.new(1, 0, 0, 0)
	page.Size = UDim2.fromOffset(64, 26)
	page.BackgroundTransparency = 1
	page.Font = Enum.Font.Gotham
	page.TextSize = 14
	page.TextColor3 = Color3.fromRGB(160, 154, 146)
	page.TextXAlignment = Enum.TextXAlignment.Right
	page.Text = ""
	page.Parent = frame
	pageLabel = page

	local text = Instance.new("TextLabel")
	text.Position = UDim2.fromOffset(0, 32)
	text.Size = UDim2.new(1, 0, 1, -118)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.Gotham
	text.TextSize = 19
	text.TextColor3 = Color3.fromRGB(238, 232, 222)
	text.TextWrapped = true
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.TextYAlignment = Enum.TextYAlignment.Top
	text.Text = ""
	text.Parent = frame
	textLabel = text

	local errorText = Instance.new("TextLabel")
	errorText.AnchorPoint = Vector2.new(0, 1)
	errorText.Position = UDim2.new(0, 0, 1, -54)
	errorText.Size = UDim2.new(1, 0, 0, 20)
	errorText.BackgroundTransparency = 1
	errorText.Font = Enum.Font.Gotham
	errorText.TextSize = 14
	errorText.TextColor3 = Color3.fromRGB(255, 120, 110)
	errorText.TextXAlignment = Enum.TextXAlignment.Left
	errorText.Text = ""
	errorText.Parent = frame
	errorLabel = errorText

	local row = Instance.new("Frame")
	row.AnchorPoint = Vector2.new(0, 1)
	row.Position = UDim2.new(0, 0, 1, 0)
	row.Size = UDim2.new(1, 0, 0, 46)
	row.BackgroundTransparency = 1
	row.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row

	closeButton = makeButton(row, "Закрыть", 1)
	nextButton = makeButton(row, "Далее", 2)
	actionButton = makeButton(row, "", 3)
	if actionButton then
		actionButton.BackgroundColor3 = Color3.fromRGB(120, 78, 36)
		actionButton.Size = UDim2.fromOffset(190, 44)
	end

	if closeButton then
		closeButton.Activated:Connect(function()
			close()
		end)
	end
	if nextButton then
		nextButton.Activated:Connect(function()
			pageIndex += 1
			render()
		end)
	end
	if actionButton then
		actionButton.Activated:Connect(function()
			local dialog = current
			if dialog and dialog.action then
				sendAction(dialog.action)
			end
		end)
	end
end

function DialogueController.Start(remotes: Folder)
	remoteAction = remotes:WaitForChild("RequestDialogAction") :: RemoteFunction
	local openEvent = remotes:WaitForChild("DialogOpen") :: RemoteEvent
	build()

	openEvent.OnClientEvent:Connect(function(payload: any)
		if typeof(payload) ~= "table" or typeof(payload.lines) ~= "table" or typeof(payload.npcId) ~= "string" then
			return
		end
		show(payload :: Dialog)
	end)

	-- Walking away closes the window (the server checks the distance again for every action).
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed < 0.5 then
			return
		end
		elapsed = 0
		local dialog = current
		if not dialog then
			return
		end
		local character = Players.LocalPlayer.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if root and root:IsA("BasePart") and (root.Position - dialog.position).Magnitude > CLOSE_DISTANCE then
			close()
		end
	end)
end

return DialogueController
