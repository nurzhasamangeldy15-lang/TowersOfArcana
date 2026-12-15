--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local sharedFolder = ReplicatedStorage:WaitForChild("Shared")
sharedFolder:WaitForChild("Types")
sharedFolder:WaitForChild("SpellCompiler")
local configFolder = sharedFolder:WaitForChild("Config")

local Types = require(ReplicatedStorage.Shared.Types)
local CharacterData = require(sharedFolder:WaitForChild("CharacterData") :: ModuleScript)
local SpellCompiler = require(ReplicatedStorage.Shared.SpellCompiler)
local ModuleRegistry = require(sharedFolder:WaitForChild("ModuleRegistry") :: ModuleScript)
local Modules = require(configFolder:WaitForChild("Modules") :: ModuleScript)
local Levels = require(configFolder:WaitForChild("Levels") :: ModuleScript)
local Statuses = require(configFolder:WaitForChild("Statuses") :: ModuleScript)

type ActionResult = Types.ActionResult
type CompiledSpell = Types.CompiledSpell
type ElementId = Types.ElementId
type Profile = Types.Profile
type SpellRecipe = Types.SpellRecipe
type SpellSlotId = Types.SpellSlotId

type ElementTheme = {
	accent: Color3,
	accentSoft: Color3,
	core: Color3,
	cardBg: Color3,
	pillBg: Color3,
	tag: string,
}

local DELIVERY_ORDER: { [string]: number } = {
	mod_projectile = 1,
	mod_beam = 2,
	mod_ward = 3,
}

local ELEMENT_ORDER: { [string]: number } = {
	elem_ember = 1,
	elem_stone = 2,
	elem_wind = 3,
}

local AUGMENT_ORDER: { [string]: number } = {
	mod_explosion = 1,
	mod_split = 2,
	mod_chain = 3,
}

local DELIVERY_META: { [string]: { glyph: string, role: string, hint: string } } = {
	mod_projectile = { glyph = "◆", role = "Bolt", hint = "12 Dmg • 0 Focus • 0.5s" },
	mod_beam = { glyph = "━▶", role = "Piercing Beam", hint = "40 Dmg • 22 Focus • 55s" },
	mod_ward = { glyph = "◎", role = "Shield Aura", hint = "50 Shield • 25 Focus • 6s" },
}

local AUGMENT_META: { [string]: { badge: string, effect: string } } = {
	mod_explosion = { badge = "AOE", effect = "+14 Dmg • 18s Cluster Blast" },
	mod_split = { badge = "BOSS", effect = "3 Hits (0.8x) • Stacks Solo" },
	mod_chain = { badge = "CROWD", effect = "+3 Arcs • 100/70/50/30%" },
}

local ELEMENT_THEMES: { [string]: ElementTheme } = {
	ember = {
		accent = Color3.fromRGB(255, 112, 42),
		accentSoft = Color3.fromRGB(232, 74, 34),
		core = Color3.fromRGB(255, 214, 108),
		cardBg = Color3.fromRGB(48, 26, 20),
		pillBg = Color3.fromRGB(86, 36, 20),
		tag = "1.2x Raw Dmg • Avg Range",
	},
	gale = {
		accent = Color3.fromRGB(78, 214, 255),
		accentSoft = Color3.fromRGB(54, 154, 240),
		core = Color3.fromRGB(218, 250, 255),
		cardBg = Color3.fromRGB(20, 42, 56),
		pillBg = Color3.fromRGB(24, 66, 88),
		tag = "0.85x Dmg • +Reach & Speed",
	},
	tide = {
		accent = Color3.fromRGB(74, 152, 232),
		accentSoft = Color3.fromRGB(48, 108, 186),
		core = Color3.fromRGB(196, 232, 255),
		cardBg = Color3.fromRGB(22, 32, 46),
		pillBg = Color3.fromRGB(28, 46, 70),
		tag = "Tide",
	},
	stone = {
		accent = Color3.fromRGB(214, 166, 86),
		accentSoft = Color3.fromRGB(168, 122, 54),
		core = Color3.fromRGB(246, 224, 174),
		cardBg = Color3.fromRGB(40, 34, 26),
		pillBg = Color3.fromRGB(64, 52, 34),
		tag = "1.45x Hit • +Shield • Heavy",
	},
	arcane = {
		accent = Color3.fromRGB(186, 112, 255),
		accentSoft = Color3.fromRGB(136, 74, 216),
		core = Color3.fromRGB(242, 214, 255),
		cardBg = Color3.fromRGB(36, 24, 52),
		pillBg = Color3.fromRGB(56, 34, 82),
		tag = "Arcane",
	},
	neutral = {
		accent = Color3.fromRGB(190, 200, 224),
		accentSoft = Color3.fromRGB(132, 144, 174),
		core = Color3.fromRGB(238, 242, 255),
		cardBg = Color3.fromRGB(34, 34, 46),
		pillBg = Color3.fromRGB(54, 56, 76),
		tag = "Neutral Affinity",
	},
}

local UiTheme = require(script.Parent.UiTheme)

local COLORS = {
	backdrop = Color3.fromRGB(8, 6, 14),
	modalBg = Color3.fromRGB(22, 18, 32),
	modalStroke = Color3.fromRGB(204, 164, 92),
	headerBg = Color3.fromRGB(48, 37, 62),
	columnBg = Color3.fromRGB(28, 23, 40),
	resultBg = Color3.fromRGB(30, 25, 43),
	cardBg = Color3.fromRGB(38, 32, 54),
	cardHoverBg = Color3.fromRGB(54, 45, 74),
	cardLockedBg = Color3.fromRGB(26, 22, 36),
	statCardBg = Color3.fromRGB(36, 30, 50),
	pillNeutralBg = Color3.fromRGB(46, 42, 58),
	pillAugmentBg = Color3.fromRGB(56, 42, 68),
	pillAugmentStroke = Color3.fromRGB(178, 134, 232),
	sectionBg = Color3.fromRGB(30, 25, 43),
	sectionText = Color3.fromRGB(232, 200, 140),
	titleText = Color3.fromRGB(252, 228, 160),
	textPrimary = Color3.fromRGB(240, 238, 244),
	textSecondary = Color3.fromRGB(204, 196, 216),
	textMuted = Color3.fromRGB(152, 144, 168),
	validGreen = Color3.fromRGB(128, 228, 152),
	errorRed = Color3.fromRGB(246, 108, 108),
	errorBg = Color3.fromRGB(58, 24, 28),
	warningBg = Color3.fromRGB(68, 44, 18),
	warningStroke = Color3.fromRGB(228, 166, 62),
	warningText = Color3.fromRGB(255, 212, 104),
	saveBtn = Color3.fromRGB(50, 146, 96),
	castBtn = Color3.fromRGB(222, 96, 44),
	disabledBtn = Color3.fromRGB(42, 38, 54),
	tabInactive = Color3.fromRGB(44, 37, 60),
	closeBtn = Color3.fromRGB(116, 46, 50),
	scrollBar = Color3.fromRGB(168, 134, 84),
}

local SpellBuilderController = {}

local visibilityCallbacks: { (boolean) -> () } = {}
local setOpenImpl: ((boolean) -> ())? = nil
local isOpenState = false

function SpellBuilderController.IsOpen(): boolean
	return isOpenState
end

function SpellBuilderController.SetOpen(open: boolean)
	if setOpenImpl then
		setOpenImpl(open)
	end
end

function SpellBuilderController.Toggle()
	SpellBuilderController.SetOpen(not isOpenState)
end

function SpellBuilderController.OnVisibilityChanged(callback: (boolean) -> ())
	table.insert(visibilityCallbacks, callback)
end

local function getElementTheme(element: string?): ElementTheme
	if element and ELEMENT_THEMES[element] then
		return ELEMENT_THEMES[element]
	end
	return ELEMENT_THEMES.neutral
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
		if not child:IsA("UIListLayout") and not child:IsA("UIGridLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

local function makeSectionHeader(parent: Instance, title: string, rightText: string?, layoutOrder: number): (Frame, TextLabel)
	local bar = Instance.new("Frame")
	bar.Size = UDim2.new(1, 0, 0, 22)
	bar.BackgroundColor3 = COLORS.sectionBg
	bar.BackgroundTransparency = 0.15
	bar.BorderSizePixel = 0
	bar.LayoutOrder = layoutOrder
	bar.Parent = parent
	addCorner(bar, 5)

	local left = Instance.new("TextLabel")
	left.Size = UDim2.new(0.65, -8, 1, 0)
	left.Position = UDim2.fromOffset(8, 0)
	left.BackgroundTransparency = 1
	left.Font = Enum.Font.GothamBold
	left.TextSize = 11
	left.TextColor3 = COLORS.sectionText
	left.TextXAlignment = Enum.TextXAlignment.Left
	left.Text = string.upper(title)
	left.Parent = bar

	local right = Instance.new("TextLabel")
	right.Size = UDim2.new(0.35, -8, 1, 0)
	right.Position = UDim2.new(0.65, 0, 0, 0)
	right.BackgroundTransparency = 1
	right.Font = Enum.Font.GothamBold
	right.TextSize = 10
	right.TextColor3 = COLORS.textMuted
	right.TextXAlignment = Enum.TextXAlignment.Right
	right.Text = rightText or ""
	right.Parent = bar

	return bar, right
end

local function makeGridContainer(parent: Instance, columns: number, cellHeight: number, layoutOrder: number): Frame
	local container = Instance.new("Frame")
	container.Size = UDim2.new(1, 0, 0, 0)
	container.AutomaticSize = Enum.AutomaticSize.Y
	container.BackgroundTransparency = 1
	container.LayoutOrder = layoutOrder
	container.Parent = parent

	local grid = Instance.new("UIGridLayout")
	local padding = 6
	local offsetAdjust = math.floor((padding * (columns - 1)) / columns)
	grid.CellSize = UDim2.new(1 / columns, -offsetAdjust, 0, cellHeight)
	grid.CellPadding = UDim2.fromOffset(padding, padding)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = container

	return container
end

local function makeButton(parent: Instance, text: string, size: UDim2, layoutOrder: number, bgColor: Color3): TextButton
	local button = Instance.new("TextButton")
	button.Size = size
	button.BackgroundColor3 = bgColor
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.TextSize = 12
	button.TextColor3 = Color3.fromRGB(255, 255, 255)
	button.Text = text
	button.LayoutOrder = layoutOrder
	button.Parent = parent
	addCorner(button, 6)
	return button
end

local function copyRecipe(recipe: SpellRecipe): SpellRecipe
	local augs: { string } = {}
	if recipe.augments then
		for _, augId in recipe.augments do
			table.insert(augs, augId)
		end
	end
	return {
		delivery = recipe.delivery,
		element = recipe.element,
		augments = augs,
	}
end

local function recipesEqual(a: SpellRecipe?, b: SpellRecipe?): boolean
	if a == nil and b == nil then
		return true
	end
	if a == nil or b == nil then
		return false
	end
	if (a.delivery or "") ~= (b.delivery or "") or (a.element or "") ~= (b.element or "") then
		return false
	end
	local augA = a.augments or {}
	local augB = b.augments or {}
	if #augA ~= #augB then
		return false
	end
	for index = 1, #augA do
		if augA[index] ~= augB[index] then
			return false
		end
	end
	return true
end

local function defaultRecipeForSlot(slot: SpellSlotId): SpellRecipe
	if slot == "defense" then
		return {
			delivery = "mod_ward",
			element = "elem_ember",
			augments = {},
		}
	end
	return {
		delivery = "mod_projectile",
		element = "elem_ember",
		augments = {},
	}
end

local function collectComponentCatalog(): ({ string }, { string }, { string })
	local deliveries: { string } = {}
	local elements: { string } = {}
	local augments: { string } = {}
	for moduleId, def in Modules do
		if def.component then
			if def.component.kind == "delivery" then
				table.insert(deliveries, moduleId)
			elseif def.component.kind == "element" then
				table.insert(elements, moduleId)
			elseif def.component.kind == "augment" then
				table.insert(augments, moduleId)
			end
		end
	end
	table.sort(deliveries, function(a, b)
		local oa = DELIVERY_ORDER[a] or 99
		local ob = DELIVERY_ORDER[b] or 99
		if oa ~= ob then
			return oa < ob
		end
		return a < b
	end)
	table.sort(elements, function(a, b)
		local oa = ELEMENT_ORDER[a] or 99
		local ob = ELEMENT_ORDER[b] or 99
		if oa ~= ob then
			return oa < ob
		end
		return a < b
	end)
	table.sort(augments, function(a, b)
		local oa = AUGMENT_ORDER[a] or 99
		local ob = AUGMENT_ORDER[b] or 99
		if oa ~= ob then
			return oa < ob
		end
		return a < b
	end)
	return deliveries, elements, augments
end

local function formatSpellType(compiled: CompiledSpell): string
	local elemDef = if compiled.elementModule ~= "" then Modules[compiled.elementModule] else nil
	local elemName = if elemDef then elemDef.name else "Neutral"

	if compiled.bare then
		return "Bare Cast (Self) • " .. elemName
	end
	if compiled.deliveryMode == "self" then
		return "Protective Self Ward • " .. elemName
	end

	local deliveryLabel = if compiled.deliveryMode == "line" then "Beam" else "Projectile"
	local modifiers: { string } = {}
	if compiled.aoeRadius > 0 then
		table.insert(modifiers, "Area")
	end
	if compiled.targetCount > 1 then
		table.insert(modifiers, "Multi")
	end
	if compiled.chainCount > 0 then
		table.insert(modifiers, "Chain")
	end

	local prefix = if #modifiers > 0 then table.concat(modifiers, " ") .. " " else ""
	return prefix .. deliveryLabel .. " • " .. elemName
end

local function formatTargetsText(compiled: CompiledSpell): string
	if compiled.targeting == "self" then
		return "Self"
	end
	local parts: { string } = {}
	if compiled.deliveryMode == "line" then
		table.insert(parts, "Line")
	elseif compiled.targetCount <= 1 then
		table.insert(parts, "1")
	end
	if compiled.targetCount > 1 then
		table.insert(parts, tostring(compiled.targetCount))
	end
	if compiled.chainCount > 0 then
		table.insert(parts, string.format("+%d Chain", compiled.chainCount))
	end
	if compiled.aoeRadius > 0 then
		table.insert(parts, string.format("AoE (%ds)", compiled.aoeRadius))
	end
	return table.concat(parts, " / ")
end

local function formatSpecialEffects(compiled: CompiledSpell): string
	local effects: { string } = {}
	if compiled.bare then
		if not compiled.bare.hasEffect then
			return "No effect (Focus & cooldown spent)"
		end
		if compiled.bare.mode == "throw" then
			table.insert(effects, string.format("Stone Throw (%d-stud cone)", Statuses.stoneThrowRange))
		else
			table.insert(effects, string.format("Front Burst at %ds (radius %g)", compiled.bare.offset, compiled.bare.radius))
		end
		if compiled.bare.hitsCaster then
			table.insert(effects, "Hits Caster (Self Damage)")
		end
	elseif compiled.deliveryMode == "self" then
		table.insert(
			effects,
			string.format("Grants %d Shield for %.0fs", compiled.shield or 0, compiled.duration or 0)
		)
	elseif compiled.deliveryMode == "line" then
		table.insert(effects, string.format("Pierces targets in %d-stud beam", compiled.range))
	end
	if compiled.aoeRadius > 0 then
		table.insert(effects, string.format("Cluster Explosion (%d-stud radius)", compiled.aoeRadius))
	end
	if compiled.targetCount > 1 then
		table.insert(
			effects,
			string.format("Fires %d shots (multi-hits single target)", compiled.targetCount)
		)
	end
	if compiled.chainCount > 0 then
		local falloffText = "100/70/50/30%"
		if compiled.chainFalloff and #compiled.chainFalloff > 0 then
			local pcts: { string } = {}
			for _, mult in compiled.chainFalloff do
				table.insert(pcts, tostring(math.floor(mult * 100 + 0.5)) .. "%")
			end
			falloffText = table.concat(pcts, "/")
		end
		table.insert(
			effects,
			string.format("Chains +%d arcs (%ds, %s)", compiled.chainCount, compiled.chainRange, falloffText)
		)
	end
	if compiled.element == "gale" and compiled.deliveryMode ~= "self" then
		if compiled.deliveryMode == "single" then
			table.insert(effects, string.format("Wind Speed (%d studs/s) & -20%% CD", compiled.projectileSpeed))
		else
			table.insert(effects, "Wind Extended Reach & -20% CD")
		end
	elseif compiled.staggerDuration and compiled.staggerDuration > 0 then
		table.insert(effects, string.format("Earthquake Stagger (%.1fs)", compiled.staggerDuration))
	elseif compiled.element == "stone" then
		if compiled.deliveryMode == "self" and not compiled.bare then
			table.insert(effects, "Stone Bastion (+20 Shield, +2s Duration)")
		elseif compiled.deliveryMode == "single" then
			table.insert(
				effects,
				string.format("Heavy Stone Stagger (0.85s) • %d studs/s", compiled.projectileSpeed)
			)
		else
			table.insert(effects, "Heavy Stone Impact Stagger (0.85s)")
		end
	elseif compiled.element == "ember" and compiled.deliveryMode ~= "self" then
		table.insert(effects, "High Raw Ember Damage (1.2x)")
	end
	if #effects == 0 then
		return "Balanced Spell"
	end
	return table.concat(effects, "  •  ")
end

local function makeSelectableCard(
	parent: Instance,
	titleText: string,
	subtitleText: string,
	badgeText: string,
	accentColor: Color3,
	bgColor: Color3,
	isSelected: boolean,
	isLocked: boolean,
	layoutOrder: number
): TextButton
	local card = Instance.new("TextButton")
	card.Size = UDim2.fromOffset(0, 68)
	card.BackgroundColor3 = if isLocked then COLORS.cardLockedBg else bgColor
	card.BackgroundTransparency = if isLocked then 0.25 else 0.05
	card.BorderSizePixel = 0
	card.Text = ""
	card.AutoButtonColor = not isLocked
	card.Active = not isLocked
	card.LayoutOrder = layoutOrder
	card.Parent = parent
	addCorner(card, 7)

	local strokeColor = if isSelected
		then accentColor
		elseif isLocked then Color3.fromRGB(58, 54, 72)
		else Color3.fromRGB(68, 62, 84)
	addStroke(card, strokeColor, if isSelected then 2 else 1, if isSelected then 0 else 0.35)

	local topStrip = Instance.new("Frame")
	topStrip.Size = UDim2.new(1, 0, 0, 3)
	topStrip.BackgroundColor3 = if isLocked then Color3.fromRGB(72, 68, 86) else accentColor
	topStrip.BackgroundTransparency = if isSelected then 0 else 0.45
	topStrip.BorderSizePixel = 0
	topStrip.Parent = card
	addCorner(topStrip, 2)

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 7)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.Parent = card

	local badge = Instance.new("TextLabel")
	badge.Size = UDim2.new(1, 0, 0, 14)
	badge.BackgroundTransparency = 1
	badge.Font = Enum.Font.GothamBold
	badge.TextSize = 10
	badge.TextXAlignment = Enum.TextXAlignment.Left
	badge.TextColor3 = if isLocked then COLORS.textMuted elseif isSelected then accentColor else COLORS.textSecondary
	badge.Text = badgeText
	badge.Parent = card

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 19)
	title.Position = UDim2.fromOffset(0, 15)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextSize = 13
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.TextColor3 = if isLocked then COLORS.textMuted else COLORS.textPrimary
	title.Text = titleText
	title.Parent = card

	local subtitle = Instance.new("TextLabel")
	subtitle.Size = UDim2.new(1, 0, 0, 14)
	subtitle.Position = UDim2.fromOffset(0, 36)
	subtitle.BackgroundTransparency = 1
	subtitle.Font = Enum.Font.Gotham
	subtitle.TextSize = 10
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.TextTruncate = Enum.TextTruncate.AtEnd
	subtitle.TextColor3 = if isLocked then COLORS.textMuted else COLORS.textSecondary
	subtitle.Text = subtitleText
	subtitle.Parent = card

	return card
end

local function makeStatTile(parent: Instance, labelText: string, layoutOrder: number): (TextLabel, TextLabel)
	local tile = Instance.new("Frame")
	tile.Size = UDim2.fromOffset(0, 36)
	tile.BackgroundColor3 = COLORS.statCardBg
	tile.BackgroundTransparency = 0.1
	tile.BorderSizePixel = 0
	tile.LayoutOrder = layoutOrder
	tile.Parent = parent
	addCorner(tile, 6)
	addStroke(tile, Color3.fromRGB(64, 58, 78), 1, 0.5)

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 4)
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.Parent = tile

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, 0, 0, 11)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.GothamBold
	nameLbl.TextSize = 9
	nameLbl.TextColor3 = COLORS.textMuted
	nameLbl.TextXAlignment = Enum.TextXAlignment.Left
	nameLbl.Text = string.upper(labelText)
	nameLbl.Parent = tile

	local valLbl = Instance.new("TextLabel")
	valLbl.Size = UDim2.new(1, 0, 0, 16)
	valLbl.Position = UDim2.fromOffset(0, 12)
	valLbl.BackgroundTransparency = 1
	valLbl.Font = Enum.Font.GothamBold
	valLbl.TextSize = 12
	valLbl.TextColor3 = COLORS.textPrimary
	valLbl.TextXAlignment = Enum.TextXAlignment.Left
	valLbl.TextTruncate = Enum.TextTruncate.AtEnd
	valLbl.Text = "--"
	valLbl.Parent = tile

	return valLbl, nameLbl
end

local function createRecipePill(parent: Instance, text: string, bgColor: Color3, borderColor: Color3, order: number)
	local pill = Instance.new("TextLabel")
	pill.Size = UDim2.fromOffset(math.max(58, #text * 7 + 16), 22)
	pill.BackgroundColor3 = bgColor
	pill.BackgroundTransparency = 0.08
	pill.BorderSizePixel = 0
	pill.Font = Enum.Font.GothamBold
	pill.TextSize = 11
	pill.TextColor3 = COLORS.textPrimary
	pill.Text = text
	pill.LayoutOrder = order
	pill.Parent = parent
	addCorner(pill, 5)
	addStroke(pill, borderColor, 1, 0.2)
end

local function createRecipePlus(parent: Instance, order: number)
	local plus = Instance.new("TextLabel")
	plus.Size = UDim2.fromOffset(14, 22)
	plus.BackgroundTransparency = 1
	plus.Font = Enum.Font.GothamBold
	plus.TextSize = 12
	plus.TextColor3 = COLORS.textMuted
	plus.Text = "+"
	plus.LayoutOrder = order
	plus.Parent = parent
end

function SpellBuilderController.Start(remotes: Folder)
	local snapshotRemote = remotes:WaitForChild("ProfileSnapshot") :: RemoteEvent
	local requestSetRecipe = remotes:WaitForChild("RequestSetSpellRecipe") :: RemoteFunction
	local requestCast = remotes:WaitForChild("RequestCast") :: RemoteFunction

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "SpellBuilderGui"
	screenGui.ResetOnSpawn = false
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
	modal.Size = UDim2.fromOffset(820, 560)
	modal.BackgroundColor3 = COLORS.modalBg
	modal.BackgroundTransparency = 0.04
	modal.BorderSizePixel = 0
	modal.Visible = false
	modal.ZIndex = 2
	modal.Parent = screenGui
	addCorner(modal, 10)
	local modalStroke = addStroke(modal, COLORS.modalStroke, 1.5, 0.1)
	modal.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	local modalFill = Instance.new("UIGradient")
	modalFill.Color = ColorSequence.new(UiTheme.C.panelTop, UiTheme.C.panelBottom)
	modalFill.Rotation = 90
	modalFill.Parent = modal
	UiTheme.cornerDiamonds(modal, 9, UiTheme.C.gold)

	local function updateResponsiveSize()
		local camera = workspace.CurrentCamera
		local viewportX = if camera then camera.ViewportSize.X else 1920
		local viewportY = if camera then camera.ViewportSize.Y else 1080
		local width = math.clamp(viewportX - 48, 600, 840)
		local height = math.clamp(viewportY - 48, 430, 570)
		modal.Size = UDim2.fromOffset(width, height)
	end
	updateResponsiveSize()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveSize)
	end
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		updateResponsiveSize()
		if workspace.CurrentCamera then
			workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveSize)
		end
	end)

	local modalPad = Instance.new("UIPadding")
	modalPad.PaddingTop = UDim.new(0, 10)
	modalPad.PaddingBottom = UDim.new(0, 10)
	modalPad.PaddingLeft = UDim.new(0, 12)
	modalPad.PaddingRight = UDim.new(0, 12)
	modalPad.Parent = modal

	-- Top Header
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 34)
	header.BackgroundColor3 = COLORS.headerBg
	header.BackgroundTransparency = 0.1
	header.BorderSizePixel = 0
	header.Parent = modal
	addCorner(header, 7)
	addStroke(header, Color3.fromRGB(92, 68, 50), 1, 0.35)

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(0, 230, 1, 0)
	titleLabel.Position = UDim2.fromOffset(12, 0)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = UiTheme.TITLE_FONT
	titleLabel.TextSize = 19
	titleLabel.TextColor3 = COLORS.titleText
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.Text = "SPELL FORGE"
	titleLabel.Parent = header
	UiTheme.goldText(titleLabel)

	local slotSwitch = Instance.new("Frame")
	slotSwitch.Size = UDim2.fromOffset(256, 26)
	slotSwitch.Position = UDim2.new(0.5, -128, 0.5, -13)
	slotSwitch.BackgroundTransparency = 1
	slotSwitch.Parent = header

	local primaryTab = makeButton(slotSwitch, "Staff 1", UDim2.new(0.5, -3, 1, 0), 1, COLORS.cardBg)
	primaryTab.TextSize = 11
	local defenseTab = makeButton(slotSwitch, "Staff 2", UDim2.new(0.5, -3, 1, 0), 2, COLORS.tabInactive)
	defenseTab.Position = UDim2.new(0.5, 3, 0, 0)
	defenseTab.TextSize = 11

	local closeButton = makeButton(header, "✕", UDim2.fromOffset(28, 26), 3, COLORS.closeBtn)
	closeButton.Position = UDim2.new(1, -34, 0.5, -13)
	closeButton.TextSize = 13

	-- Body split: Left (Forge Components) | Right (Always-Visible Result & Actions)
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Size = UDim2.new(1, 0, 1, -44)
	body.Position = UDim2.fromOffset(0, 44)
	body.BackgroundTransparency = 1
	body.Parent = modal

	-- Left Column: Component Builder
	local leftScroll = Instance.new("ScrollingFrame")
	leftScroll.Name = "ForgeScroll"
	leftScroll.Size = UDim2.new(0.56, -6, 1, 0)
	leftScroll.CanvasSize = UDim2.fromOffset(0, 0)
	leftScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	leftScroll.ScrollingDirection = Enum.ScrollingDirection.Y
	leftScroll.ScrollBarThickness = 4
	leftScroll.ScrollBarImageColor3 = COLORS.scrollBar
	leftScroll.BackgroundColor3 = COLORS.columnBg
	leftScroll.BackgroundTransparency = 0.2
	leftScroll.BorderSizePixel = 0
	leftScroll.Parent = body
	addCorner(leftScroll, 8)
	addStroke(leftScroll, Color3.fromRGB(64, 56, 74), 1, 0.4)

	local leftPad = Instance.new("UIPadding")
	leftPad.PaddingTop = UDim.new(0, 10)
	leftPad.PaddingBottom = UDim.new(0, 10)
	leftPad.PaddingLeft = UDim.new(0, 10)
	leftPad.PaddingRight = UDim.new(0, 12)
	leftPad.Parent = leftScroll

	local leftLayout = Instance.new("UIListLayout")
	leftLayout.SortOrder = Enum.SortOrder.LayoutOrder
	leftLayout.Padding = UDim.new(0, 8)
	leftLayout.Parent = leftScroll

	makeSectionHeader(leftScroll, "Delivery", "Choose Form", 1)
	local deliveryGrid = makeGridContainer(leftScroll, 3, 68, 2)

	makeSectionHeader(leftScroll, "Element", "Choose Affinity", 3)
	local elementGrid = makeGridContainer(leftScroll, 3, 68, 4)

	local _, augmentCountLabel = makeSectionHeader(leftScroll, "Augments", "0 / 1 Active", 5)
	local augmentGrid = makeGridContainer(leftScroll, 3, 64, 6)

	local noAugmentsLabel = Instance.new("TextLabel")
	noAugmentsLabel.Size = UDim2.new(1, 0, 0, 28)
	noAugmentsLabel.BackgroundColor3 = COLORS.cardBg
	noAugmentsLabel.BackgroundTransparency = 0.25
	noAugmentsLabel.BorderSizePixel = 0
	noAugmentsLabel.Font = Enum.Font.Gotham
	noAugmentsLabel.TextSize = 11
	noAugmentsLabel.TextColor3 = COLORS.textMuted
	noAugmentsLabel.Text = "No augments unlocked yet. Open Spellbook to view unlock requirements."
	noAugmentsLabel.LayoutOrder = 7
	noAugmentsLabel.Visible = false
	noAugmentsLabel.Parent = leftScroll
	addCorner(noAugmentsLabel, 6)

	-- Right Column: Result Panel
	local rightPanel = Instance.new("Frame")
	rightPanel.Name = "ResultPanel"
	rightPanel.Size = UDim2.new(0.44, -6, 1, 0)
	rightPanel.Position = UDim2.new(0.56, 6, 0, 0)
	rightPanel.BackgroundColor3 = COLORS.resultBg
	rightPanel.BackgroundTransparency = 0.08
	rightPanel.BorderSizePixel = 0
	rightPanel.Parent = body
	addCorner(rightPanel, 8)
	local rightStroke = addStroke(rightPanel, COLORS.modalStroke, 1.5, 0.2)

	local rightPad = Instance.new("UIPadding")
	rightPad.PaddingTop = UDim.new(0, 10)
	rightPad.PaddingBottom = UDim.new(0, 10)
	rightPad.PaddingLeft = UDim.new(0, 10)
	rightPad.PaddingRight = UDim.new(0, 10)
	rightPad.Parent = rightPanel

	local rightScroll = Instance.new("ScrollingFrame")
	rightScroll.Size = UDim2.new(1, 0, 1, 0)
	rightScroll.CanvasSize = UDim2.fromOffset(0, 0)
	rightScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	rightScroll.ScrollingDirection = Enum.ScrollingDirection.Y
	rightScroll.ScrollBarThickness = 3
	rightScroll.ScrollBarImageColor3 = COLORS.scrollBar
	rightScroll.BackgroundTransparency = 1
	rightScroll.BorderSizePixel = 0
	rightScroll.Parent = rightPanel

	local rightLayout = Instance.new("UIListLayout")
	rightLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rightLayout.Padding = UDim.new(0, 5)
	rightLayout.Parent = rightScroll

	makeSectionHeader(rightScroll, "Result", "Live Preview", 1)

	-- 3D Spell Preview Viewport
	local previewBox = Instance.new("Frame")
	previewBox.Name = "SpellPreview3D"
	previewBox.Size = UDim2.new(1, 0, 0, 96)
	previewBox.BackgroundColor3 = Color3.fromRGB(12, 10, 18)
	previewBox.BorderSizePixel = 0
	previewBox.LayoutOrder = 2
	previewBox.Parent = rightScroll
	addCorner(previewBox, 7)
	local previewStroke = addStroke(previewBox, COLORS.modalStroke, 1, 0.25)

	local previewViewport = Instance.new("ViewportFrame")
	previewViewport.Size = UDim2.fromScale(1, 1)
	previewViewport.BackgroundTransparency = 1
	previewViewport.Ambient = Color3.fromRGB(165, 160, 182)
	previewViewport.LightColor = Color3.fromRGB(255, 242, 224)
	previewViewport.LightDirection = Vector3.new(-1, -1.5, -0.8)
	previewViewport.Parent = previewBox

	local previewWorld = Instance.new("WorldModel")
	previewWorld.Parent = previewViewport

	local previewCamera = Instance.new("Camera")
	previewCamera.FieldOfView = 42
	previewCamera.CFrame = CFrame.lookAt(Vector3.new(0, 4.3, 9.6), Vector3.new(0, 0.55, 0))
	previewCamera.Parent = previewViewport
	previewViewport.CurrentCamera = previewCamera

	local previewBadge = Instance.new("TextLabel")
	previewBadge.Size = UDim2.fromOffset(92, 16)
	previewBadge.Position = UDim2.fromOffset(7, 5)
	previewBadge.BackgroundColor3 = Color3.fromRGB(18, 15, 24)
	previewBadge.BackgroundTransparency = 0.3
	previewBadge.Font = Enum.Font.GothamBold
	previewBadge.TextSize = 9
	previewBadge.TextColor3 = COLORS.textSecondary
	previewBadge.Text = "3D PREVIEW"
	previewBadge.ZIndex = 3
	previewBadge.Parent = previewBox
	addCorner(previewBadge, 4)

	-- Recipe Visualization Card ([Projectile] + [Ember] + [Explosion] \n ↓)
	local recipeCard = Instance.new("Frame")
	recipeCard.Size = UDim2.new(1, 0, 0, 0)
	recipeCard.AutomaticSize = Enum.AutomaticSize.Y
	recipeCard.BackgroundColor3 = Color3.fromRGB(20, 17, 25)
	recipeCard.BackgroundTransparency = 0.1
	recipeCard.BorderSizePixel = 0
	recipeCard.LayoutOrder = 3
	recipeCard.Parent = rightScroll
	addCorner(recipeCard, 7)
	addStroke(recipeCard, Color3.fromRGB(70, 62, 86), 1, 0.4)

	local recipeCardPad = Instance.new("UIPadding")
	recipeCardPad.PaddingTop = UDim.new(0, 8)
	recipeCardPad.PaddingBottom = UDim.new(0, 6)
	recipeCardPad.PaddingLeft = UDim.new(0, 8)
	recipeCardPad.PaddingRight = UDim.new(0, 8)
	recipeCardPad.Parent = recipeCard

	local recipeCardLayout = Instance.new("UIListLayout")
	recipeCardLayout.SortOrder = Enum.SortOrder.LayoutOrder
	recipeCardLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	recipeCardLayout.Padding = UDim.new(0, 4)
	recipeCardLayout.Parent = recipeCard

	local pillsContainer = Instance.new("Frame")
	pillsContainer.Size = UDim2.new(1, 0, 0, 0)
	pillsContainer.AutomaticSize = Enum.AutomaticSize.Y
	pillsContainer.BackgroundTransparency = 1
	pillsContainer.LayoutOrder = 1
	pillsContainer.Parent = recipeCard

	local pillsRowsLayout = Instance.new("UIListLayout")
	pillsRowsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pillsRowsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	pillsRowsLayout.Padding = UDim.new(0, 4)
	pillsRowsLayout.Parent = pillsContainer

	local arrowLabel = Instance.new("TextLabel")
	arrowLabel.Size = UDim2.new(1, 0, 0, 16)
	arrowLabel.BackgroundTransparency = 1
	arrowLabel.Font = Enum.Font.GothamBold
	arrowLabel.TextSize = 14
	arrowLabel.TextColor3 = COLORS.titleText
	arrowLabel.Text = "↓"
	arrowLabel.LayoutOrder = 2
	arrowLabel.Parent = recipeCard

	-- Resulting Spell Title & Type Card
	local resultHero = Instance.new("Frame")
	resultHero.Size = UDim2.new(1, 0, 0, 50)
	resultHero.BackgroundColor3 = COLORS.cardBg
	resultHero.BackgroundTransparency = 0.08
	resultHero.BorderSizePixel = 0
	resultHero.LayoutOrder = 4
	resultHero.Parent = rightScroll
	addCorner(resultHero, 7)
	local resultHeroStroke = addStroke(resultHero, COLORS.titleText, 1.5, 0.25)

	local spellNameLabel = Instance.new("TextLabel")
	spellNameLabel.Size = UDim2.new(1, -16, 0, 24)
	spellNameLabel.Position = UDim2.fromOffset(8, 5)
	spellNameLabel.BackgroundTransparency = 1
	spellNameLabel.Font = Enum.Font.GothamBold
	spellNameLabel.TextSize = 17
	spellNameLabel.TextColor3 = COLORS.titleText
	spellNameLabel.TextXAlignment = Enum.TextXAlignment.Center
	spellNameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	spellNameLabel.Text = "FIRE BURST"
	spellNameLabel.Parent = resultHero

	local spellTypeLabel = Instance.new("TextLabel")
	spellTypeLabel.Size = UDim2.new(1, -16, 0, 16)
	spellTypeLabel.Position = UDim2.fromOffset(8, 29)
	spellTypeLabel.BackgroundTransparency = 1
	spellTypeLabel.Font = Enum.Font.Gotham
	spellTypeLabel.TextSize = 11
	spellTypeLabel.TextColor3 = COLORS.textSecondary
	spellTypeLabel.TextXAlignment = Enum.TextXAlignment.Center
	spellTypeLabel.TextTruncate = Enum.TextTruncate.AtEnd
	spellTypeLabel.Text = "Area Projectile • Ember"
	spellTypeLabel.Parent = resultHero

	-- Stats Grid (Damage/Shield, Focus Cost, Range, Targets, Cooldown)
	local statsGrid = makeGridContainer(rightScroll, 2, 34, 5)
	local statPowerVal, statPowerHeader = makeStatTile(statsGrid, "Damage", 1)
	local statFocusVal = makeStatTile(statsGrid, "Focus Cost", 2)
	local statRangeVal = makeStatTile(statsGrid, "Range", 3)
	local statTargetsVal = makeStatTile(statsGrid, "Targets", 4)
	local statCooldownVal = makeStatTile(statsGrid, "Cooldown", 5)
	local statSlotVal = makeStatTile(statsGrid, "Spell Slot", 6)

	-- Special Effects Card
	local effectsCard = Instance.new("Frame")
	effectsCard.Size = UDim2.new(1, 0, 0, 0)
	effectsCard.AutomaticSize = Enum.AutomaticSize.Y
	effectsCard.BackgroundColor3 = COLORS.statCardBg
	effectsCard.BackgroundTransparency = 0.1
	effectsCard.BorderSizePixel = 0
	effectsCard.LayoutOrder = 6
	effectsCard.Parent = rightScroll
	addCorner(effectsCard, 6)
	addStroke(effectsCard, Color3.fromRGB(68, 60, 84), 1, 0.45)

	local effectsPad = Instance.new("UIPadding")
	effectsPad.PaddingTop = UDim.new(0, 6)
	effectsPad.PaddingBottom = UDim.new(0, 6)
	effectsPad.PaddingLeft = UDim.new(0, 8)
	effectsPad.PaddingRight = UDim.new(0, 8)
	effectsPad.Parent = effectsCard

	local effectsLayout = Instance.new("UIListLayout")
	effectsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	effectsLayout.Padding = UDim.new(0, 2)
	effectsLayout.Parent = effectsCard

	local effectsTitle = Instance.new("TextLabel")
	effectsTitle.Size = UDim2.new(1, 0, 0, 12)
	effectsTitle.BackgroundTransparency = 1
	effectsTitle.Font = Enum.Font.GothamBold
	effectsTitle.TextSize = 9
	effectsTitle.TextColor3 = COLORS.textMuted
	effectsTitle.TextXAlignment = Enum.TextXAlignment.Left
	effectsTitle.Text = "SPECIAL EFFECTS"
	effectsTitle.LayoutOrder = 1
	effectsTitle.Parent = effectsCard

	local effectsValue = Instance.new("TextLabel")
	effectsValue.Size = UDim2.new(1, 0, 0, 0)
	effectsValue.AutomaticSize = Enum.AutomaticSize.Y
	effectsValue.BackgroundTransparency = 1
	effectsValue.Font = Enum.Font.Gotham
	effectsValue.TextSize = 11
	effectsValue.TextColor3 = COLORS.textPrimary
	effectsValue.TextXAlignment = Enum.TextXAlignment.Left
	effectsValue.TextWrapped = true
	effectsValue.Text = "--"
	effectsValue.LayoutOrder = 2
	effectsValue.Parent = effectsCard

	-- Bare Cast Warning Banner
	local bareWarningBanner = Instance.new("TextLabel")
	bareWarningBanner.Name = "BareWarning"
	bareWarningBanner.Size = UDim2.new(1, 0, 0, 0)
	bareWarningBanner.AutomaticSize = Enum.AutomaticSize.Y
	bareWarningBanner.BackgroundColor3 = COLORS.errorBg
	bareWarningBanner.BackgroundTransparency = 0.08
	bareWarningBanner.BorderSizePixel = 0
	bareWarningBanner.Font = Enum.Font.GothamBold
	bareWarningBanner.TextSize = 12
	bareWarningBanner.TextWrapped = true
	bareWarningBanner.TextColor3 = COLORS.errorRed
	bareWarningBanner.Text = ""
	bareWarningBanner.LayoutOrder = 7
	bareWarningBanner.Visible = false
	bareWarningBanner.Parent = rightScroll
	addCorner(bareWarningBanner, 6)
	local bareWarningStroke = addStroke(bareWarningBanner, COLORS.errorRed, 1, 0.2)
	local bareWarningPad = Instance.new("UIPadding")
	bareWarningPad.PaddingTop = UDim.new(0, 5)
	bareWarningPad.PaddingBottom = UDim.new(0, 5)
	bareWarningPad.PaddingLeft = UDim.new(0, 8)
	bareWarningPad.PaddingRight = UDim.new(0, 8)
	bareWarningPad.Parent = bareWarningBanner

	-- Unsaved Warning Banner
	local unsavedBanner = Instance.new("TextLabel")
	unsavedBanner.Name = "UnsavedWarning"
	unsavedBanner.Size = UDim2.new(1, 0, 0, 24)
	unsavedBanner.BackgroundColor3 = COLORS.warningBg
	unsavedBanner.BackgroundTransparency = 0.08
	unsavedBanner.BorderSizePixel = 0
	unsavedBanner.Font = Enum.Font.GothamBold
	unsavedBanner.TextSize = 11
	unsavedBanner.TextColor3 = COLORS.warningText
	unsavedBanner.Text = "⚠ Unsaved Changes — Save Recipe to apply"
	unsavedBanner.LayoutOrder = 8
	unsavedBanner.Visible = false
	unsavedBanner.Parent = rightScroll
	addCorner(unsavedBanner, 6)
	addStroke(unsavedBanner, COLORS.warningStroke, 1, 0.2)

	-- Action Buttons Row (Large Save Recipe & Cast Test)
	local actionRow = Instance.new("Frame")
	actionRow.Size = UDim2.new(1, 0, 0, 36)
	actionRow.BackgroundTransparency = 1
	actionRow.LayoutOrder = 9
	actionRow.Parent = rightScroll

	local saveButton = makeButton(actionRow, "Save Recipe", UDim2.new(0.5, -4, 1, 0), 1, COLORS.saveBtn)
	saveButton.TextSize = 13
	local castButton = makeButton(actionRow, "Cast Test", UDim2.new(0.5, -4, 1, 0), 2, COLORS.castBtn)
	castButton.Position = UDim2.new(0.5, 4, 0, 0)
	castButton.TextSize = 13

	-- Feedback Status Bar
	local statusLabel = Instance.new("TextLabel")
	statusLabel.Size = UDim2.new(1, 0, 0, 22)
	statusLabel.BackgroundColor3 = COLORS.statCardBg
	statusLabel.BackgroundTransparency = 0.2
	statusLabel.BorderSizePixel = 0
	statusLabel.Font = Enum.Font.GothamBold
	statusLabel.TextSize = 11
	statusLabel.TextColor3 = COLORS.textMuted
	statusLabel.Text = "Ready to forge spells"
	statusLabel.LayoutOrder = 10
	statusLabel.Parent = rightScroll
	addCorner(statusLabel, 5)

	local deliveries, elements, augments = collectComponentCatalog()
	local latestProfile: Profile? = nil
	local activeSlot: SpellSlotId = "primary"
	local draftRecipe: SpellRecipe = defaultRecipeForSlot("primary")
	local draftDirty = false
	local currentValid = false
	local canSaveState = false
	local canCastState = false
	local hasUnsavedState = false

	-- 3D Preview simulation state
	type PreviewProjectile = {
		orb: Part,
		tail: Part,
		startPos: Vector3,
		endPos: Vector3,
	}
	type PreviewBeam = {
		outer: Part,
		inner: Part,
		baseOuterRadius: number,
		baseInnerRadius: number,
		length: number,
		centerCF: CFrame,
	}
	type PreviewExplosion = {
		ring: Part,
		core: Part,
		center: Vector3,
	}
	type PreviewChain = {
		segments: { { outer: Part, inner: Part } },
		hopIndex: number,
	}

	local previewSignature = ""
	local previewCycleStart = os.clock()
	local previewRenderConn: RBXScriptConnection? = nil
	local previewMode: "single" | "line" | "self" | "invalid" = "single"
	local previewTheme: ElementTheme = getElementTheme("ember")
	local previewProjectiles: { PreviewProjectile } = {}
	local previewBeams: { PreviewBeam } = {}
	local previewExplosions: { PreviewExplosion } = {}
	local previewChains: { PreviewChain } = {}
	local previewWardDisc: Part? = nil
	local previewWardRing: Model? = nil
	local previewWardCore: Part? = nil

	local function makePreviewPart(
		shape: Enum.PartType,
		size: Vector3,
		color: Color3,
		material: Enum.Material,
		transparency: number
	): Part
		local p = Instance.new("Part")
		p.Shape = shape
		p.Size = size
		p.Color = color
		p.Material = material
		p.Transparency = transparency
		p.Anchored = true
		p.CanCollide = false
		p.CastShadow = false
		return p
	end

	local function buildCylinderBar(
		parent: Instance,
		p0: Vector3,
		p1: Vector3,
		radius: number,
		color: Color3,
		transparency: number
	): Part
		local delta = p1 - p0
		local dist = math.max(0.05, delta.Magnitude)
		local mid = p0:Lerp(p1, 0.5)
		local bar = makePreviewPart(
			Enum.PartType.Cylinder,
			Vector3.new(dist, radius * 2, radius * 2),
			color,
			Enum.Material.Neon,
			transparency
		)
		if delta.Magnitude > 1e-4 then
			bar.CFrame = CFrame.lookAt(mid, p1) * CFrame.Angles(0, math.rad(90), 0)
		else
			bar.CFrame = CFrame.new(mid)
		end
		bar.Parent = parent
		return bar
	end

	local function rebuild3DPreview(compiled: CompiledSpell?, theme: ElementTheme, isValid: boolean)
		local sig = if isValid and compiled
			then compiled.recipeKey
			else string.format("invalid:%s:%s:%s", draftRecipe.delivery or "none", draftRecipe.element or "none", tostring(isValid))
		if sig == previewSignature then
			return
		end
		previewSignature = sig
		previewCycleStart = os.clock()
		previewTheme = theme
		previewProjectiles = {}
		previewBeams = {}
		previewExplosions = {}
		previewChains = {}
		previewWardDisc = nil
		previewWardRing = nil
		previewWardCore = nil
		previewWorld:ClearAllChildren()

		previewStroke.Color = if isValid then theme.accent else COLORS.errorRed
		previewBadge.Text = if not isValid
			then "3D PREVIEW (INVALID)"
			elseif compiled and compiled.bare then (if compiled.bare.mode == "throw" then "3D THROW PREVIEW" else "3D BARE CAST PREVIEW")
			elseif compiled and compiled.deliveryMode == "self" then "3D WARD PREVIEW"
			elseif compiled and compiled.deliveryMode == "line" then "3D BEAM PREVIEW"
			else "3D SPELL PREVIEW"
		previewBadge.TextColor3 = if isValid then theme.accent else COLORS.errorRed

		-- Obsidian arena stage floor
		local floorDisc = makePreviewPart(
			Enum.PartType.Cylinder,
			Vector3.new(0.16, 11.4, 11.4),
			Color3.fromRGB(28, 24, 34),
			Enum.Material.SmoothPlastic,
			0
		)
		floorDisc.CFrame = CFrame.new(0, -0.08, 0) * CFrame.Angles(0, 0, math.rad(90))
		floorDisc.Parent = previewWorld

		if not isValid or not compiled then
			previewMode = "invalid"
			local brokenCore = makePreviewPart(
				Enum.PartType.Ball,
				Vector3.new(1.1, 1.1, 1.1),
				COLORS.errorRed,
				Enum.Material.Neon,
				0.25
			)
			brokenCore.CFrame = CFrame.new(0, 0.9, 0)
			brokenCore.Parent = previewWorld
			previewWardCore = brokenCore
			return
		end

		if compiled.deliveryMode == "self" then
			previewMode = "self"
			local radius = 2.95
			local disc = makePreviewPart(
				Enum.PartType.Cylinder,
				Vector3.new(0.08, radius * 2, radius * 2),
				theme.accent,
				Enum.Material.Neon,
				0.76
			)
			disc.CFrame = CFrame.new(0, 0.05, 0) * CFrame.Angles(0, 0, math.rad(90))
			disc.Parent = previewWorld
			previewWardDisc = disc

			local ringModel = Instance.new("Model")
			ringModel.Name = "WardRing"
			ringModel.Parent = previewWorld
			local segCount = 16
			local segLength = (2 * math.pi * radius) / segCount * 0.92
			for index = 1, segCount do
				local theta = ((index - 1) / segCount) * math.pi * 2
				local segPos = Vector3.new(math.cos(theta) * radius, 0.12, math.sin(theta) * radius)
				local seg = makePreviewPart(
					Enum.PartType.Block,
					Vector3.new(segLength, 0.14, 0.18),
					theme.accent,
					Enum.Material.Neon,
					0.1
				)
				seg.CFrame = CFrame.lookAt(segPos, Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, math.rad(90), 0)
				seg.Parent = ringModel
			end
			local pivotPart = makePreviewPart(
				Enum.PartType.Block,
				Vector3.new(0.2, 0.2, 0.2),
				theme.accent,
				Enum.Material.SmoothPlastic,
				1
			)
			pivotPart.CFrame = CFrame.new(0, 0.12, 0)
			pivotPart.Parent = ringModel
			ringModel.PrimaryPart = pivotPart
			previewWardRing = ringModel

			local pillar = makePreviewPart(
				Enum.PartType.Cylinder,
				Vector3.new(1.1, 0.7, 0.7),
				Color3.fromRGB(56, 50, 68),
				Enum.Material.SmoothPlastic,
				0
			)
			pillar.CFrame = CFrame.new(0, 0.55, 0) * CFrame.Angles(0, 0, math.rad(90))
			pillar.Parent = previewWorld

			local wardOrb = makePreviewPart(
				Enum.PartType.Ball,
				Vector3.new(0.85, 0.85, 0.85),
				theme.core,
				Enum.Material.Neon,
				0.1
			)
			wardOrb.CFrame = CFrame.new(0, 1.45, 0)
			wardOrb.Parent = previewWorld
			previewWardCore = wardOrb
			return
		end

		local casterPos = Vector3.new(-3.4, 0.85, 0)
		local primaryTargetPos = Vector3.new(2.0, 0.85, 0)
		local hasSplit = compiled.targetCount > 1
		local hasChain = compiled.chainCount > 0
		local hasExplosion = compiled.aoeRadius > 0

		local function spawnDummyCube(pos: Vector3, tint: Color3, sizeScale: number?)
			local s = 0.85 * (sizeScale or 1)
			local dummy = makePreviewPart(
				Enum.PartType.Block,
				Vector3.new(s, s * 1.35, s),
				tint,
				Enum.Material.SmoothPlastic,
				0
			)
			dummy.CFrame = CFrame.new(pos)
			dummy.Parent = previewWorld
		end

		-- Caster node
		local casterNode = makePreviewPart(
			Enum.PartType.Ball,
			Vector3.new(0.7, 0.7, 0.7),
			theme.core,
			Enum.Material.Neon,
			0.12
		)
		casterNode.CFrame = CFrame.new(casterPos)
		casterNode.Parent = previewWorld

		-- Primary target
		spawnDummyCube(primaryTargetPos, Color3.fromRGB(82, 74, 96), 1)

		local splitTargets: { Vector3 } = {}
		if hasSplit then
			splitTargets = {
				Vector3.new(1.75, 0.75, -1.9),
				Vector3.new(1.75, 0.75, 1.9),
			}
			for _, sPos in splitTargets do
				spawnDummyCube(sPos, Color3.fromRGB(72, 66, 86), 0.85)
			end
		end

		local chainTargets: { Vector3 } = {}
		if hasChain then
			chainTargets = {
				Vector3.new(3.45, 0.75, -1.55),
				Vector3.new(4.2, 0.75, 1.35),
			}
			for _, cPos in chainTargets do
				spawnDummyCube(cPos, Color3.fromRGB(68, 72, 92), 0.82)
			end
		end

		local impactCenters: { Vector3 } = { primaryTargetPos }
		for _, sPos in splitTargets do
			table.insert(impactCenters, sPos)
		end

		if compiled.deliveryMode == "line" then
			previewMode = "line"
			local beamEnd = Vector3.new(3.9, 0.85, 0)
			local function addBeam(p0: Vector3, p1: Vector3, outerRad: number, innerRad: number)
				local outer = buildCylinderBar(previewWorld, p0, p1, outerRad, theme.accent, 0.25)
				local inner = buildCylinderBar(previewWorld, p0, p1, innerRad, theme.core, 0.05)
				local delta = p1 - p0
				local mid = p0:Lerp(p1, 0.5)
				local centerCF = if delta.Magnitude > 1e-4
					then CFrame.lookAt(mid, p1) * CFrame.Angles(0, math.rad(90), 0)
					else CFrame.new(mid)
				table.insert(previewBeams, {
					outer = outer,
					inner = inner,
					baseOuterRadius = outerRad,
					baseInnerRadius = innerRad,
					length = math.max(0.05, delta.Magnitude),
					centerCF = centerCF,
				})
			end
			addBeam(casterPos, beamEnd, 0.26, 0.1)
			for _, sPos in splitTargets do
				addBeam(casterPos, sPos, 0.16, 0.06)
			end
		else
			previewMode = "single"
			local destinations = { primaryTargetPos }
			for _, sPos in splitTargets do
				table.insert(destinations, sPos)
			end
			for _, dest in destinations do
				local orb = makePreviewPart(
					Enum.PartType.Ball,
					Vector3.new(0.76, 0.76, 0.76),
					theme.accent,
					Enum.Material.Neon,
					0.05
				)
				orb.CFrame = CFrame.new(casterPos)
				orb.Parent = previewWorld

				local tail = makePreviewPart(
					Enum.PartType.Cylinder,
					Vector3.new(1.0, 0.34, 0.34),
					theme.core,
					Enum.Material.Neon,
					0.25
				)
				tail.CFrame = CFrame.new(casterPos)
				tail.Parent = previewWorld

				table.insert(previewProjectiles, {
					orb = orb,
					tail = tail,
					startPos = casterPos,
					endPos = dest,
				})
			end
		end

		if hasExplosion then
			for _, center in impactCenters do
				local expCenter = Vector3.new(center.X, 0.14, center.Z)
				local ring = makePreviewPart(
					Enum.PartType.Cylinder,
					Vector3.new(0.12, 0.6, 0.6),
					theme.accent,
					Enum.Material.Neon,
					1
				)
				ring.CFrame = CFrame.new(expCenter) * CFrame.Angles(0, 0, math.rad(90))
				ring.Parent = previewWorld

				local core = makePreviewPart(
					Enum.PartType.Ball,
					Vector3.new(0.5, 0.5, 0.5),
					theme.core,
					Enum.Material.Neon,
					1
				)
				core.CFrame = CFrame.new(center)
				core.Parent = previewWorld

				table.insert(previewExplosions, {
					ring = ring,
					core = core,
					center = center,
				})
			end
		end

		if hasChain then
			local chainNodes = { primaryTargetPos }
			for _, cPos in chainTargets do
				table.insert(chainNodes, cPos)
			end
			for hopIndex = 1, #chainNodes - 1 do
				local p0 = chainNodes[hopIndex]
				local p3 = chainNodes[hopIndex + 1]
				local delta = p3 - p0
				local dir = if delta.Magnitude > 1e-4 then delta.Unit else Vector3.new(1, 0, 0)
				local side = dir:Cross(Vector3.new(0, 1, 0))
				if side.Magnitude <= 1e-4 then
					side = Vector3.new(0, 0, 1)
				else
					side = side.Unit
				end
				local sign = if hopIndex % 2 == 0 then 1 else -1
				local p1 = p0:Lerp(p3, 0.33) + side * (0.45 * sign) + Vector3.new(0, 0.4, 0)
				local p2 = p0:Lerp(p3, 0.67) + side * (-0.45 * sign) + Vector3.new(0, 0.55, 0)
				local pts = { p0, p1, p2, p3 }
				local segments: { { outer: Part, inner: Part } } = {}
				for sIdx = 1, #pts - 1 do
					local outer = buildCylinderBar(previewWorld, pts[sIdx], pts[sIdx + 1], 0.1, theme.accent, 1)
					local inner = buildCylinderBar(previewWorld, pts[sIdx], pts[sIdx + 1], 0.04, theme.core, 1)
					table.insert(segments, { outer = outer, inner = inner })
				end
				table.insert(previewChains, {
					segments = segments,
					hopIndex = hopIndex,
				})
			end
		end
	end

	local function step3DPreview()
		if not isOpenState then
			return
		end
		local now = os.clock()
		local elapsed = now - previewCycleStart

		if previewMode == "invalid" then
			if previewWardCore then
				local pulse = 0.25 + 0.2 * math.sin(elapsed * 4)
				previewWardCore.Transparency = pulse
			end
			return
		end

		if previewMode == "self" then
			if previewWardDisc then
				previewWardDisc.Transparency = 0.72 + 0.08 * math.sin(elapsed * 3.5)
			end
			if previewWardRing and previewWardRing.PrimaryPart then
				previewWardRing:PivotTo(CFrame.new(0, 0.12, 0) * CFrame.Angles(0, elapsed * 0.65, 0))
			end
			if previewWardCore then
				previewWardCore.CFrame = CFrame.new(0, 1.45 + 0.14 * math.sin(elapsed * 3), 0)
			end
			return
		end

		local cycle = elapsed % 1.25
		local hitTime = if previewMode == "line" then 0.06 else 0.52

		if previewMode == "single" then
			local travelT = math.clamp(cycle / hitTime, 0, 1)
			local inFlight = cycle < hitTime
			for _, proj in previewProjectiles do
				local pos = proj.startPos:Lerp(proj.endPos, travelT)
				proj.orb.CFrame = CFrame.new(pos)
				proj.orb.Transparency = if inFlight then 0.05 else 1
				local tailPos = proj.startPos:Lerp(proj.endPos, math.max(0, travelT - 0.12))
				local mid = tailPos:Lerp(pos, 0.5)
				if (pos - tailPos).Magnitude > 1e-4 then
					proj.tail.CFrame = CFrame.lookAt(mid, pos) * CFrame.Angles(0, math.rad(90), 0)
				end
				proj.tail.Transparency = if inFlight then 0.3 else 1
			end
		elseif previewMode == "line" then
			local beamAlpha = math.clamp(cycle / 0.65, 0, 1)
			local active = cycle < 0.65
			local widthScale = if active then (1 - 0.55 * beamAlpha) else 0.2
			for _, beam in previewBeams do
				local outerDiam = beam.baseOuterRadius * 2 * widthScale
				local innerDiam = beam.baseInnerRadius * 2 * widthScale
				beam.outer.Size = Vector3.new(beam.length, outerDiam, outerDiam)
				beam.outer.CFrame = beam.centerCF
				beam.outer.Transparency = if active then (0.18 + 0.82 * beamAlpha) else 1
				beam.inner.Size = Vector3.new(beam.length, innerDiam, innerDiam)
				beam.inner.CFrame = beam.centerCF
				beam.inner.Transparency = if active then (0.04 + 0.96 * beamAlpha) else 1
			end
		end

		for _, exp in previewExplosions do
			local sinceHit = cycle - hitTime
			if sinceHit >= 0 and sinceHit <= 0.52 then
				local t = sinceHit / 0.52
				local eased = 1 - (1 - t) * (1 - t)
				local ringDiam = 0.6 + 3.2 * eased
				local coreDiam = 0.5 + 1.8 * eased
				exp.ring.Size = Vector3.new(0.12, ringDiam, ringDiam)
				exp.ring.Transparency = 0.22 + 0.78 * t
				exp.core.Size = Vector3.new(coreDiam, coreDiam, coreDiam)
				exp.core.Transparency = 0.1 + 0.9 * t
			else
				exp.ring.Transparency = 1
				exp.core.Transparency = 1
			end
		end

		for _, chain in previewChains do
			local hopStart = hitTime + (chain.hopIndex - 1) * 0.1
			local sinceHop = cycle - hopStart
			if sinceHop >= 0 and sinceHop <= 0.42 then
				local t = sinceHop / 0.42
				for _, seg in chain.segments do
					seg.outer.Transparency = 0.1 + 0.9 * t
					seg.inner.Transparency = t
				end
			else
				for _, seg in chain.segments do
					seg.outer.Transparency = 1
					seg.inner.Transparency = 1
				end
			end
		end
	end

	local function setStatus(text: string, color: Color3?)
		statusLabel.Text = text
		statusLabel.TextColor3 = color or COLORS.textMuted
	end

	local function getSavedSlotRecipe(profile: Profile?, slot: SpellSlotId): SpellRecipe?
		local spells = CharacterData.GetSpells(profile)
		if not spells then
			return nil
		end
		if slot == "defense" then
			return spells.defense
		end
		return spells.primary
	end

	local function getComponentDisplayName(moduleId: string?): string
		if not moduleId or moduleId == "" then
			return "None"
		end
		local def = Modules[moduleId]
		return if def then def.name else moduleId
	end

	local function hasAugmentSelected(augId: string): boolean
		for _, id in draftRecipe.augments or {} do
			if id == augId then
				return true
			end
		end
		return false
	end

	local function syncDraftDirtyState()
		local saved = getSavedSlotRecipe(latestProfile, activeSlot)
		draftDirty = not recipesEqual(draftRecipe, saved)
		if draftDirty then
			setStatus("Unsaved changes — press Save Recipe before casting", COLORS.warningText)
		else
			setStatus("Matches active spell", COLORS.textMuted)
		end
	end

	local function rebuildRecipePills(theme: ElementTheme)
		clearChildren(pillsContainer)

		type PillSpec = { kind: "pill" | "plus", text: string, bg: Color3, border: Color3, width: number }
		local tokens: { PillSpec } = {}

		local function appendPill(text: string, bg: Color3, border: Color3, minWidth: number)
			if #tokens > 0 then
				table.insert(tokens, {
					kind = "plus",
					text = "+",
					bg = COLORS.pillNeutralBg,
					border = COLORS.pillNeutralBg,
					width = 14,
				})
			end
			table.insert(tokens, {
				kind = "pill",
				text = text,
				bg = bg,
				border = border,
				width = math.max(minWidth, #text * 7 + 18),
			})
		end

		if draftRecipe.delivery and draftRecipe.delivery ~= "" then
			appendPill(
				getComponentDisplayName(draftRecipe.delivery),
				COLORS.pillNeutralBg,
				Color3.fromRGB(132, 128, 158),
				60
			)
		end

		if draftRecipe.element and draftRecipe.element ~= "" then
			appendPill(
				getComponentDisplayName(draftRecipe.element),
				theme.pillBg,
				theme.accent,
				58
			)
		end

		for _, augId in draftRecipe.augments or {} do
			appendPill(
				getComponentDisplayName(augId),
				COLORS.pillAugmentBg,
				COLORS.pillAugmentStroke,
				62
			)
		end

		if #tokens == 0 then
			appendPill("Select a Module", COLORS.cardLockedBg, COLORS.errorRed, 110)
		end

		local maxRowWidth = if pillsContainer.AbsoluteSize.X > 0
			then math.max(180, pillsContainer.AbsoluteSize.X - 8)
			else 286
		local currentRow: Frame? = nil
		local currentWidth = 0
		local rowIndex = 0
		local itemIndex = 0

		local function ensureRow()
			rowIndex += 1
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, 0, 0, 24)
			row.BackgroundTransparency = 1
			row.LayoutOrder = rowIndex
			row.Parent = pillsContainer

			local rowLayout = Instance.new("UIListLayout")
			rowLayout.FillDirection = Enum.FillDirection.Horizontal
			rowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
			rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
			rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
			rowLayout.Padding = UDim.new(0, 4)
			rowLayout.Parent = row

			currentRow = row
			currentWidth = 0
		end

		ensureRow()
		for _, token in tokens do
			if currentRow and currentWidth > 0 and currentWidth + token.width + 4 > maxRowWidth and token.kind == "pill" then
				ensureRow()
			end
			itemIndex += 1
			if currentRow then
				if token.kind == "plus" then
					createRecipePlus(currentRow, itemIndex)
				else
					createRecipePill(currentRow, token.text, token.bg, token.border, itemIndex)
				end
				currentWidth += token.width + 4
			end
		end
	end

	local function refreshAll()
		local profile = latestProfile
		local playerLevel = if profile then profile.level else 1
		local devUnlockAll = ModuleRegistry.IsDevUnlockAll()
		local maxAugments = SpellCompiler.GetMaxAugmentsForLevel(playerLevel)

		local elemDefSelected = if draftRecipe.element and draftRecipe.element ~= "" then Modules[draftRecipe.element] else nil
		local activeTheme = getElementTheme(if elemDefSelected then elemDefSelected.element else "neutral")

		modalStroke.Color = activeTheme.accent
		rightStroke.Color = activeTheme.accent
		arrowLabel.TextColor3 = activeTheme.accent

		primaryTab.BackgroundColor3 = if activeSlot == "primary" then activeTheme.accentSoft else COLORS.tabInactive
		defenseTab.BackgroundColor3 = if activeSlot == "defense" then activeTheme.accentSoft else COLORS.tabInactive
		defenseTab.Text = if not devUnlockAll and playerLevel < 5 then "Staff 2 [Lv 5]" else "Staff 2"
		augmentCountLabel.Text = if devUnlockAll
			then string.format("%d Active (Dev Override)", #(draftRecipe.augments or {}))
			else string.format("%d / %d Active", #(draftRecipe.augments or {}), maxAugments)

		-- Rebuild Delivery cards (only unlocked modules shown)
		clearChildren(deliveryGrid)
		local deliveryOrder = 0
		for _, moduleId in deliveries do
			if not ModuleRegistry.IsUnlockedInProfile(profile, moduleId) then
				continue
			end
			deliveryOrder += 1
			local isSelected = draftRecipe.delivery == moduleId
			local meta = DELIVERY_META[moduleId]
			local badge = if isSelected
				then ((if meta then meta.glyph .. " " else "") .. "SELECTED")
				elseif meta then meta.glyph .. " " .. string.upper(meta.role)
				else "DELIVERY"
			local subtitle = if meta then meta.hint else "Spell Form"
			local card = makeSelectableCard(
				deliveryGrid,
				getComponentDisplayName(moduleId),
				subtitle,
				badge,
				activeTheme.accent,
				if isSelected then activeTheme.cardBg else COLORS.cardBg,
				isSelected,
				false,
				deliveryOrder
			)
			card.MouseButton1Click:Connect(function()
				if draftRecipe.delivery == moduleId then
					draftRecipe.delivery = nil
				else
					draftRecipe.delivery = moduleId
				end
				syncDraftDirtyState()
				refreshAll()
			end)
		end

		-- Rebuild Element cards (only unlocked modules shown)
		clearChildren(elementGrid)
		local elementOrder = 0
		for _, moduleId in elements do
			if not ModuleRegistry.IsUnlockedInProfile(profile, moduleId) then
				continue
			end
			elementOrder += 1
			local def = Modules[moduleId]
			local elemTheme = getElementTheme(if def then def.element else "ember")
			local reqLevel = if def then SpellCompiler.GetRequiredElementLevel(def.element) else 1
			local levelMet = devUnlockAll or (playerLevel >= reqLevel)
			local isSelected = draftRecipe.element == moduleId

			local badge = if not levelMet
				then string.format("LOCKED • LV %d", reqLevel)
				elseif isSelected then "SELECTED ELEMENT"
				elseif devUnlockAll then "UNLOCKED"
				else string.format("UNLOCKED • LV %d+", reqLevel)

			local subtitle = if not levelMet
				then string.format("Requires Level %d", reqLevel)
				else elemTheme.tag

			local card = makeSelectableCard(
				elementGrid,
				getComponentDisplayName(moduleId),
				subtitle,
				badge,
				elemTheme.accent,
				if isSelected then elemTheme.cardBg else COLORS.cardBg,
				isSelected,
				not levelMet,
				elementOrder
			)
			if levelMet then
				card.MouseButton1Click:Connect(function()
					if draftRecipe.element == moduleId then
						draftRecipe.element = nil
					else
						draftRecipe.element = moduleId
					end
					syncDraftDirtyState()
					refreshAll()
				end)
			end
		end

		-- Rebuild Augment toggle cards (only unlocked modules shown)
		clearChildren(augmentGrid)
		local augmentOrder = 0
		for _, moduleId in augments do
			if not ModuleRegistry.IsUnlockedInProfile(profile, moduleId) then
				continue
			end
			augmentOrder += 1
			local isSelected = hasAugmentSelected(moduleId)
			local meta = AUGMENT_META[moduleId]
			local badge = if isSelected
				then "✓ ACTIVE"
				elseif meta then "+ " .. meta.badge
				else "+ AUGMENT"
			local subtitle = if meta then meta.effect else "Modifier"
			local card = makeSelectableCard(
				augmentGrid,
				getComponentDisplayName(moduleId),
				subtitle,
				badge,
				if isSelected then activeTheme.accent else COLORS.pillAugmentStroke,
				if isSelected then COLORS.pillAugmentBg else COLORS.cardBg,
				isSelected,
				false,
				augmentOrder
			)
			card.MouseButton1Click:Connect(function()
				local nextAugs: { string } = {}
				local removed = false
				for _, id in draftRecipe.augments or {} do
					if id == moduleId then
						removed = true
					else
						table.insert(nextAugs, id)
					end
				end
				if not removed then
					table.insert(nextAugs, moduleId)
				end
				table.sort(nextAugs)
				draftRecipe.augments = nextAugs
				syncDraftDirtyState()
				refreshAll()
			end)
		end
		augmentGrid.Visible = augmentOrder > 0
		noAugmentsLabel.Visible = augmentOrder == 0

		-- Visual Recipe Formula Pills
		rebuildRecipePills(activeTheme)

		-- Compile & validate via SpellCompiler + slot/ownership rules
		local compileRes = SpellCompiler.Compile(draftRecipe, {
			playerLevel = playerLevel,
			mastery = CharacterData.GetMasteryBook(profile),
			ignoreProgression = devUnlockAll,
		})
		local validationError: string? = nil

		local hasDeliverySelected = draftRecipe.delivery ~= nil and draftRecipe.delivery ~= ""
		local hasElementSelected = draftRecipe.element ~= nil and draftRecipe.element ~= ""
		local selectedAugments = draftRecipe.augments or {}
		local hasAnySelected = hasDeliverySelected or hasElementSelected or #selectedAugments > 0

		if profile then
			if
				(hasDeliverySelected and not ModuleRegistry.IsUnlockedInProfile(profile, draftRecipe.delivery :: string))
				or (hasElementSelected and not ModuleRegistry.IsUnlockedInProfile(profile, draftRecipe.element :: string))
			then
				validationError = "Component not unlocked"
			else
				for _, augId in selectedAugments do
					if not ModuleRegistry.IsUnlockedInProfile(profile, augId) then
						validationError = "Augment not unlocked"
						break
					end
				end
			end
		end

		if not validationError and activeSlot == "defense" and not devUnlockAll and playerLevel < 5 then
			validationError = "Staff 2 slot requires Level 5"
		end

		if not validationError and (not compileRes.ok or not compileRes.spell) then
			validationError = tostring(compileRes.error or "invalid_recipe")
		end

		local compiled = compileRes.spell

		if validationError or not compiled then
			currentValid = false
			resultHero.BackgroundColor3 = COLORS.errorBg
			resultHeroStroke.Color = COLORS.errorRed
			spellNameLabel.TextColor3 = COLORS.errorRed
			spellNameLabel.Text = "INVALID RECIPE"
			spellTypeLabel.Text = tostring(validationError)
			statPowerHeader.Text = "DAMAGE"
			statPowerVal.Text = "--"
			statFocusVal.Text = "--"
			statRangeVal.Text = "--"
			statTargetsVal.Text = "--"
			statCooldownVal.Text = "--"
			statSlotVal.Text = if activeSlot == "defense" then "Staff 2" else "Staff 1"
			effectsValue.Text = tostring(validationError)
			effectsValue.TextColor3 = COLORS.errorRed
			rebuild3DPreview(nil, activeTheme, false)
		else
			currentValid = true
			resultHero.BackgroundColor3 = activeTheme.cardBg
			resultHeroStroke.Color = activeTheme.accent
			spellNameLabel.TextColor3 = activeTheme.accent
			spellNameLabel.Text = string.upper(compiled.displayName)
			spellTypeLabel.Text = formatSpellType(compiled)
			if compiled.bare then
				statPowerHeader.Text = "DAMAGE"
				statPowerVal.Text = tostring(compiled.bare.damage)
			elseif compiled.targeting == "self" then
				statPowerHeader.Text = "SHIELD"
				statPowerVal.Text = string.format("%d", compiled.shield or 0)
			elseif compiled.targetCount > 1 then
				statPowerHeader.Text = "DAMAGE"
				statPowerVal.Text = string.format("%d x %d (%d)", compiled.damage, compiled.targetCount, compiled.damage * compiled.targetCount)
			else
				statPowerHeader.Text = "DAMAGE"
				statPowerVal.Text = tostring(compiled.damage)
			end
			statFocusVal.Text = tostring(compiled.focusCost)
			statRangeVal.Text = if compiled.bare
				then (if compiled.bare.mode == "throw"
					then string.format("%d studs", Statuses.stoneThrowRange)
					else string.format("%ds / R%g", compiled.bare.offset, compiled.bare.radius))
				elseif compiled.targeting == "self" then "Self"
				else string.format("%d studs", compiled.range)
			statTargetsVal.Text = if compiled.bare
				then (if not compiled.bare.hasEffect
					then "None"
					elseif compiled.bare.mode == "throw" then (if compiled.bare.chain then "Throw + Chain" else "Throw")
					elseif compiled.bare.chain then "Chain"
					elseif compiled.bare.hitsCaster then "Area + Self"
					else "Area")
				else formatTargetsText(compiled)
			statCooldownVal.Text = string.format("%.1fs", compiled.cooldown)
			statSlotVal.Text = if activeSlot == "defense" then "Staff 2" else "Staff 1"
			effectsValue.Text = formatSpecialEffects(compiled)
			effectsValue.TextColor3 = COLORS.textPrimary
			rebuild3DPreview(compiled, activeTheme, true)
		end

		local isOnlySplit = not hasDeliverySelected
			and not hasElementSelected
			and #selectedAugments == 1
			and selectedAugments[1] == "mod_split"

		if compiled and compiled.bare and compiled.bare.hitsCaster then
			bareWarningBanner.Visible = true
			bareWarningBanner.Text = "⚠ Это заклинание заденет вас"
			bareWarningBanner.BackgroundColor3 = COLORS.errorBg
			bareWarningBanner.TextColor3 = COLORS.errorRed
			bareWarningStroke.Color = COLORS.errorRed
		elseif isOnlySplit then
			bareWarningBanner.Visible = true
			bareWarningBanner.Text = "⚠ Ничего не произойдёт"
			bareWarningBanner.BackgroundColor3 = COLORS.warningBg
			bareWarningBanner.TextColor3 = COLORS.warningText
			bareWarningStroke.Color = COLORS.warningStroke
		else
			bareWarningBanner.Visible = false
		end

		-- Unsaved state + action buttons
		local saved = getSavedSlotRecipe(profile, activeSlot)
		local isSlotLocked = activeSlot == "defense" and not devUnlockAll and playerLevel < 5
		local hasChanges = profile ~= nil and not recipesEqual(draftRecipe, saved)
		local showUnsavedWarning = hasChanges and not (saved == nil and isSlotLocked)

		hasUnsavedState = showUnsavedWarning
		unsavedBanner.Visible = showUnsavedWarning
		if showUnsavedWarning then
			unsavedBanner.Text = if saved == nil
				then "⚠ Unsaved Changes — Save Recipe to activate"
				else "⚠ Unsaved Changes — Save Recipe to apply"
		end

		local canSave = currentValid and hasAnySelected and profile ~= nil and hasChanges
		canSaveState = canSave
		saveButton.Active = canSave
		saveButton.AutoButtonColor = canSave
		saveButton.Text = if showUnsavedWarning and currentValid then "Save Recipe *" else "Save Recipe"
		saveButton.BackgroundColor3 = if canSave then COLORS.saveBtn else COLORS.disabledBtn
		saveButton.TextColor3 = if canSave then Color3.fromRGB(255, 255, 255) else COLORS.textMuted

		local canCast = profile ~= nil and saved ~= nil and not hasChanges and not isSlotLocked
		canCastState = canCast
		castButton.Active = canCast
		castButton.AutoButtonColor = canCast
		castButton.BackgroundColor3 = if canCast then activeTheme.accentSoft else COLORS.disabledBtn
		castButton.TextColor3 = if canCast then Color3.fromRGB(255, 255, 255) else COLORS.textMuted
		if isSlotLocked then
			castButton.Text = "Locked (Lv 5)"
		elseif saved == nil then
			castButton.Text = "Save First"
		elseif hasChanges then
			castButton.Text = "Save to Cast"
		else
			local savedCompiled = SpellCompiler.Compile(saved, {
				playerLevel = playerLevel,
				mastery = CharacterData.GetMasteryBook(profile),
				ignoreProgression = devUnlockAll,
			})
			if savedCompiled.ok and savedCompiled.spell then
				castButton.Text = "Cast Test: " .. savedCompiled.spell.displayName
			else
				castButton.Text = "Cast Test"
			end
		end
	end

	local function loadSlotIntoDraft(slot: SpellSlotId)
		activeSlot = slot
		draftDirty = false
		local saved = getSavedSlotRecipe(latestProfile, slot)
		draftRecipe = if saved then copyRecipe(saved) else defaultRecipeForSlot(slot)
		setStatus("Ready to forge spells", COLORS.textMuted)
		refreshAll()
	end

	local function applyOpenState(open: boolean)
		isOpenState = open
		backdrop.Visible = open
		modal.Visible = open
		if open then
			UiTheme.pop(modal)
		end
		if open then
			previewCycleStart = os.clock()
			if not previewRenderConn then
				previewRenderConn = RunService.RenderStepped:Connect(step3DPreview)
			end
		elseif previewRenderConn then
			previewRenderConn:Disconnect()
			previewRenderConn = nil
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

	primaryTab.MouseButton1Click:Connect(function()
		loadSlotIntoDraft("primary")
	end)

	defenseTab.MouseButton1Click:Connect(function()
		loadSlotIntoDraft("defense")
	end)

	saveButton.MouseButton1Click:Connect(function()
		if not canSaveState or not currentValid then
			return
		end
		local payload = copyRecipe(draftRecipe)
		setStatus("Forging recipe...", COLORS.textMuted)
		task.spawn(function()
			local ok, result = pcall(function(): ActionResult
				return requestSetRecipe:InvokeServer(activeSlot, payload)
			end)
			if not ok then
				setStatus("Save call failed", COLORS.errorRed)
				return
			end
			if result.ok then
				draftDirty = false
				local compiledCheck = SpellCompiler.Compile(payload, {
					playerLevel = if latestProfile then latestProfile.level else 1,
					mastery = CharacterData.GetMasteryBook(latestProfile),
					ignoreProgression = ModuleRegistry.IsDevUnlockAll(),
				})
				local spellTitle = if compiledCheck.ok and compiledCheck.spell
					then compiledCheck.spell.displayName
					else "Spell"
				setStatus("Saved! " .. spellTitle .. " is now active.", COLORS.validGreen)
			else
				setStatus("Save error: " .. tostring(result.error), COLORS.errorRed)
			end
			refreshAll()
		end)
	end)

	castButton.MouseButton1Click:Connect(function()
		if not canCastState then
			if hasUnsavedState then
				setStatus("Save changes before casting", COLORS.warningText)
			end
			return
		end
		task.spawn(function()
			local ok, result = pcall(function(): ActionResult
				return requestCast:InvokeServer(activeSlot)
			end)
			if not ok then
				setStatus("Cast call failed", COLORS.errorRed)
				return
			end
			if result.ok then
				setStatus("Cast succeeded!", COLORS.validGreen)
			else
				setStatus("Cast error: " .. tostring(result.error), COLORS.errorRed)
			end
		end)
	end)

	snapshotRemote.OnClientEvent:Connect(function(profile: Profile)
		local firstLoad = latestProfile == nil
		latestProfile = profile
		if firstLoad or not draftDirty then
			local saved = getSavedSlotRecipe(profile, activeSlot)
			draftRecipe = if saved then copyRecipe(saved) else defaultRecipeForSlot(activeSlot)
			draftDirty = false
		end
		refreshAll()
	end)

	refreshAll()
end

return SpellBuilderController
