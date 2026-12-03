--!strict

local TradeController = {
	Latest = nil :: any,
}

function TradeController.Start(remotes: Folder)
	local state = remotes:WaitForChild("TradeState") :: RemoteEvent
	state.OnClientEvent:Connect(function(payload: any)
		TradeController.Latest = payload
	end)
end

return TradeController
