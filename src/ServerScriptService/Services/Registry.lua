--!strict

local Types = require(game:GetService("ReplicatedStorage").Shared.Types)
type Service = Types.Service

local ServicesFolder = script.Parent

local PlayerDataService = require(ServicesFolder.PlayerDataService)
local CombatService = require(ServicesFolder.CombatService)
local ModuleService = require(ServicesFolder.ModuleService)
local PartyService = require(ServicesFolder.PartyService)
local TowerService = require(ServicesFolder.TowerService)
local QuestService = require(ServicesFolder.QuestService)
local AchievementService = require(ServicesFolder.AchievementService)
local TradeService = require(ServicesFolder.TradeService)
local WorldBossService = require(ServicesFolder.WorldBossService)

local ordered: { Service } = {
	PlayerDataService,
	CombatService,
	ModuleService,
	PartyService,
	TowerService,
	QuestService,
	AchievementService,
	TradeService,
	WorldBossService,
}

local Registry = {
	Ordered = ordered,
	Data = PlayerDataService,
}

return Registry