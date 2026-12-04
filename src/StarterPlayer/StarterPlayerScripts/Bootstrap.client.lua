--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local sharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Net = require(sharedFolder:WaitForChild("Net") :: ModuleScript)

local playerScripts = script.Parent
if not playerScripts then
	error("PlayerScripts parent missing")
end

local controllersFolder = playerScripts:WaitForChild("Controllers")
local Controllers = require(controllersFolder:WaitForChild("Registry") :: ModuleScript)

local remotes = ReplicatedStorage:WaitForChild(Net.FolderName)
if not remotes:IsA("Folder") then
	error("Remotes folder missing")
end

for _, controller in Controllers do
	controller.Start(remotes)
end

print("[TowersOfArcana] Client bootstrap finished")
