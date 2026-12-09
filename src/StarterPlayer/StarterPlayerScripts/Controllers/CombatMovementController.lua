--!strict

local Players = game:GetService("Players")

local CombatMovementController = {}

function CombatMovementController.Start(remotes: Folder)
	local recoilRemote = remotes:WaitForChild("CombatRecoil") :: RemoteEvent

	recoilRemote.OnClientEvent:Connect(function(velocity: Vector3)
		if typeof(velocity) ~= "Vector3" then
			return
		end
		local character = Players.LocalPlayer.Character
		if not character then
			return
		end
		local rootPart = character:FindFirstChild("HumanoidRootPart")
		if not rootPart or not rootPart:IsA("BasePart") then
			return
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid:GetState() ~= Enum.HumanoidStateType.Dead and velocity.Y > 0 then
			humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
		end
		local current = rootPart.AssemblyLinearVelocity
		rootPart.AssemblyLinearVelocity = Vector3.new(velocity.X, math.max(current.Y, velocity.Y), velocity.Z)
	end)
end

return CombatMovementController
