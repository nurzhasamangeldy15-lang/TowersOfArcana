--!strict

--[[
	Spell hotbar, bottom centre (UI redesign, stage 3). Built from the existing spell slots; no new loadout
	architecture. Click / tap or keys 1-5 call the same RequestCast as the old buttons; the server decides.
	Each slot shows the spell name, Focus cost, cooldown and whether it is locked. On phones the slots
	themselves are the buttons. Updates on events; a 10 Hz timer runs only while a cooldown or Focus regen is on.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(shared:WaitForChild("Types") :: ModuleScript)
local CharacterData = require(shared:WaitForChild("CharacterData") :: ModuleScript)
local SpellCompiler = require(shared:WaitForChild("SpellCompiler") :: ModuleScript)
local SpellCompilerV2 = require(shared:WaitForChild("SpellCompilerV2") :: ModuleScript)
local ModuleRegistry = require(shared:WaitForChild("ModuleRegistry") :: ModuleScript)
local StaffData = require(shared:WaitForChild("StaffData") :: ModuleScript)
local Hotbar = require((shared:WaitForChild("Config") :: Folder):WaitForChild("Hotbar") :: ModuleScript)

type CombatSnapshot = Types.CombatSnapshot
type Profile = Types.Profile
type ActionResult = Types.ActionResult

local COLORS = {
	panel = Color3.fromRGB(22, 20, 24),
	stroke = Color3.fromRGB(196, 150, 70),
	ember = Color3.fromRGB(232, 120, 48),
	gold = Color3.fromRGB(232, 200, 130),
	text = Color3.fromRGB(240, 234, 224),
	muted = Color3.fromRGB(128, 122, 120),
	focus = Color3.fromRGB(96, 206, 238),
	noFocus = Color3.fromRGB(230, 90, 70),
	error = Color3.fromRGB(240, 150, 120),
}

local SLOT_SIZE = 54
local SLOT_GAP = 6

type SlotView = {
	def: Hotbar.SlotDef,
	button: TextButton,
	stroke: UIStroke,
	nameLabel: TextLabel,
	costLabel: TextLabel,
	cooldownCover: Frame,
	cooldownText: TextLabel,
	lockedLabel: TextLabel,
	-- computed from the profile (not per tick)
	name: string,
	cost: number,
	baseCooldown: number,
	hasSpell: boolean,
	locked: string?,
	totalCooldown: number,
}

local views: { SlotView } = {}
local latestProfile: Profile? = nil
local latestCombat: CombatSnapshot? = nil
local combatReceivedAt = 0
local requestCast: RemoteFunction
local toastLabel: TextLabel
local toastSerial = 0
local casting = false

local HotbarController = {}

local function toast(text: string)
	toastSerial += 1
	local serial = toastSerial
	toastLabel.Text = text
	toastLabel.Visible = true
	task.delay(2.2, function()
		if serial == toastSerial then
			toastLabel.Visible = false
		end
	end)
end

local function corner(inst: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = inst
end

local function newLabel(parent: Instance, size: number, color: Color3, bold: boolean): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = if bold then Enum.Font.GothamBold else Enum.Font.Gotham
	label.TextSize = size
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.6
	label.Text = ""
	label.Parent = parent
	return label
end

local function devUnlockAll(): boolean
	return ModuleRegistry.IsDevUnlockAll()
end

-- Name, cost and base cooldown of the spell in a slot (same compile calls the old buttons used).
local function describeSpell(profile: Profile, spellSlot: string): (string?, number, number)
	local spells = CharacterData.GetSpells(profile)
	local recipe = if spells then (if spellSlot == "defense" then spells.defense else spells.primary) else nil
	if recipe == nil then
		return nil, 0, 0
	end
	if recipe.sequence and #recipe.sequence > 0 then
		local result = SpellCompilerV2.Compile(recipe.sequence, {
			playerLevel = profile.level,
			mastery = CharacterData.GetMasteryBook(profile),
			ignoreProgression = devUnlockAll(),
			capacity = StaffData.EffectiveCapacity(spellSlot :: any, #recipe.sequence),
		})
		if result.ok and result.root then
			return result.root.stats.displayName, result.focusCost or result.root.stats.focusCost, result.cooldown or result.root.stats.cooldown
		end
	else
		local result = SpellCompiler.Compile(recipe, {
			playerLevel = profile.level,
			mastery = CharacterData.GetMasteryBook(profile),
			ignoreProgression = devUnlockAll(),
		})
		if result.ok and result.spell then
			return result.spell.displayName, result.spell.focusCost, result.spell.cooldown
		end
	end
	return "Заклинание", 0, 0
end

local function recompute()
	local profile = latestProfile
	if profile == nil then
		return
	end
	for _, view in views do
		view.locked = Hotbar.LockedText(view.def, profile.level, devUnlockAll())
		view.hasSpell = false
		view.name = ""
		view.cost = 0
		view.baseCooldown = 0
		if view.locked == nil and view.def.spellSlot ~= nil then
			local name, cost, cooldown = describeSpell(profile, view.def.spellSlot)
			if name ~= nil then
				view.hasSpell = true
				view.name = name
				view.cost = cost
				view.baseCooldown = cooldown
			end
		end
	end
end

local function render()
	local state = latestCombat
	local elapsed = math.max(0, os.clock() - combatReceivedAt)
	local focus = 0
	if state then
		focus = math.min(state.maxFocus, state.focus + elapsed * state.focusRegen)
	end
	for _, view in views do
		local locked = view.locked
		view.lockedLabel.Visible = locked ~= nil or not view.hasSpell
		if locked ~= nil then
			view.lockedLabel.Text = locked
			view.nameLabel.Text = ""
			view.costLabel.Text = ""
			view.cooldownCover.Visible = false
			view.cooldownText.Text = ""
			view.button.BackgroundTransparency = 0.5
			view.stroke.Transparency = 0.85
		elseif not view.hasSpell then
			view.lockedLabel.Text = "Пусто"
			view.nameLabel.Text = ""
			view.costLabel.Text = ""
			view.cooldownCover.Visible = false
			view.cooldownText.Text = ""
			view.button.BackgroundTransparency = 0.35
			view.stroke.Transparency = 0.75
		else
			view.nameLabel.Text = view.name
			view.costLabel.Text = tostring(view.cost)
			view.costLabel.TextColor3 = if focus + 0.01 >= view.cost then COLORS.focus else COLORS.noFocus
			local remaining = 0
			if state and view.def.spellSlot then
				remaining = math.max(0, (state.cooldowns[view.def.spellSlot] or 0) - elapsed)
			end
			view.totalCooldown = math.max(view.totalCooldown, remaining, view.baseCooldown)
			if remaining > 0 then
				local ratio = Hotbar.CooldownRatio(remaining, view.totalCooldown)
				view.cooldownCover.Visible = true
				view.cooldownCover.Size = UDim2.fromScale(1, ratio)
				view.cooldownText.Text = if remaining >= 10 then string.format("%d", math.ceil(remaining)) else string.format("%.1f", remaining)
			else
				view.cooldownCover.Visible = false
				view.cooldownText.Text = ""
			end
			view.button.BackgroundTransparency = 0.1
			view.stroke.Transparency = if remaining > 0 then 0.7 else 0.35
			view.stroke.Color = if remaining > 0 then COLORS.muted else COLORS.ember
		end
	end
end

local function needsTimer(): boolean
	local state = latestCombat
	if state == nil then
		return false
	end
	local elapsed = os.clock() - combatReceivedAt
	if state.focus + elapsed * state.focusRegen < state.maxFocus then
		return true
	end
	for _, remaining in state.cooldowns do
		if remaining - elapsed > 0 then
			return true
		end
	end
	return false
end

local function castSlot(view: SlotView)
	if view.locked ~= nil then
		toast(if view.def.spellSlot == nil then "Слот пока недоступен" else "Откроется на " .. view.locked)
		return
	end
	if not view.hasSpell or view.def.spellSlot == nil then
		toast("Собери заклинание в Spell Builder")
		return
	end
	if casting then
		return
	end
	casting = true
	task.spawn(function()
		local ok, result = pcall(function(): ActionResult
			return requestCast:InvokeServer(view.def.spellSlot)
		end)
		casting = false
		if not ok then
			toast("Не удалось: нет связи с сервером")
		elseif not result.ok then
			toast(Hotbar.errorTexts[tostring(result.error)] or ("Ошибка: " .. tostring(result.error)))
		end
	end)
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "SpellHotbar"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 3
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 1)
	holder.Position = UDim2.new(0.5, 0, 1, -12)
	holder.Size = UDim2.fromOffset(#Hotbar.slots * SLOT_SIZE + (#Hotbar.slots - 1) * SLOT_GAP, SLOT_SIZE)
	holder.BackgroundTransparency = 1
	holder.Parent = gui

	local scale = Instance.new("UIScale")
	scale.Parent = holder
	local function updateScale()
		local camera = Workspace.CurrentCamera
		if camera then
			scale.Scale = if camera.ViewportSize.X < 700 then 0.85 else 1
		end
	end
	updateScale()
	if Workspace.CurrentCamera then
		Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end

	toastLabel = newLabel(holder, 14, COLORS.error, true)
	toastLabel.AnchorPoint = Vector2.new(0.5, 1)
	toastLabel.Position = UDim2.new(0.5, 0, 0, -6)
	toastLabel.Size = UDim2.fromOffset(320, 20)
	toastLabel.Visible = false

	for i, def in Hotbar.slots do
		local button = Instance.new("TextButton")
		button.Name = "Slot" .. def.index
		button.AutoButtonColor = false
		button.Text = ""
		button.Position = UDim2.fromOffset((i - 1) * (SLOT_SIZE + SLOT_GAP), 0)
		button.Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
		button.BackgroundColor3 = COLORS.panel
		button.BorderSizePixel = 0
		button.ClipsDescendants = true
		button.Parent = holder
		corner(button, 9)

		local stroke = Instance.new("UIStroke")
		stroke.Color = COLORS.ember
		stroke.Thickness = 1.5
		stroke.Transparency = 0.5
		stroke.Parent = button

		local nameLabel = newLabel(button, 10, COLORS.text, false)
		nameLabel.AnchorPoint = Vector2.new(0, 1)
		nameLabel.Position = UDim2.new(0, 2, 1, -2)
		nameLabel.Size = UDim2.new(1, -4, 0, 24)
		nameLabel.TextWrapped = true
		nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
		nameLabel.TextYAlignment = Enum.TextYAlignment.Bottom

		local keyLabel = newLabel(button, 11, COLORS.gold, true)
		keyLabel.Position = UDim2.fromOffset(4, 2)
		keyLabel.Size = UDim2.fromOffset(14, 14)
		keyLabel.TextXAlignment = Enum.TextXAlignment.Left
		keyLabel.Text = def.keyText
		-- On touch screens the number only adds clutter.
		keyLabel.Visible = not UserInputService.TouchEnabled or UserInputService.KeyboardEnabled

		local costLabel = newLabel(button, 12, COLORS.focus, true)
		costLabel.AnchorPoint = Vector2.new(1, 0)
		costLabel.Position = UDim2.new(1, -4, 0, 2)
		costLabel.Size = UDim2.fromOffset(26, 14)
		costLabel.TextXAlignment = Enum.TextXAlignment.Right

		local cover = Instance.new("Frame")
		cover.AnchorPoint = Vector2.new(0, 1)
		cover.Position = UDim2.fromScale(0, 1)
		cover.Size = UDim2.fromScale(1, 0)
		cover.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		cover.BackgroundTransparency = 0.45
		cover.BorderSizePixel = 0
		cover.Visible = false
		cover.ZIndex = 3
		cover.Parent = button

		local cooldownText = newLabel(button, 16, COLORS.text, true)
		cooldownText.Size = UDim2.fromScale(1, 1)
		cooldownText.ZIndex = 4

		local lockedLabel = newLabel(button, 12, COLORS.muted, true)
		lockedLabel.Size = UDim2.fromScale(1, 1)
		lockedLabel.Text = ""
		lockedLabel.TextWrapped = true

		local view: SlotView = {
			def = def,
			button = button,
			stroke = stroke,
			nameLabel = nameLabel,
			costLabel = costLabel,
			cooldownCover = cover,
			cooldownText = cooldownText,
			lockedLabel = lockedLabel,
			name = "",
			cost = 0,
			baseCooldown = 0,
			hasSpell = false,
			locked = def.lockedText,
			totalCooldown = 0,
		}
		views[i] = view
		button.Activated:Connect(function()
			castSlot(view)
		end)
	end
end

function HotbarController.Start(remotes: Folder)
	requestCast = remotes:WaitForChild("RequestCast") :: RemoteFunction
	build()
	render()

	local snapshot = remotes:WaitForChild("ProfileSnapshot") :: RemoteEvent
	local combatState = remotes:WaitForChild("CombatState") :: RemoteEvent

	snapshot.OnClientEvent:Connect(function(profile: Profile)
		latestProfile = profile
		recompute()
		render()
	end)
	combatState.OnClientEvent:Connect(function(state: CombatSnapshot)
		latestCombat = state
		combatReceivedAt = os.clock()
		render()
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		local def = Hotbar.SlotForKey(input.KeyCode)
		if def ~= nil and views[def.index] ~= nil then
			castSlot(views[def.index])
		end
	end)

	local timer = 0
	RunService.Heartbeat:Connect(function(dt: number)
		timer += dt
		if timer < 0.1 then
			return
		end
		timer = 0
		if needsTimer() then
			render()
		end
	end)
end

return HotbarController
