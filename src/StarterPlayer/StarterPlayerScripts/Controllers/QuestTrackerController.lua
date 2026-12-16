--!strict

--[[
	Quest tracker on screen (docs/QUEST_SYSTEM.md stage 5b): one story quest and up to three side quests,
	with progress and an "abandon" button for quests that allow it. It shows what the server sends in
	QuestState; abandoning is only a request, the server decides. Placeholder UI, polished before release.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Quests = require(ReplicatedStorage.Shared.Config.Quests)
local Relics = require(ReplicatedStorage.Shared.Config.Relics)
local QuestTracker = require(ReplicatedStorage.Shared.QuestTracker)

local QuestTrackerController = {}

local remoteAbandon: RemoteFunction? = nil
local screenGui: ScreenGui? = nil
local listFrame: Frame? = nil
local toggleButton: TextButton? = nil
local collapsed = false
local latestQuests: { [string]: any } = {}
local latestFlags: { [string]: boolean } = {}
local confirmQuestId: string? = nil
local confirmToken = 0

local KIND_TITLE = {
	main = "Сюжет",
	trial = "Испытание",
	side = "Побочное",
}
local KIND_COLOR = {
	main = Color3.fromRGB(232, 194, 124),
	trial = Color3.fromRGB(255, 150, 120),
	side = Color3.fromRGB(150, 205, 255),
}

local function clearList()
	if not listFrame then
		return
	end
	for _, child in listFrame:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	if #ownedRelics > 0 then
		local relicBlock = Instance.new("Frame")
		relicBlock.LayoutOrder = #entries + 1
		relicBlock.Size = UDim2.new(1, 0, 0, 0)
		relicBlock.AutomaticSize = Enum.AutomaticSize.Y
		relicBlock.BackgroundTransparency = 1
		relicBlock.Parent = listFrame
		local relicLayout = Instance.new("UIListLayout")
		relicLayout.SortOrder = Enum.SortOrder.LayoutOrder
		relicLayout.Padding = UDim.new(0, 2)
		relicLayout.Parent = relicBlock

		addLabel(relicBlock, "Артефакты", 15, Color3.fromRGB(196, 152, 255), 1, true)
		for relicIdx, relic in ownedRelics do
			local baseOrder = relicIdx * 10
			addLabel(relicBlock, "◆ " .. relic.name, 14, Color3.fromRGB(224, 196, 255), baseOrder + 1, true)
			addLabel(relicBlock, relic.effect, 13, Color3.fromRGB(170, 224, 180), baseOrder + 2)
			addLabel(relicBlock, relic.description, 12, Color3.fromRGB(205, 198, 214), baseOrder + 3)
		end
	end
end

local function addLabel(parent: Instance, text: string, size: number, color: Color3, order: number, bold: boolean?): TextLabel
	local label = Instance.new("TextLabel")
	label.LayoutOrder = order
	label.Size = UDim2.new(1, 0, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundTransparency = 1
	label.Font = if bold then Enum.Font.GothamBold else Enum.Font.Gotham
	label.TextSize = size
	label.TextColor3 = color
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = text
	label.Parent = parent
	return label
end

local function refresh()
	if not listFrame or not toggleButton then
		return
	end
	clearList()
	local entries = QuestTracker.Build(latestQuests, Quests)
	local ownedRelics = Relics.Owned(latestFlags)
	local totalItems = #entries + #ownedRelics
	toggleButton.Text = if collapsed then string.format("Журнал (%d) ▸", totalItems) else "Журнал ▾"
	listFrame.Visible = not collapsed and totalItems > 0
	if collapsed then
		return
	end

	for index, entry in entries do
		local block = Instance.new("Frame")
		block.LayoutOrder = index
		block.Size = UDim2.new(1, 0, 0, 0)
		block.AutomaticSize = Enum.AutomaticSize.Y
		block.BackgroundTransparency = 1
		block.Parent = listFrame
		local layout = Instance.new("UIListLayout")
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Padding = UDim.new(0, 2)
		layout.Parent = block

		local title = KIND_TITLE[entry.kind] or "Задание"
		local color = KIND_COLOR[entry.kind] or Color3.fromRGB(230, 230, 230)
		addLabel(block, string.format("%s: %s", title, entry.name), 16, color, 1, true)
		for lineIndex, line in entry.lines do
			local mark = if line.done then "✓ " else "• "
			local text = string.format("%s%s  %d/%d", mark, line.text, line.progress, line.count)
			addLabel(block, text, 14, if line.done then Color3.fromRGB(150, 220, 150) else Color3.fromRGB(235, 230, 222), 1 + lineIndex)
		end
		if entry.hint then
			addLabel(block, entry.hint, 14, Color3.fromRGB(255, 220, 140), 50, true)
		end
		if entry.canAbandon then
			local confirming = confirmQuestId == entry.questId
			local button = Instance.new("TextButton")
			button.LayoutOrder = 60
			button.Size = UDim2.fromOffset(150, 30)
			button.BackgroundColor3 = if confirming then Color3.fromRGB(150, 60, 50) else Color3.fromRGB(60, 52, 50)
			button.BorderSizePixel = 0
			button.Font = Enum.Font.GothamBold
			button.TextSize = 13
			button.TextColor3 = Color3.fromRGB(240, 232, 220)
			button.Text = if confirming then "Точно отказаться?" else "Отказаться"
			button.Parent = block
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 6)
			corner.Parent = button
			button.Activated:Connect(function()
				if confirmQuestId ~= entry.questId then
					-- First tap arms the button for 3 seconds; the second tap sends the request.
					confirmQuestId = entry.questId
					confirmToken += 1
					local token = confirmToken
					refresh()
					task.delay(3, function()
						if confirmToken == token then
							confirmQuestId = nil
							refresh()
						end
					end)
					return
				end
				confirmQuestId = nil
				confirmToken += 1
				local remote = remoteAbandon
				if remote then
					task.spawn(function()
						pcall(function()
							remote:InvokeServer(entry.questId)
						end)
					end)
				end
				refresh()
			end)
		end
	end

	if #ownedRelics > 0 then
		local relicBlock = Instance.new("Frame")
		relicBlock.LayoutOrder = #entries + 1
		relicBlock.Size = UDim2.new(1, 0, 0, 0)
		relicBlock.AutomaticSize = Enum.AutomaticSize.Y
		relicBlock.BackgroundTransparency = 1
		relicBlock.Parent = listFrame
		local relicLayout = Instance.new("UIListLayout")
		relicLayout.SortOrder = Enum.SortOrder.LayoutOrder
		relicLayout.Padding = UDim.new(0, 2)
		relicLayout.Parent = relicBlock

		addLabel(relicBlock, "Артефакты", 15, Color3.fromRGB(196, 152, 255), 1, true)
		for relicIdx, relic in ownedRelics do
			local baseOrder = relicIdx * 10
			addLabel(relicBlock, "◆ " .. relic.name, 14, Color3.fromRGB(224, 196, 255), baseOrder + 1, true)
			addLabel(relicBlock, relic.effect, 13, Color3.fromRGB(170, 224, 180), baseOrder + 2)
			addLabel(relicBlock, relic.description, 12, Color3.fromRGB(205, 198, 214), baseOrder + 3)
		end
	end
end

local function build()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "QuestTracker"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 8
	gui.Parent = playerGui
	screenGui = gui

	local root = Instance.new("Frame")
	root.AnchorPoint = Vector2.new(1, 0)
	root.Position = UDim2.new(1, -12, 0, 8)
	root.Size = UDim2.new(0.34, 0, 0, 0)
	root.AutomaticSize = Enum.AutomaticSize.Y
	root.BackgroundTransparency = 1
	root.Parent = gui
	local limit = Instance.new("UISizeConstraint")
	limit.MinSize = Vector2.new(200, 0)
	limit.MaxSize = Vector2.new(300, math.huge)
	limit.Parent = root
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Padding = UDim.new(0, 4)
	layout.Parent = root

	local toggle = Instance.new("TextButton")
	toggle.LayoutOrder = 1
	toggle.Size = UDim2.fromOffset(150, 30)
	toggle.BackgroundColor3 = Color3.fromRGB(34, 29, 31)
	toggle.BackgroundTransparency = 0.15
	toggle.BorderSizePixel = 0
	toggle.Font = Enum.Font.GothamBold
	toggle.TextSize = 14
	toggle.TextColor3 = Color3.fromRGB(232, 194, 124)
	toggle.Text = "Журнал ▾"
	toggle.Parent = root
	local toggleCorner = Instance.new("UICorner")
	toggleCorner.CornerRadius = UDim.new(0, 9)
	toggleCorner.Parent = toggle
	local toggleStroke = Instance.new("UIStroke")
	toggleStroke.Color = Color3.fromRGB(196, 150, 70)
	toggleStroke.Transparency = 0.6
	toggleStroke.Parent = toggle
	-- Phones: smaller tracker.
	local trackerScale = Instance.new("UIScale")
	trackerScale.Parent = root
	local function updateTrackerScale()
		local camera = workspace.CurrentCamera
		if camera then
			trackerScale.Scale = if camera.ViewportSize.X < 700 then 0.82 else 1
		end
	end
	updateTrackerScale()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateTrackerScale)
	end
	toggleButton = toggle
	toggle.Activated:Connect(function()
		collapsed = not collapsed
		refresh()
	end)

	local frame = Instance.new("Frame")
	frame.LayoutOrder = 2
	frame.Size = UDim2.new(1, 0, 0, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.BackgroundColor3 = Color3.fromRGB(26, 22, 24)
	frame.BackgroundTransparency = 0.2
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = root
	listFrame = frame
	local frameCorner = Instance.new("UICorner")
	frameCorner.CornerRadius = UDim.new(0, 10)
	frameCorner.Parent = frame
	local frameStroke = Instance.new("UIStroke")
	frameStroke.Color = Color3.fromRGB(196, 150, 70)
	frameStroke.Transparency = 0.7
	frameStroke.Parent = frame
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.Parent = frame
	local listLayout = Instance.new("UIListLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 10)
	listLayout.Parent = frame
end

function QuestTrackerController.Start(remotes: Folder)
	remoteAbandon = remotes:WaitForChild("RequestQuestAbandon") :: RemoteFunction
	local state = remotes:WaitForChild("QuestState") :: RemoteEvent
	build()
	state.OnClientEvent:Connect(function(payload: any)
		if typeof(payload) ~= "table" or typeof(payload.quests) ~= "table" then
			return
		end
		latestQuests = payload.quests
		latestFlags = if typeof(payload.flags) == "table" then payload.flags else {}
		refresh()
	end)
end

return QuestTrackerController
