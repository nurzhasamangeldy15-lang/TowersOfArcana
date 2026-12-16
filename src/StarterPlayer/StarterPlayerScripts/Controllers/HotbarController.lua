--!strict

--[[
	Hotbar, bottom centre (UI redesign, stage 3). One staff slot: key 1 (or tap) draws / stows the staff.
	Only while the staff is drawn do the spell slots appear above it; Q and E (or tap) cast them. Built from the
	existing spell slots, same RequestCast as before, the server decides. Each spell slot shows the name, Focus
	cost, cooldown and whether it is locked. Updates on events; a 10 Hz timer runs only while a cooldown or
	Focus regen is on.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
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
local StaffController = require(script.Parent.StaffController)
local Hotbar = require((shared:WaitForChild("Config") :: Folder):WaitForChild("Hotbar") :: ModuleScript)

type CombatSnapshot = Types.CombatSnapshot
type Profile = Types.Profile
type ActionResult = Types.ActionResult

local UiTheme = require(script.Parent:WaitForChild("UiTheme"))

local COLORS = {
	panel = UiTheme.C.panelBottom,
	stroke = UiTheme.C.gold,
	ember = UiTheme.C.ember,
	gold = UiTheme.C.goldBright,
	text = UiTheme.C.text,
	muted = UiTheme.C.muted,
	focus = UiTheme.C.focus,
	noFocus = UiTheme.C.danger,
	error = UiTheme.C.danger,
}

local function paintSlotFill(button: GuiObject)
	button.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(UiTheme.C.panelTop, UiTheme.C.panelBottom)
	g.Rotation = 90
	g.Parent = button
end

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
	element: string?,
}

local views: { SlotView } = {}
local staffButton: TextButton
local staffStroke: UIStroke
local staffGlow: Frame
local spellRow: Frame
local spellRowShown = false
local latestProfile: Profile? = nil
local latestCombat: CombatSnapshot? = nil
local combatReceivedAt = 0
local requestCast: RemoteFunction
local requestBuySlot3: RemoteFunction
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

local function staffOwned(): boolean
	return Players.LocalPlayer:GetAttribute("StaffOwned") == true or Workspace:GetAttribute("DevNoStaffRequired") == true
end

local function staffDrawn(): boolean
	return Players.LocalPlayer:GetAttribute("StaffDrawn") == true or Workspace:GetAttribute("DevNoStaffRequired") == true
end

local function devUnlockAll(): boolean
	return ModuleRegistry.IsDevUnlockAll()
end

local function getRecipeForSlot(spells: Types.SpellBook?, spellSlot: string): Types.SpellRecipe?
	if not spells then
		return nil
	end
	if spellSlot == "defense" then
		return spells.defense
	elseif spellSlot == "slot3" then
		return spells.slot3
	end
	return spells.primary
end

-- Name, cost and base cooldown of the spell in a slot (same compile calls the old buttons used).
local function describeSpell(profile: Profile, spellSlot: string): (string?, number, number, string?)
	local spells = CharacterData.GetSpells(profile)
	local recipe = getRecipeForSlot(spells, spellSlot)
	if recipe == nil then
		return nil, 0, 0, nil
	end
	if recipe.sequence and #recipe.sequence > 0 then
		local result = SpellCompilerV2.Compile(recipe.sequence, {
			playerLevel = profile.level,
			mastery = CharacterData.GetMasteryBook(profile),
			ignoreProgression = devUnlockAll(),
			capacity = StaffData.EffectiveCapacity(spellSlot :: any, #recipe.sequence),
		})
		if result.ok and result.root then
			return result.root.stats.displayName, result.focusCost or result.root.stats.focusCost, result.cooldown or result.root.stats.cooldown, result.root.stats.element
		end
	else
		local result = SpellCompiler.Compile(recipe, {
			playerLevel = profile.level,
			mastery = CharacterData.GetMasteryBook(profile),
			ignoreProgression = devUnlockAll(),
		})
		if result.ok and result.spell then
			return result.spell.displayName, result.spell.focusCost, result.spell.cooldown, nil
		end
	end
	return "Заклинание", 0, 0, nil
end

local function recompute()
	local profile = latestProfile
	if profile == nil then
		return
	end
	for _, view in views do
		local slotKey = view.def.spellSlot
		local spellBook = CharacterData.GetSpells(profile)
		local holdsSpell = false
		if slotKey ~= nil and spellBook ~= nil then
			holdsSpell = getRecipeForSlot(spellBook, slotKey) ~= nil
		end
		view.locked = Hotbar.LockedText(view.def, profile.flags, devUnlockAll(), holdsSpell)
		view.hasSpell = false
		view.name = ""
		view.cost = 0
		view.baseCooldown = 0
		view.element = nil
		if view.locked == nil and view.def.spellSlot ~= nil then
			local name, cost, cooldown, element = describeSpell(profile, view.def.spellSlot)
			if name ~= nil then
				view.hasSpell = true
				view.name = name
				view.cost = cost
				view.baseCooldown = cooldown
				view.element = element
			end
		end
	end
end

local function showSpellRow(show: boolean)
	if show == spellRowShown then
		return
	end
	spellRowShown = show
	if show then
		spellRow.Visible = true
		spellRow.Position = UDim2.new(0.5, 0, 1, -(SLOT_SIZE + SLOT_GAP) + 10)
		TweenService:Create(spellRow, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.new(0.5, 0, 1, -(SLOT_SIZE + SLOT_GAP)),
		}):Play()
	else
		spellRow.Visible = false
	end
end

local function render()
	local drawn = staffDrawn()
	staffStroke.Color = if drawn then COLORS.gold else COLORS.ember
	staffStroke.Transparency = if drawn then 0 else (if staffOwned() then 0.4 else 0.8)
	staffGlow.Visible = drawn
	staffButton.BackgroundTransparency = if staffOwned() then 0.1 else 0.5
	showSpellRow(drawn)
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
			view.stroke.Transparency = if remaining > 0 then 0.7 else 0.12
			view.stroke.Color = if remaining > 0 then COLORS.muted else UiTheme.elementColor(view.element)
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
	if not staffDrawn() then
		toast(if staffOwned() then Hotbar.errorTexts.staff_stowed else Hotbar.errorTexts.no_staff)
		return
	end
	if view.locked ~= nil then
		if view.def.spellSlot == "slot3" then
			task.spawn(function()
				local ok, res = pcall(function(): ActionResult
					return requestBuySlot3:InvokeServer()
				end)
				if not ok then
					toast("Нет связи с сервером")
				elseif not res.ok then
					toast("Слот R откроется за Robux (настройте GamePassId)")
				else
					toast("Слот 3 (R) открыт!")
				end
			end)
			return
		end
		toast(if view.def.spellSlot == nil then "Слот пока недоступен" else "Откроется: " .. view.locked)
		return
	end
	if not view.hasSpell or view.def.spellSlot == nil then
		toast("Собери заклинание в конструкторе (меню M)")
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
	local slotCount = math.max(2, #Hotbar.slots)
	holder.Size = UDim2.fromOffset(slotCount * SLOT_SIZE + (slotCount - 1) * SLOT_GAP, SLOT_SIZE * 2 + SLOT_GAP)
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

	-- The staff slot: a plain square with a staff drawn in it, no number.
	staffButton = Instance.new("TextButton")
	staffButton.Name = "StaffSlot"
	staffButton.AutoButtonColor = false
	staffButton.Text = ""
	staffButton.AnchorPoint = Vector2.new(0.5, 1)
	staffButton.Position = UDim2.fromScale(0.5, 1)
	staffButton.Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
	staffButton.BackgroundColor3 = COLORS.panel
	staffButton.BorderSizePixel = 0
	staffButton.Parent = holder
	corner(staffButton, 9)
	paintSlotFill(staffButton)
	UiTheme.cornerDiamonds(staffButton, 6, COLORS.stroke)
	staffStroke = Instance.new("UIStroke")
	staffStroke.Color = COLORS.ember
	staffStroke.Thickness = 1.5
	staffStroke.Parent = staffButton

	staffGlow = Instance.new("Frame")
	staffGlow.Size = UDim2.fromScale(1, 1)
	staffGlow.BackgroundColor3 = COLORS.gold
	staffGlow.BackgroundTransparency = 0.88
	staffGlow.BorderSizePixel = 0
	staffGlow.Visible = false
	staffGlow.Parent = staffButton
	corner(staffGlow, 9)
	-- The glow of a drawn staff breathes slowly (an engine tween, no per-frame code).
	UiTheme.breathe(staffGlow, "BackgroundTransparency", 0.9, 0.68, 1.6)

	-- Staff icon from three simple shapes: shaft, ring, crystal.
	local shaft = Instance.new("Frame")
	shaft.AnchorPoint = Vector2.new(0.5, 0.5)
	shaft.Position = UDim2.fromScale(0.5, 0.56)
	shaft.Size = UDim2.fromOffset(4, 34)
	shaft.Rotation = 28
	shaft.BackgroundColor3 = Color3.fromRGB(150, 108, 66)
	shaft.BorderSizePixel = 0
	shaft.Parent = staffButton
	corner(shaft, 2)
	local crystal = Instance.new("Frame")
	crystal.AnchorPoint = Vector2.new(0.5, 0.5)
	crystal.Position = UDim2.new(0.5, 8, 0.5, -17)
	crystal.Size = UDim2.fromOffset(11, 11)
	crystal.Rotation = 45
	crystal.BackgroundColor3 = COLORS.focus
	UiTheme.breathe(crystal, "BackgroundTransparency", 0, 0.4, 2.2)
	crystal.BorderSizePixel = 0
	crystal.Parent = staffButton
	corner(crystal, 2)

	staffButton.Activated:Connect(function()
		if not staffOwned() then
			toast(Hotbar.errorTexts.no_staff)
			return
		end
		StaffController.Toggle()
	end)

	-- Spell slots above it.
	spellRow = Instance.new("Frame")
	spellRow.Name = "SpellRow"
	spellRow.AnchorPoint = Vector2.new(0.5, 1)
	spellRow.Position = UDim2.new(0.5, 0, 1, -(SLOT_SIZE + SLOT_GAP))
	spellRow.Size = UDim2.fromOffset(#Hotbar.slots * SLOT_SIZE + (#Hotbar.slots - 1) * SLOT_GAP, SLOT_SIZE)
	spellRow.BackgroundTransparency = 1
	spellRow.Visible = false
	spellRow.Parent = holder

	local touchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	for i, def in Hotbar.slots do
		local button = Instance.new("TextButton")
		button.Name = "Spell" .. def.index
		button.AutoButtonColor = false
		button.Text = ""
		button.Position = UDim2.fromOffset((i - 1) * (SLOT_SIZE + SLOT_GAP), 0)
		button.Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
		button.BackgroundColor3 = COLORS.panel
		button.BorderSizePixel = 0
		button.ClipsDescendants = true
		button.Parent = spellRow
		corner(button, 9)
		paintSlotFill(button)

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

		local keyLabel = newLabel(button, 12, COLORS.gold, true)
		keyLabel.Position = UDim2.fromOffset(5, 2)
		keyLabel.Size = UDim2.fromOffset(16, 14)
		keyLabel.TextXAlignment = Enum.TextXAlignment.Left
		keyLabel.Text = def.keyText
		keyLabel.Visible = not touchOnly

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
			element = nil,
		}
		views[i] = view
		button.Activated:Connect(function()
			castSlot(view)
		end)
	end
end

function HotbarController.Start(remotes: Folder)
	requestCast = remotes:WaitForChild("RequestCast") :: RemoteFunction
	requestBuySlot3 = remotes:WaitForChild("RequestBuySlot3") :: RemoteFunction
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

	local player = Players.LocalPlayer
	player:GetAttributeChangedSignal("StaffDrawn"):Connect(render)
	player:GetAttributeChangedSignal("StaffOwned"):Connect(render)
	Workspace:GetAttributeChangedSignal("DevNoStaffRequired"):Connect(render)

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
