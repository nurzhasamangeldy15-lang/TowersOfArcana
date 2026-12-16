--!strict

--[[
	Monetization configuration (Robux GamePasses).
	Set Slot3GamePassId to a real Roblox GamePass ID before publishing live.
	When Slot3GamePassId == 0 in Roblox Studio, ShopService supports local testing.
]]

local Shop = {}

Shop.Slot3GamePassId = 0
Shop.Slot3Title = "3-й слот заклинаний (R)"
Shop.Slot3Flag = "paid_slot_3"

function Shop.IsSlot3GamePassConfigured(): boolean
	return Shop.Slot3GamePassId > 0
end

return Shop
