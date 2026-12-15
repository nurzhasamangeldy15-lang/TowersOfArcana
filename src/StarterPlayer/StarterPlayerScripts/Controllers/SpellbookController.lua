--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local sharedFolder = ReplicatedStorage:WaitForChild("Shared")
sharedFolder:WaitForChild("Types")

local Types = require(ReplicatedStorage.Shared.Types)
local ModuleDefinition = require(sharedFolder:WaitForChild("ModuleDefinition") :: ModuleScript)
local ModuleRegistry = require(sharedFolder:WaitForChild("ModuleRegistry") :: ModuleScript)

type ModuleBucketKey = ModuleDefinition.ModuleBucketKey
type ModuleDefEntry = ModuleRegistry.ModuleDefEntry
type Profile = Types.Profile

local MODULE_ACCENTS: { [string]: Color3 } = {
	projectile = Color3.fromRGB(238, 174, 88),
	beam = Color3.fromRGB(246, 128, 72),
	ward = Color3.fromRGB(118, 206, 152),
	ember = Color3.fromRGB(255, 110, 44),
	stone = Color3.fromRGB(214, 152, 74),
	wind = Color3.fromRGB(78, 214, 255),
	explosion = Color3.fromRGB(255, 134, 72),
	split = Color3.fromRGB(244, 198, 92),
	chain = Color3.fromRGB(122, 224, 255),
}

local SECTIONS: { { bucket: ModuleBucketKey, title: string, subtitle: string } } = {
	{
		bucket = "deliveries",
		title = "DELIVERIES",
		subtitle = "Core spell forms that define how magic casts and targets enemies.",
	},
	{
		bucket = "elements",
		title = "ELEMENTS",
		subtitle = "Elemental affinities that shape damage, range, and elemental behavior.",
	},
	{
		bucket = "augments",
		title = "AUGMENTS",
		subtitle = "Modifiers that alter targeting, AoE explosions, chains, and multi-shot bursts.",
	},
}

local UiTheme = require(script.Parent.UiTheme)

local COLORS = {
	backdrop = Color3.fromRGB(8, 6, 14),
	modalBg = Color3.fromRGB(22, 18, 32),
	modalStroke = Color3.fromRGB(204, 164, 92),
	headerBg = Color3.fromRGB(48, 37, 62),
	sectionBg = Color3.fromRGB(30, 25, 43),
	cardBg = Color3.fromRGB(38, 32, 54),
	lockedCardBg = Color3.fromRGB(26, 22, 36),
	titleText = Color3.fromRGB(252, 228, 160),
	textPrimary = Color3.fromRGB(240, 238, 244),
	textSecondary = Color3.fromRGB(204, 196, 216),
	textMuted = Color3.fromRGB(152, 144, 168),
	unlockedBg = Color3.fromRGB(32, 68, 46),
	unlockedText = Color3.fromRGB(134, 234, 160),
	ownedPendingBg = Color3.fromRGB(48, 46, 62),
	ownedPendingText = Color3.fromRGB(204, 200, 218),
	ownedPendingBorder = Color3.fromRGB(108, 104, 126),
	ownedPendingStrip = Color3.fromRGB(140, 136, 158),
	lockedBg = Color3.fromRGB(52, 34, 38),
	lockedText = Color3.fromRGB(224, 138, 132),
	devBadgeBg = Color3.fromRGB(56, 44, 88),
	devBadgeText = Color3.fromRGB(204, 178, 255),
	closeBtn = Color3.fromRGB(116, 46, 50),
	scrollBar = Color3.fromRGB(168, 134, 84),
}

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

local function addStroke(instance: GuiObject, color: Color3, thickness: number, transparency: number?)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency or 0
	stroke.Parent = instance
end

local function clearChildren(container: Instance)
	for _, child in container:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") and not child:IsA("UIGridLayout") then
			child:Destroy()
		end
	end
end

function SpellbookController.Start(remotes: Folder)
	local snapshotRemote = remotes:WaitForChild("ProfileSnapshot") :: RemoteEvent

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "SpellbookGui"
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
	modal.Size = UDim2.fromOffset(720, 560)
	modal.BackgroundColor3 = COLORS.modalBg
	modal.BackgroundTransparency = 0.04
	modal.BorderSizePixel = 0
	modal.Visible = false
	modal.ZIndex = 2
	modal.Parent = screenGui
	addCorner(modal, 10)
	addStroke(modal, COLORS.modalStroke, 1.5, 0.1)
	UiTheme.skin(modal, 12, 0.1)
	UiTheme.cornerDiamonds(modal, 9, UiTheme.C.gold)

	local function updateResponsiveSize()
		local camera = workspace.CurrentCamera
		local viewportX = if camera then camera.ViewportSize.X else 1920
		local viewportY = if camera then camera.ViewportSize.Y else 1080
		local width = math.clamp(viewportX - 24, 300, 740)
		local height = math.clamp(viewportY - 24, 320, 580)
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

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 10)
	pad.PaddingBottom = UDim.new(0, 10)
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 12)
	pad.Parent = modal

	-- Header
	local header = Instance.new("Frame")
	header.Size = UDim2.new(1, 0, 0, 38)
	header.BackgroundColor3 = COLORS.headerBg
	header.BackgroundTransparency = 0.1
	header.BorderSizePixel = 0
	header.Parent = modal
	addCorner(header, 7)
	addStroke(header, Color3.fromRGB(92, 68, 50), 1, 0.35)

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(0.36, -12, 1, 0)
	titleLabel.Position = UDim2.fromOffset(12, 0)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = UiTheme.TITLE_FONT
	titleLabel.TextSize = 20
	titleLabel.TextColor3 = COLORS.titleText
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.Text = "SPELLBOOK"
	titleLabel.Parent = header
	UiTheme.goldText(titleLabel)

	local progressLabel = Instance.new("TextLabel")
	progressLabel.Size = UDim2.new(0.64, -46, 1, 0)
	progressLabel.Position = UDim2.new(0.36, 0, 0, 0)
	progressLabel.BackgroundTransparency = 1
	progressLabel.Font = Enum.Font.GothamBold
	progressLabel.TextSize = 12
	progressLabel.TextTruncate = Enum.TextTruncate.AtEnd
	progressLabel.TextColor3 = COLORS.textSecondary
	progressLabel.TextXAlignment = Enum.TextXAlignment.Right
	progressLabel.Text = "Owned: 0 / 0"
	progressLabel.Parent = header

	local closeButton = Instance.new("TextButton")
	closeButton.Size = UDim2.fromOffset(28, 26)
	closeButton.Position = UDim2.new(1, -34, 0.5, -13)
	closeButton.BackgroundColor3 = COLORS.closeBtn
	closeButton.BorderSizePixel = 0
	closeButton.Font = Enum.Font.GothamBold
	closeButton.TextSize = 13
	closeButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	closeButton.Text = "✕"
	closeButton.Parent = header
	addCorner(closeButton, 6)

	-- Scrollable section body
	local bodyScroll = Instance.new("ScrollingFrame")
	bodyScroll.Size = UDim2.new(1, 0, 1, -84)
	bodyScroll.Position = UDim2.fromOffset(0, 46)
	bodyScroll.CanvasSize = UDim2.fromOffset(0, 0)
	bodyScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	bodyScroll.ScrollingDirection = Enum.ScrollingDirection.Y
	bodyScroll.ScrollBarThickness = 4
	bodyScroll.ScrollBarImageColor3 = COLORS.scrollBar
	bodyScroll.BackgroundTransparency = 1
	bodyScroll.BorderSizePixel = 0
	bodyScroll.Parent = modal

	local bodyPad = Instance.new("UIPadding")
	bodyPad.PaddingTop = UDim.new(0, 2)
	bodyPad.PaddingBottom = UDim.new(0, 4)
	bodyPad.PaddingRight = UDim.new(0, 6)
	bodyPad.Parent = bodyScroll

	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Padding = UDim.new(0, 12)
	bodyLayout.Parent = bodyScroll

	local footerLabel = Instance.new("TextLabel")
	footerLabel.Size = UDim2.new(1, 0, 0, 30)
	footerLabel.Position = UDim2.new(0, 0, 1, -30)
	footerLabel.BackgroundColor3 = COLORS.cardBg
	footerLabel.BackgroundTransparency = 0.2
	footerLabel.BorderSizePixel = 0
	footerLabel.Font = Enum.Font.Gotham
	footerLabel.TextSize = 12
	footerLabel.TextWrapped = true
	footerLabel.TextColor3 = COLORS.textMuted
	footerLabel.Text = "Permanent character unlocks. Collect modules across Towers to expand your Spell Builder."
	footerLabel.Parent = modal
	addCorner(footerLabel, 5)

	local latestProfile: Profile? = nil

	type CardState = "usable" | "ownedPending" | "locked"

	local function createModuleCard(
		def: ModuleDefEntry,
		layoutOrder: number,
		state: CardState,
		isOwned: boolean,
		displayHint: string?,
		parent: Instance
	)
		local accent = MODULE_ACCENTS[def.id] or COLORS.titleText
		local isUsable = state == "usable"
		local isOwnedPending = state == "ownedPending"

		local card = Instance.new("Frame")
		card.Name = "Module_" .. def.id
		card.Size = UDim2.new(1, 0, 0, 0)
		card.AutomaticSize = Enum.AutomaticSize.Y
		card.BackgroundColor3 = if state == "locked" then COLORS.lockedCardBg else COLORS.cardBg
		card.BackgroundTransparency = if state == "locked" then 0.16 else 0.06
		card.BorderSizePixel = 0
		card.LayoutOrder = layoutOrder
		card.Parent = parent
		addCorner(card, 7)

		local strokeColor = if isUsable
			then accent
			elseif isOwnedPending then COLORS.ownedPendingBorder
			else Color3.fromRGB(72, 66, 86)
		addStroke(
			card,
			strokeColor,
			if isUsable then 1.25 else 1,
			if isUsable then 0.25 else 0.45
		)

		local accentStrip = Instance.new("Frame")
		accentStrip.Size = UDim2.new(0, 4, 1, 0)
		accentStrip.BackgroundColor3 = if isUsable
			then accent
			elseif isOwnedPending then COLORS.ownedPendingStrip
			else COLORS.textMuted
		accentStrip.BackgroundTransparency = if state == "locked" then 0.45 else 0
		accentStrip.BorderSizePixel = 0
		accentStrip.Parent = card
		addCorner(accentStrip, 3)

		local cardContent = Instance.new("Frame")
		cardContent.Size = UDim2.new(1, -4, 0, 0)
		cardContent.Position = UDim2.fromOffset(4, 0)
		cardContent.AutomaticSize = Enum.AutomaticSize.Y
		cardContent.BackgroundTransparency = 1
		cardContent.Parent = card

		local cardPad = Instance.new("UIPadding")
		cardPad.PaddingTop = UDim.new(0, 8)
		cardPad.PaddingBottom = UDim.new(0, 8)
		cardPad.PaddingLeft = UDim.new(0, 10)
		cardPad.PaddingRight = UDim.new(0, 10)
		cardPad.Parent = cardContent

		local cardLayout = Instance.new("UIListLayout")
		cardLayout.SortOrder = Enum.SortOrder.LayoutOrder
		cardLayout.Padding = UDim.new(0, 4)
		cardLayout.Parent = cardContent

		local topRow = Instance.new("Frame")
		topRow.Size = UDim2.new(1, 0, 0, 0)
		topRow.AutomaticSize = Enum.AutomaticSize.Y
		topRow.BackgroundTransparency = 1
		topRow.LayoutOrder = 1
		topRow.Parent = cardContent

		local nameLabel = Instance.new("TextLabel")
		nameLabel.Size = UDim2.new(1, -162, 0, 22)
		nameLabel.AutomaticSize = Enum.AutomaticSize.Y
		nameLabel.BackgroundTransparency = 1
		nameLabel.Font = Enum.Font.GothamBold
		nameLabel.TextSize = 14
		nameLabel.TextWrapped = true
		nameLabel.TextColor3 = if state == "locked" then COLORS.textSecondary else COLORS.textPrimary
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.TextYAlignment = Enum.TextYAlignment.Center
		nameLabel.Text = def.name
		nameLabel.Parent = topRow

		local badgeText = if isUsable
			then (if isOwned then "✓ UNLOCKED" else "✓ UNLOCKED (DEV)")
			elseif isOwnedPending then string.format("OWNED · LV %d", def.requiredLevel or 1)
			else "🔒 LOCKED"
		local badgeBg = if isUsable
			then (if isOwned then COLORS.unlockedBg else COLORS.devBadgeBg)
			elseif isOwnedPending then COLORS.ownedPendingBg
			else COLORS.lockedBg
		local badgeTextColor = if isUsable
			then (if isOwned then COLORS.unlockedText else COLORS.devBadgeText)
			elseif isOwnedPending then COLORS.ownedPendingText
			else COLORS.lockedText

		local statusBadge = Instance.new("TextLabel")
		statusBadge.Size = UDim2.fromOffset(0, 22)
		statusBadge.AutomaticSize = Enum.AutomaticSize.X
		statusBadge.AnchorPoint = Vector2.new(1, 0)
		statusBadge.Position = UDim2.new(1, 0, 0, 0)
		statusBadge.BackgroundColor3 = badgeBg
		statusBadge.BorderSizePixel = 0
		statusBadge.Font = Enum.Font.GothamBold
		statusBadge.TextSize = 12
		statusBadge.TextColor3 = badgeTextColor
		statusBadge.Text = badgeText
		statusBadge.Parent = topRow
		addCorner(statusBadge, 4)

		local badgePad = Instance.new("UIPadding")
		badgePad.PaddingLeft = UDim.new(0, 8)
		badgePad.PaddingRight = UDim.new(0, 8)
		badgePad.Parent = statusBadge

		local descLabel = Instance.new("TextLabel")
		descLabel.Size = UDim2.new(1, 0, 0, 0)
		descLabel.AutomaticSize = Enum.AutomaticSize.Y
		descLabel.BackgroundTransparency = 1
		descLabel.Font = Enum.Font.Gotham
		descLabel.TextSize = 12
		descLabel.TextWrapped = true
		descLabel.TextColor3 = if state == "locked" then COLORS.textMuted else COLORS.textSecondary
		descLabel.TextXAlignment = Enum.TextXAlignment.Left
		descLabel.TextYAlignment = Enum.TextYAlignment.Top
		descLabel.Text = def.description
		descLabel.LayoutOrder = 2
		descLabel.Parent = cardContent

		local hintText: string? = nil
		local hintColor = COLORS.titleText
		if isOwnedPending then
			hintText = string.format("Reaches full power at level %d", def.requiredLevel or 1)
			hintColor = COLORS.ownedPendingText
		elseif state == "locked" and displayHint then
			hintText = "Unlock: " .. displayHint
			hintColor = COLORS.titleText
		end

		if hintText then
			local reqLabel = Instance.new("TextLabel")
			reqLabel.Size = UDim2.new(1, 0, 0, 0)
			reqLabel.AutomaticSize = Enum.AutomaticSize.Y
			reqLabel.BackgroundTransparency = 1
			reqLabel.Font = Enum.Font.GothamBold
			reqLabel.TextSize = 12
			reqLabel.TextWrapped = true
			reqLabel.TextColor3 = hintColor
			reqLabel.TextXAlignment = Enum.TextXAlignment.Left
			reqLabel.Text = hintText
			reqLabel.LayoutOrder = 3
			reqLabel.Parent = cardContent
		end
	end

	local function refreshAll()
		local profile = latestProfile
		local devAll = ModuleRegistry.IsDevUnlockAll()
		local unlockedCount, _ = ModuleRegistry.CountUnlocked(profile)
		local ownedCount = 0
		local visibleTotal = 0

		for _, def in ModuleRegistry.GetAll() do
			local isOwned = ModuleRegistry.IsUnlockedInProfile(profile, def.id, true)
			local isUnlocked = ModuleRegistry.IsUnlockedInProfile(profile, def.id)
			local displayHint = ModuleRegistry.GetDisplayHint(def)
			if isOwned then
				ownedCount += 1
			end
			if isOwned or isUnlocked or displayHint ~= nil then
				visibleTotal += 1
			end
		end

		if devAll then
			progressLabel.Text = string.format("Owned: %d / %d  (Dev: %d / %d)", ownedCount, visibleTotal, unlockedCount, visibleTotal)
			footerLabel.Text = "Developer Override Active: All modules accessible in Spell Builder for testing."
			footerLabel.TextColor3 = COLORS.devBadgeText
		else
			progressLabel.Text = string.format("Owned: %d / %d", ownedCount, visibleTotal)
			footerLabel.Text = "Permanent character unlocks. Collect modules across Towers to expand your Spell Builder."
			footerLabel.TextColor3 = COLORS.textMuted
		end

		clearChildren(bodyScroll)

		for sectionIndex, section in SECTIONS do
			local defs = ModuleRegistry.GetByBucket(section.bucket)
			local visibleDefs: { { def: ModuleDefEntry, state: CardState, isOwned: boolean, hint: string? } } = {}
			local sectionOwnedOrActive = 0
			for _, def in defs do
				local isOwned = ModuleRegistry.IsUnlockedInProfile(profile, def.id, true)
				local isUnlocked = ModuleRegistry.IsUnlockedInProfile(profile, def.id)
				local isUsable = ModuleRegistry.IsUsableInProfile(profile, def.id)
				local displayHint = ModuleRegistry.GetDisplayHint(def)

				if not isOwned and not isUnlocked and displayHint == nil then
					continue
				end

				local state: CardState = if isUsable
					then "usable"
					elseif isOwned then "ownedPending"
					else "locked"
				if isOwned or isUnlocked then
					sectionOwnedOrActive += 1
				end
				table.insert(visibleDefs, {
					def = def,
					state = state,
					isOwned = isOwned,
					hint = displayHint,
				})
			end

			if #visibleDefs == 0 then
				continue
			end

			local sectionFrame = Instance.new("Frame")
			sectionFrame.Name = "Section_" .. section.bucket
			sectionFrame.Size = UDim2.new(1, 0, 0, 0)
			sectionFrame.AutomaticSize = Enum.AutomaticSize.Y
			sectionFrame.BackgroundColor3 = COLORS.sectionBg
			sectionFrame.BackgroundTransparency = 0.25
			sectionFrame.BorderSizePixel = 0
			sectionFrame.LayoutOrder = sectionIndex
			sectionFrame.Parent = bodyScroll
			addCorner(sectionFrame, 8)
			addStroke(sectionFrame, Color3.fromRGB(76, 62, 54), 1, 0.45)

			local sectionPad = Instance.new("UIPadding")
			sectionPad.PaddingTop = UDim.new(0, 8)
			sectionPad.PaddingBottom = UDim.new(0, 10)
			sectionPad.PaddingLeft = UDim.new(0, 10)
			sectionPad.PaddingRight = UDim.new(0, 10)
			sectionPad.Parent = sectionFrame

			local sectionLayout = Instance.new("UIListLayout")
			sectionLayout.SortOrder = Enum.SortOrder.LayoutOrder
			sectionLayout.Padding = UDim.new(0, 6)
			sectionLayout.Parent = sectionFrame

			local sectionHeader = Instance.new("Frame")
			sectionHeader.Size = UDim2.new(1, 0, 0, 22)
			sectionHeader.BackgroundTransparency = 1
			sectionHeader.LayoutOrder = 1
			sectionHeader.Parent = sectionFrame

			local sectionTitle = Instance.new("TextLabel")
			sectionTitle.Size = UDim2.new(0.7, 0, 1, 0)
			sectionTitle.BackgroundTransparency = 1
			sectionTitle.Font = Enum.Font.GothamBold
			sectionTitle.TextSize = 13
			sectionTitle.TextColor3 = COLORS.titleText
			sectionTitle.TextXAlignment = Enum.TextXAlignment.Left
			sectionTitle.Text = section.title
			sectionTitle.Parent = sectionHeader

			local sectionCount = Instance.new("TextLabel")
			sectionCount.Size = UDim2.new(0.3, 0, 1, 0)
			sectionCount.Position = UDim2.new(0.7, 0, 0, 0)
			sectionCount.BackgroundTransparency = 1
			sectionCount.Font = Enum.Font.GothamBold
			sectionCount.TextSize = 12
			sectionCount.TextColor3 = COLORS.textMuted
			sectionCount.TextXAlignment = Enum.TextXAlignment.Right
			sectionCount.Text = string.format("%d / %d", sectionOwnedOrActive, #visibleDefs)
			sectionCount.Parent = sectionHeader

			local sectionSub = Instance.new("TextLabel")
			sectionSub.Size = UDim2.new(1, 0, 0, 0)
			sectionSub.AutomaticSize = Enum.AutomaticSize.Y
			sectionSub.BackgroundTransparency = 1
			sectionSub.Font = Enum.Font.Gotham
			sectionSub.TextSize = 12
			sectionSub.TextWrapped = true
			sectionSub.TextColor3 = COLORS.textMuted
			sectionSub.TextXAlignment = Enum.TextXAlignment.Left
			sectionSub.Text = section.subtitle
			sectionSub.LayoutOrder = 2
			sectionSub.Parent = sectionFrame

			for itemIndex, entry in visibleDefs do
				createModuleCard(entry.def, 2 + itemIndex, entry.state, entry.isOwned, entry.hint, sectionFrame)
			end
		end
	end

	local function applyOpenState(open: boolean)
		isOpenState = open
		backdrop.Visible = open
		modal.Visible = open
		if open then
			UiTheme.pop(modal)
		end
		if open then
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
		refreshAll()
	end)

	refreshAll()
end

return SpellbookController
