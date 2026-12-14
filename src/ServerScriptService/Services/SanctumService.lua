--!strict

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local TrainingYard = require(ReplicatedStorage.Shared.Config.TrainingYard)
local TowerService = require(script.Parent.TowerService)
local UiVisibility = require(ReplicatedStorage.Shared.Config.UiVisibility)
local WorldLabelTag = require(script.Parent.WorldLabelTag)

local SANCTUM_NAME = "CinderSanctum"
local SANCTUM_ORIGIN = Vector3.new(0, 0, -10)
local FLOOR_SIZE = Vector3.new(96, 2, 96)
local WALL_HEIGHT = 16
local WALL_THICKNESS = 3
local TRIGGER_COOLDOWN_SECONDS = 1.0

local COLORS = {
	floor = Color3.fromRGB(38, 33, 34),
	path = Color3.fromRGB(43, 37, 37),
	wall = Color3.fromRGB(40, 34, 35),
	pillar = Color3.fromRGB(46, 39, 39),
	pedestal = Color3.fromRGB(50, 42, 40),
	emberTrim = Color3.fromRGB(108, 52, 26),
	emberNeon = Color3.fromRGB(112, 46, 16),
	emberBright = Color3.fromRGB(122, 64, 24),
	portalCore = Color3.fromRGB(120, 54, 18),
	emberText = Color3.fromRGB(236, 168, 108),
	archivistTrim = Color3.fromRGB(112, 88, 46),
	archivistNeon = Color3.fromRGB(122, 98, 52),
	archivistText = Color3.fromRGB(232, 194, 124),
	fireMasterRobe = Color3.fromRGB(132, 44, 30),
	archivistRobe = Color3.fromRGB(110, 78, 42),
	instructorRobe = Color3.fromRGB(146, 68, 34),
	figureHood = Color3.fromRGB(42, 35, 36),
	spawnPad = Color3.fromRGB(44, 38, 37),
}

local SanctumService = {
	Name = "SanctumService",
	SpawnCFrame = CFrame.lookAt(Vector3.new(0, 3.5, 24), Vector3.new(0, 3.5, -44)),
}

local built = false
local started = false
local portalPrompt: ProximityPrompt? = nil
local lastTriggerAt: { [Player]: number } = {}

local function configureLighting()
	Lighting.ClockTime = 15.5
	Lighting.EnvironmentSpecularScale = 0
	Lighting.EnvironmentDiffuseScale = 0.35
	Lighting.Ambient = Color3.fromRGB(84, 70, 66)
	Lighting.OutdoorAmbient = Color3.fromRGB(92, 76, 70)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 224, 194)
	Lighting.ColorShift_Bottom = Color3.fromRGB(64, 48, 44)
	Lighting.Brightness = 1.15
	Lighting.ExposureCompensation = -0.1
	Lighting.GlobalShadows = false

	local existingAtmosphere = Lighting:FindFirstChild("SanctumAtmosphere")
	local atmosphere: Atmosphere = if existingAtmosphere and existingAtmosphere:IsA("Atmosphere")
		then existingAtmosphere
		else Instance.new("Atmosphere")
	atmosphere.Name = "SanctumAtmosphere"
	atmosphere.Density = 0.18
	atmosphere.Offset = 0.1
	atmosphere.Color = Color3.fromRGB(226, 176, 142)
	atmosphere.Decay = Color3.fromRGB(172, 114, 86)
	atmosphere.Glare = 0
	atmosphere.Haze = 0.8
	atmosphere.Parent = Lighting

	local existingBloom = Lighting:FindFirstChild("SanctumBloom")
	local bloom: BloomEffect = if existingBloom and existingBloom:IsA("BloomEffect")
		then existingBloom
		else Instance.new("BloomEffect")
	bloom.Name = "SanctumBloom"
	bloom.Enabled = true
	bloom.Intensity = 0.16
	bloom.Size = 12
	bloom.Threshold = 1.25
	bloom.Parent = Lighting
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = if canCollide ~= nil then canCollide else true
	part.Material = material
	part.Color = color
	part.Parent = parent
	return part
end

local function addPointLight(parent: Instance, color: Color3, brightness: number, range: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = brightness
	light.Range = range
	light.Parent = parent
end

local function attachNameplate(adornee: BasePart, title: string, subtitle: string, titleColor: Color3, offsetY: number, kind: string?, hasPrompt: boolean?)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Nameplate"
	billboard.Size = UDim2.fromOffset(160, 42)
	billboard.StudsOffset = Vector3.new(0, offsetY, 0)
	billboard.Adornee = adornee
	billboard.Parent = adornee
	WorldLabelTag.Tag(billboard, kind or "building", { hasPrompt = hasPrompt })

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(20, 14, 16)
	bg.BackgroundTransparency = 0.2
	bg.BorderSizePixel = 0
	bg.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = bg

	local stroke = Instance.new("UIStroke")
	stroke.Color = COLORS.emberNeon
	stroke.Thickness = 1
	stroke.Transparency = 0.35
	stroke.Parent = bg

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(1, -8, 0, 22)
	titleLabel.Position = UDim2.fromOffset(4, 2)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextSize = 13
	titleLabel.TextColor3 = titleColor
	titleLabel.Text = title
	titleLabel.Parent = bg

	local subLabel = Instance.new("TextLabel")
	subLabel.Size = UDim2.new(1, -8, 0, 16)
	subLabel.Position = UDim2.fromOffset(4, 24)
	subLabel.BackgroundTransparency = 1
	subLabel.Font = Enum.Font.Gotham
	subLabel.TextSize = 11
	subLabel.TextColor3 = Color3.fromRGB(208, 194, 186)
	subLabel.Text = subtitle
	subLabel.Parent = bg
end

local function buildBrazierColumn(parent: Instance, name: string, basePos: Vector3, height: number)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	makePart(
		model,
		"Plinth",
		Vector3.new(4.2, 1.2, 4.2),
		CFrame.new(basePos + Vector3.new(0, 0.6, 0)),
		COLORS.pedestal,
		Enum.Material.Cobblestone
	)
	makePart(
		model,
		"Shaft",
		Vector3.new(3, height, 3),
		CFrame.new(basePos + Vector3.new(0, height / 2, 0)),
		COLORS.pillar,
		Enum.Material.Slate
	)
	makePart(
		model,
		"EmberBand",
		Vector3.new(3.2, 0.45, 3.2),
		CFrame.new(basePos + Vector3.new(0, 3.5, 0)),
		COLORS.emberNeon,
		Enum.Material.Neon
	)
	local flame = makePart(
		model,
		"BrazierCore",
		Vector3.new(1.8, 1.2, 1.8),
		CFrame.new(basePos + Vector3.new(0, 4.4, 0)),
		COLORS.emberBright,
		Enum.Material.Neon,
		false
	)
	addPointLight(flame, COLORS.emberBright, 0.35, 28)
end

local function buildNpcPlaceholder(
	parent: Instance,
	name: string,
	displayTitle: string,
	subtitle: string,
	position: Vector3,
	lookTarget: Vector3,
	robeColor: Color3,
	trimColor: Color3,
	accentColor: Color3,
	titleColor: Color3
)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local flatLook = Vector3.new(lookTarget.X, position.Y, lookTarget.Z)
	local facing = CFrame.lookAt(position, flatLook)

	makePart(
		model,
		"Dais",
		Vector3.new(11, 0.8, 11),
		facing * CFrame.new(0, 0.4, 0),
		COLORS.pedestal,
		Enum.Material.Concrete
	)
	makePart(
		model,
		"DaisTrim",
		Vector3.new(9.6, 0.86, 9.6),
		facing * CFrame.new(0, 0.43, 0),
		trimColor,
		Enum.Material.SmoothPlastic,
		false
	)
	makePart(
		model,
		"DaisTop",
		Vector3.new(9, 0.9, 9),
		facing * CFrame.new(0, 0.45, 0),
		COLORS.path,
		Enum.Material.Concrete
	)

	makePart(
		model,
		"PlaceholderPedestal",
		Vector3.new(3.6, 0.6, 3.6),
		facing * CFrame.new(0, 1.2, 0),
		COLORS.pillar,
		Enum.Material.Cobblestone
	)
	local body = makePart(
		model,
		"PlaceholderBody",
		Vector3.new(2.2, 3.4, 1.4),
		facing * CFrame.new(0, 3.2, 0),
		robeColor,
		Enum.Material.SmoothPlastic
	)
	local head = makePart(
		model,
		"PlaceholderHead",
		Vector3.new(1.5, 1.5, 1.5),
		facing * CFrame.new(0, 5.65, 0),
		COLORS.figureHood,
		Enum.Material.SmoothPlastic
	)
	makePart(
		model,
		"EmberCrest",
		Vector3.new(0.6, 0.6, 0.2),
		facing * CFrame.new(0, 3.8, -0.75),
		accentColor,
		Enum.Material.Neon,
		false
	)
	addPointLight(body, accentColor, 0.25, 14)

	attachNameplate(head, displayTitle, subtitle, titleColor, 2.6, "npc")
end

local function buildCentralHall(sanctum: Folder)
	local hall = Instance.new("Folder")
	hall.Name = "CentralHall"
	hall.Parent = sanctum

	-- Raised slightly above Y = 0 so the entire Sanctum floor clears any default Baseplate with zero z-fighting
	makePart(
		hall,
		"SanctumFloor",
		FLOOR_SIZE,
		CFrame.new(SANCTUM_ORIGIN - Vector3.new(0, FLOOR_SIZE.Y / 2 - 0.12, 0)),
		COLORS.floor,
		Enum.Material.Concrete
	)

	-- Non-overlapping cross pathways on consistent volcanic stone
	makePart(
		hall,
		"NorthSouthPath",
		Vector3.new(12, 0.16, 74),
		CFrame.new(Vector3.new(0, 0.18, -9)),
		COLORS.path,
		Enum.Material.Concrete
	)
	makePart(
		hall,
		"WestPath",
		Vector3.new(27, 0.16, 10),
		CFrame.new(Vector3.new(-19.5, 0.18, -10)),
		COLORS.path,
		Enum.Material.Concrete
	)
	makePart(
		hall,
		"EastPath",
		Vector3.new(27, 0.16, 10),
		CFrame.new(Vector3.new(19.5, 0.18, -10)),
		COLORS.path,
		Enum.Material.Concrete
	)

	-- Central Ember Hearth medallion (no neon floor slabs)
	local hearthCenter = Vector3.new(0, 0, -10)
	makePart(
		hall,
		"HearthOuter",
		Vector3.new(16, 0.35, 16),
		CFrame.new(hearthCenter + Vector3.new(0, 0.175, 0)),
		COLORS.pillar,
		Enum.Material.Concrete
	)
	makePart(
		hall,
		"HearthRuneRing",
		Vector3.new(12.4, 0.42, 12.4),
		CFrame.new(hearthCenter + Vector3.new(0, 0.21, 0)),
		COLORS.emberTrim,
		Enum.Material.SmoothPlastic,
		false
	)
	makePart(
		hall,
		"HearthInner",
		Vector3.new(10.8, 0.48, 10.8),
		CFrame.new(hearthCenter + Vector3.new(0, 0.24, 0)),
		COLORS.floor,
		Enum.Material.Concrete
	)
	makePart(
		hall,
		"HearthBrazier",
		Vector3.new(4.2, 1.4, 4.2),
		CFrame.new(hearthCenter + Vector3.new(0, 0.7, 0)),
		COLORS.pedestal,
		Enum.Material.Cobblestone
	)
	local hearthFlame = makePart(
		hall,
		"HearthEmberCore",
		Vector3.new(2.4, 1.6, 2.4),
		CFrame.new(hearthCenter + Vector3.new(0, 1.9, 0)),
		COLORS.emberBright,
		Enum.Material.Neon,
		false
	)
	addPointLight(hearthFlame, COLORS.emberBright, 0.45, 36)

	-- Perimeter walls
	local halfX = FLOOR_SIZE.X / 2
	local halfZ = FLOOR_SIZE.Z / 2
	local wallY = WALL_HEIGHT / 2

	local walls = {
		{
			name = "NorthWall",
			size = Vector3.new(FLOOR_SIZE.X, WALL_HEIGHT, WALL_THICKNESS),
			pos = Vector3.new(SANCTUM_ORIGIN.X, wallY, SANCTUM_ORIGIN.Z - halfZ + WALL_THICKNESS / 2),
		},
		{
			name = "SouthWall",
			size = Vector3.new(FLOOR_SIZE.X, WALL_HEIGHT, WALL_THICKNESS),
			pos = Vector3.new(SANCTUM_ORIGIN.X, wallY, SANCTUM_ORIGIN.Z + halfZ - WALL_THICKNESS / 2),
		},
		{
			name = "WestWall",
			size = Vector3.new(WALL_THICKNESS, WALL_HEIGHT, FLOOR_SIZE.Z - WALL_THICKNESS * 2),
			pos = Vector3.new(SANCTUM_ORIGIN.X - halfX + WALL_THICKNESS / 2, wallY, SANCTUM_ORIGIN.Z),
		},
		{
			name = "EastWallNorth",
			size = Vector3.new(WALL_THICKNESS, WALL_HEIGHT, 39),
			pos = Vector3.new(SANCTUM_ORIGIN.X + halfX - WALL_THICKNESS / 2, wallY, -35.5),
		},
		{
			name = "EastWallSouth",
			size = Vector3.new(WALL_THICKNESS, WALL_HEIGHT, 39),
			pos = Vector3.new(SANCTUM_ORIGIN.X + halfX - WALL_THICKNESS / 2, wallY, 15.5),
		},
	}

	for _, spec in walls do
		makePart(hall, spec.name, spec.size, CFrame.new(spec.pos), COLORS.wall, Enum.Material.Cobblestone)
	end

	local archZCenter = (TrainingYard.archZMin + TrainingYard.archZMax) / 2
	local archWidth = TrainingYard.archZMax - TrainingYard.archZMin
	local archLintel = makePart(
		hall,
		"TrainingYardArchLintel",
		Vector3.new(WALL_THICKNESS + 0.6, 5, archWidth + 2),
		CFrame.new(Vector3.new(SANCTUM_ORIGIN.X + halfX - WALL_THICKNESS / 2, WALL_HEIGHT - 2.5, archZCenter)),
		COLORS.pillar,
		Enum.Material.Cobblestone
	)
	attachNameplate(archLintel, "Тренировочный двор", "Тест заклинаний и манекены", COLORS.emberText, 3.0)

	-- Hall columns
	local columnPositions = {
		Vector3.new(-16, 0, -28),
		Vector3.new(16, 0, -28),
		Vector3.new(-16, 0, 8),
		Vector3.new(16, 0, 8),
		Vector3.new(-38, 0, -34),
		Vector3.new(38, 0, -34),
		Vector3.new(-38, 0, 14),
		Vector3.new(38, 0, 14),
	}
	for index, pos in columnPositions do
		buildBrazierColumn(hall, "HallPillar_" .. tostring(index), pos, WALL_HEIGHT)
	end

	-- Arrival SpawnLocation facing North toward Cinder Ascent Portal
	if not Workspace:FindFirstChildOfClass("SpawnLocation") then
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "SanctumSpawn"
		spawn.Size = Vector3.new(8, 1, 8)
		spawn.CFrame = CFrame.lookAt(Vector3.new(0, 0.5, 24), Vector3.new(0, 0.5, -44))
		spawn.Anchored = true
		spawn.CanCollide = true
		spawn.Neutral = true
		spawn.Duration = 0
		spawn.Material = Enum.Material.Concrete
		spawn.Color = COLORS.spawnPad
		spawn.Parent = hall
	end
end

local function buildCinderAscentPortal(sanctum: Folder): ProximityPrompt
	local portalFolder = Instance.new("Folder")
	portalFolder.Name = "CinderAscentTeleportArea"
	portalFolder.Parent = sanctum

	local basePos = Vector3.new(0, 0, -44)

	makePart(
		portalFolder,
		"PortalDaisLower",
		Vector3.new(24, 0.6, 14),
		CFrame.new(basePos + Vector3.new(0, 0.3, 0)),
		COLORS.pillar,
		Enum.Material.Cobblestone
	)
	makePart(
		portalFolder,
		"PortalDaisUpper",
		Vector3.new(18, 0.6, 10),
		CFrame.new(basePos + Vector3.new(0, 0.9, -1)),
		COLORS.pedestal,
		Enum.Material.Concrete
	)
	makePart(
		portalFolder,
		"TeleportPad",
		Vector3.new(9, 0.2, 6),
		CFrame.new(basePos + Vector3.new(0, 1.3, 1.5)),
		COLORS.emberTrim,
		Enum.Material.SmoothPlastic,
		false
	)

	makePart(
		portalFolder,
		"LeftArchPillar",
		Vector3.new(3, 12, 3),
		CFrame.new(basePos + Vector3.new(-6.5, 7.2, -2)),
		COLORS.wall,
		Enum.Material.Cobblestone
	)
	makePart(
		portalFolder,
		"RightArchPillar",
		Vector3.new(3, 12, 3),
		CFrame.new(basePos + Vector3.new(6.5, 7.2, -2)),
		COLORS.wall,
		Enum.Material.Cobblestone
	)
	local lintel = makePart(
		portalFolder,
		"ArchLintel",
		Vector3.new(17, 2.6, 3.4),
		CFrame.new(basePos + Vector3.new(0, 13.5, -2)),
		COLORS.pillar,
		Enum.Material.Cobblestone
	)
	makePart(
		portalFolder,
		"ArchEmberTrim",
		Vector3.new(14, 0.5, 3.6),
		CFrame.new(basePos + Vector3.new(0, 12.4, -2)),
		COLORS.emberNeon,
		Enum.Material.Neon,
		false
	)

	local portalCore = makePart(
		portalFolder,
		"PortalGate",
		Vector3.new(10, 10.2, 0.8),
		CFrame.new(basePos + Vector3.new(0, 6.4, -2)),
		COLORS.portalCore,
		Enum.Material.Neon,
		false
	)
	portalCore.Transparency = 0.45
	addPointLight(portalCore, COLORS.portalCore, 0.5, 30)
	attachNameplate(lintel, "THE CINDER ASCENT", "Teleport to Tower (Floor 1)", COLORS.emberText, 3.0, "building", true)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "EnterCinderAscentPrompt"
	prompt.ActionText = "Enter Cinder Ascent"
	prompt.ObjectText = "Tower Portal"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = UiVisibility.promptDistance
	prompt.RequiresLineOfSight = false
	prompt.Parent = portalCore

	return prompt
end

local function buildNpcPlaceholders(sanctum: Folder)
	local npcFolder = Instance.new("Folder")
	npcFolder.Name = "SanctumLocations"
	npcFolder.Parent = sanctum

	local hallCenter = Vector3.new(0, 0, -10)

	buildNpcPlaceholder(
		npcFolder,
		"FireMasterPlaceholder",
		"Fire Master",
		"Ember Path Leader  •  Placeholder",
		Vector3.new(-30, 0, -10),
		hallCenter,
		COLORS.fireMasterRobe,
		COLORS.emberTrim,
		COLORS.emberBright,
		COLORS.emberText
	)

	buildNpcPlaceholder(
		npcFolder,
		"ArchivistPlaceholder",
		"Archivist",
		"Sanctum Lore  •  Placeholder",
		Vector3.new(30, 0, -10),
		hallCenter,
		COLORS.archivistRobe,
		COLORS.archivistTrim,
		COLORS.archivistNeon,
		COLORS.archivistText
	)

	buildNpcPlaceholder(
		npcFolder,
		"ModuleInstructorPlaceholder",
		"Module Instructor",
		"Spellcraft Training  •  Placeholder",
		Vector3.new(26, 0, 12),
		hallCenter,
		COLORS.instructorRobe,
		COLORS.emberTrim,
		COLORS.emberNeon,
		COLORS.emberText
	)

	-- Symmetric decorative ember monument opposite Module Instructor
	buildBrazierColumn(npcFolder, "SanctumEmberMonument", Vector3.new(-26, 0, 12), 7)
end

local function buildTrainingYard(sanctum: Folder)
	local yard = Instance.new("Folder")
	yard.Name = "TrainingYard"
	yard.Parent = sanctum

	local center = TrainingYard.floorCenter
	local floorSize = TrainingYard.floorSize
	local padSize = TrainingYard.innerPadSize

	-- Base floor aligned with SanctumFloor top (Y = 0.12)
	makePart(
		yard,
		"TrainingYardFloor",
		floorSize,
		CFrame.new(center - Vector3.new(0, floorSize.Y / 2 - 0.12, 0)),
		COLORS.floor,
		Enum.Material.Concrete
	)

	-- Distinct border trim and inner tile so the combat zone is clearly visible
	makePart(
		yard,
		"TrainingYardBorder",
		Vector3.new(padSize.X + 2, 0.12, padSize.Z + 2),
		CFrame.new(center + Vector3.new(0, 0.14, 0)),
		COLORS.emberTrim,
		Enum.Material.SmoothPlastic,
		false
	)
	makePart(
		yard,
		"TrainingYardPad",
		padSize,
		CFrame.new(center + Vector3.new(0, 0.18, 0)),
		Color3.fromRGB(58, 49, 46),
		Enum.Material.Slate
	)

	-- Low perimeter walls on North, South, and East sides
	local halfX = floorSize.X / 2
	local halfZ = floorSize.Z / 2
	local lowWallHeight = 5
	local lowWallY = lowWallHeight / 2
	local yardWalls = {
		{
			name = "YardNorthWall",
			size = Vector3.new(floorSize.X, lowWallHeight, WALL_THICKNESS),
			pos = Vector3.new(center.X, lowWallY, center.Z - halfZ + WALL_THICKNESS / 2),
		},
		{
			name = "YardSouthWall",
			size = Vector3.new(floorSize.X, lowWallHeight, WALL_THICKNESS),
			pos = Vector3.new(center.X, lowWallY, center.Z + halfZ - WALL_THICKNESS / 2),
		},
		{
			name = "YardEastWall",
			size = Vector3.new(WALL_THICKNESS, lowWallHeight, floorSize.Z - WALL_THICKNESS * 2),
			pos = Vector3.new(center.X + halfX - WALL_THICKNESS / 2, lowWallY, center.Z),
		},
	}
	for _, spec in yardWalls do
		makePart(yard, spec.name, spec.size, CFrame.new(spec.pos), COLORS.wall, Enum.Material.Cobblestone)
	end

	local signPost = makePart(
		yard,
		"TrainingYardSign",
		Vector3.new(2, 6, 2),
		CFrame.new(Vector3.new(center.X + halfX - 4, 3, center.Z)),
		COLORS.pedestal,
		Enum.Material.Cobblestone
	)
	attachNameplate(signPost, "Тренировочный двор", "Самоурон активен • Прогресс отключён", COLORS.emberText, 4.0)
end

function SanctumService:Init()
	if built then
		return
	end
	built = true

	configureLighting()

	if Workspace:FindFirstChild(SANCTUM_NAME) then
		return
	end

	local sanctum = Instance.new("Folder")
	sanctum.Name = SANCTUM_NAME
	sanctum.Parent = Workspace

	buildCentralHall(sanctum)
	buildTrainingYard(sanctum)
	portalPrompt = buildCinderAscentPortal(sanctum)
	buildNpcPlaceholders(sanctum)
end

function SanctumService:Start()
	if started then
		return
	end
	started = true

	if portalPrompt then
		portalPrompt.Triggered:Connect(function(player: Player)
			local now = os.clock()
			local last = lastTriggerAt[player] or 0
			if now - last < TRIGGER_COOLDOWN_SECONDS then
				return
			end
			lastTriggerAt[player] = now
			TowerService:StartRun(player, "cinder_ascent", nil)
		end)
	end
end

function SanctumService:OnPlayerReady(_player: Player) end

return SanctumService
