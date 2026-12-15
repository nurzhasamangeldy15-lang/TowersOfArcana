--!strict

--[[
	"You entered ..." banner at the top centre of the screen (like many MMORPGs): a short title that fades in,
	stays a couple of seconds and fades out. Purely visual. Checks the position a few times a second; the same
	place is not announced again within REPEAT_COOLDOWN seconds (no spam on a border).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Places = require(game:GetService("ReplicatedStorage").Shared.Config.Places)
local UiTheme = require(script.Parent.UiTheme)

local CHECK_INTERVAL = 0.25
local REPEAT_COOLDOWN = 45
local FADE_IN = 0.5
local HOLD = 2.6
local FADE_OUT = 1.0

local GOLD = Color3.fromRGB(232, 200, 130)

local PlaceBannerController = {}

local titleLabel: TextLabel
local subtitleLabel: TextLabel
local lineFrame: Frame
local diamondFrame: Frame
local currentId: string? = nil
local lastShownAt: { [string]: number } = {}
local showToken = 0

local function setTransparency(value: number)
	titleLabel.TextTransparency = value
	titleLabel.TextStrokeTransparency = 0.5 + value * 0.5
	subtitleLabel.TextTransparency = value
	subtitleLabel.TextStrokeTransparency = 0.6 + value * 0.4
	lineFrame.BackgroundTransparency = 0.3 + value * 0.7
	diamondFrame.BackgroundTransparency = 0.1 + value * 0.9
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "PlaceBanner"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 5
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.Position = UDim2.new(0.5, 0, 0, 56)
	holder.Size = UDim2.fromOffset(420, 72)
	holder.BackgroundTransparency = 1
	holder.Parent = gui

	titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(1, 0, 0, 36)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = UiTheme.TITLE_FONT
	titleLabel.TextSize = 30
	titleLabel.TextColor3 = GOLD
	titleLabel.TextStrokeColor3 = Color3.fromRGB(10, 8, 8)
	titleLabel.Parent = holder
	UiTheme.goldText(titleLabel)

	lineFrame = Instance.new("Frame")
	lineFrame.AnchorPoint = Vector2.new(0.5, 0)
	lineFrame.Position = UDim2.new(0.5, 0, 0, 41)
	lineFrame.Size = UDim2.fromOffset(260, 1)
	lineFrame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	lineFrame.BorderSizePixel = 0
	lineFrame.Parent = holder
	-- The rule fades out toward both ends; a diamond sits in the middle.
	local lineGradient = Instance.new("UIGradient")
	lineGradient.Color = ColorSequence.new(UiTheme.C.gold, UiTheme.C.goldBright)
	lineGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	lineGradient.Parent = lineFrame
	diamondFrame = UiTheme.diamond(holder, 7, UiTheme.C.gold, Vector2.new(0.5, 0.5), UDim2.new(0.5, 0, 0, 41))

	subtitleLabel = Instance.new("TextLabel")
	subtitleLabel.Position = UDim2.fromOffset(0, 47)
	subtitleLabel.Size = UDim2.new(1, 0, 0, 18)
	subtitleLabel.BackgroundTransparency = 1
	subtitleLabel.Font = UiTheme.BODY_FONT
	subtitleLabel.TextSize = 14
	subtitleLabel.TextColor3 = Color3.fromRGB(214, 198, 168)
	subtitleLabel.TextStrokeColor3 = Color3.fromRGB(10, 8, 8)
	subtitleLabel.Parent = holder

	setTransparency(1)
end

local function show(place: Places.Place)
	showToken += 1
	local token = showToken
	titleLabel.Text = place.title
	subtitleLabel.Text = place.subtitle or ""
	subtitleLabel.Visible = place.subtitle ~= nil
	setTransparency(1)

	local value = Instance.new("NumberValue")
	value.Value = 1
	value.Changed:Connect(function(v: number)
		if token == showToken then
			setTransparency(v)
		end
	end)
	local tweenIn = TweenService:Create(value, TweenInfo.new(FADE_IN, Enum.EasingStyle.Sine), { Value = 0 })
	tweenIn:Play()
	task.delay(FADE_IN + HOLD, function()
		if token ~= showToken then
			value:Destroy()
			return
		end
		local tweenOut = TweenService:Create(value, TweenInfo.new(FADE_OUT, Enum.EasingStyle.Sine), { Value = 1 })
		tweenOut:Play()
		tweenOut.Completed:Wait()
		value:Destroy()
	end)
end

function PlaceBannerController.Start(_remotes: Folder)
	build()
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed < CHECK_INTERVAL then
			return
		end
		elapsed = 0
		local character = Players.LocalPlayer.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if root == nil or not root:IsA("BasePart") then
			return
		end
		local place = Places.Find(root.Position)
		local id = if place then place.id else nil
		if id == currentId then
			return
		end
		currentId = id
		if place ~= nil then
			local now = os.clock()
			if now - (lastShownAt[place.id] or -math.huge) >= REPEAT_COOLDOWN then
				lastShownAt[place.id] = now
				show(place)
			end
		end
	end)
end

return PlaceBannerController
