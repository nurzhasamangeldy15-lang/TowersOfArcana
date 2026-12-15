--!strict

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Cutscenes = require(ReplicatedStorage.Shared.Config.Cutscenes)
local Refuge = require(ReplicatedStorage.Shared.Config.Refuge)
local UiTheme = require(script.Parent:WaitForChild("UiTheme") :: ModuleScript)

type CutsceneDef = Cutscenes.CutsceneDef
type CutsceneShot = Cutscenes.CutsceneShot

local CutsceneController = {}

local LOCK_ACTION_NAME = "CutsceneLockMovement"
local localPlayer = Players.LocalPlayer

local function easeInOut(t: number): number
	return t * t * (3 - 2 * t)
end

local function lockMovement(lock: boolean)
	if lock then
		ContextActionService:BindActionAtPriority(
			LOCK_ACTION_NAME,
			function()
				return Enum.ContextActionResult.Sink
			end,
			false,
			Enum.ContextActionPriority.High.Value + 50,
			Enum.PlayerActions.CharacterForward,
			Enum.PlayerActions.CharacterBackward,
			Enum.PlayerActions.CharacterLeft,
			Enum.PlayerActions.CharacterRight,
			Enum.PlayerActions.CharacterJump
		)
	else
		ContextActionService:UnbindAction(LOCK_ACTION_NAME)
	end
end

function CutsceneController.Start(remotes: Folder)
	local playRemote = remotes:WaitForChild("CutscenePlay") :: RemoteEvent
	local doneRemote = remotes:WaitForChild("CutsceneDone") :: RemoteEvent

	local activeGui: ScreenGui? = nil
	local activeConn: RBXScriptConnection? = nil
	local isPlaying = false

	local function cleanupPlayback(prevType: Enum.CameraType?, prevFov: number?)
		if activeConn then
			activeConn:Disconnect()
			activeConn = nil
		end
		lockMovement(false)
		local camera = Workspace.CurrentCamera
		if camera then
			camera.CameraType = prevType or Enum.CameraType.Custom
			if prevFov then
				camera.FieldOfView = prevFov
			end
		end
		if activeGui then
			activeGui:Destroy()
			activeGui = nil
		end
		isPlaying = false
	end

	local function playCutscene(def: CutsceneDef, anchor: Vector3)
		if isPlaying then
			return
		end
		isPlaying = true

		local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
		local camera = Workspace.CurrentCamera
		if not playerGui or not camera then
			isPlaying = false
			doneRemote:FireServer(def.id, false)
			return
		end

		local prevCameraType = camera.CameraType
		local prevFov = camera.FieldOfView
		camera.CameraType = Enum.CameraType.Scriptable
		lockMovement(true)

		local gui = Instance.new("ScreenGui")
		gui.Name = "CutsceneOverlay"
		gui.IgnoreGuiInset = true
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 50
		gui.Parent = playerGui
		activeGui = gui

		local fadeFrame = Instance.new("Frame")
		fadeFrame.Name = "FadeFrame"
		fadeFrame.Size = UDim2.fromScale(1, 1)
		fadeFrame.BackgroundColor3 = Color3.new(0, 0, 0)
		fadeFrame.BackgroundTransparency = 0
		fadeFrame.BorderSizePixel = 0
		fadeFrame.ZIndex = 10
		fadeFrame.Parent = gui

		local topBar = Instance.new("Frame")
		topBar.Name = "TopBar"
		topBar.Size = UDim2.fromScale(1, 0.1)
		topBar.Position = UDim2.fromScale(0, 0)
		topBar.BackgroundColor3 = Color3.new(0, 0, 0)
		topBar.BorderSizePixel = 0
		topBar.ZIndex = 5
		topBar.Parent = gui

		local bottomBar = Instance.new("Frame")
		bottomBar.Name = "BottomBar"
		bottomBar.Size = UDim2.fromScale(1, 0.14)
		bottomBar.Position = UDim2.fromScale(0, 0.86)
		bottomBar.BackgroundColor3 = Color3.new(0, 0, 0)
		bottomBar.BorderSizePixel = 0
		bottomBar.ZIndex = 5
		bottomBar.Parent = gui

		local speakerLabel = Instance.new("TextLabel")
		speakerLabel.Name = "SpeakerLabel"
		speakerLabel.Size = UDim2.new(0.8, 0, 0, 24)
		speakerLabel.Position = UDim2.new(0.1, 0, 0.12, 0)
		speakerLabel.BackgroundTransparency = 1
		speakerLabel.Font = Enum.Font.GothamBold
		speakerLabel.TextSize = 18
		speakerLabel.TextColor3 = UiTheme.C.gold
		speakerLabel.Text = ""
		speakerLabel.ZIndex = 6
		speakerLabel.Parent = bottomBar

		local subtitleLabel = Instance.new("TextLabel")
		subtitleLabel.Name = "SubtitleLabel"
		subtitleLabel.Size = UDim2.new(0.8, 0, 0, 52)
		subtitleLabel.Position = UDim2.new(0.1, 0, 0.36, 0)
		subtitleLabel.BackgroundTransparency = 1
		subtitleLabel.Font = Enum.Font.Gotham
		subtitleLabel.TextSize = 20
		subtitleLabel.TextColor3 = UiTheme.C.text
		subtitleLabel.TextWrapped = true
		subtitleLabel.TextYAlignment = Enum.TextYAlignment.Top
		subtitleLabel.Text = ""
		subtitleLabel.ZIndex = 6
		subtitleLabel.Parent = bottomBar

		local finished = false
		local function finish(skipped: boolean)
			if finished then
				return
			end
			finished = true

			local fadeOutTime = if skipped then 0.2 else math.max(0.15, def.fadeOut)
			local tweenOut = TweenService:Create(
				fadeFrame,
				TweenInfo.new(fadeOutTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ BackgroundTransparency = 0 }
			)
			tweenOut:Play()
			tweenOut.Completed:Wait()

			cleanupPlayback(prevCameraType, prevFov)
			doneRemote:FireServer(def.id, skipped)
		end

		if def.skippable then
			local skipButton = Instance.new("TextButton")
			skipButton.Name = "SkipButton"
			skipButton.Size = UDim2.fromOffset(130, 36)
			skipButton.Position = UDim2.new(1, -150, 0, 22)
			skipButton.BackgroundColor3 = UiTheme.C.raised
			skipButton.TextColor3 = UiTheme.C.text
			skipButton.Font = Enum.Font.GothamBold
			skipButton.TextSize = 15
			skipButton.Text = "Пропустить"
			skipButton.AutoButtonColor = true
			skipButton.ZIndex = 12
			skipButton.Parent = gui

			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 6)
			corner.Parent = skipButton

			local stroke = Instance.new("UIStroke")
			stroke.Color = UiTheme.C.goldDim
			stroke.Thickness = 1.5
			stroke.Parent = skipButton

			skipButton.MouseButton1Click:Connect(function()
				task.spawn(finish, true)
			end)
		end

		local fadeInTime = math.max(0.1, def.fadeIn)
		TweenService:Create(
			fadeFrame,
			TweenInfo.new(fadeInTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 1 }
		):Play()

		local shots = def.shots
		local totalShots = #shots
		if totalShots == 0 then
			task.spawn(finish, false)
			return
		end

		local shotIndex = 1
		local shotElapsed = 0

		local function applyShotText(shot: CutsceneShot)
			speakerLabel.Text = shot.speaker or ""
			subtitleLabel.Text = shot.subtitle or ""
			if shot.fov then
				camera.FieldOfView = shot.fov
			else
				camera.FieldOfView = prevFov
			end
		end

		applyShotText(shots[1])

		activeConn = RunService.RenderStepped:Connect(function(dt: number)
			if finished then
				return
			end
			shotElapsed += dt
			local shot = shots[shotIndex]
			while shot and shotElapsed >= shot.duration do
				shotElapsed -= shot.duration
				shotIndex += 1
				if shotIndex > totalShots then
					if activeConn then
						activeConn:Disconnect()
						activeConn = nil
					end
					task.spawn(finish, false)
					return
				end
				shot = shots[shotIndex]
				applyShotText(shot)
			end
			if not shot then
				return
			end

			local alpha = math.clamp(shotElapsed / math.max(0.01, shot.duration), 0, 1)
			local t = easeInOut(alpha)

			local fromPos = anchor + shot.fromOffset
			local toPos = anchor + (shot.toOffset or shot.fromOffset)
			local fromLook = anchor + shot.lookAtOffset
			local toLook = anchor + (shot.toLookAtOffset or shot.lookAtOffset)

			local camPos = fromPos:Lerp(toPos, t)
			local lookPos = fromLook:Lerp(toLook, t)

			if shot.shake and shot.shake > 0 then
				local decay = 1 - alpha * 0.6
				local amp = shot.shake * decay
				local timeVal = shotElapsed * 28
				local sx = math.sin(timeVal * 1.7) * amp
				local sy = math.cos(timeVal * 2.3) * amp * 0.7
				camPos += Vector3.new(sx, sy, 0)
			end

			camera.CFrame = CFrame.lookAt(camPos, lookPos)
		end)
	end

	playRemote.OnClientEvent:Connect(function(payload: any)
		if typeof(payload) ~= "table" or typeof(payload.id) ~= "string" then
			return
		end
		local def = Cutscenes.Get(payload.id)
		if not def then
			return
		end
		local anchor = if typeof(payload.anchor) == "Vector3" then payload.anchor else Refuge.origin
		playCutscene(def, anchor)
	end)
end

return CutsceneController
