--!strict

--[[
	Client-side smooth atmospheric lighting per region (Stage B):
	- The Refuge: cool dusk blue-slate so glowing Ward Crystals and warm torches pop.
	- Ruined Tower: misty violet-ash gloom.
	- Refuge Siege: stormy crimson haze.
	- Cinder Sanctum: warm volcanic ember (matches SanctumService).
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Places = require(ReplicatedStorage.Shared.Config.Places)

local PlaceLightingController = {}

type MoodPreset = {
	ambient: Color3,
	outdoorAmbient: Color3,
	colorShiftTop: Color3,
	brightness: number,
	atmoColor: Color3,
	atmoDecay: Color3,
	atmoDensity: number,
}

local MOODS: { [string]: MoodPreset } = {
	refuge = {
		ambient = Color3.fromRGB(94, 104, 124),
		outdoorAmbient = Color3.fromRGB(108, 120, 144),
		colorShiftTop = Color3.fromRGB(186, 206, 240),
		brightness = 1.35,
		atmoColor = Color3.fromRGB(168, 188, 218),
		atmoDecay = Color3.fromRGB(98, 114, 142),
		atmoDensity = 0.16,
	},
	ruin = {
		ambient = Color3.fromRGB(72, 64, 86),
		outdoorAmbient = Color3.fromRGB(82, 74, 98),
		colorShiftTop = Color3.fromRGB(168, 152, 208),
		brightness = 1.0,
		atmoColor = Color3.fromRGB(132, 120, 158),
		atmoDecay = Color3.fromRGB(72, 58, 92),
		atmoDensity = 0.28,
	},
	siege = {
		ambient = Color3.fromRGB(78, 52, 62),
		outdoorAmbient = Color3.fromRGB(96, 62, 70),
		colorShiftTop = Color3.fromRGB(224, 142, 142),
		brightness = 1.05,
		atmoColor = Color3.fromRGB(148, 86, 102),
		atmoDecay = Color3.fromRGB(92, 42, 56),
		atmoDensity = 0.24,
	},
	sanctum = {
		ambient = Color3.fromRGB(84, 70, 66),
		outdoorAmbient = Color3.fromRGB(92, 76, 70),
		colorShiftTop = Color3.fromRGB(255, 224, 194),
		brightness = 1.15,
		atmoColor = Color3.fromRGB(226, 176, 142),
		atmoDecay = Color3.fromRGB(172, 114, 86),
		atmoDensity = 0.18,
	},
}

local function resolveMood(placeId: string?, siegeActive: boolean): string
	if siegeActive then
		return "siege"
	end
	if placeId == "ruined_tower" or placeId == "tower_road" then
		return "ruin"
	elseif placeId == "sanctum" or placeId == "sanctum_training" then
		return "sanctum"
	end
	return "refuge"
end

function PlaceLightingController.Start(remotes: Folder)
	local siegeRemote = remotes:WaitForChild("SiegeState") :: RemoteEvent
	local localPlayer = Players.LocalPlayer
	local siegeActive = false
	local currentMood = ""

	local function applyMood(moodKey: string)
		if moodKey == currentMood then
			return
		end
		local preset = MOODS[moodKey]
		if not preset then
			return
		end
		currentMood = moodKey

		local tweenInfo = TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(Lighting, tweenInfo, {
			Ambient = preset.ambient,
			OutdoorAmbient = preset.outdoorAmbient,
			ColorShift_Top = preset.colorShiftTop,
			Brightness = preset.brightness,
		}):Play()

		local atmo = Lighting:FindFirstChild("SanctumAtmosphere")
		if atmo and atmo:IsA("Atmosphere") then
			TweenService:Create(atmo, tweenInfo, {
				Color = preset.atmoColor,
				Decay = preset.atmoDecay,
				Density = preset.atmoDensity,
			}):Play()
		end
	end

	siegeRemote.OnClientEvent:Connect(function(payload: any)
		if typeof(payload) == "table" then
			siegeActive = payload.active == true
		end
	end)

	task.spawn(function()
		while true do
			local character = localPlayer.Character
			local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
			local place = if root and root:IsA("BasePart") then Places.Find(root.Position) else nil
			applyMood(resolveMood(if place then place.id else nil, siegeActive))
			task.wait(0.6)
		end
	end)
end

return PlaceLightingController
