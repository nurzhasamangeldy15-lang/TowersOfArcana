--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Types = require(ReplicatedStorage.Shared.Types)
type ActionResult = Types.ActionResult

local Remotes = {}

local function rejectUnimplemented(_player: Player): ActionResult
	return {
		ok = false,
		error = "not_implemented",
	}
end

function Remotes.Build(): Folder
	local existing = ReplicatedStorage:FindFirstChild(Net.FolderName)
	local folder: Folder
	if existing and existing:IsA("Folder") then
		folder = existing
	else
		folder = Instance.new("Folder")
		folder.Name = Net.FolderName
		folder.Parent = ReplicatedStorage
	end

	for _, spec in Net.Specs do
		local child = folder:FindFirstChild(spec.name)
		if child then
			continue
		end

		if spec.kind == "Function" then
			local remote = Instance.new("RemoteFunction")
			remote.Name = spec.name
			remote.OnServerInvoke = rejectUnimplemented
			remote.Parent = folder
		else
			local remote = Instance.new("RemoteEvent")
			remote.Name = spec.name
			remote.Parent = folder
		end
	end

	return folder
end

return Remotes
