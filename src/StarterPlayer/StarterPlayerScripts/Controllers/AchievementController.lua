--!strict

local AchievementController = {
	Latest = nil :: any,
}

function AchievementController.Start(remotes: Folder)
	local snapshot = remotes:WaitForChild("ProfileSnapshot") :: RemoteEvent
	snapshot.OnClientEvent:Connect(function(payload: any)
		AchievementController.Latest = payload
	end)
end

return AchievementController
