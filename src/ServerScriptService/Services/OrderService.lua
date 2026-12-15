--!strict

--[[
	Server authority for Order (magic school) selection at level 10.
	Validates via OrderRules, persists via PlayerDataService:SetOrder, and grants the Order's base element module.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(script.Parent.Parent.Internal.Signal)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ModuleService = require(script.Parent.ModuleService)
local Orders = require(ReplicatedStorage.Shared.Config.Orders)
local OrderRules = require(ReplicatedStorage.Shared.OrderRules)
local Net = require(ReplicatedStorage.Shared.Net)
local Types = require(ReplicatedStorage.Shared.Types)

type ActionResult = Types.ActionResult

local RATE_LIMIT_SECONDS = 0.5

local OrderService = {}
OrderService.OrderChosen = Signal.new() :: Signal.Signal<Player, string>

local lastAttemptAt: { [Player]: number } = {}
local chooseRemote: RemoteFunction? = nil
local npcChecker: ((Player, string) -> boolean)? = nil

function OrderService:SetNpcChecker(checker: (Player, string) -> boolean)
	npcChecker = checker
end

function OrderService:Choose(player: Player, orderId: string): ActionResult
	if typeof(orderId) ~= "string" then
		return { ok = false, error = "bad_order" }
	end
	local profile = PlayerDataService:GetProfile(player)
	local canChoose, err = OrderRules.CanChoose(profile, orderId)
	if not canChoose then
		return { ok = false, error = err or "cannot_accept" }
	end

	local orderDef = Orders.ById[orderId]
	if not npcChecker or not orderDef or not npcChecker(player, orderDef.envoyId) then
		return { ok = false, error = "no_npc" }
	end

	local setRes = PlayerDataService:SetOrder(player, orderId, "order_choice")
	if not setRes.ok then
		return setRes
	end

	-- Unlock the Order's base element module and signature Order modules.
	if orderDef then
		if orderDef.elementModule then
			ModuleService:Unlock(player, orderDef.elementModule, "order_choice")
		end
		if orderDef.orderModules then
			for _, modId in orderDef.orderModules do
				ModuleService:Unlock(player, modId, "order_choice")
			end
		end
	end

	OrderService.OrderChosen:Fire(player, orderId)
	return { ok = true }
end

function OrderService:Init(remotes: Folder?)
	local remotesFolder = remotes or (ReplicatedStorage:WaitForChild(Net.FolderName) :: Folder)
	chooseRemote = remotesFolder:WaitForChild("ChooseOrder") :: RemoteFunction
	if chooseRemote then
		chooseRemote.OnServerInvoke = function(player: Player, orderId: any): ActionResult
			local now = os.clock()
			local prev = lastAttemptAt[player]
			if prev and (now - prev) < RATE_LIMIT_SECONDS then
				return { ok = false, error = "rate_limited" }
			end
			lastAttemptAt[player] = now
			if typeof(orderId) ~= "string" then
				return { ok = false, error = "bad_order" }
			end
			return OrderService:Choose(player, orderId)
		end
	end
end

function OrderService:Start()
	Players.PlayerRemoving:Connect(function(player: Player)
		lastAttemptAt[player] = nil
	end)
end

function OrderService:OnPlayerReady(_player: Player) end

return OrderService
