--!strict

--[[
	Draw / stow the staff: key Z, key 1 and the staff slot of the hotbar (HotbarController calls Toggle).
	The client only sends the request; the server decides (it must own the staff). The staff starts stowed
	and spells need it drawn.
]]

local ContextActionService = game:GetService("ContextActionService")

local StaffController = {}

local remote: RemoteFunction? = nil
local busy = false

-- Returns immediately; the result shows up as the replicated player attribute StaffDrawn.
function StaffController.Toggle()
	local target = remote
	if target == nil or busy then
		return
	end
	busy = true
	task.spawn(function()
		pcall(function()
			target:InvokeServer()
		end)
		busy = false
	end)
end

function StaffController.Start(remotes: Folder)
	remote = remotes:WaitForChild("RequestStaffToggle") :: RemoteFunction

	local function handle(_name: string, state: Enum.UserInputState): Enum.ContextActionResult
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Pass
		end
		StaffController.Toggle()
		return Enum.ContextActionResult.Sink
	end

	-- No separate touch button: on phones the staff slot of the hotbar is the button.
	ContextActionService:BindAction("ToggleStaff", handle, false, Enum.KeyCode.Z, Enum.KeyCode.One)
end

return StaffController
