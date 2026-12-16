--!strict

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Signal = require(script.Parent.Parent.Internal.Signal)
local PlayerDataService = require(script.Parent.PlayerDataService)
local Types = require(ReplicatedStorage.Shared.Types)
local Net = require(ReplicatedStorage.Shared.Net)
local Shop = require(ReplicatedStorage.Shared.Config.Shop)
local SlotAccess = require(ReplicatedStorage.Shared.SlotAccess)

type ActionResult = Types.ActionResult

local ShopService = {
	Name = "ShopService",
	Slot3Unlocked = Signal.new(),
}

local RATE_LIMIT_SECONDS = 1.0
local lastAttemptAt: { [Player]: number } = {}
local started = false

local function grantSlot3(player: Player): ActionResult
	local res = PlayerDataService:UnlockPaidSlot3(player)
	if res.ok then
		ShopService.Slot3Unlocked:Fire(player)
	end
	return res
end

function ShopService.CanGrantFreeInEnv(isStudio: boolean, gamePassId: number): boolean
	return isStudio and gamePassId <= 0
end

function ShopService:RequestSlot3Purchase(player: Player): ActionResult
	local profile = PlayerDataService:GetProfile(player)
	if not profile then
		return { ok = false, error = "not_ready" }
	end

	if SlotAccess.IsUnlocked(profile.flags, "slot3", false) then
		return { ok = true }
	end

	local passId = Shop.Slot3GamePassId
	if passId > 0 then
		local ok, err = pcall(function()
			MarketplaceService:PromptGamePassPurchase(player, passId)
		end)
		if not ok then
			warn(string.format("[ShopService] PromptGamePassPurchase failed: %s", tostring(err)))
			return { ok = false, error = "not_ready" }
		end
		return { ok = true }
	end

	-- Only allow zero-cost test unlock in Roblox Studio when GamePassId is still 0 (placeholder).
	if ShopService.CanGrantFreeInEnv(RunService:IsStudio(), passId) then
		return grantSlot3(player)
	end

	return { ok = false, error = "not_implemented" }
end

function ShopService:Init(remotes: Folder?)
	local folder = remotes or ReplicatedStorage:WaitForChild(Net.FolderName)
	local remote = folder:FindFirstChild("RequestBuySlot3")
	if remote and remote:IsA("RemoteFunction") then
		remote.OnServerInvoke = function(player: Player): ActionResult
			local now = os.clock()
			local prev = lastAttemptAt[player]
			if prev and now - prev < RATE_LIMIT_SECONDS then
				return { ok = false, error = "rate_limited" }
			end
			lastAttemptAt[player] = now
			return ShopService:RequestSlot3Purchase(player)
		end
	end
end

function ShopService:Start()
	if started then
		return
	end
	started = true

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, gamePassId: number, wasPurchased: boolean)
		if wasPurchased and Shop.Slot3GamePassId > 0 and gamePassId == Shop.Slot3GamePassId then
			local ownsOk, owns = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, gamePassId)
			end)
			if not ownsOk or owns == true then
				grantSlot3(player)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		lastAttemptAt[player] = nil
	end)
end

function ShopService:OnPlayerReady(player: Player)
	local passId = Shop.Slot3GamePassId
	if passId <= 0 then
		return
	end
	task.spawn(function()
		local ok, owns = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
		end)
		if ok and owns == true and player.Parent then
			local profile = PlayerDataService:GetProfile(player)
			if profile and not SlotAccess.IsUnlocked(profile.flags, "slot3", false) then
				grantSlot3(player)
			end
		end
	end)
end

return ShopService
