--!strict

--[[
	Player damage feedback: a red screen flash and a red number above the player's head when
	health drops, a blue number when the shield absorbs a hit.
	Client only: derived from CombatState snapshots, no server changes needed.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local sharedFolder = ReplicatedStorage:WaitForChild("Shared")
sharedFolder:WaitForChild("Types")

local Types = require(ReplicatedStorage.Shared.Types)

type CombatSnapshot = Types.CombatSnapshot

local HEALTH_COLOR = Color3.fromRGB(255, 80, 80)
local SHIELD_COLOR = Color3.fromRGB(120, 200, 255)
local NUMBER_DURATION = 1.0
local MIN_SHOWN_DAMAGE = 1

local PlayerDamageFeedbackController = {}

local flashFrame: Frame? = nil
local lastHealth: number? = nil
local lastShield = 0
local lastShieldRemaining = 0

local function ensureFlashFrame(): Frame?
	if flashFrame and flashFrame.Parent then
		return flashFrame
	end
	local player = Players.LocalPlayer
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return nil
	end
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "PlayerDamageFlash"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 50
	screenGui.Parent = playerGui

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromRGB(190, 20, 20)
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Active = false
	frame.Parent = screenGui
	flashFrame = frame
	return frame
end

local function flashScreen(strength: number)
	local frame = ensureFlashFrame()
	if not frame then
		return
	end
	-- Bigger hits flash stronger, but never fully cover the screen.
	local startTransparency = math.clamp(0.8 - strength * 0.01, 0.45, 0.75)
	frame.BackgroundTransparency = startTransparency
	TweenService:Create(frame, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		BackgroundTransparency = 1,
	}):Play()
end

local function spawnNumber(text: string, color: Color3)
	local character = Players.LocalPlayer.Character
	local rootPart = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not rootPart or not rootPart:IsA("BasePart") then
		return
	end

	local anchor = Instance.new("Part")
	anchor.Name = "PlayerDamageNumber"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	local startPos = rootPart.Position + Vector3.new(math.random(-6, 6) * 0.1, 3.2, math.random(-6, 6) * 0.1)
	anchor.CFrame = CFrame.new(startPos)
	anchor.Parent = Workspace
	Debris:AddItem(anchor, NUMBER_DURATION + 0.3)

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(120, 40)
	billboard.AlwaysOnTop = true
	billboard.Adornee = anchor
	billboard.Parent = anchor

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 22
	label.TextColor3 = color
	label.TextStrokeColor3 = Color3.fromRGB(16, 12, 20)
	label.TextStrokeTransparency = 0.2
	label.Text = text
	label.Parent = billboard

	TweenService:Create(anchor, TweenInfo.new(NUMBER_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CFrame = CFrame.new(startPos + Vector3.new(0, 2.5, 0)),
	}):Play()
	TweenService:Create(label, TweenInfo.new(NUMBER_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
end

local function onCombatState(snapshot: CombatSnapshot)
	local previousHealth = lastHealth
	local previousShield = lastShield
	local previousShieldRemaining = lastShieldRemaining
	lastHealth = snapshot.health
	lastShield = snapshot.shield
	lastShieldRemaining = snapshot.shieldRemaining

	if previousHealth == nil then
		return
	end

	local healthLost = previousHealth - snapshot.health
	if healthLost >= MIN_SHOWN_DAMAGE then
		flashScreen(healthLost)
		spawnNumber("-" .. tostring(math.floor(healthLost + 0.5)), HEALTH_COLOR)
	end

	-- Shield absorbed a hit: it dropped while it was still going to last (not a plain expiry).
	local shieldLost = previousShield - snapshot.shield
	if shieldLost >= MIN_SHOWN_DAMAGE and previousShieldRemaining > 0.6 then
		spawnNumber("-" .. tostring(math.floor(shieldLost + 0.5)), SHIELD_COLOR)
	end
end

function PlayerDamageFeedbackController.Start(remotes: Folder)
	local combatStateRemote = remotes:WaitForChild("CombatState") :: RemoteEvent
	combatStateRemote.OnClientEvent:Connect(function(snapshot: CombatSnapshot)
		if typeof(snapshot) ~= "table" then
			return
		end
		onCombatState(snapshot)
	end)
end

return PlayerDamageFeedbackController
