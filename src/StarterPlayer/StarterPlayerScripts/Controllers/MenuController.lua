--!strict

--[[
	Compact main menu (UI redesign, stage 4): one button (key M) that opens a short list. It only opens the
	existing windows (Spellbook, Spell Builder, Staff Editor, Mastery); entries that do not exist yet are shown
	disabled. Replaces the temporary button block of the old LoadoutController panel.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local SpellBuilderController = require(script.Parent.SpellBuilderController)
local StaffBuilderController = require(script.Parent.StaffBuilderController)
local SpellbookController = require(script.Parent.SpellbookController)
local MasteryController = require(script.Parent.MasteryController)

local UiTheme = require(script.Parent.UiTheme)

local COLORS = {
	panel = UiTheme.C.panelBottom,
	stroke = UiTheme.C.gold,
	gold = UiTheme.C.goldBright,
	text = UiTheme.C.text,
	muted = UiTheme.C.muted,
	row = UiTheme.C.raised,
	rowOpen = Color3.fromRGB(116, 64, 32),
}

type Window = {
	isOpen: () -> boolean,
	setOpen: (boolean) -> (),
}

type Entry = {
	id: string,
	title: string,
	window: Window?, -- nil = not available yet
	soon: string?,
}

local windows: { [string]: Window } = {
	spellbook = { isOpen = SpellbookController.IsOpen, setOpen = SpellbookController.SetOpen },
	builder = { isOpen = SpellBuilderController.IsOpen, setOpen = SpellBuilderController.SetOpen },
	staff = { isOpen = StaffBuilderController.IsOpen, setOpen = StaffBuilderController.SetOpen },
	mastery = { isOpen = MasteryController.IsOpen, setOpen = MasteryController.SetOpen },
}

local entries: { Entry } = {
	{ id = "spellbook", title = "Книга заклинаний", window = windows.spellbook },
	{ id = "builder", title = "Конструктор заклинаний", window = windows.builder },
	{ id = "staff", title = "Слоты заклинаний", window = windows.staff },
	{ id = "mastery", title = "Мастерство", window = windows.mastery },
	{ id = "character", title = "Персонаж", window = nil, soon = "скоро" },
	{ id = "inventory", title = "Инвентарь", window = nil, soon = "скоро" },
	{ id = "settings", title = "Настройки", window = nil, soon = "скоро" },
}

local MenuController = {}

local menuFrame: Frame
local rows: { [string]: TextButton } = {}

local function corner(inst: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = inst
end

local function refreshRows()
	for _, entry in entries do
		local row = rows[entry.id]
		if row ~= nil and entry.window ~= nil then
			row.BackgroundColor3 = if entry.window.isOpen() then COLORS.rowOpen else COLORS.row
		end
	end
end

local function setMenuOpen(open: boolean)
	menuFrame.Visible = open
	if open then
		refreshRows()
		UiTheme.pop(menuFrame)
	end
end

local function openWindow(id: string)
	local target = windows[id]
	if target == nil then
		return
	end
	local willOpen = not target.isOpen()
	-- One big window at a time.
	for otherId, other in windows do
		if otherId ~= id and other.isOpen() then
			other.setOpen(false)
		end
	end
	target.setOpen(willOpen)
	setMenuOpen(false)
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "MainMenu"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 4
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(1, if touch then 0.5 else 1)
	holder.Position = if touch then UDim2.new(1, -12, 0.55, 0) else UDim2.new(1, -12, 1, -12)
	holder.Size = UDim2.fromOffset(190, 0)
	holder.AutomaticSize = Enum.AutomaticSize.Y
	holder.BackgroundTransparency = 1
	holder.Parent = gui

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Padding = UDim.new(0, 6)
	layout.Parent = holder

	local scale = Instance.new("UIScale")
	scale.Scale = if Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize.X < 700 then 0.85 else 1
	scale.Parent = holder

	menuFrame = Instance.new("Frame")
	menuFrame.LayoutOrder = 1
	menuFrame.Size = UDim2.fromOffset(190, 0)
	menuFrame.AutomaticSize = Enum.AutomaticSize.Y
	menuFrame.BackgroundColor3 = COLORS.panel
	menuFrame.BackgroundTransparency = 0.15
	menuFrame.BorderSizePixel = 0
	menuFrame.Visible = false
	menuFrame.Parent = holder
	corner(menuFrame, 10)
	local stroke = Instance.new("UIStroke")
	stroke.Color = COLORS.stroke
	stroke.Transparency = 0.55
	stroke.Parent = menuFrame
	UiTheme.skin(menuFrame, 10, 0.2)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.PaddingLeft = UDim.new(0, 6)
	pad.PaddingRight = UDim.new(0, 6)
	pad.Parent = menuFrame
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 4)
	list.Parent = menuFrame

	for order, entry in entries do
		local row = Instance.new("TextButton")
		row.LayoutOrder = order
		row.Size = UDim2.new(1, 0, 0, 30)
		row.BackgroundColor3 = COLORS.row
		row.BorderSizePixel = 0
		row.AutoButtonColor = entry.window ~= nil
		row.Font = Enum.Font.GothamBold
		row.TextSize = 13
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.TextColor3 = if entry.window ~= nil then COLORS.text else COLORS.muted
		row.Text = "  " .. entry.title .. (if entry.soon then "  · " .. entry.soon else "")
		row.Active = entry.window ~= nil
		row.Parent = menuFrame
		corner(row, 7)
		rows[entry.id] = row
		if entry.window ~= nil then
			row.Activated:Connect(function()
				openWindow(entry.id)
			end)
		end
	end

	local button = Instance.new("TextButton")
	button.LayoutOrder = 2
	button.Size = UDim2.fromOffset(if touch then 56 else 96, 34)
	button.BackgroundColor3 = COLORS.panel
	button.BackgroundTransparency = 0.15
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.TextSize = 14
	button.TextColor3 = COLORS.gold
	button.Text = if touch then "Меню" else "Меню [M]"
	button.AutoButtonColor = true
	button.Parent = holder
	corner(button, 9)
	local buttonStroke = Instance.new("UIStroke")
	buttonStroke.Color = COLORS.stroke
	buttonStroke.Transparency = 0.5
	buttonStroke.Parent = button
	button.Activated:Connect(function()
		setMenuOpen(not menuFrame.Visible)
	end)
end

function MenuController.Start(_remotes: Folder)
	build()
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.M then
			setMenuOpen(not menuFrame.Visible)
		end
	end)
end

return MenuController
