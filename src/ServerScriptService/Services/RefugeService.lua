--!strict

--[[
	The Refuge greybox generator (docs/REFUGE.md). Builds a lightweight placeholder settlement from
	Config/Refuge.lua at server start. It only builds; it holds no gameplay logic (quests, combat and NPCs
	live in their own services and only read the same config).

	Coexisting with Studio:
	  - Everything goes under Workspace.TheRefuge. If that folder already exists (for example you pasted the
	    generated one into Studio and edited it), it is reused.
	  - Every element is created only if no object with the same name exists in its folder. Delete or replace
	    an element in Studio and it stays as you left it; nothing is ever deleted or overwritten.
	  - A real model named like a building (Config/Refuge.lua id, e.g. "AwakeningHouse") placed in
	    TheRefuge/Buildings replaces the greybox one. Coordinates of NPCs, the spawn and the enemy zones do not change.
	  - Set Workspace.TheRefuge attribute "Generate" to false (or remove this service from the Registry) to build nothing.
	The Red Sanctum is not touched. Lighting is not touched either (it is global and owned by SanctumService for now).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Refuge = require(ReplicatedStorage.Shared.Config.Refuge)
local UiVisibility = require(ReplicatedStorage.Shared.Config.UiVisibility)
local WorldLabelTag = require(script.Parent.WorldLabelTag)

type BuildingDef = Refuge.BuildingDef

local ROOT_NAME = "TheRefuge"
local GROUND_TOP = Refuge.groundTopY

local COLORS = {
	ground = Color3.fromRGB(90, 115, 65),
	road = Color3.fromRGB(112, 96, 72),
	plaza = Color3.fromRGB(130, 138, 137),
	plazaRing = Color3.fromRGB(99, 95, 98),
	wall = Color3.fromRGB(105, 105, 105),
	wallTop = Color3.fromRGB(99, 95, 98),
	timber = Color3.fromRGB(78, 53, 36),
	plaster = Color3.fromRGB(190, 176, 150),
	roof = Color3.fromRGB(43, 51, 61),
	canvas = Color3.fromRGB(196, 182, 150),
	crystal = Color3.fromRGB(40, 180, 255),
	glow = Color3.fromRGB(100, 200, 255),
	training = Color3.fromRGB(124, 100, 70),
	foliage = Color3.fromRGB(70, 100, 58),
	trunk = Color3.fromRGB(85, 62, 42),
	banner = Color3.fromRGB(35, 45, 60),
	ruin = Color3.fromRGB(72, 68, 70),
	ruinDark = Color3.fromRGB(44, 41, 43),
	soot = Color3.fromRGB(30, 27, 29),
	seal = Color3.fromRGB(150, 110, 220),
	deadWood = Color3.fromRGB(52, 44, 40),
}

local RefugeService = {
	Name = "RefugeService",
}

local built = false
local started = false
local spawnPart: BasePart? = nil
local placedOnce: { [Player]: boolean } = {}

-- ---------- helpers ----------

local function folder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = name
	created.Parent = parent
	return created
end

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	options: { shape: Enum.PartType?, collide: boolean?, neon: boolean?, transparency: number? }?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Anchored = true
	p.CanCollide = if options and options.collide ~= nil then options.collide else true
	p.Material = if options and options.neon then Enum.Material.Neon else (material or Enum.Material.SmoothPlastic)
	p.Color = color
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if options and options.shape then
		p.Shape = options.shape
	end
	if options and options.transparency then
		p.Transparency = options.transparency
	end
	p:SetAttribute("Greybox", true)
	p.Parent = parent
	return p
end

-- Builds an element only when nothing with that name exists yet (a Studio edit wins over generation).
local function once(parent: Instance, name: string, build: (Model) -> ()): Model?
	if parent:FindFirstChild(name) then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("Greybox", true)
	build(model)
	model.Parent = parent
	return model
end

local function world(localPos: Vector3): Vector3
	return Refuge.ToWorld(localPos)
end

local function addSign(parent: Instance, name: string, localPos: Vector3, text: string)
	once(parent, "Sign_" .. name, function(model)
		local post = part(model, "Post", Vector3.new(0.8, 9, 0.8), CFrame.new(world(localPos) + Vector3.new(0, GROUND_TOP + 4.5, 0)), COLORS.timber, Enum.Material.Wood)
		local board = part(model, "Board", Vector3.new(0.4, 0.4, 0.4), post.CFrame * CFrame.new(0, 5, 0), COLORS.timber, Enum.Material.Wood, { collide = false, transparency = 1 })
		local gui = Instance.new("BillboardGui")
		gui.Adornee = board
		gui.Size = UDim2.fromOffset(190, 26)
		gui.Parent = board
		WorldLabelTag.Tag(gui, "building")
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 0.25
		label.BackgroundColor3 = Color3.fromRGB(26, 24, 28)
		label.TextColor3 = Color3.fromRGB(232, 214, 170)
		label.Font = Enum.Font.GothamBold
		label.TextSize = 14
		label.Text = text
		label.Parent = gui
	end)
end

-- ---------- terrain-like base ----------

local function buildGround(root: Folder)
	local ground = folder(root, "Ground")
	once(ground, "RefugeGround", function(model)
		local min, max = Refuge.groundMin, Refuge.groundMax
		local size = Vector3.new(max.X - min.X, 4, max.Z - min.Z)
		local center = world(Vector3.new((min.X + max.X) / 2, GROUND_TOP - 2, (min.Z + max.Z) / 2))
		part(model, "Plate", size, CFrame.new(center), COLORS.ground, Enum.Material.Grass)
	end)

	-- Invisible walls so nobody walks off the plate (real terrain and cliffs come from Studio later).
	local boundaries = folder(root, "Boundaries")
	once(boundaries, "Fence", function(model)
		local min, max = Refuge.groundMin, Refuge.groundMax
		local height = 80
		local thickness = 4
		local midX = (min.X + max.X) / 2
		local midZ = (min.Z + max.Z) / 2
		local sizeX = max.X - min.X
		local sizeZ = max.Z - min.Z
		local function wall(name: string, offset: Vector3, size: Vector3)
			part(model, name, size, CFrame.new(world(offset + Vector3.new(0, height / 2, 0))), COLORS.ground, nil, { transparency = 1 })
		end
		wall("North", Vector3.new(midX, 0, min.Z - thickness / 2), Vector3.new(sizeX, height, thickness))
		wall("South", Vector3.new(midX, 0, max.Z + thickness / 2), Vector3.new(sizeX, height, thickness))
		wall("West", Vector3.new(min.X - thickness / 2, 0, midZ), Vector3.new(thickness, height, sizeZ))
		wall("East", Vector3.new(max.X + thickness / 2, 0, midZ), Vector3.new(thickness, height, sizeZ))
	end)
end

-- ---------- roads ----------

local function roadStrip(parent: Instance, name: string, fromLocal: Vector3, toLocal: Vector3, width: number)
	once(parent, name, function(model)
		local a = world(Vector3.new(fromLocal.X, 0, fromLocal.Z))
		local b = world(Vector3.new(toLocal.X, 0, toLocal.Z))
		local length = (b - a).Magnitude
		local mid = (a + b) / 2
		local cf = CFrame.lookAt(Vector3.new(mid.X, GROUND_TOP + 0.05, mid.Z), Vector3.new(b.X, GROUND_TOP + 0.05, b.Z))
		part(model, "Strip", Vector3.new(width, 0.1, length), cf, COLORS.road, Enum.Material.Cobblestone)
	end)
end

local function buildRoads(root: Folder)
	local roads = folder(root, "Roadways")
	local plaza = Vector3.new(0, 0, 0)
	roadStrip(roads, "Road_MainGate", Vector3.new(0, 0, 36), Vector3.new(0, 0, 120), 18)
	roadStrip(roads, "Road_ForestRoad", Vector3.new(0, 0, 120), Vector3.new(0, 0, Refuge.forest.roadEndZ), Refuge.forest.roadWidth)
	roadStrip(roads, "Road_NorthGate", Vector3.new(0, 0, -36), Vector3.new(0, 0, -Refuge.wallHalf), 18)
	-- The old stone road from the north gate to the door of the ruined tower (quest 6).
	roadStrip(roads, "Road_TowerRoad", Vector3.new(0, 0, -Refuge.wallHalf), Vector3.new(0, 0, Refuge.RuinedTowerDoorZ()), Refuge.ruinedTower.roadWidth)
	roadStrip(roads, "Road_Awakening", plaza, Vector3.new(-70, 0, -54), 12)
	roadStrip(roads, "Road_Archive", plaza, Vector3.new(75, 0, -53), 14)
	roadStrip(roads, "Road_Training", plaza, Vector3.new(34, 0, 48), 12)
	roadStrip(roads, "Road_Residential", plaza, Vector3.new(-70, 0, 50), 12)
end

-- ---------- walls and gate ----------

local function buildWalls(root: Folder)
	local walls = folder(root, "WallsAndGates")
	local half = Refuge.wallHalf
	local height = Refuge.wallHeight
	local t = Refuge.wallThickness
	local gate = Refuge.gateWidth / 2
	local y = GROUND_TOP + height / 2

	local function segment(model: Model, name: string, centerLocal: Vector3, size: Vector3)
		part(model, name, size, CFrame.new(world(Vector3.new(centerLocal.X, 0, centerLocal.Z)) + Vector3.new(0, y, 0)), COLORS.wall, Enum.Material.Slate)
		part(model, name .. "_Top", Vector3.new(size.X + 1, 1.5, size.Z + 1), CFrame.new(world(Vector3.new(centerLocal.X, 0, centerLocal.Z)) + Vector3.new(0, GROUND_TOP + height + 0.75, 0)), COLORS.wallTop, Enum.Material.Slate)
	end

	once(walls, "Wall_North", function(m)
		local len = half - gate
		segment(m, "West", Vector3.new(-(gate + len / 2), 0, -half), Vector3.new(len + t / 2, height, t))
		segment(m, "East", Vector3.new(gate + len / 2, 0, -half), Vector3.new(len + t / 2, height, t))
	end)
	once(walls, "Wall_West", function(m)
		segment(m, "Segment", Vector3.new(-half, 0, 0), Vector3.new(t, height, half * 2))
	end)
	once(walls, "Wall_East", function(m)
		segment(m, "Segment", Vector3.new(half, 0, 0), Vector3.new(t, height, half * 2))
	end)
	once(walls, "Wall_South", function(m)
		local len = half - gate
		segment(m, "West", Vector3.new(-(gate + len / 2), 0, half), Vector3.new(len + t / 2, height, t))
		segment(m, "East", Vector3.new(gate + len / 2, 0, half), Vector3.new(len + t / 2, height, t))
	end)

	-- Gate arch between the gate towers (the towers themselves are buildings, see buildBuildings).
	once(walls, "GateArch", function(m)
		part(m, "Lintel", Vector3.new(Refuge.gateWidth + 4, 6, 8), CFrame.new(world(Vector3.new(0, 0, half)) + Vector3.new(0, GROUND_TOP + 30, 0)), COLORS.wallTop, Enum.Material.Slate)
		for index, offset in { -10, 10 } do
			part(m, "Banner_" .. tostring(index), Vector3.new(0.4, 9, 4), CFrame.new(world(Vector3.new(offset, 0, half + 4.4)) + Vector3.new(0, GROUND_TOP + 22, 0)), COLORS.banner, nil, { collide = false })
		end
	end)

	-- The north gate: same arch, facing the old stone road.
	once(walls, "GateArchNorth", function(m)
		part(m, "Lintel", Vector3.new(Refuge.gateWidth + 4, 6, 8), CFrame.new(world(Vector3.new(0, 0, -half)) + Vector3.new(0, GROUND_TOP + 30, 0)), COLORS.wallTop, Enum.Material.Slate)
		for index, offset in { -10, 10 } do
			part(m, "Banner_" .. tostring(index), Vector3.new(0.4, 9, 4), CFrame.new(world(Vector3.new(offset, 0, -half - 4.4)) + Vector3.new(0, GROUND_TOP + 22, 0)), COLORS.banner, nil, { collide = false })
		end
	end)
end

-- ---------- buildings ----------

local function sideFrame(def: BuildingDef, side: string): (Vector3, Vector3, number, number)
	-- normal, tangent, offset from the center to this wall, length of the wall
	if side == "south" then
		return Vector3.new(0, 0, 1), Vector3.new(1, 0, 0), def.size.Z / 2, def.size.X
	elseif side == "north" then
		return Vector3.new(0, 0, -1), Vector3.new(1, 0, 0), def.size.Z / 2, def.size.X
	elseif side == "east" then
		return Vector3.new(1, 0, 0), Vector3.new(0, 0, 1), def.size.X / 2, def.size.Z
	end
	return Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), def.size.X / 2, def.size.Z
end

local function wallPiece(model: Model, name: string, def: BuildingDef, side: string, along: number, length: number, y0: number, y1: number, color: Color3)
	local normal, tangent, offset = sideFrame(def, side)
	local thickness = 1.5
	local h = y1 - y0
	if h <= 0 or length <= 0 then
		return
	end
	local center = world(def.center) + normal * offset + tangent * along + Vector3.new(0, GROUND_TOP + y0 + h / 2, 0)
	local size = if tangent.X ~= 0 then Vector3.new(length, h, thickness) else Vector3.new(thickness, h, length)
	part(model, name, size, CFrame.new(center), color, Enum.Material.WoodPlanks)
end

local function buildHouseLike(model: Model, def: BuildingDef)
	local height = def.size.Y
	local doorWidth = def.doorWidth or 8
	local doorHeight = math.min(9, height - 3)
	for _, side in { "north", "south", "east", "west" } do
		local _, _, _, length = sideFrame(def, side)
		if def.door == side then
			local rest = (length - doorWidth) / 2
			wallPiece(model, "Wall_" .. side .. "_A", def, side, -(doorWidth / 2 + rest / 2), rest, 0, height, COLORS.plaster)
			wallPiece(model, "Wall_" .. side .. "_B", def, side, doorWidth / 2 + rest / 2, rest, 0, height, COLORS.plaster)
			wallPiece(model, "Wall_" .. side .. "_Header", def, side, 0, doorWidth, doorHeight, height, COLORS.plaster)
		else
			wallPiece(model, "Wall_" .. side, def, side, 0, length, 0, height, COLORS.plaster)
		end
	end
	-- Timber corner posts
	local c = world(def.center)
	for index, corner in { Vector3.new(1, 0, 1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, -1) } do
		part(model, "Beam_" .. tostring(index), Vector3.new(2, height, 2), CFrame.new(c + Vector3.new(corner.X * def.size.X / 2, GROUND_TOP + height / 2, corner.Z * def.size.Z / 2)), COLORS.timber, Enum.Material.Wood)
	end
	-- Stepped dark roof
	part(model, "Roof", Vector3.new(def.size.X + 4, 1.5, def.size.Z + 4), CFrame.new(c + Vector3.new(0, GROUND_TOP + height + 0.75, 0)), COLORS.roof, Enum.Material.Slate)
	part(model, "RoofRidge", Vector3.new(def.size.X - 6, 3, def.size.Z - 6), CFrame.new(c + Vector3.new(0, GROUND_TOP + height + 3, 0)), COLORS.roof, Enum.Material.Slate)
	-- Glowing windows on the door side
	if def.door then
		local normal, tangent, offset, length = sideFrame(def, def.door)
		for index, along in { -length * 0.3, length * 0.3 } do
			local pos = c + normal * (offset + 0.9) + tangent * along + Vector3.new(0, GROUND_TOP + height * 0.55, 0)
			local size = if tangent.X ~= 0 then Vector3.new(3, 4.5, 0.3) else Vector3.new(0.3, 4.5, 3)
			part(model, "Window_" .. tostring(index), size, CFrame.new(pos), COLORS.glow, nil, { neon = true, collide = false })
		end
	end
end

local function buildTower(model: Model, def: BuildingDef)
	local c = world(def.center)
	part(model, "Shaft", def.size, CFrame.new(c + Vector3.new(0, GROUND_TOP + def.size.Y / 2, 0)), COLORS.wall, Enum.Material.Slate)
	part(model, "Battlement", Vector3.new(def.size.X + 3, 2, def.size.Z + 3), CFrame.new(c + Vector3.new(0, GROUND_TOP + def.size.Y + 1, 0)), COLORS.wallTop, Enum.Material.Slate)
	part(model, "Roof", Vector3.new(def.size.X - 2, 4, def.size.Z - 2), CFrame.new(c + Vector3.new(0, GROUND_TOP + def.size.Y + 4, 0)), COLORS.roof, Enum.Material.Slate)
end

local function buildTent(model: Model, def: BuildingDef)
	local c = world(def.center)
	part(model, "Canvas", def.size, CFrame.new(c + Vector3.new(0, GROUND_TOP + def.size.Y / 2, 0)), COLORS.canvas, Enum.Material.Fabric)
end

local function buildBuildings(root: Folder)
	local buildings = folder(root, "Buildings")
	for _, def in Refuge.buildings do
		once(buildings, def.id, function(model)
			if def.kind == "tower" then
				buildTower(model, def)
			elseif def.kind == "tent" then
				buildTent(model, def)
			else
				buildHouseLike(model, def)
			end
			model:SetAttribute("RefugeBuildingId", def.id)
		end)
	end

	-- The player spawn inside the Awakening House (a SpawnLocation named RefugeSpawn made in Studio wins).
	local spawns = folder(root, "SpawnPoints")
	if not spawns:FindFirstChild("RefugeSpawn") then
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "RefugeSpawn"
		spawn.Size = Vector3.new(6, 1, 6)
		spawn.CFrame = CFrame.lookAt(world(Refuge.spawn), world(Refuge.npcs.talia.position))
		spawn.Anchored = true
		spawn.Neutral = true
		spawn.Duration = 0
		spawn.Transparency = 0.6
		spawn.Material = Enum.Material.SmoothPlastic
		spawn.Color = COLORS.glow
		spawn:SetAttribute("Greybox", true)
		spawn.Parent = spawns
	end
end

-- ---------- plaza, props ----------

local function lantern(parent: Instance, name: string, localPos: Vector3)
	once(parent, name, function(model)
		local base = world(Vector3.new(localPos.X, 0, localPos.Z)) + Vector3.new(0, GROUND_TOP, 0)
		part(model, "Post", Vector3.new(0.8, 10, 0.8), CFrame.new(base + Vector3.new(0, 5, 0)), COLORS.timber, Enum.Material.Wood)
		part(model, "Lamp", Vector3.new(1.8, 1.8, 1.8), CFrame.new(base + Vector3.new(0, 10.5, 0)), COLORS.glow, nil, { neon = true, collide = false })
	end)
end

local function bench(parent: Instance, name: string, localPos: Vector3, yaw: number)
	once(parent, name, function(model)
		local cf = CFrame.new(world(Vector3.new(localPos.X, 0, localPos.Z)) + Vector3.new(0, GROUND_TOP, 0)) * CFrame.Angles(0, yaw, 0)
		part(model, "Seat", Vector3.new(7, 0.5, 2), cf * CFrame.new(0, 1.6, 0), COLORS.timber, Enum.Material.Wood)
		part(model, "LegA", Vector3.new(0.5, 1.6, 1.6), cf * CFrame.new(-2.8, 0.8, 0), COLORS.timber, Enum.Material.Wood)
		part(model, "LegB", Vector3.new(0.5, 1.6, 1.6), cf * CFrame.new(2.8, 0.8, 0), COLORS.timber, Enum.Material.Wood)
	end)
end

local function stall(parent: Instance, name: string, localPos: Vector3, yaw: number, color: Color3)
	once(parent, name, function(model)
		local cf = CFrame.new(world(Vector3.new(localPos.X, 0, localPos.Z)) + Vector3.new(0, GROUND_TOP, 0)) * CFrame.Angles(0, yaw, 0)
		part(model, "Table", Vector3.new(8, 3, 3.5), cf * CFrame.new(0, 1.5, 0), COLORS.timber, Enum.Material.Wood)
		part(model, "PostA", Vector3.new(0.6, 8, 0.6), cf * CFrame.new(-4, 4, -2.5), COLORS.timber, Enum.Material.Wood)
		part(model, "PostB", Vector3.new(0.6, 8, 0.6), cf * CFrame.new(4, 4, -2.5), COLORS.timber, Enum.Material.Wood)
		part(model, "Canopy", Vector3.new(10, 0.5, 7), cf * CFrame.new(0, 8.2, 0), color, Enum.Material.Fabric)
	end)
end

local function buildPlaza(root: Folder)
	local plaza = folder(root, "Plaza")
	local radius = Refuge.plazaRadius

	once(plaza, "PlazaFloor", function(model)
		local center = world(Vector3.new(0, 0, 0)) + Vector3.new(0, GROUND_TOP + 0.1, 0)
		part(model, "Floor", Vector3.new(0.3, radius * 2, radius * 2), CFrame.new(center) * CFrame.Angles(0, 0, math.pi / 2), COLORS.plaza, Enum.Material.Cobblestone, { shape = Enum.PartType.Cylinder })
		part(model, "Ring", Vector3.new(0.4, 26, 26), CFrame.new(center + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, 0, math.pi / 2), COLORS.plazaRing, Enum.Material.Cobblestone, { shape = Enum.PartType.Cylinder })
	end)

	once(plaza, "ProtectiveCrystal", function(model)
		local base = world(Vector3.new(0, 0, 0)) + Vector3.new(0, GROUND_TOP, 0)
		part(model, "Pedestal", Vector3.new(3, 14, 14), CFrame.new(base + Vector3.new(0, 1.5, 0)) * CFrame.Angles(0, 0, math.pi / 2), COLORS.plazaRing, Enum.Material.Slate, { shape = Enum.PartType.Cylinder })
		local crystal = part(model, "Crystal", Vector3.new(5, 14, 5), CFrame.new(base + Vector3.new(0, 11, 0)) * CFrame.Angles(0, math.pi / 4, 0), COLORS.crystal, nil, { neon = true, collide = false })
		local light = Instance.new("PointLight")
		light.Color = COLORS.crystal
		light.Range = 40
		light.Brightness = 2
		light.Shadows = false
		light.Parent = crystal
	end)

	-- Quest notice board
	once(plaza, "QuestBoard", function(model)
		local base = world(Vector3.new(-18, 0, -22)) + Vector3.new(0, GROUND_TOP, 0)
		part(model, "PostA", Vector3.new(0.8, 9, 0.8), CFrame.new(base + Vector3.new(-3.5, 4.5, 0)), COLORS.timber, Enum.Material.Wood)
		part(model, "PostB", Vector3.new(0.8, 9, 0.8), CFrame.new(base + Vector3.new(3.5, 4.5, 0)), COLORS.timber, Enum.Material.Wood)
		part(model, "Board", Vector3.new(8, 5, 0.6), CFrame.new(base + Vector3.new(0, 5.5, 0)), COLORS.plaster, Enum.Material.Wood)
		part(model, "Cover", Vector3.new(9.5, 0.6, 2.4), CFrame.new(base + Vector3.new(0, 8.4, 0)), COLORS.roof, Enum.Material.Slate)
	end)

	local props = folder(root, "PropsAndFoliage")
	local stallColors = { Color3.fromRGB(150, 60, 50), Color3.fromRGB(60, 80, 130), Color3.fromRGB(190, 150, 70), Color3.fromRGB(70, 110, 80) }
	local stallSpots = { Vector3.new(-24, 0, 12), Vector3.new(24, 0, 12), Vector3.new(-24, 0, -12), Vector3.new(24, 0, -12) }
	for index, spot in stallSpots do
		stall(plaza, "Stall_" .. tostring(index), spot, if spot.X < 0 then math.pi / 2 else -math.pi / 2, stallColors[index])
	end
	bench(plaza, "Bench_1", Vector3.new(0, 0, 20), 0)
	bench(plaza, "Bench_2", Vector3.new(0, 0, -20), math.pi)
	bench(plaza, "Bench_3", Vector3.new(14, 0, 0), math.pi / 2)
	bench(plaza, "Bench_4", Vector3.new(-14, 0, 0), -math.pi / 2)

	-- Lanterns around the plaza and along the main road
	for index = 0, 7 do
		local angle = index * math.pi / 4
		lantern(props, "PlazaLantern_" .. tostring(index), Vector3.new(math.cos(angle) * (radius - 2), 0, math.sin(angle) * (radius - 2)))
	end
	for index = 0, 3 do
		local z = 50 + index * 22
		lantern(props, "RoadLantern_W" .. tostring(index), Vector3.new(-11, 0, z))
		lantern(props, "RoadLantern_E" .. tostring(index), Vector3.new(11, 0, z))
	end
end

-- ---------- training courtyard ----------

local function buildTraining(root: Folder)
	local zone = folder(root, "TrainingCourtyard")
	local c = Refuge.training.center
	local size = Refuge.training.size

	once(zone, "CourtyardFloor", function(model)
		part(model, "Pad", Vector3.new(size.X, 0.2, size.Z), CFrame.new(world(c) + Vector3.new(0, GROUND_TOP + 0.05, 0)), COLORS.training, Enum.Material.Ground)
	end)
	once(zone, "StonePillars", function(model)
		for index, corner in { Vector3.new(1, 0, 1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, -1) } do
			part(model, "Pillar_" .. tostring(index), Vector3.new(3, 12, 3), CFrame.new(world(c) + Vector3.new(corner.X * (size.X / 2 - 2), GROUND_TOP + 6, corner.Z * (size.Z / 2 - 2))), COLORS.wall, Enum.Material.Slate)
		end
	end)
	-- Low fence with an opening on the plaza side (west)
	once(zone, "Fence", function(model)
		local halfX, halfZ = size.X / 2, size.Z / 2
		local function rail(name: string, a: Vector3, b: Vector3)
			local mid = (a + b) / 2
			local length = (b - a).Magnitude
			local cf = CFrame.lookAt(world(c) + mid + Vector3.new(0, GROUND_TOP + 2.5, 0), world(c) + b + Vector3.new(0, GROUND_TOP + 2.5, 0))
			part(model, name, Vector3.new(0.6, 0.6, length), cf, COLORS.timber, Enum.Material.Wood)
		end
		rail("North", Vector3.new(-halfX, 0, -halfZ), Vector3.new(halfX, 0, -halfZ))
		rail("South", Vector3.new(-halfX, 0, halfZ), Vector3.new(halfX, 0, halfZ))
		rail("East", Vector3.new(halfX, 0, -halfZ), Vector3.new(halfX, 0, halfZ))
		rail("WestNorth", Vector3.new(-halfX, 0, -halfZ), Vector3.new(-halfX, 0, -12))
		rail("WestSouth", Vector3.new(-halfX, 0, 12), Vector3.new(-halfX, 0, halfZ))
	end)
	addSign(zone, "TrainingCourtyard", c + Vector3.new(-size.X / 2 + 3, 0, -14), "Тренировочный двор")
end

-- ---------- zone signs, fence, barrels, forest ----------

local function buildOutside(root: Folder)
	local props = folder(root, "PropsAndFoliage")
	local fenceCfg = Refuge.outerFence

	once(props, "OuterFence", function(model)
		local x = fenceCfg.xMin
		while x <= fenceCfg.xMax do
			if math.abs(x) > fenceCfg.breachHalfWidth then
				part(model, "Post_" .. tostring(x), Vector3.new(1, 6, 1), CFrame.new(world(Vector3.new(x, 0, fenceCfg.z)) + Vector3.new(0, GROUND_TOP + 3, 0)), COLORS.timber, Enum.Material.Wood)
			end
			x += fenceCfg.postSpacing
		end
		local function rail(name: string, x1: number, x2: number)
			local length = x2 - x1
			part(model, name, Vector3.new(length, 0.6, 0.6), CFrame.new(world(Vector3.new((x1 + x2) / 2, 0, fenceCfg.z)) + Vector3.new(0, GROUND_TOP + 4.2, 0)), COLORS.timber, Enum.Material.Wood)
		end
		rail("RailWest", fenceCfg.xMin, -fenceCfg.breachHalfWidth)
		rail("RailEast", fenceCfg.breachHalfWidth, fenceCfg.xMax)
	end)

	once(props, "Barrels", function(model)
		for index, position in Refuge.barrels do
			part(model, "Barrel_" .. tostring(index), Vector3.new(4, 3.4, 3.4), CFrame.new(world(position) + Vector3.new(0, GROUND_TOP + 1.7, 0)) * CFrame.Angles(0, 0, math.pi / 2), COLORS.timber, Enum.Material.Wood, { shape = Enum.PartType.Cylinder })
		end
	end)

	once(props, "Forest", function(model)
		local rng = Random.new(Refuge.forest.seed)
		local half = Refuge.wallHalf + 10
		local min, max = Refuge.groundMin, Refuge.groundMax
		local placed = 0
		local attempts = 0
		while placed < Refuge.forest.treeCount and attempts < Refuge.forest.treeCount * 20 do
			attempts += 1
			local x = rng:NextNumber(min.X + 8, max.X - 8)
			local z = rng:NextNumber(min.Z + 8, max.Z - 8)
			local insideWalls = math.abs(x) <= half and math.abs(z) <= half
			local onRoad = math.abs(x) <= Refuge.forest.roadWidth and z > 0
			local inZones = math.abs(x) <= 70 and z >= 140 and z <= 245
			-- The old stone road north, the apron of the north gate and the ground around the ruin stay clear.
			local tower = Refuge.ruinedTower
			local onNorthRoad = math.abs(x) <= tower.roadWidth + 6 and z < -Refuge.wallHalf and z > Refuge.RuinedTowerDoorZ() - 4
			local northApron = math.abs(x) <= 40 and z < -Refuge.wallHalf and z > -Refuge.wallHalf - 40
			local nearTower = Vector2.new(x - tower.center.X, z - tower.center.Z).Magnitude < 55
			if not insideWalls and not onRoad and not inZones and not onNorthRoad and not northApron and not nearTower then
				placed += 1
				local height = rng:NextNumber(10, 16)
				local base = world(Vector3.new(x, 0, z)) + Vector3.new(0, GROUND_TOP, 0)
				part(model, "Trunk_" .. tostring(placed), Vector3.new(2, height, 2), CFrame.new(base + Vector3.new(0, height / 2, 0)), COLORS.trunk, Enum.Material.Wood)
				part(model, "Crown_" .. tostring(placed), Vector3.new(11, 11, 11), CFrame.new(base + Vector3.new(0, height + 3, 0)), COLORS.foliage, Enum.Material.Grass, { shape = Enum.PartType.Ball, collide = false })
			end
		end
	end)
end

local function buildSigns(root: Folder)
	local signs = folder(root, "Signs")
	addSign(signs, "AwakeningHouse", Vector3.new(-70, 0, -50), "Дом пробуждения")
	addSign(signs, "ArcaneArchive", Vector3.new(75, 0, -49), "Архив магии")
	addSign(signs, "CentralPlaza", Vector3.new(0, 0, 30), "Центральная площадь")
	addSign(signs, "Residential", Vector3.new(-62, 0, 40), "Жилая зона")
	addSign(signs, "MainGate", Vector3.new(14, 0, 110), "Главные ворота")
	addSign(signs, "ForestRoad", Vector3.new(14, 0, 135), "Лесная дорога (опасно)")
	addSign(signs, "NorthGate", Vector3.new(14, 0, -110), "Северные ворота")
	addSign(signs, "TowerRoad", Vector3.new(14, 0, -Refuge.wallHalf - 18), "Старая дорога к башне")
end

-- ---------- ruined tower (quest 6) ----------

-- Greybox of a burnt tower north of the Refuge: four broken corner columns, wall stumps of different height,
-- a door in the south wall facing the road, rubble, faded seals on the ground, dead trees and a ground that
-- gets darker towards the tower. A real architecture replaces this later; nothing in the gameplay depends on it.
local function buildRuinedTower(root: Folder)
	local site = folder(root, "RuinedTowerSite")
	local tower = Refuge.ruinedTower
	local c = world(tower.center)
	local half = tower.footprint.X / 2 - 3 -- centre line of the walls
	local thick = 3

	local function block(model: Model, name: string, offsetX: number, offsetZ: number, sizeX: number, height: number, sizeZ: number, color: Color3, tilt: CFrame?)
		local cf = CFrame.new(c + Vector3.new(offsetX, GROUND_TOP + height / 2, offsetZ))
		part(model, name, Vector3.new(sizeX, height, sizeZ), if tilt then cf * tilt else cf, color, Enum.Material.Slate)
	end

	once(site, "RuinedTower", function(model)
		-- corner columns: north-west is the tallest, its top is the landmark seen from the gates
		local corners = {
			{ name = "NW", x = -half, z = -half, h = tower.height },
			{ name = "NE", x = half, z = -half, h = tower.height * 0.74 },
			{ name = "SW", x = -half, z = half, h = tower.height * 0.63 },
			{ name = "SE", x = half, z = half, h = tower.height * 0.86 },
		}
		for _, corner in corners do
			block(model, "Column_" .. corner.name, corner.x, corner.z, 6, corner.h, 6, COLORS.ruin, nil)
			-- jagged broken top
			part(model, "BrokenTop_" .. corner.name, Vector3.new(4.5, 3, 5), CFrame.new(c + Vector3.new(corner.x, GROUND_TOP + corner.h + 1, corner.z)) * CFrame.Angles(0.22, 0.4, 0.12), COLORS.ruinDark, Enum.Material.Slate)
		end

		local run = half - 3 -- the wall runs between the columns
		-- back (north) wall: mostly standing
		block(model, "Wall_North", 0, -half, run * 2, 40, thick, COLORS.ruin, nil)
		-- west wall: one tall part, one breach, one stump
		block(model, "Wall_West_A", -half, -run + 5, thick, 34, 10, COLORS.ruin, nil)
		block(model, "Wall_West_B", -half, run - 3, thick, 12, 6, COLORS.ruinDark, nil)
		-- east wall: collapsed in the middle
		block(model, "Wall_East_A", half, -run + 4, thick, 26, 8, COLORS.ruin, nil)
		block(model, "Wall_East_B", half, run - 2, thick, 8, 4, COLORS.ruinDark, nil)
		-- south wall with the door in the middle (doorWidth), stumps on both sides
		local sideLength = run - tower.doorWidth / 2
		block(model, "Wall_South_West", -(tower.doorWidth / 2 + sideLength / 2), half, sideLength, 22, thick, COLORS.ruin, nil)
		block(model, "Wall_South_East", tower.doorWidth / 2 + sideLength / 2, half, sideLength, 15, thick, COLORS.ruinDark, nil)
		-- a fallen lintel lies in front of the door, off the road centre
		part(model, "FallenLintel", Vector3.new(11, 2.4, 3.2), CFrame.new(c + Vector3.new(11, GROUND_TOP + 1.2, half + 8)) * CFrame.Angles(0, -0.5, 0.06), COLORS.ruin, Enum.Material.Slate)

		-- the burnt floor inside
		part(model, "ScorchedFloor", Vector3.new(tower.footprint.X - 8, 0.2, tower.footprint.Z - 8), CFrame.new(c + Vector3.new(0, GROUND_TOP + 0.08, 0)), COLORS.soot, Enum.Material.Slate, { collide = false })

		-- rubble in a ring, none on the road in front of the door
		local rng = Random.new(11)
		for index = 1, 18 do
			local angle = rng:NextNumber(0, math.pi * 2)
			local radius = rng:NextNumber(14, 30)
			local x = math.cos(angle) * radius
			local z = math.sin(angle) * radius
			if not (math.abs(x) < 8 and z > half) then
				local size = rng:NextNumber(1.5, 4)
				part(model, "Rubble_" .. tostring(index), Vector3.new(size * rng:NextNumber(0.8, 1.6), size * 0.7, size), CFrame.new(c + Vector3.new(x, GROUND_TOP + size * 0.3, z)) * CFrame.Angles(rng:NextNumber(0, 0.5), rng:NextNumber(0, 3), rng:NextNumber(0, 0.5)), if index % 3 == 0 then COLORS.ruinDark else COLORS.ruin, Enum.Material.Slate)
			end
		end
	end)

	-- Remains of magic seals: faint rings and rune plates on the ground around the ruin (decoration only).
	once(site, "FadedSeals", function(model)
		for index, radius in { 24, 29 } do
			part(model, "SealRing_" .. tostring(index), Vector3.new(0.12, radius * 2, radius * 2), CFrame.new(c + Vector3.new(0, GROUND_TOP + 0.09 + index * 0.01, 0)) * CFrame.Angles(0, 0, math.pi / 2), COLORS.seal, Enum.Material.Neon, { shape = Enum.PartType.Cylinder, transparency = 0.82, collide = false })
		end
		for index = 1, 6 do
			local angle = index * math.pi / 3 + 0.3
			local x = math.cos(angle) * 26
			local z = math.sin(angle) * 26
			part(model, "RunePlate_" .. tostring(index), Vector3.new(3.2, 0.12, 3.2), CFrame.new(c + Vector3.new(x, GROUND_TOP + 0.1, z)) * CFrame.Angles(0, angle, 0), COLORS.seal, Enum.Material.Neon, { transparency = 0.6, collide = false })
		end
	end)

	-- Burnt dead trees around the tower (trunk and two bare branches).
	once(site, "DeadTrees", function(model)
		local rng = Random.new(23)
		local placed = 0
		local attempts = 0
		while placed < 14 and attempts < 200 do
			attempts += 1
			local angle = rng:NextNumber(0, math.pi * 2)
			local radius = rng:NextNumber(34, 72)
			local x = math.cos(angle) * radius
			local z = math.sin(angle) * radius
			local localPos = tower.center + Vector3.new(x, 0, z)
			local onRoad = math.abs(localPos.X) <= tower.roadWidth + 4 and localPos.Z > tower.center.Z
			if not onRoad then
				placed += 1
				local height = rng:NextNumber(8, 14)
				local base = c + Vector3.new(x, GROUND_TOP, z)
				part(model, "Dead_" .. tostring(placed), Vector3.new(1.6, height, 1.6), CFrame.new(base + Vector3.new(0, height / 2, 0)), COLORS.deadWood, Enum.Material.Wood)
				for branch = 1, 2 do
					local side = if branch == 1 then 1 else -1
					part(model, "DeadBranch_" .. tostring(placed) .. "_" .. tostring(branch), Vector3.new(0.7, 4.5, 0.7), CFrame.new(base + Vector3.new(side * 1.6, height * 0.72, 0)) * CFrame.Angles(0, 0, -side * 0.9), COLORS.deadWood, Enum.Material.Wood, { collide = false })
				end
			end
		end
	end)

	-- The ground gets gloomier towards the tower: flat dark layers, darker the closer to the ruin. The road stays on top.
	once(site, "Gloom", function(model)
		for index, band in tower.gloom do
			local length = math.abs(band.zTo - band.zFrom)
			local centerZ = (band.zFrom + band.zTo) / 2
			part(model, "Gloom_" .. tostring(index), Vector3.new(260, 0.04, length), CFrame.new(world(Vector3.new(0, 0, centerZ)) + Vector3.new(0, GROUND_TOP + 0.03, 0)), COLORS.soot, Enum.Material.SmoothPlastic, { transparency = band.transparency, collide = false })
		end
	end)
end

-- ---------- temporary travel pads ----------

local lastTravelAt: { [Player]: number } = {}

local function travelPad(parent: Instance, name: string, worldPos: Vector3, label: string, destination: () -> CFrame)
	once(parent, name, function(model)
		local pad = part(model, "Pad", Vector3.new(0.4, 8, 8), CFrame.new(worldPos + Vector3.new(0, GROUND_TOP + 0.3, 0)) * CFrame.Angles(0, 0, math.pi / 2), COLORS.crystal, nil, { shape = Enum.PartType.Cylinder, neon = true, collide = false })
		pad.Transparency = 0.45
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "TravelPrompt"
		prompt.ActionText = "Идти"
		prompt.ObjectText = label
		prompt.HoldDuration = 0.4
		prompt.MaxActivationDistance = UiVisibility.promptDistance
		prompt.RequiresLineOfSight = false
		prompt.Parent = pad
		prompt.Triggered:Connect(function(player: Player)
			local now = os.clock()
			if now - (lastTravelAt[player] or 0) < Refuge.travel.cooldownSeconds then
				return
			end
			lastTravelAt[player] = now
			local character = player.Character
			if character and character.Parent then
				character:PivotTo(destination())
			end
		end)
	end)
end

local function buildTravel(root: Folder)
	local travel = folder(root, "Travel")
	local cfg = Refuge.travel
	travelPad(travel, "ToSanctum", world(cfg.toSanctumPad), cfg.toSanctumLabel, function()
		return CFrame.lookAt(cfg.sanctumArrival, cfg.sanctumArrival + Vector3.new(0, 0, -60))
	end)
	-- The return pad stands in the Sanctum hall but belongs to the Refuge folder (the Sanctum itself is not edited).
	travelPad(travel, "ToRefuge", cfg.fromSanctumPad, cfg.fromSanctumLabel, function()
		local arrival = world(Vector3.new(0, 4, 100))
		return CFrame.lookAt(arrival, arrival + Vector3.new(0, 0, -60))
	end)
end

-- ---------- service ----------

function RefugeService:Init()
	if built then
		return
	end
	built = true

	local existing = Workspace:FindFirstChild(ROOT_NAME)
	if existing and existing:GetAttribute("Generate") == false then
		return
	end
	local root: Folder
	if existing and existing:IsA("Folder") then
		root = existing
	else
		root = Instance.new("Folder")
		root.Name = ROOT_NAME
		root.Parent = Workspace
	end

	buildGround(root)
	buildRoads(root)
	buildWalls(root)
	buildBuildings(root)
	buildPlaza(root)
	buildTraining(root)
	buildOutside(root)
	buildRuinedTower(root)
	buildSigns(root)
	buildTravel(root)
end

local function findSpawn(): BasePart?
	local root = Workspace:FindFirstChild(ROOT_NAME)
	local found = if root then root:FindFirstChild("RefugeSpawn", true) else nil
	if found and found:IsA("SpawnLocation") then
		return found
	end
	return nil
end

-- New players start in the Awakening House and respawn there.
local function assignSpawn(player: Player)
	local spawn = spawnPart
	if spawn and spawn.Parent then
		player.RespawnLocation = spawn :: any
	end
end

function RefugeService:Start()
	if started then
		return
	end
	started = true
	spawnPart = findSpawn()
	Players.PlayerAdded:Connect(assignSpawn)
	Players.PlayerRemoving:Connect(function(player: Player)
		placedOnce[player] = nil
		lastTravelAt[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		assignSpawn(player)
	end
end

-- The character usually exists before the saved data is ready, so the first spawn happened wherever Roblox
-- chose. Once per join, move the character to the Awakening House (respawns use RespawnLocation).
function RefugeService:OnPlayerReady(player: Player)
	assignSpawn(player)
	if placedOnce[player] then
		return
	end
	placedOnce[player] = true
	local spawn = spawnPart
	local character = player.Character
	if spawn and spawn.Parent and character and character.Parent then
		character:PivotTo(spawn.CFrame + Vector3.new(0, 4, 0))
	end
end

return RefugeService
