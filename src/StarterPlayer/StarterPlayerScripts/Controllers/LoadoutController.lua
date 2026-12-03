--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Types = require(ReplicatedStorage.Shared.Types)
type Profile = Types.Profile

local LoadoutController = {
	Latest = nil :: Profile?,
}

function LoadoutController.Start(remotes: Folder)
	local snapshot = remotes:WaitForChild("ProfileSnapshot") :: RemoteEvent
	snapshot.OnClientEvent:Connect(function(profile: Profile)
		LoadoutController.Latest = profile
	end)
end

return LoadoutController
