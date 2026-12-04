--!strict

export type Controller = {
	Start: (remotes: Folder) -> (),
}

local Controllers: { Controller } = {
	require(script.Parent.LoadoutController) :: Controller,
	require(script.Parent.TowerController) :: Controller,
	require(script.Parent.QuestController) :: Controller,
	require(script.Parent.AchievementController) :: Controller,
	require(script.Parent.TradeController) :: Controller,
	require(script.Parent.BossController) :: Controller,
}

return Controllers
