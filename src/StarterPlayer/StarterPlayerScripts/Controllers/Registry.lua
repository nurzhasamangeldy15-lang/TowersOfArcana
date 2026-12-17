--!strict

export type Controller = {
	Start: (remotes: Folder) -> (),
}

local controllersFolder = script.Parent
if not controllersFolder then
	error("Controllers folder missing")
end

local Controllers: { Controller } = {
	require(controllersFolder:WaitForChild("LoadoutController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("StaffBuilderController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("SpellbookController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("OrderController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("CutsceneController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("SiegeController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("MasteryController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("HitFeedbackController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("PlayerDamageFeedbackController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("SpellVfxController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("CombatMovementController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("TowerController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("QuestController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("DialogueController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("QuestTrackerController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("StaffController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("HudController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("MenuController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("HotbarController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("WorldLabelController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("PlaceBannerController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("PlaceLightingController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("CharacterLifeController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("AchievementController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("TradeController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("BossController") :: ModuleScript) :: Controller,
}

return Controllers
