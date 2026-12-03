--!strict

local TowerController = {
	Latest = nil :: any,
}

function TowerController.Start(remotes: Folder)
	local state = remotes:WaitForChild("TowerState") :: RemoteEvent
	state.OnClientEvent:Connect(function(payload: any)
		TowerController.Latest = payload
	end)
end

return TowerController
