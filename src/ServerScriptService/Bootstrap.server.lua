--!strict

local ServerScriptService = game:GetService("ServerScriptService")

local Remotes = require(ServerScriptService.Remotes)
local Registry = require(ServerScriptService.Services.Registry)

Remotes.Build()

for _, service in Registry.Ordered do
	service:Init()
end

Registry.Data:SetReadyHandler(function(player: Player)
	for _, service in Registry.Ordered do
		if service.Name ~= Registry.Data.Name then
			service:OnPlayerReady(player)
		end
	end
end)

for _, service in Registry.Ordered do
	service:Start()
end

print("[TowersOfArcana] Server bootstrap finished")
