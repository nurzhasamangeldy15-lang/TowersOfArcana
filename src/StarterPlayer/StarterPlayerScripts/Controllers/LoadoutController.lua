--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local sharedFolder = ReplicatedStorage:WaitForChild("Shared")
sharedFolder:WaitForChild("Types")
local configFolder = sharedFolder:WaitForChild("Config")

local Types = require(ReplicatedStorage.Shared.Types)
local Modules = require(configFolder:WaitForChild("Modules") :: ModuleScript)
local Levels = require(configFolder:WaitForChild("Levels") :: ModuleScript)

type ActionResult = Types.ActionResult
type CombatSnapshot = Types.CombatSnapshot
type Loadout = Types.Loadout
type Profile = Types.Profile

local TEST_CAST_ABILITIES = { "cinder_spark", "ash_lance", "kiln_ward" }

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
	local combatStateRemote = remotes:WaitForChild("CombatState") :: RemoteEvent
	local requestEquip = remotes:WaitForChild("RequestEquip") :: RemoteFunction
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
	local combatLabel = makeLabel(panel, "Focus: -- | Shield: 0", 22, 4)

	makeLabel(panel, "Equipped Modules:", 22, 5)
	local equippedList = makeSectionList(panel, 6)

	makeLabel(panel, "Unlocked Modules:", 22, 7)
	local unlockedList = makeSectionList(panel, 8)

	makeLabel(panel, "Cast Test:", 22, 9)
	local castList = makeSectionList(panel, 10)

	local castButtons: { [string]: TextButton } = {}
	local latestCombat: CombatSnapshot? = nil
	local combatReceivedAt = 0

	local function setStatus(text: string)
		statusLabel.Text = " Status: " .. text
	end

	local function refreshCombatDisplay()
		local state = latestCombat
		if not state then
			return
		end
		local elapsed = math.max(0, os.clock() - combatReceivedAt)
		local displayFocus = math.min(state.maxFocus, state.focus + elapsed * state.focusRegen)
		local shieldRemaining = math.max(0, state.shieldRemaining - elapsed)
		local displayShield = if shieldRemaining > 0 then state.shield else 0

		if displayShield > 0 then
			combatLabel.Text = string.format(
				" Focus: %d / %d | Shield: %d (%.1fs)",
				math.floor(displayFocus),
				state.maxFocus,
				displayShield,
				shieldRemaining
			)
		else
			combatLabel.Text = string.format(" Focus: %d / %d | Shield: 0", math.floor(displayFocus), state.maxFocus)
		end

		for abilityId, button in castButtons do
			local def = Modules[abilityId]
			local label = if def then def.name else abilityId
			local cost = if def then def.focusCost else 0
			local baseCooldown = if def then def.cooldown else 0
			local remaining = math.max(0, (state.cooldowns[abilityId] or 0) - elapsed)
			if remaining > 0 then
				button.Text = string.format("Cast %s (%dF, %.1fs)", label, cost, remaining)
			else
				button.Text = string.format("Cast %s (%dF, %.1fs CD)", label, cost, baseCooldown)
			end
		end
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

	for index, abilityId in TEST_CAST_ABILITIES do
		local def = Modules[abilityId]
		local label = if def then def.name else abilityId
		local cost = if def then def.focusCost else 0
		local cooldown = if def then def.cooldown else 0
		local button = makeButton(
			castList,
			string.format("Cast %s (%dF, %.1fs CD)", label, cost, cooldown),
			UDim2.new(1, 0, 0, 28),
			index
		)
		castButtons[abilityId] = button
		button.MouseButton1Click:Connect(function()
			task.spawn(function()
				local ok, result = pcall(function(): ActionResult
					return requestCast:InvokeServer(abilityId)
				end)
				if not ok then
					setStatus("cast call failed")
					return
				end
				if result.ok then
					setStatus("cast " .. abilityId .. " ok")
				else
					setStatus("cast error: " .. tostring(result.error))
				end
			end)
		end)
	end

	if RunService:IsStudio() then
		local debugButton = makeButton(panel, "Studio: Unlock Test Modules (Lv 5)", UDim2.new(1, 0, 0, 28), 11)
		debugButton.MouseButton1Click:Connect(function()
			task.spawn(function()
				local ok, result = pcall(function(): ActionResult
					return requestDebugGrant:InvokeServer()
				end)
				if not ok then
					setStatus("debug grant call failed")
					return
				end
				if result.ok then
					setStatus("unlocked ash_lance + kiln_ward (Lv 5+)")
				else
					setStatus("debug grant error: " .. tostring(result.error))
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
			refreshCombatDisplay()
			task.wait(0.2)
		end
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
