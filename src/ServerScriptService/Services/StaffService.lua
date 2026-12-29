--!strict

--[[
	Staff in hand or on the back (docs/STAFF_ENTITY.md). A player who holds the starter staff
	(Shared/StaffOwnership.lua, from quest 0) carries its model; everybody sees it.
	  - Equipped: in the right hand with a temporary arm pose; stowed: on the back (key 1 / Z / the hotbar staff slot).
	  - The staff starts stowed (also after respawn); spells need it drawn (cast gate "staff_stowed").
	  - Casting needs a staff, checked on the SERVER in CombatService:RequestCast through SetCastGate
	    (Shared/StaffRules.lua). Replicated attributes StaffOwned / StaffDrawn on the player drive the client hotbar.
	  - Developer mode: in Studio only, set Workspace attribute DevNoStaffRequired = true to cast without a staff.
	Model: "EquippedStaff". A real model in ReplicatedStorage/Assets/Staves/<staffId> (PrimaryPart "Handle")
	replaces the placeholder. Animation ids go in Config/StaffLooks.lua; until set, a procedural pose is used.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local Types = require(ReplicatedStorage.Shared.Types)
local StaffData = require(ReplicatedStorage.Shared.StaffData)
local StaffLooks = require(ReplicatedStorage.Shared.Config.StaffLooks)
local StaffOwnership = require(ReplicatedStorage.Shared.StaffOwnership)
local StaffRules = require(ReplicatedStorage.Shared.StaffRules)
local CombatService = require(script.Parent.CombatService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local QuestService = require(script.Parent.QuestService)

type ActionResult = Types.ActionResult

local MODEL_NAME = "EquippedStaff"
local TOGGLE_COOLDOWN = 0.4

local StaffService = {
	Name = "StaffService",
}

local started = false
-- nil = never touched = stowed: the character walks around with the staff on its back until it draws it.
local stowed: { [Player]: boolean } = {}

local function isStowed(player: Player): boolean
	return stowed[player] ~= false
end
local tracks: { [Player]: { [string]: AnimationTrack } } = {}
local lastToggleAt: { [Player]: number } = {}
local shoulderBase: { [Motor6D]: CFrame } = {}

-- ---------- model ----------

local function handOf(character: Model): BasePart?
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if hand and hand:IsA("BasePart") then
		return hand
	end
	return nil
end

local function torsoOf(character: Model): BasePart?
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	if torso and torso:IsA("BasePart") then
		return torso
	end
	return nil
end

local function shoulderOf(character: Model): Motor6D?
	local motor = character:FindFirstChild("RightShoulder", true)
	if motor and motor:IsA("Motor6D") then
		return motor
	end
	return nil
end

local function makePart(model: Model, name: string, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.Anchored = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = model
	return part
end

local function buildPlaceholder(staffId: string): Model
	local look = StaffLooks.defs[staffId] or StaffLooks.defs[StaffLooks.fallbackId]
	local model = Instance.new("Model")
	model.Name = MODEL_NAME

	local handle = makePart(model, "Handle", Vector3.new(0.32, look.length, 0.32), look.shaftColor, Enum.Material.Wood)
	model.PrimaryPart = handle
	local top = look.length / 2

	local function attach(part: Part, cframeOffset: CFrame)
		part.CFrame = handle.CFrame * cframeOffset
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = part
		weld.Parent = part
	end

	attach(makePart(model, "Cap", Vector3.new(0.55, 0.38, 0.55), look.capColor, Enum.Material.Metal), CFrame.new(0, top + 0.08, 0))
	-- Twisted twin wooden/iron prongs cradling the floating blue crystal
	attach(makePart(model, "ProngL", Vector3.new(0.2, 0.9, 0.2), look.capColor, Enum.Material.Metal), CFrame.new(-0.34, top + 0.58, 0) * CFrame.Angles(0, 0, -0.28))
	attach(makePart(model, "ProngR", Vector3.new(0.2, 0.9, 0.2), look.capColor, Enum.Material.Metal), CFrame.new(0.34, top + 0.58, 0) * CFrame.Angles(0, 0, 0.28))
	attach(makePart(model, "Claw", Vector3.new(0.68, 0.18, 0.68), look.capColor, Enum.Material.Metal), CFrame.new(0, top + 0.32, 0))
	local crystal = makePart(model, "Crystal", Vector3.new(0.46, 1.0, 0.46), look.crystalColor, Enum.Material.Glass)
	crystal.Transparency = 0.18
	crystal.Reflectance = 0.25
	attach(crystal, CFrame.new(0, top + 0.86, 0) * CFrame.Angles(0, math.pi / 4, 0))
	attach(makePart(model, "Foot", Vector3.new(0.42, 0.35, 0.42), look.capColor, Enum.Material.Metal), CFrame.new(0, -top - 0.05, 0))

	local light = Instance.new("PointLight")
	light.Color = look.crystalColor
	light.Range = look.glowRange
	light.Brightness = look.glowBrightness
	light.Shadows = false
	light.Parent = crystal
	return model
end

local MODEL_ALIASES: { [string]: { string } } = {
	starter_staff = { "starter_staff", "starter_magic_staff", "StarterMagicStaff", "Starter_Magic_Staff", "beginner_magic_staff" },
}

local function findCustomAsset(staffId: string): Instance?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	if not assets then
		return nil
	end
	local containers: { Instance } = {}
	local staves = assets:FindFirstChild("Staves")
	if staves then
		table.insert(containers, staves)
	end
	local models = assets:FindFirstChild("Models")
	if models then
		local modelStaves = models:FindFirstChild("Staves")
		if modelStaves then
			table.insert(containers, modelStaves)
		end
		table.insert(containers, models)
	end

	local names = MODEL_ALIASES[staffId] or { staffId }
	for _, container in containers do
		for _, candidateName in names do
			local found = container:FindFirstChild(candidateName)
			if found and (found:IsA("Model") or found:IsA("BasePart")) then
				return found
			end
		end
	end
	return nil
end

local function pickPrimaryHandle(model: Model): BasePart?
	if model.PrimaryPart then
		return model.PrimaryPart
	end
	for _, preferred in { "Handle", "leather_grip", "LeatherGrip", "Grip", "shaft", "Shaft" } do
		local found = model:FindFirstChild(preferred, true)
		if found and found:IsA("BasePart") then
			return found
		end
	end
	local biggest: BasePart? = nil
	local biggestVol = -1
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local vol = d.Size.Magnitude
			if vol > biggestVol then
				biggest = d
				biggestVol = vol
			end
		end
	end
	return biggest
end

local function stripEmptySurfaceAppearance(part: BasePart): boolean
	local hasImageTexture = part:IsA("MeshPart") and part.TextureID ~= ""
	for _, child in part:GetChildren() do
		if child:IsA("SurfaceAppearance") then
			if child.ColorMap ~= "" then
				hasImageTexture = true
			else
				-- Blank SurfaceAppearance exported from GLB materials hides BasePart.Color as flat grey
				child:Destroy()
			end
		end
	end
	return hasImageTexture
end

local function applyUntexturedPartLook(part: BasePart, look: StaffLooks.Look)
	if stripEmptySurfaceAppearance(part) then
		return
	end
	local lowerName = string.lower(part.Name)
	if string.find(lowerName, "crystal", 1, true) or string.find(lowerName, "mana_ring", 1, true) or string.find(lowerName, "orb", 1, true) or string.find(lowerName, "gem", 1, true) then
		part.Color = look.crystalColor
		part.Material = Enum.Material.Glass
		part.Transparency = 0.18
		part.Reflectance = 0.25
	elseif string.find(lowerName, "leather", 1, true) or string.find(lowerName, "grip", 1, true) or string.find(lowerName, "wrap", 1, true) then
		part.Color = Color3.fromRGB(54, 34, 24)
		part.Material = Enum.Material.Leather
	elseif string.find(lowerName, "shaft", 1, true) or string.find(lowerName, "wood", 1, true) or string.find(lowerName, "handle", 1, true) then
		part.Color = look.shaftColor
		part.Material = Enum.Material.Wood
	elseif
		string.find(lowerName, "holder", 1, true)
		or string.find(lowerName, "ferrule", 1, true)
		or string.find(lowerName, "band", 1, true)
		or string.find(lowerName, "collar", 1, true)
		or string.find(lowerName, "metal", 1, true)
		or string.find(lowerName, "cap", 1, true)
	then
		part.Color = Color3.fromRGB(70, 78, 92)
		part.Material = Enum.Material.Metal
	end
end

function StaffService.PrepareCustomModel(rawTemplate: Instance, staffId: string): Model?
	local cloneModel: Model
	if rawTemplate:IsA("Model") then
		cloneModel = rawTemplate:Clone()
	elseif rawTemplate:IsA("BasePart") then
		cloneModel = Instance.new("Model")
		local clonedPart = rawTemplate:Clone()
		clonedPart.Name = "Handle"
		clonedPart.Parent = cloneModel
		cloneModel.PrimaryPart = clonedPart
	else
		return nil
	end

	cloneModel.Name = MODEL_NAME
	local look = StaffLooks.defs[staffId] or StaffLooks.defs[StaffLooks.fallbackId]
	local _, preBbSize = cloneModel:GetBoundingBox()
	if preBbSize.Y > 0.1 and (preBbSize.Y < look.length * 0.65 or preBbSize.Y > look.length * 1.35) then
		cloneModel:ScaleTo(cloneModel:GetScale() * (look.length / preBbSize.Y))
	end

	local handle = pickPrimaryHandle(cloneModel)
	if not handle then
		cloneModel:Destroy()
		return nil
	end
	cloneModel.PrimaryPart = handle
	local crystalAnchor: BasePart? = nil

	for _, descendant in cloneModel:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.Massless = true
			descendant.Anchored = false
			if descendant ~= handle then
				local alreadyWelded = false
				for _, child in descendant:GetChildren() do
					if child:IsA("WeldConstraint") and (child.Part0 == handle or child.Part1 == handle) then
						alreadyWelded = true
						break
					end
				end
				if not alreadyWelded then
					local w = Instance.new("WeldConstraint")
					w.Name = "StaffPartWeld"
					w.Part0 = handle
					w.Part1 = descendant
					w.Parent = descendant
				end
			end

			applyUntexturedPartLook(descendant, look)

			local lowerName = string.lower(descendant.Name)
			if string.find(lowerName, "crystal", 1, true) or string.find(lowerName, "mana_ring", 1, true) then
				crystalAnchor = crystalAnchor or descendant
			end
		end
	end

	if not cloneModel:FindFirstChildOfClass("PointLight") and not (handle:FindFirstChildOfClass("PointLight")) then
		local lightTarget = crystalAnchor or handle
		if not lightTarget:FindFirstChildOfClass("PointLight") then
			local light = Instance.new("PointLight")
			light.Color = look.crystalColor
			light.Range = look.glowRange
			light.Brightness = look.glowBrightness
			light.Shadows = false
			light.Parent = lightTarget
		end
	end

	return cloneModel
end

local function buildModel(staffId: string): Model
	local custom = findCustomAsset(staffId)
	if custom then
		local prepared = StaffService.PrepareCustomModel(custom, staffId)
		if prepared then
			return prepared
		end
	end
	return buildPlaceholder(staffId)
end

-- ---------- pose (temporary, replaced by real animations) ----------

local function setArmPose(character: Model, degrees: number)
	if not StaffLooks.proceduralPose.enabled then
		return
	end
	local motor = shoulderOf(character)
	if not motor then
		return
	end
	local base = shoulderBase[motor]
	if not base then
		base = motor.C0
		shoulderBase[motor] = base
		motor.Destroying:Connect(function()
			shoulderBase[motor] = nil
		end)
	end
	motor.C0 = base * CFrame.Angles(math.rad(degrees), 0, 0)
end

-- ---------- attach ----------

-- Puts the staff in the hand (equipped) or on the back (stowed). Replaces the previous grip weld.
local function place(character: Model, model: Model, isStowed: boolean)
	local handle = model.PrimaryPart
	if not handle then
		return
	end
	local old = handle:FindFirstChild("StaffGrip")
	if old then
		old:Destroy()
	end
	local anchorPart = if isStowed then torsoOf(character) else handOf(character)
	if not anchorPart then
		return
	end

	local bbCf, bbSize = model:GetBoundingBox()
	local bbCenterInHandle = handle.CFrame:PointToObjectSpace(bbCf.Position)
	local length = math.max(bbSize.Y, handle.Size.Y)
	local gripOffsetFromCenter: number
	local grip: CFrame
	if isStowed then
		gripOffsetFromCenter = bbCenterInHandle.Y
		grip = CFrame.new(StaffLooks.back.offset)
			* CFrame.Angles(0, 0, math.rad(StaffLooks.back.tiltDegrees))
			* CFrame.new(0, -gripOffsetFromCenter, 0)
	else
		local gripPart = model:FindFirstChild("leather_grip", true)
		if gripPart and gripPart:IsA("BasePart") then
			gripOffsetFromCenter = handle.CFrame:PointToObjectSpace(gripPart.Position).Y
		else
			local distFromBottom = math.min(StaffLooks.gripFromBottom, length * 0.45)
			gripOffsetFromCenter = bbCenterInHandle.Y - length / 2 + distFromBottom
		end
		grip = CFrame.new(0, -0.3, 0)
			* CFrame.Angles(math.rad(-StaffLooks.gripTiltDegrees), 0, 0)
			* CFrame.new(0, -gripOffsetFromCenter, 0)
	end
	model:PivotTo(anchorPart.CFrame * grip)
	local weld = Instance.new("WeldConstraint")
	weld.Name = "StaffGrip"
	weld.Part0 = anchorPart
	weld.Part1 = handle
	weld.Parent = handle
	setArmPose(character, if isStowed then 0 else StaffLooks.proceduralPose.holdDegrees)
end

-- ---------- animations (by asset id) ----------

local function track(player: Player, key: string): AnimationTrack?
	local id = (StaffLooks.animations :: any)[key] :: string?
	if id == nil or id == "" then
		return nil
	end
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local animator = if humanoid then humanoid:FindFirstChildOfClass("Animator") else nil
	if not animator then
		return nil
	end
	local perPlayer = tracks[player]
	if not perPlayer then
		perPlayer = {}
		tracks[player] = perPlayer
	end
	local existing = (perPlayer :: any)[key] :: AnimationTrack?
	if existing and existing.Parent == animator then
		return existing
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = id
	local loaded = animator:LoadAnimation(animation)
	if key == "idle" then
		loaded.Priority = Enum.AnimationPriority.Idle
		loaded.Looped = true
	elseif key == "run" then
		loaded.Priority = Enum.AnimationPriority.Movement
		loaded.Looped = true
	else
		loaded.Priority = Enum.AnimationPriority.Action
	end
	(perPlayer :: any)[key] = loaded
	return loaded
end

local function playOnce(player: Player, key: string)
	local t = track(player, key)
	if t then
		t:Play()
	end
end

local function castPose(player: Player)
	local character = player.Character
	if not character or not StaffLooks.proceduralPose.enabled then
		return
	end
	if StaffLooks.animations.cast ~= "" then
		return
	end
	setArmPose(character, StaffLooks.proceduralPose.castDegrees)
	task.delay(StaffLooks.proceduralPose.castSeconds, function()
		if character.Parent and character:FindFirstChild(MODEL_NAME) and not isStowed(player) then
			setArmPose(character, StaffLooks.proceduralPose.holdDegrees)
		end
	end)
end

-- ---------- ownership and state ----------

local function owns(player: Player): boolean
	local profile = PlayerDataService:GetProfile(player)
	return profile ~= nil and StaffOwnership.OwnsStarterStaff(profile)
end

local function devBypass(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute("DevNoStaffRequired") == true
end

function StaffService:Refresh(player: Player)
	local character = player.Character
	local profile = PlayerDataService:GetProfile(player)
	if not character or not character.Parent or not profile then
		return
	end
	local existing = character:FindFirstChild(MODEL_NAME)
	player:SetAttribute("StaffOwned", StaffOwnership.OwnsStarterStaff(profile))
	player:SetAttribute("StaffDrawn", not isStowed(player))
	if StaffOwnership.OwnsStarterStaff(profile) then
		if existing and existing:IsA("Model") then
			return
		end
		local def = StaffData.GetDefForSlot("primary")
		local model = buildModel(def.id)
		place(character, model, isStowed(player))
		model.Parent = character
		local idle = track(player, "idle")
		if idle and not isStowed(player) then
			idle:Play()
		end
	elseif existing then
		existing:Destroy()
		setArmPose(character, 0)
	end
end

local function setStowed(player: Player, value: boolean)
	stowed[player] = value
	player:SetAttribute("StaffDrawn", not value)
	local character = player.Character
	local model = if character then character:FindFirstChild(MODEL_NAME) else nil
	if character and model and model:IsA("Model") then
		place(character, model, value)
		if value then
			local idle = track(player, "idle")
			if idle then
				idle:Stop()
			end
		else
			playOnce(player, "equip")
			local idle = track(player, "idle")
			if idle then
				idle:Play()
			end
		end
	end
end

local function castGate(player: Player): ActionResult
	local decision = StaffRules.CanCast(owns(player), isStowed(player), devBypass())
	if not decision.ok then
		return { ok = false, error = decision.error or "no_staff" }
	end
	return { ok = true }
end

function StaffService:Init() end

function StaffService:Start()
	if started then
		return
	end
	started = true

	CombatService:SetCastGate(castGate)
	CombatService.SpellCast:Connect(function(player: any)
		castPose(player)
		playOnce(player, "cast")
	end)
	QuestService.StateChanged:Connect(function(player: any)
		StaffService:Refresh(player)
	end)

	local toggle = ReplicatedStorage:FindFirstChild(Net.FolderName)
	local remote = if toggle then toggle:FindFirstChild("RequestStaffToggle") else nil
	if remote and remote:IsA("RemoteFunction") then
		remote.OnServerInvoke = function(player: Player): ActionResult
			local now = os.clock()
			if now - (lastToggleAt[player] or 0) < TOGGLE_COOLDOWN then
				return { ok = false, error = "rate_limited" }
			end
			lastToggleAt[player] = now
			local newState = StaffRules.Toggle(owns(player), isStowed(player))
			if newState == nil then
				return { ok = false, error = "no_staff" }
			end
			setStowed(player, newState)
			return { ok = true }
		end
	end

	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character: Model)
			tracks[player] = nil
			stowed[player] = nil -- every new body starts with the staff on the back
			player:SetAttribute("StaffDrawn", false)
			character:WaitForChild("Humanoid", 10)
			for _ = 1, 40 do
				if PlayerDataService:GetProfile(player) ~= nil then
					break
				end
				task.wait(0.25)
			end
			if character.Parent then
				StaffService:Refresh(player)
				local humanoid = character:FindFirstChildOfClass("Humanoid")
				if humanoid then
					humanoid.Running:Connect(function(speed: number)
						local run = track(player, "run")
						if run and character:FindFirstChild(MODEL_NAME) and not isStowed(player) then
							if speed > 1 then
								if not run.IsPlaying then
									run:Play()
								end
							else
								run:Stop()
							end
						end
					end)
				end
			end
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		tracks[player] = nil
		stowed[player] = nil
		lastToggleAt[player] = nil
	end)
end

function StaffService:OnPlayerReady(player: Player)
	StaffService:Refresh(player)
end

return StaffService
