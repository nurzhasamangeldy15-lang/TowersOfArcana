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

local COLORS = {
	backdrop = Color3.fromRGB(6, 5, 10),
	modalBg = Color3.fromRGB(18, 15, 21),
	modalStroke = Color3.fromRGB(122, 86, 54),
	headerBg = Color3.fromRGB(32, 24, 26),
	sectionBg = Color3.fromRGB(24, 20, 30),
	cardBg = Color3.fromRGB(28, 24, 34),
	lockedCardBg = Color3.fromRGB(22, 19, 27),
	titleText = Color3.fromRGB(250, 204, 140),
	textPrimary = Color3.fromRGB(240, 238, 244),
	textSecondary = Color3.fromRGB(192, 186, 204),
	textMuted = Color3.fromRGB(134, 130, 148),
	unlockedBg = Color3.fromRGB(32, 68, 46),
	unlockedText = Color3.fromRGB(134, 234, 160),
	lockedBg = Color3.fromRGB(52, 34, 38),
	lockedText = Color3.fromRGB(224, 138, 132),
	devBadgeBg = Color3.fromRGB(56, 44, 88),
	devBadgeText = Color3.fromRGB(204, 178, 255),
	closeBtn = Color3.fromRGB(116, 46, 50),
	scrollBar = Color3.fromRGB(124, 96, 72),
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

	local function updateResponsiveSize()
		local camera = workspace.CurrentCamera
		local viewportX = if camera then camera.ViewportSize.X else 1920
		local viewportY = if camera then camera.ViewportSize.Y else 1080
		local width = math.clamp(viewportX - 64, 540, 740)
		local height = math.clamp(viewportY - 64, 420, 580)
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
	titleLabel.Size = UDim2.new(0.4, -12, 1, 0)
	titleLabel.Position = UDim2.fromOffset(12, 0)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextSize = 15
	titleLabel.TextColor3 = COLORS.titleText
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.Text = "SPELLBOOK"
	titleLabel.Parent = header

	local progressLabel = Instance.new("TextLabel")
	progressLabel.Size = UDim2.new(0.6, -46, 1, 0)
	progressLabel.Position = UDim2.new(0.4, 0, 0, 0)
	progressLabel.BackgroundTransparency = 1
	progressLabel.Font = Enum.Font.GothamBold
	progressLabel.TextSize = 12
	progressLabel.TextColor3 = COLORS.textSecondary
	progressLabel.TextXAlignment = Enum.TextXAlignment.Right
	progressLabel.Text = "Unlocked Modules: 0 / 0"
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
	bodyScroll.Size = UDim2.new(1, 0, 1, -76)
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
	footerLabel.Size = UDim2.new(1, 0, 0, 22)
	footerLabel.Position = UDim2.new(0, 0, 1, -22)
	footerLabel.BackgroundColor3 = COLORS.cardBg
	footerLabel.BackgroundTransparency = 0.2
	footerLabel.BorderSizePixel = 0
	footerLabel.Font = Enum.Font.Gotham
	footerLabel.TextSize = 11
	footerLabel.TextColor3 = COLORS.textMuted
	footerLabel.Text = "Permanent character unlocks. Collect modules across Towers to expand your Spell Builder."
	footerLabel.Parent = modal
	addCorner(footerLabel, 5)

	local latestProfile: Profile? = nil

	local function createModuleCard(def: ModuleDefEntry, layoutOrder: number, isUnlocked: boolean, isOwned: boolean, parent: Instance)
		local accent = MODULE_ACCENTS[def.id] or COLORS.titleText

		local card = Instance.new("Frame")
		card.Name = "Module_" .. def.id
		card.Size = UDim2.new(1, 0, 0, if isUnlocked then 66 else 80)
		card.BackgroundColor3 = if isUnlocked then COLORS.cardBg else COLORS.lockedCardBg
		card.BackgroundTransparency = if isUnlocked then 0.06 else 0.16
		card.BorderSizePixel = 0
		card.LayoutOrder = layoutOrder
		card.Parent = parent
		addCorner(card, 7)
		addStroke(
			card,
			if isUnlocked then accent else Color3.fromRGB(72, 66, 86),
			if isUnlocked then 1.25 else 1,
			if isUnlocked then 0.25 else 0.5
		)

		local accentStrip = Instance.new("Frame")
		accentStrip.Size = UDim2.new(0, 4, 1, 0)
		accentStrip.BackgroundColor3 = if isUnlocked then accent else COLORS.textMuted
		accentStrip.BackgroundTransparency = if isUnlocked then 0 else 0.45
		accentStrip.BorderSizePixel = 0
		accentStrip.Parent = card
		addCorner(accentStrip, 3)

		local cardPad = Instance.new("UIPadding")
		cardPad.PaddingTop = UDim.new(0, 8)
		cardPad.PaddingBottom = UDim.new(0, 8)
		cardPad.PaddingLeft = UDim.new(0, 14)
		cardPad.PaddingRight = UDim.new(0, 10)
		cardPad.Parent = card

		local nameLabel = Instance.new("TextLabel")
		nameLabel.Size = UDim2.new(0.68, 0, 0, 20)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Font = Enum.Font.GothamBold
		nameLabel.TextSize = 13
		nameLabel.TextColor3 = if isUnlocked then COLORS.textPrimary else COLORS.textSecondary
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.Text = def.name
		nameLabel.Parent = card

		local statusBadge = Instance.new("TextLabel")
		statusBadge.Size = UDim2.fromOffset(if isUnlocked and not isOwned then 128 else 96, 20)
		statusBadge.AnchorPoint = Vector2.new(1, 0)
		statusBadge.Position = UDim2.new(1, 0, 0, 0)
		statusBadge.BackgroundColor3 = if isUnlocked
			then (if isOwned then COLORS.unlockedBg else COLORS.devBadgeBg)
			else COLORS.lockedBg
		statusBadge.BorderSizePixel = 0
		statusBadge.Font = Enum.Font.GothamBold
		statusBadge.TextSize = 10
		statusBadge.TextColor3 = if isUnlocked
			then (if isOwned then COLORS.unlockedText else COLORS.devBadgeText)
			else COLORS.lockedText
		statusBadge.Text = if isUnlocked
			then (if isOwned then "✓ UNLOCKED" else "✓ UNLOCKED (DEV)")
			else "🔒 LOCKED"
		statusBadge.Parent = card
		addCorner(statusBadge, 4)

		local descLabel = Instance.new("TextLabel")
		descLabel.Size = UDim2.new(1, 0, 0, 26)
		descLabel.Position = UDim2.fromOffset(0, 22)
		descLabel.BackgroundTransparency = 1
		descLabel.Font = Enum.Font.Gotham
		descLabel.TextSize = 11
		descLabel.TextWrapped = true
		descLabel.TextColor3 = if isUnlocked then COLORS.textSecondary else COLORS.textMuted
		descLabel.TextXAlignment = Enum.TextXAlignment.Left
		descLabel.TextYAlignment = Enum.TextYAlignment.Top
		descLabel.Text = def.description
		descLabel.Parent = card

		if not isUnlocked then
			local reqLabel = Instance.new("TextLabel")
			reqLabel.Size = UDim2.new(1, 0, 0, 16)
			reqLabel.Position = UDim2.fromOffset(0, 50)
			reqLabel.BackgroundTransparency = 1
			reqLabel.Font = Enum.Font.GothamBold
			reqLabel.TextSize = 10
			reqLabel.TextColor3 = COLORS.titleText
			reqLabel.TextXAlignment = Enum.TextXAlignment.Left
			reqLabel.Text = "Unlock Requirement: " .. def.requirementText
			reqLabel.Parent = card
		end
	end

	local function refreshAll()
		local profile = latestProfile
		local devAll = ModuleRegistry.IsDevUnlockAll()
		local unlockedCount, totalCount = ModuleRegistry.CountUnlocked(profile)
		local ownedCount, _ = ModuleRegistry.CountUnlocked(profile, true)

		if devAll then
			progressLabel.Text = string.format("Unlocked Modules: %d / %d  (Owned: %d)", unlockedCount, totalCount, ownedCount)
			footerLabel.Text = "Developer Override Active: All modules accessible in Spell Builder for testing."
			footerLabel.TextColor3 = COLORS.devBadgeText
		else
			progressLabel.Text = string.format("Unlocked Modules: %d / %d", unlockedCount, totalCount)
			footerLabel.Text = "Permanent character unlocks. Collect modules across Towers to expand your Spell Builder."
			footerLabel.TextColor3 = COLORS.textMuted
		end

		clearChildren(bodyScroll)

		for sectionIndex, section in SECTIONS do
			local defs = ModuleRegistry.GetByBucket(section.bucket)
			local sectionUnlocked = 0
			for _, def in defs do
				if ModuleRegistry.IsUnlockedInProfile(profile, def.id) then
					sectionUnlocked += 1
				end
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
			sectionTitle.TextSize = 12
			sectionTitle.TextColor3 = COLORS.titleText
			sectionTitle.TextXAlignment = Enum.TextXAlignment.Left
			sectionTitle.Text = section.title
			sectionTitle.Parent = sectionHeader

			local sectionCount = Instance.new("TextLabel")
			sectionCount.Size = UDim2.new(0.3, 0, 1, 0)
			sectionCount.Position = UDim2.new(0.7, 0, 0, 0)
			sectionCount.BackgroundTransparency = 1
			sectionCount.Font = Enum.Font.GothamBold
			sectionCount.TextSize = 11
			sectionCount.TextColor3 = COLORS.textMuted
			sectionCount.TextXAlignment = Enum.TextXAlignment.Right
			sectionCount.Text = string.format("%d / %d", sectionUnlocked, #defs)
			sectionCount.Parent = sectionHeader

			local sectionSub = Instance.new("TextLabel")
			sectionSub.Size = UDim2.new(1, 0, 0, 14)
			sectionSub.BackgroundTransparency = 1
			sectionSub.Font = Enum.Font.Gotham
			sectionSub.TextSize = 10
			sectionSub.TextColor3 = COLORS.textMuted
			sectionSub.TextXAlignment = Enum.TextXAlignment.Left
			sectionSub.Text = section.subtitle
			sectionSub.LayoutOrder = 2
			sectionSub.Parent = sectionFrame

			for itemIndex, def in defs do
				local isUnlocked = ModuleRegistry.IsUnlockedInProfile(profile, def.id)
				local isOwned = ModuleRegistry.IsUnlockedInProfile(profile, def.id, true)
				createModuleCard(def, 2 + itemIndex, isUnlocked, isOwned, sectionFrame)
			end
		end
	end

	local function applyOpenState(open: boolean)
		isOpenState = open
		backdrop.Visible = open
		modal.Visible = open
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
