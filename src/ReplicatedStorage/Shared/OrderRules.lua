--!strict

--[[
	Pure rules for choosing an Order at level 10 (no Roblox services).
	Used by both OrderService (server authority) and OrderController (UI preview).
]]

local Orders = require(script.Parent.Config.Orders)
local Types = require(script.Parent.Types)

type ErrorCode = Types.ErrorCode
type Profile = Types.Profile

local OrderRules = {}

function OrderRules.CanChoose(profile: Profile?, orderId: string?, ignoreRequirements: boolean?): (boolean, ErrorCode?)
	if not profile then
		return false, "not_ready"
	end
	if typeof(orderId) ~= "string" or Orders.ById[orderId] == nil then
		return false, "bad_order"
	end
	if profile.orderId ~= nil then
		return false, "already_in_order"
	end
	if not ignoreRequirements then
		if (profile.level or 1) < Orders.RequiredLevel then
			return false, "level_too_low"
		end
		if not (profile.flags and profile.flags.rift_commander_done == true) then
			return false, "requirements_not_met"
		end
		local q = profile.quests and profile.quests.order_choice
		if not q or q.state ~= "active" then
			return false, "not_active"
		end
	end
	return true, nil
end

return OrderRules
