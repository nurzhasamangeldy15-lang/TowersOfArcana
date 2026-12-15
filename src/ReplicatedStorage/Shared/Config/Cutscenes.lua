--!strict

export type CutsceneShot = {
	duration: number,
	fromOffset: Vector3,
	lookAtOffset: Vector3,
	toOffset: Vector3?,
	toLookAtOffset: Vector3?,
	fov: number?,
	shake: number?,
	speaker: string?,
	subtitle: string?,
}

export type CutsceneDef = {
	id: string,
	title: string,
	skippable: boolean,
	fadeIn: number,
	fadeOut: number,
	shots: { CutsceneShot },
}

local Cutscenes = {}

local defs: { [string]: CutsceneDef } = {
	awakening_fall = {
		id = "awakening_fall",
		title = "Падение",
		skippable = true,
		fadeIn = 0.8,
		fadeOut = 0.6,
		shots = {
			{
				duration = 3.5,
				fromOffset = Vector3.new(-35, 32, 35),
				lookAtOffset = Vector3.new(0, 6, 0),
				toOffset = Vector3.new(-20, 22, 20),
				toLookAtOffset = Vector3.new(0, 4, 0),
				fov = 62,
				subtitle = "Когда демоны прорвали границы, небо над городом потемнело.",
			},
			{
				duration = 3.5,
				fromOffset = Vector3.new(-72, 9, -44),
				lookAtOffset = Vector3.new(-70, 5, -70),
				toOffset = Vector3.new(-64, 7, -50),
				toLookAtOffset = Vector3.new(-72, 4, -64),
				fov = 58,
				subtitle = "Ты очнулся в Убежище — среди тех, кто ещё держит свет.",
			},
		},
	},
	refuge_assault_intro = {
		id = "refuge_assault_intro",
		title = "Нападение на Убежище",
		skippable = true,
		fadeIn = 0.25,
		fadeOut = 0.4,
		shots = {
			{
				duration = 2.6,
				fromOffset = Vector3.new(-62, 6, -54),
				lookAtOffset = Vector3.new(-72, 4, -62),
				toOffset = Vector3.new(-58, 7, -50),
				toLookAtOffset = Vector3.new(-72, 4, -62),
				fov = 60,
				shake = 0.45,
				speaker = "Талья",
				subtitle = "Что?.. Нет... Только не снова! К воротам! Быстрее!",
			},
			{
				duration = 3.4,
				fromOffset = Vector3.new(0, 14, 52),
				lookAtOffset = Vector3.new(0, 10, 120),
				toOffset = Vector3.new(0, 11, 78),
				toLookAtOffset = Vector3.new(0, 8, 122),
				fov = 68,
				shake = 0.35,
				subtitle = "Защитный барьер рушится! Из дыма у главных ворот выходят демоны.",
			},
			{
				duration = 4.2,
				fromOffset = Vector3.new(12, 9, 86),
				lookAtOffset = Vector3.new(0, 7, 108),
				toOffset = Vector3.new(-10, 8, 88),
				toLookAtOffset = Vector3.new(0, 7, 108),
				fov = 56,
				speaker = "Мал'Казар",
				subtitle = "Вы действительно думали, что сможете спрятаться за этими стенами? Ваше Убежище станет ещё одной могилой.",
			},
		},
	},
	order_envoys_approach = {
		id = "order_envoys_approach",
		title = "Представители Орденов",
		skippable = true,
		fadeIn = 0.4,
		fadeOut = 0.5,
		shots = {
			{
				duration = 3.8,
				fromOffset = Vector3.new(-14, 7, 18),
				lookAtOffset = Vector3.new(-8, 4, 8),
				toOffset = Vector3.new(-10, 6, 15),
				toLookAtOffset = Vector3.new(-8, 4, 8),
				fov = 56,
				speaker = "Кай Эмбер (Красный Орден)",
				subtitle = "Ты не отступил даже перед демоническим командиром. В тебе есть сила — Красный Орден поможет её раскрыть.",
			},
			{
				duration = 3.8,
				fromOffset = Vector3.new(0, 7, 20),
				lookAtOffset = Vector3.new(0, 4, 8),
				toOffset = Vector3.new(2, 6, 16),
				toLookAtOffset = Vector3.new(0, 4, 8),
				fov = 56,
				speaker = "Ларис Вейл (Белый Орден)",
				subtitle = "Сила без контроля ничего не стоит. Но ты умеешь принимать решения посреди хаоса.",
			},
			{
				duration = 3.8,
				fromOffset = Vector3.new(14, 7, 18),
				lookAtOffset = Vector3.new(8, 4, 8),
				toOffset = Vector3.new(10, 6, 15),
				toLookAtOffset = Vector3.new(8, 4, 8),
				fov = 56,
				speaker = "Орм Дольмен (Коричневый Орден)",
				subtitle = "Ты выдержал натиск, перед которым многие бы отступили. Подойди к тому Ордену, чей путь ты выберешь.",
			},
		},
	},
}

function Cutscenes.Get(cutsceneId: string): CutsceneDef?
	return defs[cutsceneId]
end

function Cutscenes.All(): { [string]: CutsceneDef }
	return defs
end

function Cutscenes.FlagFor(cutsceneId: string): string
	return "cutscene_" .. cutsceneId .. "_seen"
end

function Cutscenes.TotalDuration(cutsceneId: string): number
	local def = defs[cutsceneId]
	if not def then
		return 0
	end
	local total = 0
	for _, shot in def.shots do
		total += shot.duration
	end
	return total
end

return Cutscenes
