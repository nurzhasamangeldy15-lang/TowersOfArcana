--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(script.Parent.Parent.Internal.Signal)
local PlayerDataService = require(script.Parent.PlayerDataService)
local Cutscenes = require(ReplicatedStorage.Shared.Config.Cutscenes)
local Refuge = require(ReplicatedStorage.Shared.Config.Refuge)
local Net = require(ReplicatedStorage.Shared.Net)

type ActiveCutscene = {
	id: string,
	token: number,
}

local CutsceneService = {
	Name = "CutsceneService",
	CutsceneCompleted = Signal.new(),
}

local playRemote: RemoteEvent? = nil
local doneRemote: RemoteEvent? = nil
local activeCutscenes: { [Player]: ActiveCutscene } = {}
local nextToken = 0
local started = false

local function completeCutscene(player: Player, cutsceneId: string, skipped: boolean)
	local active = activeCutscenes[player]
	if not active or active.id ~= cutsceneId then
		return
	end
	activeCutscenes[player] = nil

	local flagId = Cutscenes.FlagFor(cutsceneId)
	PlayerDataService:Transact(player, function(profile)
		profile.flags[flagId] = true
		return true
	end)

	CutsceneService.CutsceneCompleted:Fire(player, cutsceneId, skipped)
end

function CutsceneService:Init(remotes: Folder?)
	local folder = remotes or ReplicatedStorage:WaitForChild(Net.FolderName)
	local play = folder:WaitForChild("CutscenePlay")
	if play:IsA("RemoteEvent") then
		playRemote = play
	end
	local done = folder:WaitForChild("CutsceneDone")
	if done:IsA("RemoteEvent") then
		doneRemote = done
	end
end

function CutsceneService:Start()
	if started then
		return
	end
	started = true

	if doneRemote then
		doneRemote.OnServerEvent:Connect(function(player: Player, cutsceneId: any, skipped: any)
			if typeof(cutsceneId) ~= "string" then
				return
			end
			completeCutscene(player, cutsceneId, skipped == true)
		end)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		activeCutscenes[player] = nil
	end)
end

function CutsceneService:OnPlayerReady(_player: Player) end

function CutsceneService:IsPlaying(player: Player): boolean
	return activeCutscenes[player] ~= nil
end

function CutsceneService:Play(player: Player, cutsceneId: string, anchorPos: Vector3?, forceReplay: boolean?): boolean
	local def = Cutscenes.Get(cutsceneId)
	if not def or not playRemote then
		return false
	end

	local profile = PlayerDataService:GetProfile(player)
	if not profile then
		return false
	end

	local flagId = Cutscenes.FlagFor(cutsceneId)
	if not forceReplay and profile.flags[flagId] == true then
		return false
	end

	if activeCutscenes[player] then
		return false
	end

	nextToken += 1
	local token = nextToken
	activeCutscenes[player] = {
		id = cutsceneId,
		token = token,
	}

	local anchor = anchorPos or Refuge.origin
	playRemote:FireClient(player, {
		id = cutsceneId,
		anchor = anchor,
	})

	local timeoutSeconds = Cutscenes.TotalDuration(cutsceneId) + def.fadeIn + def.fadeOut + 6
	task.delay(timeoutSeconds, function()
		local current = activeCutscenes[player]
		if current and current.token == token then
			completeCutscene(player, cutsceneId, false)
		end
	end)

	return true
end

return CutsceneService
