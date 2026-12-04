--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Net)

local Controllers = require(script.Parent.Controllers.Registry)

local remotes = ReplicatedStorage:WaitForChild(Net.FolderName)
if not remotes:IsA("Folder") then
	error("Remotes folder missing")
end

for _, controller in Controllers do
	controller.Start(remotes)
end

print("[TowersOfArcana] Client bootstrap finished")
