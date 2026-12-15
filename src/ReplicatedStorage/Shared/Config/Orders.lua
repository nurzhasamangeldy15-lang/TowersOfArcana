--!strict

--[[
	First-release playable Orders (magic schools) chosen at level 10 (PROJECT_CONTEXT 3.1).
	Data-driven: adding a new Order only requires adding an entry here and its modules in ModuleRegistry.
]]

export type OrderId = "red" | "white" | "brown"

export type OrderDef = {
	id: OrderId,
	name: string,
	shortName: string,
	element: string,
	elementModule: string,
	orderModules: { string },
	role: string,
	envoyId: string,
	accent: Color3,
	description: string,
	envoySpeech: string,
	highlights: { string },
}

local Orders = {}

Orders.RequiredLevel = 10

Orders.List = { "red", "white", "brown" } :: { OrderId }

Orders.ById = {
	red = {
		id = "red",
		name = "Красный Орден",
		shortName = "Красный",
		element = "ember",
		elementModule = "elem_ember",
		orderModules = { "mod_ignite" },
		role = "Урон и взрывы",
		envoyId = "kai_ember",
		accent = Color3.fromRGB(240, 110, 52),
		description = "Путь огня и натиска. Поджоги, взрывы и выжженные зоны — сокрушительная сила, требующая контроля над жаром.",
		envoySpeech = "Неплохо для мага, который ещё не принадлежит ни одному Ордену. Ты не отступил даже перед демоническим командиром. В тебе есть сила. Красный Орден поможет тебе раскрыть её.",
		highlights = {
			"Стихия: Огонь (Ember)",
			"Высокий урон и поджог по целям",
			"Доступ к модулям Красного Ордена",
		},
	},
	white = {
		id = "white",
		name = "Белый Орден",
		shortName = "Белый",
		element = "gale",
		elementModule = "elem_wind",
		orderModules = { "mod_gust" },
		role = "Мобильность и контроль",
		envoyId = "laris_veil",
		accent = Color3.fromRGB(122, 220, 176),
		description = "Путь ветра и предвидения. Толчки, притяжение и вихри управляют полем боя ещё до первого удара.",
		envoySpeech = "Сила без контроля ничего не стоит. Но ты показал, что умеешь принимать решения даже посреди хаоса. В нашем Ордене ты сможешь развить свои способности.",
		highlights = {
			"Стихия: Ветер (Wind)",
			"Отбрасывание и контроль дистанции",
			"Доступ к модулям Белого Ордена",
		},
	},
	brown = {
		id = "brown",
		name = "Коричневый Орден",
		shortName = "Коричневый",
		element = "stone",
		elementModule = "elem_stone",
		orderModules = { "mod_fortify" },
		role = "Защита и зоны",
		envoyId = "orm_dolmen",
		accent = Color3.fromRGB(176, 140, 96),
		description = "Путь камня и стойкости. Прочные щиты, осколки и ударные волны превращают мага в живую крепость.",
		envoySpeech = "Ты выдержал натиск, перед которым многие бы отступили. Твоя стойкость заслуживает уважения. Присоединяйся к нам. Мы научим тебя стоять против самых опасных врагов.",
		highlights = {
			"Стихия: Земля (Stone)",
			"Усиление защиты и площади взрыва",
			"Доступ к модулям Коричневого Ордена",
		},
	},
} :: { [string]: OrderDef }

function Orders.Get(orderId: string?): OrderDef?
	if orderId == nil then
		return nil
	end
	return Orders.ById[orderId]
end

function Orders.GetByEnvoyId(envoyId: string?): OrderDef?
	if envoyId == nil then
		return nil
	end
	for _, id in Orders.List do
		local def = Orders.ById[id]
		if def and def.envoyId == envoyId then
			return def
		end
	end
	return nil
end

return Orders
