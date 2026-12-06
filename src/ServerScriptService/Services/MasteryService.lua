--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerDataService = require(script.Parent.PlayerDataService)
local Types = require(ReplicatedStorage.Shared.Types)
local Net = require(ReplicatedStorage.Shared.Net)

type ActionResult = Types.ActionResult

local started = false

local MasteryService = {
	Name = "MasteryService",
}

function MasteryService:Init() end

function MasteryService:Start()
	if started then
		return
	end
	started = true

	local folder = ReplicatedStorage:FindFirstChild(Net.FolderName)
	if not folder then
		return
	end

	local requestRankUp = folder:FindFirstChild("RequestMasteryRankUp")
	if requestRankUp and requestRankUp:IsA("RemoteFunction") then
		requestRankUp.OnServerInvoke = function(player: Player, categoryId: any): ActionResult
			if typeof(categoryId) ~= "string" then
				return { ok = false, error = "bad_item" }
			end
			return PlayerDataService:RankUpMastery(player, categoryId)
		end
	end
end

function MasteryService:OnPlayerReady(_player: Player) end

return MasteryService
