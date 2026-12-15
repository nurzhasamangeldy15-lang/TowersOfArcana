--!strict

--[[
	The Refuge (Убежище): neutral starting settlement, not part of any Order (docs/REFUGE.md).
	One place for every coordinate: buildings, NPCs, spawn, training courtyard, safe zone, spawn zones outside
	the gate. All positions here are LOCAL (relative to Refuge.origin); use Refuge.ToWorld for world positions.
	A second (north) gate in the north wall leads to the old stone road and the ruined tower (quest 6).
	The greybox generator (RefugeService) only reads this file, so moving or resizing anything is a data change,
	and replacing a greybox building with a real model never touches gameplay logic.

	Axes: +X east, +Z south, -Z north. The main gate is in the south wall (forest road to the south);
	the north gate is in the north wall (stone road to the ruined tower).
]]

export type BuildingDef = {
	id: string, -- also the name of the generated Model (a Studio model with this name replaces it)
	name: string, -- shown on the zone sign
	kind: "house" | "archive" | "tower" | "tent",
	center: Vector3, -- local, Y = 0 at the ground
	size: Vector3, -- X, height, Z
	door: ("north" | "south" | "east" | "west")?,
	doorWidth: number?,
}

local Refuge = {}

-- Far west of the Red Sanctum (which spans about X -52..88). Moving the whole settlement = changing this vector.
Refuge.origin = Vector3.new(-520, 0, 0)

-- Ground: a flat greybox plate that also covers the forest outside the gate.
-- The plate reaches far enough north to hold the ruined tower and the road to it.
Refuge.groundMin = Vector3.new(-200, 0, -460)
Refuge.groundMax = Vector3.new(200, 0, 400)
Refuge.groundTopY = 0.12 -- NpcService places figures at this height

-- Defensive wall ring around the settlement.
Refuge.wallHalf = 120
Refuge.wallHeight = 24
Refuge.wallThickness = 6
Refuge.gateWidth = 24

Refuge.plazaRadius = 36

Refuge.buildings = {
	{
		id = "AwakeningHouse",
		name = "Дом пробуждения",
		kind = "house",
		center = Vector3.new(-70, 0, -70),
		size = Vector3.new(40, 14, 32),
		door = "south",
		doorWidth = 8,
	},
	{
		id = "ArcaneArchive",
		name = "Архив магии",
		kind = "archive",
		center = Vector3.new(75, 0, -75),
		size = Vector3.new(56, 30, 44),
		door = "south",
		doorWidth = 10,
	},
	{ id = "House_1", name = "Дом", kind = "house", center = Vector3.new(-85, 0, 35), size = Vector3.new(24, 12, 20), door = "east", doorWidth = 6 },
	{ id = "House_2", name = "Дом", kind = "house", center = Vector3.new(-85, 0, 75), size = Vector3.new(24, 12, 20), door = "east", doorWidth = 6 },
	{ id = "House_3", name = "Дом", kind = "house", center = Vector3.new(-45, 0, 95), size = Vector3.new(24, 12, 20), door = "north", doorWidth = 6 },
	{ id = "House_4", name = "Дом", kind = "house", center = Vector3.new(-48, 0, 58), size = Vector3.new(22, 12, 18), door = "north", doorWidth = 6 },
	{ id = "Tent_1", name = "Палатка", kind = "tent", center = Vector3.new(-105, 0, 105), size = Vector3.new(14, 9, 14) },
	{ id = "Tent_2", name = "Палатка", kind = "tent", center = Vector3.new(-105, 0, 15), size = Vector3.new(14, 9, 14) },
	{ id = "GateTower_West", name = "Башня ворот", kind = "tower", center = Vector3.new(-20, 0, 120), size = Vector3.new(16, 40, 16) },
	{ id = "GateTower_East", name = "Башня ворот", kind = "tower", center = Vector3.new(20, 0, 120), size = Vector3.new(16, 40, 16) },
	{ id = "GateTower_North_West", name = "Башня северных ворот", kind = "tower", center = Vector3.new(-20, 0, -120), size = Vector3.new(16, 40, 16) },
	{ id = "GateTower_North_East", name = "Башня северных ворот", kind = "tower", center = Vector3.new(20, 0, -120), size = Vector3.new(16, 40, 16) },
} :: { BuildingDef }

-- NPC positions (local) and where they look. NPCs stand inside their buildings next to the door.
Refuge.npcs = {
	talia = { position = Vector3.new(-72, 0, -62), lookAt = Vector3.new(-64, 0, -74) },
	archivist = { position = Vector3.new(75, 0, -60), lookAt = Vector3.new(75, 0, -75) },
	-- Miro waits outside the ruined tower, at the entrance (he is a story NPC, not a companion yet).
	miro = { position = Vector3.new(7, 0, -300), lookAt = Vector3.new(0, 0, -268) },
	-- Envoys of the three first-release Orders (quest 8). They stand on the central plaza between the props:
	-- east, west and north of the crystal, clear of the roads (the north-south road is |x| < 9) and the benches.
	kai_ember = { position = Vector3.new(28, 0, -4), lookAt = Vector3.new(0, 0, 0) },
	laris_veil = { position = Vector3.new(-28, 0, 4), lookAt = Vector3.new(0, 0, 0) },
	orm_dolmen = { position = Vector3.new(14, 0, -30), lookAt = Vector3.new(0, 0, 0) },
} :: { [string]: { position: Vector3, lookAt: Vector3 } }

-- New players appear (and respawn) here: inside the Awakening House.
Refuge.spawn = Vector3.new(-64, 0.5, -74)

-- Combat Training Courtyard: spells and self damage work here although the settlement is a safe zone.
Refuge.training = {
	center = Vector3.new(74, 0, 48),
	size = Vector3.new(80, 0, 70),
	dummies = {
		Vector3.new(56, 2.4, 48),
		Vector3.new(74, 2.4, 48),
		Vector3.new(92, 2.4, 48),
	},
}

-- Enemy spawn zones outside the south gate (used by Config/SpawnZones.lua). Y = 2.4 is the standing height.
Refuge.zones = {
	-- Shadows that broke through the outer fence.
	fenceBreach = {
		Vector3.new(-30, 2.4, 175),
		Vector3.new(-15, 2.4, 175),
		Vector3.new(0, 2.4, 175),
		Vector3.new(15, 2.4, 175),
		Vector3.new(30, 2.4, 175),
	},
	-- The defiled in a row along X (Beam lesson).
	defiledLine = {
		Vector3.new(-24, 2.4, 225),
		Vector3.new(-12, 2.4, 225),
		Vector3.new(0, 2.4, 225),
		Vector3.new(12, 2.4, 225),
		Vector3.new(24, 2.4, 225),
	},
	-- Breachers crowded around the barrels near the gate (Explosion lesson).
	gateBarrels = {
		Vector3.new(36, 2.4, 152),
		Vector3.new(39, 2.4, 152),
		Vector3.new(36, 2.4, 155),
		Vector3.new(39, 2.4, 155),
		Vector3.new(37.5, 2.4, 153.5),
		Vector3.new(41, 2.4, 153.5),
	},
}

-- Props whose placement matches a quest (barrels at the cracked gate).
Refuge.barrels = {
	Vector3.new(33, 0, 150),
	Vector3.new(43, 0, 150),
	Vector3.new(33, 0, 158),
	Vector3.new(43, 0, 158),
}

-- Outer fence line with a breach in the middle (shadows came through here).
Refuge.outerFence = { z = 145, xMin = -80, xMax = 80, breachHalfWidth = 26, postSpacing = 8 }

Refuge.forest = { seed = 7, treeCount = 130, roadEndZ = 330, roadWidth = 16 }

-- The ruined tower (quest 6 "Tracks of the Ruined Tower"): north of the Refuge, outside the walls, part of the open
-- world (no instance). A greybox of simple parts; the architecture comes later. It is NOT in Refuge.buildings.
Refuge.ruinedTower = {
	center = Vector3.new(0, 0, -330),
	footprint = Vector3.new(36, 0, 36), -- X and Z of the ruin; the door is in the south wall, facing the road
	height = 70, -- tallest surviving corner: its top shows over the walls from the south gate
	doorWidth = 10,
	sigil = Vector3.new(0, 0, -330), -- local; the object the player inspects, inside the ruin
	-- "reach" area (Config/Areas.lua): the ground in front of the door, where Miro waits.
	approach = { center = Vector3.new(0, 0, -296), size = Vector3.new(70, 0, 50) },
	roadWidth = 14,
	-- The ground gets darker towards the tower: flat dark layers on the ground (z from, z to, transparency).
	gloom = {
		{ zFrom = -150, zTo = -215, transparency = 0.88 },
		{ zFrom = -215, zTo = -275, transparency = 0.74 },
		{ zFrom = -275, zTo = -350, transparency = 0.58 },
	},
}

-- Local z of the line of the door (the south face of the ruin).
function Refuge.RuinedTowerDoorZ(): number
	return Refuge.ruinedTower.center.Z + Refuge.ruinedTower.footprint.Z / 2
end

function Refuge.RuinedTowerSigilPosition(): Vector3
	return Refuge.ToWorld(Refuge.ruinedTower.sigil)
end

function Refuge.RuinedTowerApproachBounds(): (Vector3, Vector3)
	local approach = Refuge.ruinedTower.approach
	local c = Refuge.ToWorld(approach.center)
	local half = approach.size / 2
	return Vector3.new(c.X - half.X, -16, c.Z - half.Z), Vector3.new(c.X + half.X, 48, c.Z + half.Z)
end

-- Temporary travel between the Refuge and the Red Sanctum (where the Cinder Ascent portal still stands).
-- Replaced by a real road / the tower entrance later. All positions are WORLD positions except the Refuge pad.
Refuge.travel = {
	toSanctumPad = Vector3.new(-16, 0, 104), -- local, inside the gate
	toSanctumLabel = "Дорога в Красный Санктум",
	sanctumArrival = Vector3.new(0, 3.5, 24), -- same point SanctumService uses as its spawn
	fromSanctumPad = Vector3.new(-12, 0, 30), -- world, inside the Sanctum hall near its spawn
	fromSanctumLabel = "Дорога в Убежище",
	cooldownSeconds = 3,
}

function Refuge.ToWorld(localPos: Vector3): Vector3
	return Refuge.origin + localPos
end

function Refuge.NpcPosition(npcId: string): Vector3
	return Refuge.ToWorld(Refuge.npcs[npcId].position)
end

function Refuge.NpcLookAt(npcId: string): Vector3
	return Refuge.ToWorld(Refuge.npcs[npcId].lookAt)
end

function Refuge.SpawnPosition(): Vector3
	return Refuge.ToWorld(Refuge.spawn)
end

function Refuge.TrainingBounds(): (Vector3, Vector3)
	local c = Refuge.ToWorld(Refuge.training.center)
	local half = Refuge.training.size / 2
	return Vector3.new(c.X - half.X, -16, c.Z - half.Z), Vector3.new(c.X + half.X, 48, c.Z + half.Z)
end

local function inside(position: Vector3, min: Vector3, max: Vector3): boolean
	return position.X >= min.X
		and position.X <= max.X
		and position.Y >= min.Y
		and position.Y <= max.Y
		and position.Z >= min.Z
		and position.Z <= max.Z
end

function Refuge.IsInTraining(position: Vector3): boolean
	local min, max = Refuge.TrainingBounds()
	return inside(position, min, max)
end

-- Everything inside the walls is a safe zone, except the training courtyard. Outside the gate is open ground.
function Refuge.IsInSafeZone(position: Vector3): boolean
	local half = Refuge.wallHalf
	local o = Refuge.origin
	local min = Vector3.new(o.X - half, -16, o.Z - half)
	local max = Vector3.new(o.X + half, 60, o.Z + half)
	if not inside(position, min, max) then
		return false
	end
	return not Refuge.IsInTraining(position)
end

function Refuge.ToWorldList(list: { Vector3 }): { Vector3 }
	local result: { Vector3 } = {}
	for _, position in list do
		table.insert(result, Refuge.ToWorld(position))
	end
	return result
end

return Refuge
