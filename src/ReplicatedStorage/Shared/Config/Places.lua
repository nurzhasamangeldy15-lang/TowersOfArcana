--!strict

--[[
	Named places for the "you entered ..." banner at the top of the screen (UI redesign, stage 1).
	Rectangles on the ground plane (X/Z, world coordinates; Y is ignored). The most specific place wins:
	higher priority first, then the smaller area. Purely visual: nothing here decides gameplay.
]]

local Refuge = require(script.Parent.Refuge)
local TrainingYard = require(script.Parent.TrainingYard)

export type Place = {
	id: string,
	title: string,
	subtitle: string?,
	priority: number,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
}

local Places = {}

local function refugeRect(id: string, title: string, subtitle: string?, priority: number, x1: number, x2: number, z1: number, z2: number): Place
	local a = Refuge.ToWorld(Vector3.new(x1, 0, z1))
	local b = Refuge.ToWorld(Vector3.new(x2, 0, z2))
	return {
		id = id,
		title = title,
		subtitle = subtitle,
		priority = priority,
		minX = math.min(a.X, b.X),
		maxX = math.max(a.X, b.X),
		minZ = math.min(a.Z, b.Z),
		maxZ = math.max(a.Z, b.Z),
	}
end

local function buildingRect(placeId: string, id: string, priority: number, subtitle: string?): Place
	for _, def in Refuge.buildings do
		if def.id == id then
			local hx, hz = def.size.X / 2 + 6, def.size.Z / 2 + 6
			return refugeRect(placeId, def.name, subtitle, priority, def.center.X - hx, def.center.X + hx, def.center.Z - hz, def.center.Z + hz)
		end
	end
	error("Places: unknown Refuge building " .. id)
end

local half = Refuge.wallHalf
local plaza = Refuge.plazaRadius
local trainMin, trainMax = Refuge.TrainingBounds()

Places.defs = {
	refuge = refugeRect("refuge", "Убежище", "Безопасная зона", 1, -half, half, -half, half),
	awakening_house = buildingRect("awakening_house", "AwakeningHouse", 3, nil),
	arcane_archive = buildingRect("arcane_archive", "ArcaneArchive", 3, nil),
	central_plaza = refugeRect("central_plaza", "Центральная площадь", nil, 2, -plaza, plaza, -plaza, plaza),
	refuge_training = {
		id = "refuge_training",
		title = "Тренировочный двор",
		subtitle = "Заклинания и манекены",
		priority = 3,
		minX = trainMin.X,
		maxX = trainMax.X,
		minZ = trainMin.Z,
		maxZ = trainMax.Z,
	},
	main_gate = refugeRect("main_gate", "Главные ворота", nil, 3, -30, 30, 100, 140),
	forest_road = refugeRect("forest_road", "Лесная дорога", "Опасно", 2, -90, 90, 140, 400),
	north_gate = refugeRect("north_gate", "Северные ворота", nil, 3, -30, 30, -140, -100),
	tower_road = refugeRect("tower_road", "Старая дорога", "Путь к разрушенной башне", 2, -40, 40, -300, -140),
	ruined_tower = refugeRect("ruined_tower", "Разрушенная башня", "Печати здесь давно мертвы", 3, -80, 80, -460, -300),
	sanctum = {
		id = "sanctum",
		title = "Красный Санктум",
		subtitle = nil,
		priority = 1,
		minX = -60,
		maxX = 95,
		minZ = -60,
		maxZ = 80,
	},
	sanctum_training = {
		id = "sanctum_training",
		title = "Тренировочный двор",
		subtitle = "Заклинания и манекены",
		priority = 3,
		minX = TrainingYard.boundsMin.X,
		maxX = TrainingYard.boundsMax.X,
		minZ = TrainingYard.boundsMin.Z,
		maxZ = TrainingYard.boundsMax.Z,
	},
} :: { [string]: Place }

-- Most specific place containing the position (X/Z), or nil in open ground.
function Places.Find(position: Vector3): Place?
	local best: Place? = nil
	local bestArea = math.huge
	for _, place in Places.defs do
		if position.X >= place.minX and position.X <= place.maxX and position.Z >= place.minZ and position.Z <= place.maxZ then
			local area = (place.maxX - place.minX) * (place.maxZ - place.minZ)
			if best == nil or place.priority > best.priority or (place.priority == best.priority and area < bestArea) then
				best = place
				bestArea = area
			end
		end
	end
	return best
end

return Places
