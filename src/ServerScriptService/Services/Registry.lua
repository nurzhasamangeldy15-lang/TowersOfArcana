--!strict

local Types = require(game:GetService("ReplicatedStorage").Shared.Types)
type Service = Types.Service

local ServicesFolder = script.Parent

local PlayerDataService = require(ServicesFolder.PlayerDataService)
local UnlockService = require(ServicesFolder.UnlockService)
local CombatService = require(ServicesFolder.CombatService)
local ModuleService = require(ServicesFolder.ModuleService)
local MasteryService = require(ServicesFolder.MasteryService)
local PartyService = require(ServicesFolder.PartyService)
local TowerService = require(ServicesFolder.TowerService)
local SanctumService = require(ServicesFolder.SanctumService)
local RefugeService = require(ServicesFolder.RefugeService)
local QuestService = require(ServicesFolder.QuestService)
local NpcService = require(ServicesFolder.NpcService)
local QuestWorldService = require(ServicesFolder.QuestWorldService)
local StaffService = require(ServicesFolder.StaffService)
local OrderService = require(ServicesFolder.OrderService)
local ShopService = require(ServicesFolder.ShopService)
local CutsceneService = require(ServicesFolder.CutsceneService)
local RefugeSiegeService = require(ServicesFolder.RefugeSiegeService)
local EncounterService = require(ServicesFolder.EncounterService)
local AchievementService = require(ServicesFolder.AchievementService)
local TradeService = require(ServicesFolder.TradeService)
local WorldBossService = require(ServicesFolder.WorldBossService)

local ordered: { Service } = {
	PlayerDataService,
	UnlockService,
	CombatService,
	ModuleService,
	MasteryService,
	PartyService,
	TowerService,
	SanctumService,
	RefugeService,
	QuestService,
	NpcService,
	QuestWorldService,
	StaffService,
	OrderService,
	ShopService,
	CutsceneService,
	RefugeSiegeService,
	EncounterService,
	AchievementService,
	TradeService,
	WorldBossService,
}

local Registry = {
	Ordered = ordered,
	Data = PlayerDataService,
}

return Registry