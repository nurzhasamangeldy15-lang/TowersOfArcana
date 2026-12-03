--!strict

local QuestController = {
	Latest = nil :: any,
}

function QuestController.Start(remotes: Folder)
	local state = remotes:WaitForChild("QuestState") :: RemoteEvent
	state.OnClientEvent:Connect(function(payload: any)
		QuestController.Latest = payload
	end)
end

return QuestController
