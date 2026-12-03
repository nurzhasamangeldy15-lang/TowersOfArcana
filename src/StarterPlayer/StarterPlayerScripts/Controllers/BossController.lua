--!strict

local BossController = {
	Latest = nil :: any,
}

function BossController.Start(remotes: Folder)
	local state = remotes:WaitForChild("BossState") :: RemoteEvent
	state.OnClientEvent:Connect(function(payload: any)
		BossController.Latest = payload
	end)
end

return BossController
