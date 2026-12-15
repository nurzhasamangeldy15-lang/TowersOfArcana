--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local sharedFolder = ReplicatedStorage:WaitForChild("Shared")
sharedFolder:WaitForChild("Types")
local configFolder = sharedFolder:WaitForChild("Config")

local Types = require(ReplicatedStorage.Shared.Types)
local CharacterData = require(sharedFolder:WaitForChild("CharacterData") :: ModuleScript)
local Mastery = require(configFolder:WaitForChild("Mastery") :: ModuleScript)

type ActionResult = Types.ActionResult
type MasteryCategoryId = Types.MasteryCategoryId
type Profile = Types.Profile

local CATEGORY_ACCENTS: { [MasteryCategoryId]: Color3 } = {
	projectile = Color3.fromRGB(238, 174, 88),
	beam = Color3.fromRGB(246, 128, 72),
	ward = Color3.fromRGB(118, 206, 152),
	ember = Color3.fromRGB(255, 108, 40),
	wind = Color3.fromRGB(78, 214, 255),
}

local UiTheme = require(script.Parent.UiTheme)

local COLORS = {
	backdrop = Color3.fromRGB(8, 6, 14),
	modalBg = Color3.fromRGB(22, 18, 32),
	modalStroke = Color3.fromRGB(204, 164, 92),
	headerBg = Color3.fromRGB(48, 37, 62),
	cardBg = Color3.fromRGB(38, 32, 54),
	trackBg = Color3.fromRGB(16, 13, 24),
	titleText = Color3.fromRGB(252, 228, 160),
	textPrimary = Color3.fromRGB(240, 238, 244),
	textSecondary = Color3.fromRGB(204, 196, 216),
	textMuted = Color3.fromRGB(152, 144, 168),
	validGreen = Color3.fromRGB(128, 228, 152),
	errorRed = Color3.fromRGB(246, 108, 108),
	unlockBtn = Color3.fromRGB(50, 146, 96),
	maxBadge = Color3.fromRGB(168, 132, 54),
	disabledBtn = Color3.fromRGB(42, 38, 54),
	closeBtn = Color3.fromRGB(116, 46, 50),
	scrollBar = Color3.fromRGB(168, 134, 84),
}

local MasteryController = {}

local visibilityCallbacks: { (boolean) -> () } = {}
local setOpenImpl: ((boolean) -> ())? = nil
local isOpenState = false

function MasteryController.IsOpen(): boolean
	return isOpenState
end

function MasteryController.SetOpen(open: boolean)
	if setOpenImpl then
		setOpenImpl(open)
	end
end

function MasteryController.Toggle()
	MasteryController.SetOpen(not isOpenState)
end

function MasteryController.OnVisibilityChanged(callback: (boolean) -> ())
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
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

local function formatShardPool(profile: Profile?): string
	if not profile or not profile.shards then
		return "Shards: --"
	end
	local total = Mastery.GetTotalShards(profile.shards)
	local ember = profile.shards.ember or 0
	local gale = profile.shards.gale or 0
	if gale > 0 then
		return string.format("Shards: %d Total (Ember %d • Wind %d)", total, ember, gale)
	end
	return string.format("Shards: %d Available", total)
end

function MasteryController.Start(remotes: Folder)
	local snapshotRemote = remotes:WaitForChild("ProfileSnapshot") :: RemoteEvent
	local requestRankUp = remotes:WaitForChild("RequestMasteryRankUp") :: RemoteFunction

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "MasteryGui"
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
	modal.Size = UDim2.fromOffset(660, 520)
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
		local width = math.clamp(viewportX - 64, 520, 680)
		local height = math.clamp(viewportY - 64, 400, 540)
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
	header.Size = UDim2.new(1, 0, 0, 34)
	header.BackgroundColor3 = COLORS.headerBg
	header.BackgroundTransparency = 0.1
	header.BorderSizePixel = 0
	header.Parent = modal
	addCorner(header, 7)
	addStroke(header, Color3.fromRGB(92, 68, 50), 1, 0.35)

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(0.45, -12, 1, 0)
	titleLabel.Position = UDim2.fromOffset(12, 0)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = UiTheme.TITLE_FONT
	titleLabel.TextSize = 19
	titleLabel.TextColor3 = COLORS.titleText
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.Text = "SPELL MASTERY"
	titleLabel.Parent = header
	UiTheme.goldText(titleLabel)

	local shardsLabel = Instance.new("TextLabel")
	shardsLabel.Size = UDim2.new(0.55, -44, 1, 0)
	shardsLabel.Position = UDim2.new(0.45, 0, 0, 0)
	shardsLabel.BackgroundTransparency = 1
	shardsLabel.Font = Enum.Font.GothamBold
	shardsLabel.TextSize = 11
	shardsLabel.TextColor3 = COLORS.textSecondary
	shardsLabel.TextXAlignment = Enum.TextXAlignment.Right
	shardsLabel.Text = "Shards: --"
	shardsLabel.Parent = header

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

	-- Scrollable category list
	local listScroll = Instance.new("ScrollingFrame")
	listScroll.Size = UDim2.new(1, 0, 1, -72)
	listScroll.Position = UDim2.fromOffset(0, 42)
	listScroll.CanvasSize = UDim2.fromOffset(0, 0)
	listScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	listScroll.ScrollingDirection = Enum.ScrollingDirection.Y
	listScroll.ScrollBarThickness = 4
	listScroll.ScrollBarImageColor3 = COLORS.scrollBar
	listScroll.BackgroundTransparency = 1
	listScroll.BorderSizePixel = 0
	listScroll.Parent = modal

	local listPad = Instance.new("UIPadding")
	listPad.PaddingTop = UDim.new(0, 2)
	listPad.PaddingBottom = UDim.new(0, 2)
	listPad.PaddingRight = UDim.new(0, 6)
	listPad.Parent = listScroll

	local listLayout = Instance.new("UIListLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 8)
	listLayout.Parent = listScroll

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Size = UDim2.new(1, 0, 0, 22)
	statusLabel.Position = UDim2.new(0, 0, 1, -22)
	statusLabel.BackgroundColor3 = COLORS.cardBg
	statusLabel.BackgroundTransparency = 0.2
	statusLabel.BorderSizePixel = 0
	statusLabel.Font = Enum.Font.GothamBold
	statusLabel.TextSize = 11
	statusLabel.TextColor3 = COLORS.textMuted
	statusLabel.Text = "Cast spells in combat to earn Mastery XP"
	statusLabel.Parent = modal
	addCorner(statusLabel, 5)

	local latestProfile: Profile? = nil
	local busy = false

	local function setStatus(text: string, color: Color3?)
		statusLabel.Text = text
		statusLabel.TextColor3 = color or COLORS.textMuted
	end

	local function refreshAll()
		local profile = latestProfile
		shardsLabel.Text = formatShardPool(profile)
		clearChildren(listScroll)

		local totalShards = Mastery.GetTotalShards(if profile then profile.shards else nil)
		local masteryBook = CharacterData.GetMasteryBook(profile) or Mastery.CreateDefaultBook()

		for index, categoryId in Mastery.Order do
			local def = Mastery.Categories[categoryId]
			local record = masteryBook[categoryId] or { xp = 0, rank = 0 }
			local accent = CATEGORY_ACCENTS[categoryId] or COLORS.titleText
			local nextReq = Mastery.GetNextRequirement(record.rank)
			local currentBonus = Mastery.GetRankBonus(categoryId, record.rank)
			local nextBonus = if nextReq then Mastery.GetRankBonus(categoryId, nextReq.rank) else nil

			local card = Instance.new("Frame")
			card.Size = UDim2.new(1, 0, 0, 88)
			card.BackgroundColor3 = COLORS.cardBg
			card.BackgroundTransparency = 0.08
			card.BorderSizePixel = 0
			card.LayoutOrder = index
			card.Parent = listScroll
			addCorner(card, 7)
			addStroke(card, accent, if record.rank > 0 then 1.25 else 1, if record.rank > 0 then 0.25 else 0.65)

			local leftStrip = Instance.new("Frame")
			leftStrip.Size = UDim2.new(0, 4, 1, 0)
			leftStrip.BackgroundColor3 = accent
			leftStrip.BorderSizePixel = 0
			leftStrip.Parent = card
			addCorner(leftStrip, 3)

			local cardPad = Instance.new("UIPadding")
			cardPad.PaddingTop = UDim.new(0, 8)
			cardPad.PaddingBottom = UDim.new(0, 8)
			cardPad.PaddingLeft = UDim.new(0, 14)
			cardPad.PaddingRight = UDim.new(0, 10)
			cardPad.Parent = card

			-- Top row: Category Name + Rank Badge + XP Source
			local nameLabel = Instance.new("TextLabel")
			nameLabel.Size = UDim2.new(0.45, 0, 0, 18)
			nameLabel.BackgroundTransparency = 1
			nameLabel.Font = Enum.Font.GothamBold
			nameLabel.TextSize = 14
			nameLabel.TextColor3 = accent
			nameLabel.TextXAlignment = Enum.TextXAlignment.Left
			nameLabel.Text = string.upper(def.name)
			nameLabel.Parent = card

			local rankBadge = Instance.new("TextLabel")
			rankBadge.Size = UDim2.fromOffset(92, 18)
			rankBadge.Position = UDim2.new(0.45, 0, 0, 0)
			rankBadge.BackgroundColor3 = if record.rank >= Mastery.MaxRank
				then COLORS.maxBadge
				else Color3.fromRGB(40, 35, 50)
			rankBadge.BorderSizePixel = 0
			rankBadge.Font = Enum.Font.GothamBold
			rankBadge.TextSize = 10
			rankBadge.TextColor3 = if record.rank > 0 then COLORS.titleText else COLORS.textMuted
			rankBadge.Text = if record.rank >= Mastery.MaxRank
				then string.format("RANK %d / %d MAX", record.rank, Mastery.MaxRank)
				else string.format("RANK %d / %d", record.rank, Mastery.MaxRank)
			rankBadge.Parent = card
			addCorner(rankBadge, 4)

			local sourceLabel = Instance.new("TextLabel")
			sourceLabel.Size = UDim2.new(0.36, 0, 0, 18)
			sourceLabel.Position = UDim2.new(0.64, 0, 0, 0)
			sourceLabel.BackgroundTransparency = 1
			sourceLabel.Font = Enum.Font.Gotham
			sourceLabel.TextSize = 10
			sourceLabel.TextColor3 = COLORS.textMuted
			sourceLabel.TextXAlignment = Enum.TextXAlignment.Right
			sourceLabel.TextTruncate = Enum.TextTruncate.AtEnd
			sourceLabel.Text = def.xpSourcesText
			sourceLabel.Parent = card

			-- Middle row: XP Bar (left) + Upgrade Button (right)
			local xpTrack = Instance.new("Frame")
			xpTrack.Size = UDim2.new(0.64, -8, 0, 18)
			xpTrack.Position = UDim2.fromOffset(0, 24)
			xpTrack.BackgroundColor3 = COLORS.trackBg
			xpTrack.BorderSizePixel = 0
			xpTrack.ClipsDescendants = true
			xpTrack.Parent = card
			addCorner(xpTrack, 5)
			addStroke(xpTrack, Color3.fromRGB(64, 58, 78), 1, 0.5)

			local ratio = if nextReq and nextReq.xpRequired > 0
				then math.clamp(record.xp / nextReq.xpRequired, 0, 1)
				else 1
			local xpFill = Instance.new("Frame")
			xpFill.Size = UDim2.fromScale(ratio, 1)
			xpFill.BackgroundColor3 = accent
			xpFill.BackgroundTransparency = 0.25
			xpFill.BorderSizePixel = 0
			xpFill.ZIndex = 1
			xpFill.Parent = xpTrack
			addCorner(xpFill, 5)

			local xpText = Instance.new("TextLabel")
			xpText.Size = UDim2.fromScale(1, 1)
			xpText.BackgroundTransparency = 1
			xpText.Font = Enum.Font.GothamBold
			xpText.TextSize = 10
			xpText.TextColor3 = COLORS.textPrimary
			xpText.TextXAlignment = Enum.TextXAlignment.Left
			xpText.ZIndex = 2
			xpText.Text = if nextReq
				then string.format("  XP: %d / %d  (Rank %d Req)", record.xp, nextReq.xpRequired, nextReq.rank)
				else string.format("  XP: %d  (MAX RANK)", record.xp)
			xpText.Parent = xpTrack

			local canUpgrade = profile ~= nil
				and not busy
				and nextReq ~= nil
				and record.xp >= nextReq.xpRequired
				and totalShards >= nextReq.shardCost

			local actionBtn = Instance.new("TextButton")
			actionBtn.Size = UDim2.new(0.36, 0, 0, 26)
			actionBtn.Position = UDim2.new(0.64, 0, 0, 24)
			actionBtn.BorderSizePixel = 0
			actionBtn.Font = Enum.Font.GothamBold
			actionBtn.TextSize = 11
			actionBtn.Active = canUpgrade
			actionBtn.AutoButtonColor = canUpgrade
			actionBtn.BackgroundColor3 = if canUpgrade
				then COLORS.unlockBtn
				elseif nextReq == nil then COLORS.maxBadge
				else COLORS.disabledBtn
			actionBtn.TextColor3 = if canUpgrade or nextReq == nil
				then Color3.fromRGB(255, 255, 255)
				else COLORS.textMuted
			if not nextReq then
				actionBtn.Text = "MAX RANK"
			elseif record.xp < nextReq.xpRequired then
				actionBtn.Text = string.format("Need %d XP", nextReq.xpRequired - record.xp)
			elseif totalShards < nextReq.shardCost then
				actionBtn.Text = string.format("Need %d Shards", nextReq.shardCost)
			else
				actionBtn.Text = string.format("Rank %d (%d Shards)", nextReq.rank, nextReq.shardCost)
			end
			actionBtn.Parent = card
			addCorner(actionBtn, 6)

			if canUpgrade and nextReq then
				actionBtn.MouseButton1Click:Connect(function()
					if busy then
						return
					end
					busy = true
					setStatus("Advancing " .. def.name .. " Mastery...", COLORS.textMuted)
					refreshAll()
					task.spawn(function()
						local ok, result = pcall(function(): ActionResult
							return requestRankUp:InvokeServer(categoryId)
						end)
						busy = false
						if not ok then
							setStatus("Rank up call failed", COLORS.errorRed)
						elseif result.ok then
							setStatus(
								string.format("%s Mastery reached Rank %d!", def.name, nextReq.rank),
								COLORS.validGreen
							)
						else
							setStatus("Cannot rank up: " .. tostring(result.error), COLORS.errorRed)
						end
						refreshAll()
					end)
				end)
			end

			-- Bottom row: Active & Next bonuses
			local bonusLabel = Instance.new("TextLabel")
			bonusLabel.Size = UDim2.new(1, 0, 0, 18)
			bonusLabel.Position = UDim2.fromOffset(0, 52)
			bonusLabel.BackgroundTransparency = 1
			bonusLabel.Font = Enum.Font.Gotham
			bonusLabel.TextSize = 11
			bonusLabel.TextXAlignment = Enum.TextXAlignment.Left
			bonusLabel.TextTruncate = Enum.TextTruncate.AtEnd
			if currentBonus and nextBonus and nextReq then
				bonusLabel.TextColor3 = COLORS.textSecondary
				bonusLabel.Text = string.format(
					"Active: %s   |   Next (Rank %d): %s",
					Mastery.FormatBonus(currentBonus),
					nextReq.rank,
					Mastery.FormatBonus(nextBonus)
				)
			elseif currentBonus then
				bonusLabel.TextColor3 = COLORS.validGreen
				bonusLabel.Text = "Active Bonus: " .. Mastery.FormatBonus(currentBonus)
			elseif nextBonus and nextReq then
				bonusLabel.TextColor3 = COLORS.textMuted
				bonusLabel.Text = string.format(
					"Active: None   |   Rank %d Bonus: %s (%d Shards)",
					nextReq.rank,
					Mastery.FormatBonus(nextBonus),
					nextReq.shardCost
				)
			else
				bonusLabel.TextColor3 = COLORS.textMuted
				bonusLabel.Text = "Active: None"
			end
			bonusLabel.Parent = card
		end
	end

	local function applyOpenState(open: boolean)
		isOpenState = open
		backdrop.Visible = open
		modal.Visible = open
		if open then
			UiTheme.pop(modal)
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

return MasteryController
