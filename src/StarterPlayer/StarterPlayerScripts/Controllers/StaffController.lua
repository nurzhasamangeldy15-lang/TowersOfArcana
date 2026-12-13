--!strict

--[[
	Stow / draw the staff: key Z, and a touch button on phones. The client only sends the request;
	the server decides (it must own the staff). Casting with a stowed staff draws it automatically.
]]

local ContextActionService = game:GetService("ContextActionService")

local StaffController = {}

function StaffController.Start(remotes: Folder)
	local remote = remotes:WaitForChild("RequestStaffToggle") :: RemoteFunction
	local busy = false

	local function handle(_name: string, state: Enum.UserInputState): Enum.ContextActionResult
		if state ~= Enum.UserInputState.Begin or busy then
			return Enum.ContextActionResult.Pass
		end
		busy = true
		task.spawn(function()
			pcall(function()
				remote:InvokeServer()
			end)
			busy = false
		end)
		return Enum.ContextActionResult.Sink
	end

	ContextActionService:BindAction("ToggleStaff", handle, true, Enum.KeyCode.Z)
	ContextActionService:SetTitle("ToggleStaff", "Посох")
	ContextActionService:SetPosition("ToggleStaff", UDim2.new(1, -150, 1, -150))
end

return StaffController
