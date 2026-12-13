--!strict

--[[
	Staff in the hand (docs/STAFF_ENTITY.md, visual part of S2). A player who holds the starter staff
	(Shared/StaffOwnership.lua, from quest 0) carries its model in the right hand; everybody sees it.
	The model is rebuilt when the character spawns and removed if ownership is lost.
	Model: a Model "EquippedStaff" welded to the hand. A real model in ReplicatedStorage/Assets/Staves/<staffId>
	(PrimaryPart "Handle") replaces the placeholder. The staff carries no gameplay logic: spells still cast
	through the existing combat code; this service only shows the staff and plays an optional cast animation.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local StaffData = require(ReplicatedStorage.Shared.StaffData)
local StaffLooks = require(ReplicatedStorage.Shared.Config.StaffLooks)
local StaffOwnership = require(ReplicatedStorage.Shared.StaffOwnership)
local CombatService = require(script.Parent.CombatService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local QuestService = require(script.Parent.QuestService)

local MODEL_NAME = "EquippedStaff"

local StaffService = {
	Name = "StaffService",
}

local started = false
local castTracks: { [Player]: AnimationTrack } = {}

local function handOf(character: Model): BasePart?
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if hand and hand:IsA("BasePart") then
		return hand
	end
	return nil
end

local function makePart(model: Model, name: string, size: Vector3, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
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
	if shape then
		part.Shape = shape
	end
	part.Parent = model
	return part
end

-- Placeholder staff: shaft along Y (Handle), metal cap and crystal on top, bound with WeldConstraints.
local function buildPlaceholder(staffId: string): Model
	local look = StaffLooks.defs[staffId] or StaffLooks.defs[StaffLooks.fallbackId]
	local model = Instance.new("Model")
	model.Name = MODEL_NAME

	local handle = makePart(model, "Handle", Vector3.new(0.35, look.length, 0.35), look.shaftColor, Enum.Material.Wood)
	model.PrimaryPart = handle
	local top = look.length / 2

	local function attach(part: Part, offsetY: number)
		part.CFrame = handle.CFrame * CFrame.new(0, offsetY, 0)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = part
		weld.Parent = part
	end

	local cap = makePart(model, "Cap", Vector3.new(0.6, 0.45, 0.6), look.capColor, Enum.Material.Metal)
	attach(cap, top + 0.1)
	local crystal = makePart(model, "Crystal", Vector3.new(0.45, 0.9, 0.45), look.crystalColor, Enum.Material.Neon)
	attach(crystal, top + 0.75)
	local claw = makePart(model, "Claw", Vector3.new(0.75, 0.2, 0.75), look.capColor, Enum.Material.Metal)
	attach(claw, top + 0.45)
	local foot = makePart(model, "Foot", Vector3.new(0.45, 0.3, 0.45), look.capColor, Enum.Material.Metal)
	attach(foot, -top - 0.05)

	local light = Instance.new("PointLight")
	light.Color = look.crystalColor
	light.Range = look.glowRange
	light.Brightness = look.glowBrightness
	light.Shadows = false
	light.Parent = crystal
	return model
end

local function buildModel(staffId: string): Model
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local staves = if assets then assets:FindFirstChild("Staves") else nil
	local custom = if staves then staves:FindFirstChild(staffId) else nil
	if custom and custom:IsA("Model") and custom.PrimaryPart then
		local clone = custom:Clone()
		clone.Name = MODEL_NAME
		for _, descendant in clone:GetDescendants() do
			if descendant:IsA("BasePart") then
				descendant.CanCollide = false
				descendant.CanQuery = false
				descendant.CanTouch = false
				descendant.Massless = true
				descendant.Anchored = false
			end
		end
		return clone
	end
	return buildPlaceholder(staffId)
end

local function equip(player: Player, character: Model)
	if character:FindFirstChild(MODEL_NAME) then
		return
	end
	local hand = handOf(character)
	if not hand then
		return
	end
	local def = StaffData.GetDefForSlot("primary")
	local model = buildModel(def.id)
	local handle = model.PrimaryPart
	if not handle then
		model:Destroy()
		return
	end
	-- The hand holds the staff gripFromBottom studs above its lower end, leaning a little forward.
	local length = handle.Size.Y
	local grip = CFrame.new(0, -0.3, 0)
		* CFrame.Angles(math.rad(-StaffLooks.gripTiltDegrees), 0, 0)
		* CFrame.new(0, length / 2 - StaffLooks.gripFromBottom, 0)
	model:PivotTo(hand.CFrame * grip)
	local weld = Instance.new("WeldConstraint")
	weld.Name = "StaffGrip"
	weld.Part0 = hand
	weld.Part1 = handle
	weld.Parent = handle
	model.Parent = character
end

local function unequip(character: Model)
	local existing = character:FindFirstChild(MODEL_NAME)
	if existing then
		existing:Destroy()
	end
end

function StaffService:Refresh(player: Player)
	local character = player.Character
	local profile = PlayerDataService:GetProfile(player)
	if not character or not character.Parent or not profile then
		return
	end
	if StaffOwnership.OwnsStarterStaff(profile) then
		equip(player, character)
	else
		unequip(character)
	end
end

-- Optional cast animation (Config/StaffLooks.castAnimationId). Does nothing until an asset id is set.
local function playCastAnimation(player: Player)
	local id = StaffLooks.castAnimationId
	if id == "" then
		return
	end
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local animator = if humanoid then humanoid:FindFirstChildOfClass("Animator") else nil
	if not animator or not character or not character:FindFirstChild(MODEL_NAME) then
		return
	end
	local track = castTracks[player]
	if not track or track.Parent ~= animator then
		local animation = Instance.new("Animation")
		animation.AnimationId = id
		track = animator:LoadAnimation(animation)
		track.Priority = Enum.AnimationPriority.Action
		castTracks[player] = track
	end
	track:Play()
end

function StaffService:Init() end

function StaffService:Start()
	if started then
		return
	end
	started = true

	QuestService.StateChanged:Connect(function(player: any)
		StaffService:Refresh(player)
	end)
	CombatService.SpellCast:Connect(function(player: any)
		playCastAnimation(player)
	end)

	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character: Model)
			-- Wait for the rig and the saved data, then show the staff.
			character:WaitForChild("Humanoid", 10)
			for _ = 1, 40 do
				if PlayerDataService:GetProfile(player) ~= nil then
					break
				end
				task.wait(0.25)
			end
			if character.Parent then
				StaffService:Refresh(player)
			end
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		castTracks[player] = nil
	end)
end

function StaffService:OnPlayerReady(player: Player)
	StaffService:Refresh(player)
end

return StaffService
