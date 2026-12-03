--!strict

export type Controller = {
	Start: (remotes: Folder) -> (),
}

local Controllers: { Controller } = {
	require(script.LoadoutController) :: Controller,
	require(script.TowerController) :: Controller,
	require(script.QuestController) :: Controller,
	require(script.AchievementController) :: Controller,
	require(script.TradeController) :: Controller,
	require(script.BossController) :: Controller,
}

return Controllers
