--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local sharedFolder = ReplicatedStorage:WaitForChild("Shared")
sharedFolder:WaitForChild("Types")
local configFolder = sharedFolder:WaitForChild("Config")

local Types = require(ReplicatedStorage.Shared.Types)
local UiVisibility = require(ReplicatedStorage.Shared.Config.UiVisibility)
local Towers = require(configFolder:WaitForChild("Towers") :: ModuleScript)

type ActionResult = Types.ActionResult
type Profile = Types.Profile
type TowerSnapshot = Types.TowerSnapshot

local TOWER_ID = "cinder_ascent"

local UiTheme = require(script.Parent.UiTheme)

local COLORS = {
	panelBg = Color3.fromRGB(22, 18, 32),
	panelStroke = Color3.fromRGB(204, 164, 92),
	headerBg = Color3.fromRGB(48, 37, 62),
	rowBg = Color3.fromRGB(36, 30, 50),
	titleText = Color3.fromRGB(252, 228, 160),
	textPrimary = Color3.fromRGB(235, 234, 242),
	textMuted = Color3.fromRGB(152, 144, 168),
	rewardText = Color3.fromRGB(145, 232, 155),
	bannerGold = Color3.fromRGB(255, 214, 92),
	bossText = Color3.fromRGB(255, 130, 96),
	enterBtn = Color3.fromRGB(196, 78, 42),
	nextBtn = Color3.fromRGB(46, 108, 204),
	lockedBtn = Color3.fromRGB(46, 44, 58),
	leaveBtn = Color3.fromRGB(82, 84, 96),
}

local TowerController = {
	Latest = nil :: TowerSnapshot?,
}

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

local function makeButton(parent: Instance, text: string, height: number, layoutOrder: number, bgColor: Color3): TextButton
	local button = Instance.new("TextButton")
	button.Size = UDim2.new(1, 0, 0, height)
	button.BackgroundColor3 = bgColor
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.TextSize = 11
	button.TextColor3 = Color3.fromRGB(255, 255, 255)
	button.Text = text
	button.LayoutOrder = layoutOrder
	button.Parent = parent
	addCorner(button, 5)
	return button
end

local function clearChildren(container: Frame)
	for _, child in container:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
end

function TowerController.Start(remotes: Folder)
	local towerStateRemote = remotes:WaitForChild("TowerState") :: RemoteEvent
	local profileSnapshotRemote = remotes:WaitForChild("ProfileSnapshot") :: RemoteEvent
	local requestStart = remotes:WaitForChild("RequestTowerStart") :: RemoteFunction
	local requestLeave = remotes:WaitForChild("RequestTowerLeave") :: RemoteFunction

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "TowerTestGui"
	screenGui.ResetOnSpawn = false
	screenGui.Parent = playerGui

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.Size = UDim2.fromOffset(248, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	-- Stage 5: the left column belongs to the player (HUD, tower panel), the right one to quests.
	panel.Position = UDim2.fromOffset(12, 100)
	panel.BackgroundColor3 = COLORS.panelBg
	panel.BackgroundTransparency = 0.16
	panel.BorderSizePixel = 0
	panel.Parent = screenGui
	local panelScale = Instance.new("UIScale")
	panelScale.Parent = panel
	local function updatePanelScale()
		local camera = Workspace.CurrentCamera
		if camera then
			panelScale.Scale = if camera.ViewportSize.X < 700 then 0.8 else 1
		end
	end
	updatePanelScale()
	if Workspace.CurrentCamera then
		Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updatePanelScale)
	end
	addCorner(panel, 8)
	addStroke(panel, COLORS.panelStroke, 1, 0.2)
	UiTheme.skin(panel, 12, 0.2)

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

	local towerDef = Towers[TOWER_ID]
	local totalFloors = if towerDef then #towerDef.floors else 4

	local titleLabel =
		makeLabel(panel, if towerDef then towerDef.name else "The Cinder Ascent", 22, 1, COLORS.headerBg, COLORS.titleText)
	titleLabel.Font = UiTheme.TITLE_FONT

	local currencyLabel = makeLabel(panel, "Arcana: -- | Shards: --", 20, 2, COLORS.rowBg, COLORS.textPrimary)
	local bestFloorLabel = makeLabel(panel, "Unlocked: Floor 1 / " .. tostring(totalFloors), 20, 3, COLORS.rowBg, COLORS.textMuted)
	local floorLabel = makeLabel(panel, "Status: In Hub", 20, 4, COLORS.rowBg, COLORS.textPrimary)
	local enemiesLabel = makeLabel(panel, "Enemies: --", 20, 5, COLORS.rowBg, COLORS.textMuted)
	enemiesLabel.Visible = false

	local rewardLabel = makeLabel(panel, "", 0, 6, COLORS.rowBg, COLORS.rewardText)
	rewardLabel.AutomaticSize = Enum.AutomaticSize.Y
	rewardLabel.Size = UDim2.new(1, 0, 0, 0)
	rewardLabel.TextWrapped = true
	rewardLabel.TextTruncate = Enum.TextTruncate.None
	rewardLabel.Visible = false

	local rewardPad = Instance.new("UIPadding")
	rewardPad.PaddingTop = UDim.new(0, 3)
	rewardPad.PaddingBottom = UDim.new(0, 3)
	rewardPad.Parent = rewardLabel

	local floorList = Instance.new("Frame")
	floorList.Size = UDim2.new(1, 0, 0, 0)
	floorList.AutomaticSize = Enum.AutomaticSize.Y
	floorList.BackgroundTransparency = 1
	floorList.LayoutOrder = 7
	floorList.Parent = panel

	local floorListLayout = Instance.new("UIListLayout")
	floorListLayout.SortOrder = Enum.SortOrder.LayoutOrder
	floorListLayout.Padding = UDim.new(0, 3)
	floorListLayout.Parent = floorList

	local nextFloorButton = makeButton(panel, "Enter Floor 2", 24, 8, COLORS.nextBtn)
	nextFloorButton.Visible = false

	local leaveButton = makeButton(panel, "Leave Tower", 24, 9, COLORS.leaveBtn)
	leaveButton.Visible = false

	-- Tower Clear Screen (shown after defeating the floor 4 boss)
	local clearScreen = Instance.new("Frame")
	clearScreen.Name = "TowerClearScreen"
	clearScreen.AnchorPoint = Vector2.new(0.5, 0.5)
	clearScreen.Size = UDim2.fromOffset(330, 0)
	clearScreen.AutomaticSize = Enum.AutomaticSize.Y
	clearScreen.Position = UDim2.fromScale(0.5, 0.48)
	clearScreen.BackgroundColor3 = COLORS.panelBg
	clearScreen.BackgroundTransparency = 0.08
	clearScreen.BorderSizePixel = 0
	clearScreen.Visible = false
	clearScreen.Parent = screenGui
	addCorner(clearScreen, 10)
	addStroke(clearScreen, COLORS.bannerGold, 2, 0.1)

	local clearPad = Instance.new("UIPadding")
	clearPad.PaddingTop = UDim.new(0, 12)
	clearPad.PaddingBottom = UDim.new(0, 12)
	clearPad.PaddingLeft = UDim.new(0, 12)
	clearPad.PaddingRight = UDim.new(0, 12)
	clearPad.Parent = clearScreen

	local clearLayout = Instance.new("UIListLayout")
	clearLayout.SortOrder = Enum.SortOrder.LayoutOrder
	clearLayout.Padding = UDim.new(0, 6)
	clearLayout.Parent = clearScreen

	local clearTitle = makeLabel(clearScreen, "TOWER CLEARED!", 28, 1, COLORS.headerBg, COLORS.bannerGold)
	clearTitle.Font = Enum.Font.GothamBold
	clearTitle.TextSize = 16
	clearTitle.TextXAlignment = Enum.TextXAlignment.Center
	clearTitle.Text = "TOWER CLEARED!"

	local clearSubtitle =
		makeLabel(clearScreen, "The Cinder Ascent  |  Cindermote Defeated", 20, 2, COLORS.rowBg, COLORS.titleText)
	clearSubtitle.BackgroundTransparency = 1
	clearSubtitle.Font = Enum.Font.GothamBold
	clearSubtitle.TextXAlignment = Enum.TextXAlignment.Center
	clearSubtitle.Text = "The Cinder Ascent  |  Cindermote Defeated"

	local clearRewardsHeader = makeLabel(clearScreen, "Rewards Earned", 18, 3, COLORS.rowBg, COLORS.textMuted)
	clearRewardsHeader.BackgroundTransparency = 1
	clearRewardsHeader.Font = Enum.Font.GothamBold
	clearRewardsHeader.TextSize = 11
	clearRewardsHeader.Text = "Rewards Earned"

	local clearRewardsList = Instance.new("Frame")
	clearRewardsList.Name = "RewardsList"
	clearRewardsList.Size = UDim2.new(1, 0, 0, 0)
	clearRewardsList.AutomaticSize = Enum.AutomaticSize.Y
	clearRewardsList.BackgroundTransparency = 1
	clearRewardsList.LayoutOrder = 4
	clearRewardsList.Parent = clearScreen

	local clearRewardsLayout = Instance.new("UIListLayout")
	clearRewardsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	clearRewardsLayout.Padding = UDim.new(0, 4)
	clearRewardsLayout.Parent = clearRewardsList

	local returnHubButton = makeButton(clearScreen, "Return to Hub", 30, 5, COLORS.nextBtn)
	returnHubButton.TextSize = 13

	-- Floating floor completion notification banner (below LoadoutController's NotificationArea)
	local banner = Instance.new("Frame")
	banner.Name = "FloorCompleteBanner"
	banner.Size = UDim2.fromOffset(300, 0)
	banner.AutomaticSize = Enum.AutomaticSize.Y
	banner.Position = UDim2.new(0.5, -150, 0, 64)
	banner.BackgroundColor3 = COLORS.panelBg
	banner.BackgroundTransparency = 0.14
	banner.BorderSizePixel = 0
	banner.Visible = false
	banner.Parent = screenGui
	addCorner(banner, 8)
	addStroke(banner, COLORS.bannerGold, 1, 0.25)

	local bannerPad = Instance.new("UIPadding")
	bannerPad.PaddingTop = UDim.new(0, 6)
	bannerPad.PaddingBottom = UDim.new(0, 6)
	bannerPad.PaddingLeft = UDim.new(0, 10)
	bannerPad.PaddingRight = UDim.new(0, 10)
	bannerPad.Parent = banner

	local bannerLayout = Instance.new("UIListLayout")
	bannerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bannerLayout.Padding = UDim.new(0, 2)
	bannerLayout.Parent = banner

	local bannerTitle = makeLabel(banner, "", 18, 1, COLORS.panelBg, COLORS.bannerGold)
	bannerTitle.BackgroundTransparency = 1
	bannerTitle.Font = Enum.Font.GothamBold
	bannerTitle.TextXAlignment = Enum.TextXAlignment.Center

	local bannerDetail = makeLabel(banner, "", 0, 2, COLORS.panelBg, COLORS.rewardText)
	bannerDetail.BackgroundTransparency = 1
	bannerDetail.AutomaticSize = Enum.AutomaticSize.Y
	bannerDetail.Size = UDim2.new(1, 0, 0, 0)
	bannerDetail.TextWrapped = true
	bannerDetail.TextTruncate = Enum.TextTruncate.None
	bannerDetail.TextXAlignment = Enum.TextXAlignment.Center

	local latestProfile: Profile? = nil
	local pendingNextFloorId: string? = nil
	local bannerSerial = 0
	local lastNotifiedKey: string? = nil

	local function showBanner(headline: string, detail: string)
		bannerSerial += 1
		local current = bannerSerial
		bannerTitle.Text = headline
		bannerDetail.Text = detail
		banner.Visible = true
		task.delay(5, function()
			if bannerSerial == current and banner.Parent then
				banner.Visible = false
			end
		end)
	end

	local function invokeStart(floorId: string?)
		task.spawn(function()
			local ok, result = pcall(function(): ActionResult
				return requestStart:InvokeServer(TOWER_ID, floorId)
			end)
			if not ok then
				rewardLabel.Text = "  Start call failed"
				rewardLabel.TextColor3 = COLORS.bossText
				rewardLabel.Visible = true
				return
			end
			if not result.ok then
				rewardLabel.Text = "  Start error: " .. tostring(result.error)
				rewardLabel.TextColor3 = COLORS.bossText
				rewardLabel.Visible = true
			end
		end)
	end

	local function invokeLeave()
		task.spawn(function()
			local ok, result = pcall(function(): ActionResult
				return requestLeave:InvokeServer()
			end)
			if not ok then
				rewardLabel.Text = "  Leave call failed"
				rewardLabel.TextColor3 = COLORS.bossText
				rewardLabel.Visible = true
			elseif not result.ok then
				rewardLabel.Text = "  Leave error: " .. tostring(result.error)
				rewardLabel.TextColor3 = COLORS.bossText
				rewardLabel.Visible = true
			end
		end)
	end

	local function populateClearRewards(state: TowerSnapshot)
		clearChildren(clearRewardsList)
		local summary = state.clearRewards
		local rowIndex = 0
		local function addRewardRow(text: string, color: Color3)
			rowIndex += 1
			local row = makeLabel(clearRewardsList, text, 22, rowIndex, COLORS.rowBg, color)
			row.Font = Enum.Font.GothamBold
		end

		if summary then
			if summary.arcana > 0 then
				addRewardRow(string.format("Arcana: +%d", summary.arcana), COLORS.rewardText)
			end
			if summary.shards > 0 then
				addRewardRow(string.format("Ember Shards: +%d", summary.shards), COLORS.titleText)
			end
			local totalXp = summary.xp + (summary.bossXp or 0)
			if totalXp > 0 then
				if summary.bossXp and summary.bossXp > 0 and summary.xp > 0 then
					addRewardRow(
						string.format("XP: +%d (+%d Clear, +%d Boss)", totalXp, summary.xp, summary.bossXp),
						COLORS.bannerGold
					)
				else
					addRewardRow(string.format("XP: +%d", totalXp), COLORS.bannerGold)
				end
			end
			if summary.moduleName and summary.moduleName ~= "" then
				addRewardRow("Module Unlocked: " .. summary.moduleName, Color3.fromRGB(134, 198, 255))
			end
		end

		if rowIndex == 0 then
			addRewardRow(state.lastRewardText or "Victory!", COLORS.rewardText)
		end
	end

	local function refreshUI()
		local profile = latestProfile
		local bestFloor = 0
		if profile then
			local emberShards = profile.shards.ember or 0
			currencyLabel.Text = string.format("  Arcana: %d | Shards: %d", profile.arcana, emberShards)
			local record = profile.towers[TOWER_ID]
			bestFloor = if record then record.bestFloor else 0
			local unlockedMax = math.min(bestFloor + 1, totalFloors)
			bestFloorLabel.Text = string.format("  Unlocked: Floor %d / %d", unlockedMax, totalFloors)
		end

		local state = TowerController.Latest
		local inRun = state ~= nil and state.active

		floorList.Visible = not inRun
		leaveButton.Visible = inRun

		if not inRun and towerDef then
			clearChildren(floorList)
			for index, floorDef in towerDef.floors do
				local unlocked = index <= bestFloor + 1
				local labelPrefix = if floorDef.kind == "boss" then ("Boss (Floor " .. tostring(index) .. ")") else ("Floor " .. tostring(index))
				local buttonText = if unlocked then ("Enter " .. labelPrefix) else (labelPrefix .. " [Locked]")
				local bgColor = if not unlocked
					then COLORS.lockedBtn
					elseif floorDef.kind == "boss" then COLORS.enterBtn
					else COLORS.nextBtn

				local btn = makeButton(floorList, buttonText, 22, index, bgColor)
				btn.AutoButtonColor = unlocked
				btn.Active = unlocked
				if not unlocked then
					btn.TextColor3 = COLORS.textMuted
				else
					btn.MouseButton1Click:Connect(function()
						invokeStart(floorDef.id)
					end)
				end
			end
		end

		if state and inRun then
			enemiesLabel.Visible = true
			local kindText = if state.floorKind == "boss" then "BOSS" else "Clear"
			floorLabel.TextColor3 = if state.floorKind == "boss" then COLORS.bossText else COLORS.textPrimary
			floorLabel.Text = string.format("  Floor %d / %d (%s)", state.floorIndex, state.totalFloors, kindText)

			if state.status == "floor_cleared" and state.nextFloorId and state.nextFloorIndex then
				enemiesLabel.Text = string.format("  Floor %d Complete!", state.floorIndex)
				pendingNextFloorId = state.nextFloorId
				local nextLabel = if state.nextFloorIndex == state.totalFloors
					then string.format("Enter Boss (Floor %d)", state.nextFloorIndex)
					else string.format("Enter Floor %d", state.nextFloorIndex)
				nextFloorButton.Text = nextLabel
				nextFloorButton.Visible = true
				leaveButton.Text = "Leave Tower"
			elseif state.status == "tower_cleared" then
				enemiesLabel.Text = "  The Cinder Ascent Cleared!"
				pendingNextFloorId = nil
				nextFloorButton.Visible = false
				leaveButton.Text = "Return to Hub"
			else
				enemiesLabel.Text = string.format("  Enemies Left: %d / %d", state.enemiesRemaining, state.enemiesTotal)
				pendingNextFloorId = nil
				nextFloorButton.Visible = false
				leaveButton.Text = "Leave Tower"
			end
		else
			enemiesLabel.Visible = false
			pendingNextFloorId = nil
			nextFloorButton.Visible = false
			floorLabel.TextColor3 = COLORS.textPrimary
			if state and state.status == "tower_cleared" then
				floorLabel.Text = "  Victory! Returned to Hub"
			elseif state and state.status == "failed" then
				floorLabel.Text = "  Defeated - Returned to Hub"
			else
				floorLabel.Text = "  Status: In Hub"
			end
		end

		if state and inRun and state.status == "tower_cleared" then
			banner.Visible = false
			clearSubtitle.Text = string.format("%s  |  Boss Defeated", state.towerName or "The Cinder Ascent")
			populateClearRewards(state)
			clearScreen.Visible = true
		else
			clearScreen.Visible = false
		end

		if state and state.lastRewardText and state.lastRewardText ~= "" then
			rewardLabel.Text = "  " .. state.lastRewardText
			rewardLabel.TextColor3 = COLORS.rewardText
			rewardLabel.Visible = true
		end
	end

	nextFloorButton.MouseButton1Click:Connect(function()
		if pendingNextFloorId then
			invokeStart(pendingNextFloorId)
		end
	end)

	leaveButton.MouseButton1Click:Connect(invokeLeave)
	returnHubButton.MouseButton1Click:Connect(invokeLeave)

	profileSnapshotRemote.OnClientEvent:Connect(function(profile: Profile)
		latestProfile = profile
		refreshUI()
	end)

	towerStateRemote.OnClientEvent:Connect(function(payload: TowerSnapshot)
		TowerController.Latest = payload
		if payload.status == "floor_cleared" then
			local key = "floor_" .. tostring(payload.floorIndex) .. "_" .. tostring(payload.lastRewardText)
			if lastNotifiedKey ~= key then
				lastNotifiedKey = key
				local detail = payload.lastRewardText or ""
				if payload.nextFloorIndex then
					detail = detail .. string.format(" | Floor %d Unlocked", payload.nextFloorIndex)
				end
				showBanner(string.format("Floor %d Complete!", payload.floorIndex), detail)
			end
		elseif payload.status == "tower_cleared" and payload.active then
			lastNotifiedKey = "tower_" .. tostring(payload.floorIndex) .. "_" .. tostring(payload.lastRewardText)
		elseif payload.status == "in_floor" then
			lastNotifiedKey = nil
		end
		refreshUI()
	end)

	-- Stage 4: in the city the panel is hidden. It shows near the tower portal (floor list) or during a run.
	local portalPart: BasePart? = nil
	local function updatePanelVisibility()
		local state = TowerController.Latest
		local visible = state ~= nil and state.active
		if not visible then
			if portalPart == nil or portalPart.Parent == nil then
				local prompt = Workspace:FindFirstChild("EnterCinderAscentPrompt", true)
				portalPart = if prompt and prompt.Parent and prompt.Parent:IsA("BasePart") then prompt.Parent else nil
			end
			local character = player.Character
			local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
			if portalPart ~= nil and root ~= nil and root:IsA("BasePart") then
				visible = (root.Position - portalPart.Position).Magnitude <= UiVisibility.towerPanelDistance
			end
		end
		panel.Visible = visible == true
	end
	task.spawn(function()
		while screenGui.Parent do
			updatePanelVisibility()
			task.wait(0.5)
		end
	end)

	refreshUI()
end

return TowerController
