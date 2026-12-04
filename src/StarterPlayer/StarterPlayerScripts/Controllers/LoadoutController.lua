--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local sharedFolder = ReplicatedStorage:WaitForChild("Shared")
sharedFolder:WaitForChild("Types")
local configFolder = sharedFolder:WaitForChild("Config")

local Types = require(ReplicatedStorage.Shared.Types)
local Modules = require(configFolder:WaitForChild("Modules") :: ModuleScript)
local Levels = require(configFolder:WaitForChild("Levels") :: ModuleScript)

type ActionResult = Types.ActionResult
type Loadout = Types.Loadout
type Profile = Types.Profile

local LoadoutController = {
	Latest = nil :: Profile?,
}

local function getLoadoutSlot(loadout: Loadout, slot: string): string?
	if slot == "core" then
		return loadout.core
	elseif slot == "offense" then
		return loadout.offense
	elseif slot == "defense" then
		return loadout.defense
	elseif slot == "utility" then
		return loadout.utility
	elseif slot == "signature" then
		return loadout.signature
	end
	return nil
end

local function makeLabel(parent: Instance, text: string, height: number, layoutOrder: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 0, height)
	label.BackgroundColor3 = Color3.fromRGB(40, 40, 46)
	label.BorderSizePixel = 0
	label.Font = Enum.Font.SourceSans
	label.TextSize = 15
	label.TextColor3 = Color3.fromRGB(235, 235, 235)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = " " .. text
	label.LayoutOrder = layoutOrder
	label.Parent = parent
	return label
end

local function makeButton(parent: Instance, text: string, size: UDim2, layoutOrder: number): TextButton
	local button = Instance.new("TextButton")
	button.Size = size
	button.BackgroundColor3 = Color3.fromRGB(65, 65, 75)
	button.BorderSizePixel = 1
	button.Font = Enum.Font.SourceSansBold
	button.TextSize = 15
	button.TextColor3 = Color3.fromRGB(255, 255, 255)
	button.Text = text
	button.LayoutOrder = layoutOrder
	button.Parent = parent
	return button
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
	list.Padding = UDim.new(0, 4)
	list.Parent = container

	return container
end

local function clearRows(container: Frame)
	for _, child in container:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
end

function LoadoutController.Start(remotes: Folder)
	local snapshot = remotes:WaitForChild("ProfileSnapshot") :: RemoteEvent
	local requestEquip = remotes:WaitForChild("RequestEquip") :: RemoteFunction
	local requestCast = remotes:WaitForChild("RequestCast") :: RemoteFunction

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "LoadoutTestGui"
	screenGui.ResetOnSpawn = false
	screenGui.Parent = playerGui

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.Size = UDim2.fromOffset(320, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.Position = UDim2.fromOffset(16, 16)
	panel.BackgroundColor3 = Color3.fromRGB(24, 24, 28)
	panel.BorderSizePixel = 1
	panel.Parent = screenGui

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = panel

	makeLabel(panel, "Towers Of Arcana (Test UI)", 24, 1)
	local statusLabel = makeLabel(panel, "Status: waiting for profile...", 22, 2)
	local dummyLabel = makeLabel(panel, "Dummy HP: --", 22, 3)

	makeLabel(panel, "Equipped Modules:", 22, 4)
	local equippedList = makeSectionList(panel, 5)

	makeLabel(panel, "Unlocked Modules:", 22, 6)
	local unlockedList = makeSectionList(panel, 7)

	local castButton = makeButton(panel, "Cast cinder_spark", UDim2.new(1, 0, 0, 32), 8)

	local function setStatus(text: string)
		statusLabel.Text = " Status: " .. text
	end

	local function bindDummy(instance: Instance)
		if not instance:IsA("Model") or instance.Name ~= "TrainingDummy" then
			return
		end
		local function refreshDummy()
			local hp = instance:GetAttribute("Health")
			local maxHp = instance:GetAttribute("MaxHealth")
			if typeof(hp) == "number" and typeof(maxHp) == "number" then
				dummyLabel.Text = string.format(" Dummy HP: %d / %d", hp, maxHp)
			end
		end
		refreshDummy()
		instance:GetAttributeChangedSignal("Health"):Connect(refreshDummy)
		instance:GetAttributeChangedSignal("MaxHealth"):Connect(refreshDummy)
	end

	local existingDummy = Workspace:FindFirstChild("TrainingDummy")
	if existingDummy then
		bindDummy(existingDummy)
	end
	Workspace.ChildAdded:Connect(bindDummy)

	local function invokeEquip(slot: string, moduleId: string?)
		task.spawn(function()
			local ok, result = pcall(function(): ActionResult
				return requestEquip:InvokeServer(slot, moduleId)
			end)
			if not ok then
				setStatus("equip call failed")
				return
			end
			if result.ok then
				setStatus(if moduleId then ("equipped " .. moduleId .. " -> " .. slot) else ("cleared " .. slot))
			else
				setStatus("equip error: " .. tostring(result.error))
			end
		end)
	end

	castButton.MouseButton1Click:Connect(function()
		task.spawn(function()
			local ok, result = pcall(function(): ActionResult
				return requestCast:InvokeServer("cinder_spark")
			end)
			if not ok then
				setStatus("cast call failed")
				return
			end
			if result.ok then
				setStatus("cast cinder_spark ok")
			else
				setStatus("cast error: " .. tostring(result.error))
			end
		end)
	end)

	local function rebuild(profile: Profile)
		clearRows(equippedList)
		clearRows(unlockedList)

		for index, slotSpec in Levels.slots do
			local slot = slotSpec.slot
			local equippedId = getLoadoutSlot(profile.loadout, slot)
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, 0, 0, 24)
			row.BackgroundTransparency = 1
			row.LayoutOrder = index
			row.Parent = equippedList

			local display = "[empty]"
			if equippedId then
				local def = Modules[equippedId]
				display = if def then (def.name .. " (" .. equippedId .. ")") else equippedId
			end

			local textLabel = makeLabel(row, slot .. ": " .. display, 24, 1)
			if equippedId then
				textLabel.Size = UDim2.new(1, -68, 1, 0)
				local unequipButton = makeButton(row, "Unequip", UDim2.fromOffset(64, 24), 2)
				unequipButton.Position = UDim2.new(1, -64, 0, 0)
				unequipButton.MouseButton1Click:Connect(function()
					invokeEquip(slot, nil)
				end)
			end
		end

		local unlockedIds: { string } = {}
		for moduleId, unlocked in profile.unlockedModules do
			if unlocked then
				table.insert(unlockedIds, moduleId)
			end
		end
		table.sort(unlockedIds)

		if #unlockedIds == 0 then
			makeLabel(unlockedList, "(none)", 24, 1)
			return
		end

		for index, moduleId in unlockedIds do
			local def = Modules[moduleId]
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, 0, 0, 24)
			row.BackgroundTransparency = 1
			row.LayoutOrder = index
			row.Parent = unlockedList

			local labelText = if def then (def.name .. " [" .. def.slot .. "]") else moduleId
			local label = makeLabel(row, labelText, 24, 1)

			if def then
				local targetSlot = def.slot
				local alreadyEquipped = getLoadoutSlot(profile.loadout, targetSlot) == moduleId
				label.Size = UDim2.new(1, -76, 1, 0)
				local equipButton = makeButton(
					row,
					if alreadyEquipped then "Equipped" else "Equip",
					UDim2.fromOffset(72, 24),
					2
				)
				equipButton.Position = UDim2.new(1, -72, 0, 0)
				equipButton.Active = not alreadyEquipped
				if not alreadyEquipped then
					equipButton.MouseButton1Click:Connect(function()
						invokeEquip(targetSlot, moduleId)
					end)
				end
			end
		end
	end

	snapshot.OnClientEvent:Connect(function(profile: Profile)
		local isFirstSnapshot = LoadoutController.Latest == nil
		LoadoutController.Latest = profile
		if isFirstSnapshot then
			setStatus("profile ready (Lv " .. tostring(profile.level) .. ")")
		end
		rebuild(profile)
	end)

	if LoadoutController.Latest then
		rebuild(LoadoutController.Latest)
	end
end

return LoadoutController
