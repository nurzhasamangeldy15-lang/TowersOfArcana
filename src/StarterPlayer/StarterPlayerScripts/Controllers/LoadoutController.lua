--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local sharedFolder = ReplicatedStorage:WaitForChild("Shared")
sharedFolder:WaitForChild("Types")
local configFolder = sharedFolder:WaitForChild("Config")

local Types = require(ReplicatedStorage.Shared.Types)
local CharacterData = require(sharedFolder:WaitForChild("CharacterData") :: ModuleScript)
local SpellCompiler = require(sharedFolder:WaitForChild("SpellCompiler") :: ModuleScript)
local SpellCompilerV2 = require(sharedFolder:WaitForChild("SpellCompilerV2") :: ModuleScript)
local SpellTreeDescribe = require(sharedFolder:WaitForChild("SpellTreeDescribe") :: ModuleScript)
local ModuleRegistry = require(sharedFolder:WaitForChild("ModuleRegistry") :: ModuleScript)
local StaffData = require(sharedFolder:WaitForChild("StaffData") :: ModuleScript)
local WardPayload = require(sharedFolder:WaitForChild("WardPayload") :: ModuleScript)
local Modules = require(configFolder:WaitForChild("Modules") :: ModuleScript)
local Levels = require(configFolder:WaitForChild("Levels") :: ModuleScript)
local TrainingYard = require(configFolder:WaitForChild("TrainingYard") :: ModuleScript)
local SpellBuilderController = require(script.Parent:WaitForChild("SpellBuilderController"))
local StaffBuilderController = require(script.Parent:WaitForChild("StaffBuilderController"))
local SpellbookController = require(script.Parent:WaitForChild("SpellbookController"))
local MasteryController = require(script.Parent:WaitForChild("MasteryController"))

type ActionResult = Types.ActionResult
type CombatSnapshot = Types.CombatSnapshot
type Profile = Types.Profile
type SpellRecipe = Types.SpellRecipe
type SpellSlotId = Types.SpellSlotId

local SPELL_CAST_SLOTS: { SpellSlotId } = { "primary", "defense" }

local COLORS = {
	panelBg = Color3.fromRGB(16, 15, 22),
	panelStroke = Color3.fromRGB(84, 76, 114),
	headerBg = Color3.fromRGB(28, 25, 40),
	rowBg = Color3.fromRGB(26, 25, 36),
	scrollBar = Color3.fromRGB(110, 98, 148),
	titleText = Color3.fromRGB(234, 214, 168),
	sectionText = Color3.fromRGB(188, 174, 224),
	textPrimary = Color3.fromRGB(235, 234, 242),
	textMuted = Color3.fromRGB(142, 140, 158),

	equipBtn = Color3.fromRGB(46, 108, 204),
	equippedBtn = Color3.fromRGB(40, 52, 74),
	castBtn = Color3.fromRGB(196, 78, 42),
	castCooldownBtn = Color3.fromRGB(92, 52, 48),
	unequipBtn = Color3.fromRGB(82, 84, 96),
	debugBtn = Color3.fromRGB(118, 62, 178),

	hpTrack = Color3.fromRGB(44, 22, 28),
	hpFill = Color3.fromRGB(196, 54, 58),
	playerHpTrack = Color3.fromRGB(22, 42, 30),
	playerHpFill = Color3.fromRGB(66, 188, 98),
	focusTrack = Color3.fromRGB(22, 32, 48),
	focusFill = Color3.fromRGB(54, 148, 218),
	xpTrack = Color3.fromRGB(38, 32, 18),
	xpFill = Color3.fromRGB(216, 170, 54),
	xpGainText = Color3.fromRGB(145, 232, 155),
	levelUpText = Color3.fromRGB(255, 214, 92),
	shieldActiveBg = Color3.fromRGB(28, 54, 72),
	shieldActiveText = Color3.fromRGB(134, 226, 255),
	enemyNameText = Color3.fromRGB(255, 208, 148),
}

local RARITY_COLORS: { [Rarity]: Color3 } = {
	common = Color3.fromRGB(172, 176, 186),
	rare = Color3.fromRGB(84, 160, 255),
	epic = Color3.fromRGB(180, 104, 248),
	legendary = Color3.fromRGB(246, 152, 54),
}

local LoadoutController = {
	Latest = nil :: Profile?,
}

local function getModuleDisplayName(moduleId: string): string
	local def = Modules[moduleId]
	return if def then def.name else moduleId
end

local function formatRecipeParts(recipe: SpellRecipe): string
	local parts: { string } = {}
	if recipe.delivery and recipe.delivery ~= "" then
		table.insert(parts, getModuleDisplayName(recipe.delivery))
	end
	if recipe.element and recipe.element ~= "" then
		table.insert(parts, getModuleDisplayName(recipe.element))
	end
	if recipe.augments then
		for _, augId in recipe.augments do
			table.insert(parts, getModuleDisplayName(augId))
		end
	end
	return table.concat(parts, " + ")
end

local function addCorner(instance: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local function addStroke(instance: GuiObject, color: Color3, thickness: number, transparency: number?)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency or 0
	stroke.Parent = instance
end

local function makeLabel(
	parent: Instance,
	text: string,
	height: number,
	layoutOrder: number,
	bgColor: Color3?,
	textColor: Color3?
): TextLabel
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 0, height)
	label.BackgroundColor3 = bgColor or COLORS.rowBg
	label.BackgroundTransparency = if bgColor then 0.2 else 0.35
	label.BorderSizePixel = 0
	label.Font = Enum.Font.Gotham
	label.TextSize = 12
	label.TextColor3 = textColor or COLORS.textPrimary
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Text = "  " .. text
	label.LayoutOrder = layoutOrder
	label.Parent = parent
	addCorner(label, 5)
	return label
end

local function makeSectionHeader(parent: Instance, text: string, layoutOrder: number): TextLabel
	local header = Instance.new("TextLabel")
	header.Size = UDim2.new(1, 0, 0, 17)
	header.BackgroundColor3 = COLORS.headerBg
	header.BackgroundTransparency = 0.25
	header.BorderSizePixel = 0
	header.Font = Enum.Font.GothamBold
	header.TextSize = 11
	header.TextColor3 = COLORS.sectionText
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.Text = "  " .. string.upper(text)
	header.LayoutOrder = layoutOrder
	header.Parent = parent
	addCorner(header, 4)
	return header
end

local function makeButton(parent: Instance, text: string, size: UDim2, layoutOrder: number, bgColor: Color3): TextButton
	local button = Instance.new("TextButton")
	button.Size = size
	button.BackgroundColor3 = bgColor
	button.BorderSizePixel = 0
	button.AutoButtonColor = true
	button.Font = Enum.Font.GothamBold
	button.TextSize = 11
	button.TextColor3 = Color3.fromRGB(255, 255, 255)
	button.Text = text
	button.LayoutOrder = layoutOrder
	button.Parent = parent
	addCorner(button, 5)
	return button
end

local function makeBar(
	parent: Instance,
	initialText: string,
	height: number,
	layoutOrder: number,
	trackColor: Color3,
	fillColor: Color3
): (Frame, TextLabel)
	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, 0, 0, height)
	track.BackgroundColor3 = trackColor
	track.BackgroundTransparency = 0.15
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.LayoutOrder = layoutOrder
	track.Parent = parent
	addCorner(track, 5)
	addStroke(track, Color3.fromRGB(65, 62, 86), 1, 0.45)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = fillColor
	fill.BorderSizePixel = 0
	fill.ZIndex = 1
	fill.Parent = track
	addCorner(fill, 5)

	local textLabel = Instance.new("TextLabel")
	textLabel.Name = "ValueLabel"
	textLabel.Size = UDim2.fromScale(1, 1)
	textLabel.BackgroundTransparency = 1
	textLabel.Font = Enum.Font.GothamBold
	textLabel.TextSize = 11
	textLabel.TextColor3 = Color3.fromRGB(245, 245, 250)
	textLabel.TextXAlignment = Enum.TextXAlignment.Left
	textLabel.Text = "  " .. initialText
	textLabel.ZIndex = 2
	textLabel.Parent = track

	return fill, textLabel
end

local function makeSectionList(parent: Instance, layoutOrder: number): Frame
	local container = Instance.new("Frame")
	container.Size = UDim2.new(1, 0, 0, 0)
	container.AutomaticSize = Enum.AutomaticSize.Y
	container.BackgroundTransparency = 1
	container.LayoutOrder = layoutOrder
	container.Parent = parent

	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 3)
	list.Parent = container

	return container
end

local function makeScrollList(parent: Instance, height: number, layoutOrder: number): ScrollingFrame
	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.new(1, 0, 0, height)
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = COLORS.scrollBar
	scroll.BackgroundColor3 = COLORS.panelBg
	scroll.BackgroundTransparency = 0.55
	scroll.BorderSizePixel = 0
	scroll.LayoutOrder = layoutOrder
	scroll.Parent = parent
	addCorner(scroll, 5)

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 2)
	pad.PaddingBottom = UDim.new(0, 2)
	pad.PaddingRight = UDim.new(0, 6)
	pad.Parent = scroll

	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 3)
	list.Parent = scroll

	return scroll
end

local function clearRows(container: Instance)
	for _, child in container:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

local function attachEnemyBillboard(model: Model)
	if model:GetAttribute("IsBoss") == true then
		return
	end
	if model:FindFirstChild("EnemyHealthBillboard") then
		return
	end
	-- A training dummy is also an enemy definition: one plate only (the dummy one), not two on top of each other.
	if model:GetAttribute("DummyId") ~= nil then
		return
	end

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "EnemyHealthBillboard"
	billboard.Size = UDim2.fromOffset(140, 38)
	billboard.StudsOffset = Vector3.new(0, 3.2, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 80
	billboard.Adornee = model.PrimaryPart or model
	billboard.Parent = model

	local box = Instance.new("Frame")
	box.Size = UDim2.fromScale(1, 1)
	box.BackgroundColor3 = COLORS.panelBg
	box.BackgroundTransparency = 0.2
	box.BorderSizePixel = 0
	box.Parent = billboard
	addCorner(box, 6)
	addStroke(box, COLORS.panelStroke, 1, 0.3)

	local boxPad = Instance.new("UIPadding")
	boxPad.PaddingTop = UDim.new(0, 3)
	boxPad.PaddingBottom = UDim.new(0, 4)
	boxPad.PaddingLeft = UDim.new(0, 5)
	boxPad.PaddingRight = UDim.new(0, 5)
	boxPad.Parent = box

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, 0, 0, 14)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 11
	nameLabel.TextColor3 = COLORS.enemyNameText
	nameLabel.Text = "Ember Wisp"
	nameLabel.Parent = box

	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, 0, 0, 14)
	track.Position = UDim2.new(0, 0, 1, -14)
	track.BackgroundColor3 = COLORS.hpTrack
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Parent = box
	addCorner(track, 4)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = COLORS.hpFill
	fill.BorderSizePixel = 0
	fill.ZIndex = 1
	fill.Parent = track
	addCorner(fill, 4)

	local hpText = Instance.new("TextLabel")
	hpText.Size = UDim2.fromScale(1, 1)
	hpText.BackgroundTransparency = 1
	hpText.Font = Enum.Font.GothamBold
	hpText.TextSize = 10
	hpText.TextColor3 = Color3.fromRGB(255, 255, 255)
	hpText.Text = "-- / --"
	hpText.ZIndex = 2
	hpText.Parent = track

	local function refresh()
		local enemyName = model:GetAttribute("Name")
		if typeof(enemyName) == "string" and enemyName ~= "" then
			nameLabel.Text = enemyName
		end
		local hp = model:GetAttribute("Health")
		local maxHp = model:GetAttribute("MaxHealth")
		if typeof(hp) == "number" and typeof(maxHp) == "number" then
			local ratio = if maxHp > 0 then math.clamp(hp / maxHp, 0, 1) else 0
			fill.Size = UDim2.fromScale(ratio, 1)
			hpText.Text = string.format("%d / %d", hp, maxHp)
		end
	end

	model:GetPropertyChangedSignal("PrimaryPart"):Connect(function()
		if billboard.Parent then
			billboard.Adornee = model.PrimaryPart or model
		end
	end)
	model:GetAttributeChangedSignal("Name"):Connect(refresh)
	model:GetAttributeChangedSignal("Health"):Connect(refresh)
	model:GetAttributeChangedSignal("MaxHealth"):Connect(refresh)
	refresh()
end

local function attachDummyBillboard(model: Model)
	if model:GetAttribute("DummyId") == nil then
		return
	end
	if model:FindFirstChild("DummyStatusBillboard") then
		return
	end
	local enemyPlate = model:FindFirstChild("EnemyHealthBillboard")
	if enemyPlate then
		enemyPlate:Destroy()
	end

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "DummyStatusBillboard"
	billboard.Size = UDim2.fromOffset(170, 72)
	billboard.StudsOffset = Vector3.new(0, 4.2, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 90
	billboard.Adornee = model.PrimaryPart or model
	billboard.Parent = model

	local damageLabel = Instance.new("TextLabel")
	damageLabel.Size = UDim2.new(1, 0, 0, 18)
	damageLabel.Position = UDim2.fromOffset(0, 0)
	damageLabel.BackgroundTransparency = 1
	damageLabel.Font = Enum.Font.GothamBold
	damageLabel.TextSize = 14
	damageLabel.TextColor3 = Color3.fromRGB(255, 224, 102)
	damageLabel.TextStrokeTransparency = 0.25
	damageLabel.Text = ""
	damageLabel.Visible = false
	damageLabel.Parent = billboard

	local box = Instance.new("Frame")
	box.Size = UDim2.new(1, 0, 0, 52)
	box.Position = UDim2.fromOffset(0, 20)
	box.BackgroundColor3 = COLORS.panelBg
	box.BackgroundTransparency = 0.2
	box.BorderSizePixel = 0
	box.Parent = billboard
	addCorner(box, 6)
	addStroke(box, COLORS.panelStroke, 1, 0.3)

	local boxPad = Instance.new("UIPadding")
	boxPad.PaddingTop = UDim.new(0, 3)
	boxPad.PaddingBottom = UDim.new(0, 4)
	boxPad.PaddingLeft = UDim.new(0, 5)
	boxPad.PaddingRight = UDim.new(0, 5)
	boxPad.Parent = box

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, 0, 0, 14)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 11
	nameLabel.TextColor3 = COLORS.enemyNameText
	nameLabel.Text = "Training Dummy"
	nameLabel.Parent = box

	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, 0, 0, 14)
	track.Position = UDim2.fromOffset(0, 16)
	track.BackgroundColor3 = COLORS.hpTrack
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Parent = box
	addCorner(track, 4)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = COLORS.hpFill
	fill.BorderSizePixel = 0
	fill.ZIndex = 1
	fill.Parent = track
	addCorner(fill, 4)

	local hpText = Instance.new("TextLabel")
	hpText.Size = UDim2.fromScale(1, 1)
	hpText.BackgroundTransparency = 1
	hpText.Font = Enum.Font.GothamBold
	hpText.TextSize = 10
	hpText.TextColor3 = Color3.fromRGB(255, 255, 255)
	hpText.Text = "-- / --"
	hpText.ZIndex = 2
	hpText.Parent = track

	local statusRow = Instance.new("Frame")
	statusRow.Size = UDim2.new(1, 0, 0, 14)
	statusRow.Position = UDim2.fromOffset(0, 32)
	statusRow.BackgroundTransparency = 1
	statusRow.Parent = box

	local statusLayout = Instance.new("UIListLayout")
	statusLayout.FillDirection = Enum.FillDirection.Horizontal
	statusLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	statusLayout.Padding = UDim.new(0, 4)
	statusLayout.Parent = statusRow

	local function makeBadge(text: string, bg: Color3): TextLabel
		local badge = Instance.new("TextLabel")
		badge.Size = UDim2.fromOffset(66, 14)
		badge.BackgroundColor3 = bg
		badge.BorderSizePixel = 0
		badge.Font = Enum.Font.GothamBold
		badge.TextSize = 9
		badge.TextColor3 = Color3.fromRGB(255, 255, 255)
		badge.Text = text
		badge.Visible = false
		badge.Parent = statusRow
		addCorner(badge, 3)
		return badge
	end

	local burnBadge = makeBadge("Горит", Color3.fromRGB(204, 72, 24))
	local staggerBadge = makeBadge("Оглушён", Color3.fromRGB(168, 128, 32))

	local function refresh()
		local dummyName = model:GetAttribute("Name")
		if typeof(dummyName) == "string" and dummyName ~= "" then
			nameLabel.Text = dummyName
		end
		local hp = model:GetAttribute("Health")
		local maxHp = model:GetAttribute("MaxHealth")
		if typeof(hp) == "number" and typeof(maxHp) == "number" then
			local ratio = if maxHp > 0 then math.clamp(hp / maxHp, 0, 1) else 0
			fill.Size = UDim2.fromScale(ratio, 1)
			hpText.Text = string.format("%d / %d", hp, maxHp)
		end
		burnBadge.Visible = model:GetAttribute("Burning") == true
		staggerBadge.Visible = model:GetAttribute("Staggered") == true
	end

	local function refreshDamage()
		local dmg = model:GetAttribute("LastDamage")
		local seq = model:GetAttribute("LastDamageSeq")
		if typeof(dmg) == "number" and dmg > 0 and typeof(seq) == "number" then
			damageLabel.Text = string.format("-%d", math.floor(dmg + 0.5))
			damageLabel.Visible = true
			task.delay(TrainingYard.lastDamageDuration, function()
				if billboard.Parent and model:GetAttribute("LastDamageSeq") == seq then
					damageLabel.Visible = false
				end
			end)
		end
	end

	model:GetPropertyChangedSignal("PrimaryPart"):Connect(function()
		if billboard.Parent then
			billboard.Adornee = model.PrimaryPart or model
		end
	end)
	model:GetAttributeChangedSignal("Name"):Connect(refresh)
	model:GetAttributeChangedSignal("Health"):Connect(refresh)
	model:GetAttributeChangedSignal("MaxHealth"):Connect(refresh)
	model:GetAttributeChangedSignal("Burning"):Connect(refresh)
	model:GetAttributeChangedSignal("Staggered"):Connect(refresh)
	model:GetAttributeChangedSignal("LastDamageSeq"):Connect(refreshDamage)
	refresh()
end

function LoadoutController.Start(remotes: Folder)
	local snapshot = remotes:WaitForChild("ProfileSnapshot") :: RemoteEvent
	local combatStateRemote = remotes:WaitForChild("CombatState") :: RemoteEvent
	local requestCast = remotes:WaitForChild("RequestCast") :: RemoteFunction
	local requestDebugGrant = remotes:WaitForChild("RequestDebugGrant") :: RemoteFunction

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "LoadoutTestGui"
	screenGui.ResetOnSpawn = false
	screenGui.Parent = playerGui

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.Size = UDim2.fromOffset(268, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	-- Temporary home of the cast buttons and the menu buttons until the hotbar (UI stage 3) and the main menu
	-- (stage 4) replace them. The stat bars moved to HudController (stage 2).
	panel.Visible = false -- nothing left to show; F8 in Studio brings it back for the debug tools
	panel.AnchorPoint = Vector2.new(0, 1)
	panel.Position = UDim2.new(0, 12, 1, -12)
	panel.BackgroundColor3 = COLORS.panelBg
	panel.BackgroundTransparency = 0.16
	panel.BorderSizePixel = 0
	panel.Parent = screenGui
	addCorner(panel, 8)
	addStroke(panel, COLORS.panelStroke, 1, 0.2)

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = panel

	local titleLabel = makeLabel(panel, "Player HUD", 22, 1, COLORS.headerBg, COLORS.titleText)
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextSize = 12

	local statsRow = Instance.new("Frame")
	statsRow.Size = UDim2.new(1, 0, 0, 20)
	statsRow.BackgroundTransparency = 1
	statsRow.LayoutOrder = 2
	statsRow.Parent = panel

	local levelLabel = makeLabel(statsRow, "Lv --", 20, 1, COLORS.rowBg, COLORS.titleText)
	levelLabel.Size = UDim2.new(0.42, -2, 1, 0)
	levelLabel.Font = Enum.Font.GothamBold

	local shieldLabel = makeLabel(statsRow, "Shield: Off", 20, 2, COLORS.rowBg, COLORS.textMuted)
	shieldLabel.Size = UDim2.new(0.58, -2, 1, 0)
	shieldLabel.Position = UDim2.new(0.42, 2, 0, 0)

	local xpFill, xpLabel = makeBar(panel, "XP: --", 17, 3, COLORS.xpTrack, COLORS.xpFill)
	local playerHpFill, playerHpLabel = makeBar(panel, "HP: --", 17, 4, COLORS.playerHpTrack, COLORS.playerHpFill)
	local focusFill, focusLabel = makeBar(panel, "Focus: --", 17, 5, COLORS.focusTrack, COLORS.focusFill)
	local dummyFill, dummyLabel = makeBar(panel, "Dummy HP: --", 16, 6, COLORS.hpTrack, COLORS.hpFill)
	-- Stage 2: the old stat rows are hidden, not deleted (they keep updating; HudController shows the same data).
	titleLabel.Visible = false
	statsRow.Visible = false
	for _, fill in { xpFill, playerHpFill, focusFill, dummyFill } do
		if fill.Parent and fill.Parent:IsA("GuiObject") then
			fill.Parent.Visible = false
		end
	end

	local spellsHeader = makeSectionHeader(panel, "Active Spells", 7)
	local spellsList = makeSectionList(panel, 8)
	-- Stage 3: the cast buttons live on the bottom hotbar (HotbarController); these stay hidden but keep updating.
	spellsHeader.Visible = false
	spellsList.Visible = false

	local navColumn = Instance.new("Frame")
	navColumn.Visible = false -- Stage 4: the main menu (MenuController) opens these windows now
	navColumn.Size = UDim2.new(1, 0, 0, 50)
	navColumn.BackgroundTransparency = 1
	navColumn.LayoutOrder = 9
	navColumn.Parent = panel

	local topNavRow = Instance.new("Frame")
	topNavRow.Size = UDim2.new(1, 0, 0, 24)
	topNavRow.Position = UDim2.fromOffset(0, 0)
	topNavRow.BackgroundTransparency = 1
	topNavRow.Parent = navColumn

	local spellBuilderButton =
		makeButton(topNavRow, "Spell Builder", UDim2.new(0.5, -2, 1, 0), 1, COLORS.equipBtn)
	local staffEditorBtnColor = Color3.fromRGB(110, 74, 42)
	local staffEditorButton =
		makeButton(topNavRow, "Staff Editor", UDim2.new(0.5, -2, 1, 0), 2, staffEditorBtnColor)
	staffEditorButton.Position = UDim2.new(0.5, 2, 0, 0)

	local subNavRow = Instance.new("Frame")
	subNavRow.Size = UDim2.new(1, 0, 0, 22)
	subNavRow.Position = UDim2.fromOffset(0, 28)
	subNavRow.BackgroundTransparency = 1
	subNavRow.Parent = navColumn

	local spellbookBtnColor = Color3.fromRGB(72, 64, 120)
	local spellbookButton =
		makeButton(subNavRow, "Spellbook", UDim2.new(0.5, -2, 1, 0), 1, spellbookBtnColor)
	local masteryButton =
		makeButton(subNavRow, "Mastery", UDim2.new(0.5, -2, 1, 0), 2, COLORS.debugBtn)
	masteryButton.Position = UDim2.new(0.5, 2, 0, 0)

	-- Compact floating notification area outside the main panel
	local notificationArea = Instance.new("Frame")
	notificationArea.Name = "NotificationArea"
	notificationArea.Size = UDim2.fromOffset(260, 0)
	notificationArea.AutomaticSize = Enum.AutomaticSize.Y
	notificationArea.Position = UDim2.new(0.5, -130, 0, 12)
	notificationArea.BackgroundTransparency = 1
	notificationArea.Parent = screenGui

	local notifyLayout = Instance.new("UIListLayout")
	notifyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	notifyLayout.Padding = UDim.new(0, 3)
	notifyLayout.Parent = notificationArea

	local statusLabel = makeLabel(notificationArea, "Waiting for profile...", 20, 1, COLORS.panelBg, COLORS.textMuted)
	statusLabel.BackgroundTransparency = 0.22
	statusLabel.TextXAlignment = Enum.TextXAlignment.Center
	statusLabel.Text = ""
	statusLabel.Visible = false
	addStroke(statusLabel, COLORS.panelStroke, 1, 0.35)

	local progressionNoticeLabel =
		makeLabel(notificationArea, "", 20, 2, COLORS.panelBg, COLORS.xpGainText)
	progressionNoticeLabel.BackgroundTransparency = 0.22
	progressionNoticeLabel.Font = Enum.Font.GothamBold
	progressionNoticeLabel.TextXAlignment = Enum.TextXAlignment.Center
	progressionNoticeLabel.Visible = false
	addStroke(progressionNoticeLabel, COLORS.panelStroke, 1, 0.35)

	local castButtons: { [string]: TextButton } = {}
	local latestCombat: CombatSnapshot? = nil
	local combatReceivedAt = 0
	local statusSerial = 0
	local noticeSerial = 0

	local function setStatus(text: string, color: Color3?)
		statusSerial += 1
		local currentSerial = statusSerial
		statusLabel.Text = text
		statusLabel.TextColor3 = color or COLORS.textPrimary
		statusLabel.Visible = true
		task.delay(3, function()
			if statusSerial == currentSerial and statusLabel.Parent then
				statusLabel.Visible = false
			end
		end)
	end

	local function showProgressionNotice(text: string, color: Color3)
		noticeSerial += 1
		local currentSerial = noticeSerial
		progressionNoticeLabel.Text = text
		progressionNoticeLabel.TextColor3 = color
		progressionNoticeLabel.Visible = true
		task.delay(4, function()
			if noticeSerial == currentSerial and progressionNoticeLabel.Parent then
				progressionNoticeLabel.Visible = false
			end
		end)
	end

	local function refreshProgression(profile: Profile, previous: Profile?)
		levelLabel.Text = string.format("  Lv %d / %d", profile.level, Levels.cap)
		if profile.level >= Levels.cap then
			xpFill.Size = UDim2.fromScale(1, 1)
			xpLabel.Text = string.format("  XP: %d (MAX)", profile.xp)
		else
			local xpPerLevel = Levels.xpPerLevel
			local ratio = if xpPerLevel > 0 then math.clamp(profile.xp / xpPerLevel, 0, 1) else 0
			xpFill.Size = UDim2.fromScale(ratio, 1)
			xpLabel.Text = string.format("  XP: %d / %d", profile.xp, xpPerLevel)
		end

		if not previous then
			return
		end

		local leveledUp = profile.level > previous.level
		local xpPerLevel = Levels.xpPerLevel
		local gainedXP = (profile.level - previous.level) * xpPerLevel + (profile.xp - previous.xp)

		if leveledUp then
			if gainedXP > 0 and (profile.level - previous.level == 1 or profile.xp ~= previous.xp) then
				showProgressionNotice(
					string.format("LEVEL UP! Level %d (+%d XP)", profile.level, gainedXP),
					COLORS.levelUpText
				)
			else
				showProgressionNotice(string.format("LEVEL UP! Reached Level %d", profile.level), COLORS.levelUpText)
			end
		elseif gainedXP > 0 then
			showProgressionNotice(string.format("+%d XP", gainedXP), COLORS.xpGainText)
		end
	end

	local function refreshCombatDisplay()
		local state = latestCombat
		if not state then
			return
		end
		local hpRatio = if state.maxHealth > 0 then math.clamp(state.health / state.maxHealth, 0, 1) else 0
		playerHpFill.Size = UDim2.fromScale(hpRatio, 1)
		playerHpFill.BackgroundColor3 = if hpRatio <= 0.35 then COLORS.hpFill else COLORS.playerHpFill
		if state.health <= 0 then
			playerHpLabel.Text = string.format("  HP: 0 / %d (Respawning...)", state.maxHealth)
		else
			playerHpLabel.Text = string.format("  HP: %d / %d", math.floor(state.health), state.maxHealth)
		end

		local elapsed = math.max(0, os.clock() - combatReceivedAt)
		local displayFocus = math.min(state.maxFocus, state.focus + elapsed * state.focusRegen)
		local focusRatio = if state.maxFocus > 0 then math.clamp(displayFocus / state.maxFocus, 0, 1) else 0
		focusFill.Size = UDim2.fromScale(focusRatio, 1)
		focusLabel.Text = string.format("  Focus: %d / %d", math.floor(displayFocus), state.maxFocus)

		local shieldRemaining = math.max(0, state.shieldRemaining - elapsed)
		local displayShield = if shieldRemaining > 0 then state.shield else 0
		if displayShield > 0 then
			shieldLabel.BackgroundColor3 = COLORS.shieldActiveBg
			shieldLabel.TextColor3 = COLORS.shieldActiveText
			shieldLabel.Text = string.format("  Shield: %d (%.1fs)", displayShield, shieldRemaining)
		else
			shieldLabel.BackgroundColor3 = COLORS.rowBg
			shieldLabel.TextColor3 = COLORS.textMuted
			shieldLabel.Text = "  Shield: Off"
		end

		for _, slot in SPELL_CAST_SLOTS do
			local button = castButtons[slot]
			if not button then
				continue
			end
			local profile = LoadoutController.Latest
			local spells = CharacterData.GetSpells(profile)
			local recipe = if spells
				then (if slot == "defense" then spells.defense else spells.primary)
				else nil

			local devUnlockAll = ModuleRegistry.IsDevUnlockAll()
			if slot == "defense" and profile and not devUnlockAll and profile.level < 5 then
				button.Text = "Staff 2 (Unlocks Lv 5)"
				button.BackgroundColor3 = COLORS.equippedBtn
				button.TextColor3 = COLORS.textMuted
				button.Active = false
				button.AutoButtonColor = false
				continue
			end

			if not recipe then
				button.Text = (if slot == "defense" then "Staff 2" else "Staff 1") .. ": Craft in Spell Builder"
				button.BackgroundColor3 = COLORS.equippedBtn
				button.TextColor3 = COLORS.textMuted
				button.Active = false
				button.AutoButtonColor = false
				continue
			end

			button.Active = true
			button.AutoButtonColor = true
			button.TextColor3 = Color3.fromRGB(255, 255, 255)

			local label = if slot == "defense" then "Staff 2" else "Staff 1"
			local cost = 0
			local baseCooldown = 0
			if recipe.sequence and #recipe.sequence > 0 then
				local v2Res = SpellCompilerV2.Compile(recipe.sequence, {
					playerLevel = if profile then profile.level else 1,
					mastery = CharacterData.GetMasteryBook(profile),
					ignoreProgression = ModuleRegistry.IsDevUnlockAll(),
					capacity = StaffData.EffectiveCapacity(slot, #recipe.sequence),
				})
				if v2Res.ok and v2Res.root then
					label = v2Res.root.stats.displayName
					cost = v2Res.focusCost or v2Res.root.stats.focusCost
					baseCooldown = v2Res.cooldown or v2Res.root.stats.cooldown
					if not WardPayload.IsFullyExecuted(v2Res.root) then
						label ..= " [нагрузка скоро]"
					end
				end
			else
				local compiledRes = SpellCompiler.Compile(recipe, {
					playerLevel = if profile then profile.level else 1,
					mastery = CharacterData.GetMasteryBook(profile),
					ignoreProgression = ModuleRegistry.IsDevUnlockAll(),
				})
				if compiledRes.ok and compiledRes.spell then
					label = compiledRes.spell.displayName
					cost = compiledRes.spell.focusCost
					baseCooldown = compiledRes.spell.cooldown
				end
			end

			local remaining = math.max(0, (state.cooldowns[slot] or 0) - elapsed)
			if remaining > 0 then
				button.Text = string.format("Cast %s (%dF | %.1fs)", label, cost, remaining)
				button.BackgroundColor3 = COLORS.castCooldownBtn
			else
				button.Text = string.format("Cast %s (%dF | %.1fs)", label, cost, baseCooldown)
				button.BackgroundColor3 = COLORS.castBtn
			end
		end
	end

	local function bindDummy(instance: Model)
		local function refreshDummy()
			local hp = instance:GetAttribute("Health")
			local maxHp = instance:GetAttribute("MaxHealth")
			if typeof(hp) == "number" and typeof(maxHp) == "number" then
				local ratio = if maxHp > 0 then math.clamp(hp / maxHp, 0, 1) else 0
				dummyFill.Size = UDim2.fromScale(ratio, 1)
				dummyLabel.Text = string.format("  Dummy HP: %d / %d", hp, maxHp)
			end
		end
		refreshDummy()
		instance:GetAttributeChangedSignal("Health"):Connect(refreshDummy)
		instance:GetAttributeChangedSignal("MaxHealth"):Connect(refreshDummy)
	end

	local function inspectWorldChild(instance: Instance)
		if not instance:IsA("Model") then
			return
		end
		if instance:GetAttribute("DummyId") ~= nil then
			attachDummyBillboard(instance)
		end
		if instance.Name == "TrainingDummy" then
			bindDummy(instance)
		elseif instance:GetAttribute("IsBoss") == true then
			return
		elseif instance:GetAttribute("EnemyId") ~= nil or instance.Name == "EmberWisp" then
			attachEnemyBillboard(instance)
		else
			instance:GetAttributeChangedSignal("DummyId"):Connect(function()
				if instance:GetAttribute("DummyId") ~= nil then
					attachDummyBillboard(instance)
				end
			end)
			instance:GetAttributeChangedSignal("EnemyId"):Connect(function()
				if instance:GetAttribute("EnemyId") ~= nil and instance:GetAttribute("IsBoss") ~= true then
					attachEnemyBillboard(instance)
				end
			end)
		end
	end

	for _, child in Workspace:GetChildren() do
		inspectWorldChild(child)
	end
	Workspace.ChildAdded:Connect(inspectWorldChild)

	local recipeSummaryLabels: { [string]: TextLabel } = {}

	for index, slot in SPELL_CAST_SLOTS do
		local slotFrame = Instance.new("Frame")
		slotFrame.Size = UDim2.new(1, 0, 0, 0)
		slotFrame.AutomaticSize = Enum.AutomaticSize.Y
		slotFrame.BackgroundTransparency = 1
		slotFrame.LayoutOrder = index
		slotFrame.Parent = spellsList

		local slotLayout = Instance.new("UIListLayout")
		slotLayout.SortOrder = Enum.SortOrder.LayoutOrder
		slotLayout.Padding = UDim.new(0, 2)
		slotLayout.Parent = slotFrame

		local defaultTitle = if slot == "defense" then "Staff 2" else "Staff 1"
		local summaryLabel = makeLabel(slotFrame, defaultTitle, 17, 1, COLORS.rowBg, COLORS.textMuted)
		summaryLabel.TextSize = 10
		summaryLabel.TextTruncate = Enum.TextTruncate.AtEnd
		recipeSummaryLabels[slot] = summaryLabel

		local button = makeButton(
			slotFrame,
			"Cast " .. defaultTitle,
			UDim2.new(1, 0, 0, 22),
			2,
			COLORS.castBtn
		)
		button.TextTruncate = Enum.TextTruncate.AtEnd
		castButtons[slot] = button
		button.MouseButton1Click:Connect(function()
			task.spawn(function()
				local ok, result = pcall(function(): ActionResult
					return requestCast:InvokeServer(slot)
				end)
				if not ok then
					setStatus("Cast failed", Color3.fromRGB(240, 120, 120))
					return
				end
				if not result.ok then
					local message = if result.error == "no_staff" then "Нужен посох: его выдаёт Талья" elseif result.error == "staff_stowed" then "Достань посох (клавиша 1)" else "Cast error: " .. tostring(result.error)
					setStatus(message, Color3.fromRGB(240, 150, 120))
				end
			end)
		end)
	end

	local function updateSpellBuilderButton(open: boolean)
		spellBuilderButton.Text = if open then "Close Builder" else "Spell Builder"
		spellBuilderButton.BackgroundColor3 = if open then COLORS.unequipBtn else COLORS.equipBtn
		if open then
			if StaffBuilderController.IsOpen() then
				StaffBuilderController.SetOpen(false)
			end
			if SpellbookController.IsOpen() then
				SpellbookController.SetOpen(false)
			end
			if MasteryController.IsOpen() then
				MasteryController.SetOpen(false)
			end
		end
	end

	local function updateStaffEditorButton(open: boolean)
		staffEditorButton.Text = if open then "Close Staff" else "Staff Editor"
		staffEditorButton.BackgroundColor3 = if open then COLORS.unequipBtn else staffEditorBtnColor
		if open then
			if SpellBuilderController.IsOpen() then
				SpellBuilderController.SetOpen(false)
			end
			if SpellbookController.IsOpen() then
				SpellbookController.SetOpen(false)
			end
			if MasteryController.IsOpen() then
				MasteryController.SetOpen(false)
			end
		end
	end

	local function updateSpellbookButton(open: boolean)
		spellbookButton.Text = if open then "Close Spellbook" else "Spellbook"
		spellbookButton.BackgroundColor3 = if open then COLORS.unequipBtn else spellbookBtnColor
		if open then
			if SpellBuilderController.IsOpen() then
				SpellBuilderController.SetOpen(false)
			end
			if StaffBuilderController.IsOpen() then
				StaffBuilderController.SetOpen(false)
			end
			if MasteryController.IsOpen() then
				MasteryController.SetOpen(false)
			end
		end
	end

	local function updateMasteryButton(open: boolean)
		masteryButton.Text = if open then "Close Mastery" else "Mastery"
		masteryButton.BackgroundColor3 = if open then COLORS.unequipBtn else COLORS.debugBtn
		if open then
			if SpellBuilderController.IsOpen() then
				SpellBuilderController.SetOpen(false)
			end
			if StaffBuilderController.IsOpen() then
				StaffBuilderController.SetOpen(false)
			end
			if SpellbookController.IsOpen() then
				SpellbookController.SetOpen(false)
			end
		end
	end

	spellBuilderButton.MouseButton1Click:Connect(function()
		SpellBuilderController.Toggle()
	end)
	staffEditorButton.MouseButton1Click:Connect(function()
		StaffBuilderController.Toggle()
	end)
	spellbookButton.MouseButton1Click:Connect(function()
		SpellbookController.Toggle()
	end)
	masteryButton.MouseButton1Click:Connect(function()
		MasteryController.Toggle()
	end)
	SpellBuilderController.OnVisibilityChanged(updateSpellBuilderButton)
	StaffBuilderController.OnVisibilityChanged(updateStaffEditorButton)
	SpellbookController.OnVisibilityChanged(updateSpellbookButton)
	MasteryController.OnVisibilityChanged(updateMasteryButton)
	updateSpellBuilderButton(SpellBuilderController.IsOpen())
	updateStaffEditorButton(StaffBuilderController.IsOpen())
	updateSpellbookButton(SpellbookController.IsOpen())
	updateMasteryButton(MasteryController.IsOpen())

	if RunService:IsStudio() then
		local debugExpanded = false
		local debugToggleButton =
			makeButton(panel, "Debug Tools  [+]", UDim2.new(1, 0, 0, 20), 10, COLORS.headerBg)
		debugToggleButton.TextColor3 = COLORS.sectionText
		debugToggleButton.TextXAlignment = Enum.TextXAlignment.Left
		debugToggleButton.Text = "  Debug Tools  [+]"
		debugToggleButton.Visible = false -- Studio only: F8 shows the debug tools

		local debugBody = makeSectionList(panel, 11)
		debugBody.Visible = false

		UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if not processed and input.KeyCode == Enum.KeyCode.F8 then
				debugToggleButton.Visible = not debugToggleButton.Visible
				panel.Visible = debugToggleButton.Visible
				if not debugToggleButton.Visible then
					debugBody.Visible = false
					debugExpanded = false
					debugToggleButton.Text = "  Debug Tools  [+]"
				end
			end
		end)

		debugToggleButton.MouseButton1Click:Connect(function()
			debugExpanded = not debugExpanded
			debugBody.Visible = debugExpanded
			debugToggleButton.Text = if debugExpanded then "  Debug Tools  [-]" else "  Debug Tools  [+]"
		end)

		local debugCastButton =
			makeButton(debugBody, "Debug: Arcane Delete (99999)", UDim2.new(1, 0, 0, 22), 1, COLORS.castBtn)
		debugCastButton.MouseButton1Click:Connect(function()
			task.spawn(function()
				local ok, result = pcall(function(): ActionResult
					return requestCast:InvokeServer("arcane_delete")
				end)
				if not ok then
					setStatus("Arcane Delete call failed", Color3.fromRGB(240, 120, 120))
					return
				end
				if result.ok then
					setStatus("Arcane Delete cast ok", Color3.fromRGB(255, 214, 92))
				else
					setStatus("Arcane Delete error: " .. tostring(result.error), Color3.fromRGB(240, 150, 120))
				end
			end)
		end)

		local debugButton =
			makeButton(debugBody, "Unlock Test Modules (Lv 12)", UDim2.new(1, 0, 0, 22), 2, COLORS.debugBtn)
		debugButton.MouseButton1Click:Connect(function()
			task.spawn(function()
				local ok, result = pcall(function(): ActionResult
					return requestDebugGrant:InvokeServer()
				end)
				if not ok then
					setStatus("Debug grant failed", Color3.fromRGB(240, 120, 120))
					return
				end
				if result.ok then
					setStatus("Unlocked All Test Components (Lv 12)", Color3.fromRGB(195, 160, 255))
				else
					setStatus("Debug grant error: " .. tostring(result.error), Color3.fromRGB(240, 150, 120))
				end
			end)
		end)
	end

	combatStateRemote.OnClientEvent:Connect(function(state: CombatSnapshot)
		latestCombat = state
		combatReceivedAt = os.clock()
		refreshCombatDisplay()
	end)

	task.spawn(function()
		while screenGui.Parent do
			-- The old panel is hidden by default (HudController and the hotbar show this data now).
			if panel.Visible then
				refreshCombatDisplay()
			end
			task.wait(0.2)
		end
	end)

	local function rebuild(profile: Profile)
		for _, slot in SPELL_CAST_SLOTS do
			local summaryLabel = recipeSummaryLabels[slot]
			if not summaryLabel then
				continue
			end
			local titlePrefix = if slot == "defense" then "Staff 2: " else "Staff 1: "
			local spells = CharacterData.GetSpells(profile)
			local recipe = if spells
				then (if slot == "defense" then spells.defense else spells.primary)
				else nil

			if slot == "defense" and not ModuleRegistry.IsDevUnlockAll() and profile.level < 5 then
				summaryLabel.Text = "  " .. titlePrefix .. "Locked (Lv 5)"
				summaryLabel.TextColor3 = COLORS.textMuted
			elseif recipe then
				local summaryText: string? = nil
				if recipe.sequence and #recipe.sequence > 0 then
					local v2Res = SpellCompilerV2.Compile(recipe.sequence, {
						playerLevel = profile.level,
						mastery = CharacterData.GetMasteryBook(profile),
						ignoreProgression = ModuleRegistry.IsDevUnlockAll(),
						capacity = StaffData.EffectiveCapacity(slot, #recipe.sequence),
					})
					if v2Res.ok and v2Res.root then
						local treeText = SpellTreeDescribe.Describe(v2Res.root)
						if treeText ~= "" then
							summaryText = treeText
						end
					end
				end
				summaryLabel.Text = "  " .. titlePrefix .. (summaryText or formatRecipeParts(recipe))
				summaryLabel.TextColor3 = COLORS.titleText
			else
				summaryLabel.Text = "  " .. titlePrefix .. "Craft in Spell Builder"
				summaryLabel.TextColor3 = COLORS.textMuted
			end
		end
		refreshCombatDisplay()
	end

	snapshot.OnClientEvent:Connect(function(profile: Profile)
		local previous = LoadoutController.Latest
		LoadoutController.Latest = profile
		refreshProgression(profile, previous)
		rebuild(profile)
	end)

	if LoadoutController.Latest then
		refreshProgression(LoadoutController.Latest, nil)
		rebuild(LoadoutController.Latest)
	end
end

return LoadoutController
