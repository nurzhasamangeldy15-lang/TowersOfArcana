--!strict

local Players = game:GetService("Players")

local Types = require(game:GetService("ReplicatedStorage").Shared.Types)
local UiTheme = require(script.Parent:WaitForChild("UiTheme") :: ModuleScript)

type SiegeSnapshot = Types.SiegeSnapshot

local SiegeController = {}

local localPlayer = Players.LocalPlayer

function SiegeController.Start(remotes: Folder)
	local siegeRemote = remotes:WaitForChild("SiegeState") :: RemoteEvent

	local gui: ScreenGui? = nil
	local banner: Frame? = nil
	local titleLabel: TextLabel? = nil
	local detailLabel: TextLabel? = nil

	local function ensureUi()
		if gui and gui.Parent then
			return
		end
		local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
		if not playerGui then
			return
		end

		local screen = Instance.new("ScreenGui")
		screen.Name = "SiegeHud"
		screen.ResetOnSpawn = false
		screen.DisplayOrder = 15
		screen.Parent = playerGui
		gui = screen

		local frame = Instance.new("Frame")
		frame.Name = "SiegeBanner"
		frame.Size = UDim2.fromOffset(380, 68)
		frame.Position = UDim2.new(0.5, -190, 0, 14)
		frame.BackgroundColor3 = UiTheme.C.panelBottom
		frame.BackgroundTransparency = 0.15
		frame.BorderSizePixel = 0
		frame.Visible = false
		frame.Parent = screen
		banner = frame

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = frame

		local stroke = Instance.new("UIStroke")
		stroke.Color = UiTheme.C.gold
		stroke.Thickness = 1.5
		stroke.Parent = frame

		local title = Instance.new("TextLabel")
		title.Name = "Title"
		title.Size = UDim2.new(1, -20, 0, 26)
		title.Position = UDim2.fromOffset(10, 6)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBold
		title.TextSize = 17
		title.TextColor3 = UiTheme.C.goldBright
		title.Text = ""
		title.Parent = frame
		titleLabel = title

		local detail = Instance.new("TextLabel")
		detail.Name = "Detail"
		detail.Size = UDim2.new(1, -20, 0, 24)
		detail.Position = UDim2.fromOffset(10, 34)
		detail.BackgroundTransparency = 1
		detail.Font = Enum.Font.Gotham
		detail.TextSize = 14
		detail.TextColor3 = UiTheme.C.text
		detail.Text = ""
		detail.Parent = frame
		detailLabel = detail
	end

	siegeRemote.OnClientEvent:Connect(function(snapshot: any)
		if typeof(snapshot) ~= "table" then
			return
		end
		local data = snapshot :: SiegeSnapshot
		ensureUi()
		if not banner or not titleLabel or not detailLabel then
			return
		end
		if not data.active then
			banner.Visible = false
			return
		end
		banner.Visible = true
		titleLabel.Text = data.title or string.format("Осада Убежища — Фаза %d", data.phase)
		detailLabel.Text = data.message or string.format("Волна %d/%d • Осталось врагов: %d", data.wave, data.totalWaves, data.enemiesRemaining)
	end)
end

return SiegeController
