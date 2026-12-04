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
	require(controllersFolder:WaitForChild("TowerController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("QuestController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("AchievementController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("TradeController") :: ModuleScript) :: Controller,
	require(controllersFolder:WaitForChild("BossController") :: ModuleScript) :: Controller,
}

return Controllers
