--!strict

--[[
	Stylized 3D character, enemy, and boss builders (Stage B visual upgrade).
	Matches the user's R15/custom character reference sheets:
	  - Mentors: Talya, Archivist Irven, Miro
	  - Order Envoys: Kai Ember (Red), Laris Veil (White), Orm Dolmen (Brown)
	  - Enemies: Shadow, Defiled (Corrupted), Breacher (Raider)
	  - Bosses: Cindermote (Fire Guardian), Mal'Kazar (Harbinger of Ruin)
	  - Training Dummy
	Automatic Studio override: if ReplicatedStorage/Assets/Models/(Npcs|Enemies)/<id> exists, clones it instead.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CharacterModelBuilder = {}

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	options: { shape: Enum.PartType?, neon: boolean?, transparency: number?, collide: boolean? }?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Anchored = true
	p.CanCollide = if options and options.collide ~= nil then options.collide else false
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
	p.Parent = parent
	return p
end

local function addLight(parent: Instance, color: Color3, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = parent
end

local function addSmokeOrGlow(parent: Instance, color: Color3, rate: number, sizeNum: number)
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(color)
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, sizeNum),
		NumberSequenceKeypoint.new(1, 0.1),
	})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Lifetime = NumberRange.new(0.8, 1.5)
	pe.Speed = NumberRange.new(1, 3)
	pe.Rate = rate
	pe.LightEmission = 0.7
	pe.Parent = parent
end

local function tryStudioOverride(category: "Npcs" | "Enemies", id: string, targetCf: CFrame): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local models = if assets then assets:FindFirstChild("Models") else nil
	local group = if models then models:FindFirstChild(category) else nil
	local custom = if group then group:FindFirstChild(id) else nil
	if custom and custom:IsA("Model") and custom.PrimaryPart then
		local clone = custom:Clone()
		for _, d in clone:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
			end
		end
		clone:PivotTo(targetCf)
		return clone
	end
	return nil
end

-- Helper to construct a clean R15-proportioned standing humanoid frame with cloak/armor/staff
local function buildHumanoidShell(
	model: Model,
	baseCf: CFrame,
	scale: number,
	skinColor: Color3,
	tunicColor: Color3,
	armorColor: Color3,
	pantsColor: Color3,
	hairColor: Color3,
	options: {
		hooded: boolean?,
		hoodColor: Color3?,
		beard: boolean?,
		glowEyes: Color3?,
		capeColor: Color3?,
		staffColor: Color3?,
		staffCrystal: Color3?,
		lantern: boolean?,
	}
): (Part, Part)
	local s = scale
	-- Legs
	for _, side in { -0.52, 0.52 } do
		part(model, "Leg", Vector3.new(0.95 * s, 2.0 * s, 0.95 * s), baseCf * CFrame.new(side * s, 1.0 * s, 0), pantsColor, Enum.Material.Fabric)
		part(model, "Boot", Vector3.new(1.02 * s, 0.7 * s, 1.15 * s), baseCf * CFrame.new(side * s, 0.35 * s, -0.05 * s), armorColor, Enum.Material.Leather)
	end

	-- Collidable Body core
	local body = part(model, "Body", Vector3.new(2.05 * s, 2.1 * s, 1.15 * s), baseCf * CFrame.new(0, 3.05 * s, 0), tunicColor, Enum.Material.Fabric, { collide = true })
	-- Coat skirt / lower robe
	part(model, "RobeSkirt", Vector3.new(2.15 * s, 1.4 * s, 1.25 * s), baseCf * CFrame.new(0, 1.8 * s, 0), tunicColor, Enum.Material.Fabric)
	-- Belt & buckle
	part(model, "Belt", Vector3.new(2.18 * s, 0.35 * s, 1.28 * s), baseCf * CFrame.new(0, 2.25 * s, 0), armorColor, Enum.Material.Leather)
	part(model, "BeltBuckle", Vector3.new(0.55 * s, 0.42 * s, 1.34 * s), baseCf * CFrame.new(0, 2.25 * s, 0), Color3.fromRGB(205, 174, 96), Enum.Material.Metal)

	-- Shoulder pauldrons & Arms
	for _, side in { -1, 1 } do
		part(model, "Pauldron", Vector3.new(1.15 * s, 0.7 * s, 1.25 * s), baseCf * CFrame.new(side * 1.45 * s, 3.85 * s, 0) * CFrame.Angles(0, 0, side * -0.15), armorColor, Enum.Material.Metal)
		part(model, "Arm", Vector3.new(0.88 * s, 1.9 * s, 0.88 * s), baseCf * CFrame.new(side * 1.48 * s, 3.05 * s, 0), tunicColor, Enum.Material.Fabric)
		part(model, "Hand", Vector3.new(0.82 * s, 0.55 * s, 0.82 * s), baseCf * CFrame.new(side * 1.48 * s, 1.95 * s, 0), skinColor, Enum.Material.SmoothPlastic)
	end

	-- Cape
	if options.capeColor then
		part(model, "Cape", Vector3.new(2.1 * s, 3.0 * s, 0.25 * s), baseCf * CFrame.new(0, 2.4 * s, 0.78 * s) * CFrame.Angles(0.08, 0, 0), options.capeColor, Enum.Material.Fabric)
	end

	-- Head & Facial features
	local head = part(model, "Head", Vector3.new(1.45 * s, 1.45 * s, 1.45 * s), baseCf * CFrame.new(0, 4.85 * s, 0), skinColor, Enum.Material.SmoothPlastic)
	local eyeColor = options.glowEyes or Color3.fromRGB(24, 24, 30)
	local eyeNeon = options.glowEyes ~= nil
	for _, ex in { -0.32, 0.32 } do
		part(model, "Eye", Vector3.new(0.22 * s, 0.24 * s, 0.14 * s), baseCf * CFrame.new(ex * s, 4.92 * s, -0.72 * s), eyeColor, nil, { neon = eyeNeon })
	end

	if options.beard then
		part(model, "Beard", Vector3.new(1.15 * s, 0.8 * s, 0.45 * s), baseCf * CFrame.new(0, 4.35 * s, -0.62 * s), hairColor, Enum.Material.SmoothPlastic)
	end

	if options.hooded then
		local hCol = options.hoodColor or tunicColor
		part(model, "HoodTop", Vector3.new(1.75 * s, 0.55 * s, 1.8 * s), baseCf * CFrame.new(0, 5.55 * s, 0.08 * s), hCol, Enum.Material.Fabric)
		part(model, "HoodBack", Vector3.new(1.75 * s, 1.5 * s, 0.55 * s), baseCf * CFrame.new(0, 4.85 * s, 0.72 * s), hCol, Enum.Material.Fabric)
	else
		part(model, "HairTop", Vector3.new(1.56 * s, 0.52 * s, 1.58 * s), baseCf * CFrame.new(0, 5.5 * s, 0.05 * s), hairColor, Enum.Material.SmoothPlastic)
		part(model, "HairBack", Vector3.new(1.52 * s, 1.3 * s, 0.48 * s), baseCf * CFrame.new(0, 4.8 * s, 0.68 * s), hairColor, Enum.Material.SmoothPlastic)
	end

	-- Held Staff in right hand (-X local facing -Z)
	if options.staffColor then
		local staffX = -1.75 * s
		local staffZ = -0.35 * s
		part(model, "StaffShaft", Vector3.new(0.24 * s, 5.4 * s, 0.24 * s), baseCf * CFrame.new(staffX, 2.75 * s, staffZ), options.staffColor, Enum.Material.Wood)
		if options.staffCrystal then
			part(model, "StaffHead", Vector3.new(0.65 * s, 0.6 * s, 0.65 * s), baseCf * CFrame.new(staffX, 5.55 * s, staffZ), armorColor, Enum.Material.Metal)
			local crys = part(model, "StaffCrystal", Vector3.new(0.5 * s, 0.95 * s, 0.5 * s), baseCf * CFrame.new(staffX, 6.2 * s, staffZ) * CFrame.Angles(0, math.pi / 4, 0), options.staffCrystal, nil, { neon = true })
			addLight(crys, options.staffCrystal, 14 * s, 1.1)
		end
	end

	-- Hand lantern (Miro)
	if options.lantern then
		local lx, lz = 1.65 * s, -0.45 * s
		local lantern = part(model, "LanternGlow", Vector3.new(0.55 * s, 0.75 * s, 0.55 * s), baseCf * CFrame.new(lx, 1.45 * s, lz), Color3.fromRGB(255, 200, 100), nil, { neon = true })
		part(model, "LanternCap", Vector3.new(0.7 * s, 0.2 * s, 0.7 * s), baseCf * CFrame.new(lx, 1.9 * s, lz), Color3.fromRGB(56, 56, 62), Enum.Material.Metal)
		addLight(lantern, Color3.fromRGB(255, 195, 105), 18, 1.4)
	end

	model.PrimaryPart = body
	return body, head
end

function CharacterModelBuilder.BuildNpcModel(npcId: string, _name: string, _title: string, facing: CFrame, parent: Instance): (Model, BasePart, BasePart)
	local custom = tryStudioOverride("Npcs", npcId, facing)
	if custom then
		custom.Name = "Npc_" .. npcId
		custom.Parent = parent
		local body = custom.PrimaryPart :: BasePart
		local head = (custom:FindFirstChild("Head") or body) :: BasePart
		return custom, body, head
	end

	local model = Instance.new("Model")
	model.Name = "Npc_" .. npcId
	model.Parent = parent

	local skin = Color3.fromRGB(232, 194, 166)
	local body: Part
	local head: Part

	if npcId == "talia" then
		body, head = buildHumanoidShell(model, facing, 1.0, skin, Color3.fromRGB(58, 88, 68), Color3.fromRGB(108, 74, 52), Color3.fromRGB(48, 44, 42), Color3.fromRGB(44, 34, 30), {
			capeColor = Color3.fromRGB(48, 74, 58),
			staffColor = Color3.fromRGB(96, 68, 44),
		})
	elseif npcId == "archivist" then
		body, head = buildHumanoidShell(model, facing, 1.0, skin, Color3.fromRGB(48, 60, 88), Color3.fromRGB(142, 152, 168), Color3.fromRGB(38, 44, 62), Color3.fromRGB(220, 224, 232), {
			beard = true,
			capeColor = Color3.fromRGB(38, 48, 74),
			staffColor = Color3.fromRGB(84, 62, 46),
			staffCrystal = Color3.fromRGB(86, 206, 255),
		})
	elseif npcId == "miro" then
		body, head = buildHumanoidShell(model, facing, 0.94, skin, Color3.fromRGB(108, 82, 58), Color3.fromRGB(88, 66, 46), Color3.fromRGB(58, 52, 44), Color3.fromRGB(84, 56, 38), {
			capeColor = Color3.fromRGB(86, 72, 54),
			staffColor = Color3.fromRGB(104, 76, 48),
			lantern = true,
		})
	elseif npcId == "kai_ember" then
		body, head = buildHumanoidShell(model, facing, 1.02, skin, Color3.fromRGB(148, 40, 32), Color3.fromRGB(72, 48, 46), Color3.fromRGB(46, 34, 34), Color3.fromRGB(38, 28, 28), {
			hooded = true,
			hoodColor = Color3.fromRGB(132, 34, 28),
			glowEyes = Color3.fromRGB(255, 164, 68),
			capeColor = Color3.fromRGB(110, 28, 24),
			staffColor = Color3.fromRGB(72, 44, 36),
			staffCrystal = Color3.fromRGB(255, 96, 42),
		})
	elseif npcId == "laris_veil" then
		body, head = buildHumanoidShell(model, facing, 1.0, skin, Color3.fromRGB(226, 232, 242), Color3.fromRGB(162, 178, 198), Color3.fromRGB(198, 206, 218), Color3.fromRGB(240, 244, 250), {
			hooded = true,
			hoodColor = Color3.fromRGB(218, 226, 236),
			glowEyes = Color3.fromRGB(136, 228, 255),
			capeColor = Color3.fromRGB(205, 214, 228),
			staffColor = Color3.fromRGB(168, 184, 204),
			staffCrystal = Color3.fromRGB(140, 228, 255),
		})
	elseif npcId == "orm_dolmen" then
		body, head = buildHumanoidShell(model, facing, 1.08, skin, Color3.fromRGB(102, 78, 56), Color3.fromRGB(136, 112, 82), Color3.fromRGB(68, 56, 44), Color3.fromRGB(74, 52, 38), {
			hooded = true,
			beard = true,
			hoodColor = Color3.fromRGB(88, 68, 48),
			capeColor = Color3.fromRGB(76, 58, 42),
			staffColor = Color3.fromRGB(86, 66, 46),
			staffCrystal = Color3.fromRGB(224, 168, 68),
		})
	else
		body, head = buildHumanoidShell(model, facing, 1.0, skin, Color3.fromRGB(70, 82, 104), Color3.fromRGB(120, 126, 138), Color3.fromRGB(52, 56, 64), Color3.fromRGB(50, 42, 38), {})
	end

	return model, body, head
end

function CharacterModelBuilder.BuildEnemyModel(enemyId: string, name: string, position: Vector3): Model
	local baseCf = CFrame.new(position)
	local custom = tryStudioOverride("Enemies", enemyId, baseCf)
	if custom then
		custom.Name = name
		custom.Parent = Workspace
		return custom
	end

	local model = Instance.new("Model")
	model.Name = name
	model.Parent = Workspace

	-- Keep Body anchored & centered at `position` so CombatService/HitFeedbackController bounding & targeting stay exact.
	if enemyId == "shadow" then
		-- Spectral hovering demon with glowing purple eyes & orbiting crystal shards
		local body = part(model, "Body", Vector3.new(2.2, 3.0, 1.4), baseCf, Color3.fromRGB(34, 24, 48), Enum.Material.SmoothPlastic, { collide = true })
		part(model, "TailWisp", Vector3.new(1.2, 1.6, 1.0), baseCf * CFrame.new(0, -1.8, 0.2) * CFrame.Angles(0.25, 0, 0), Color3.fromRGB(48, 30, 72), Enum.Material.SmoothPlastic, { transparency = 0.2 })
		local head = part(model, "Head", Vector3.new(1.5, 1.5, 1.5), baseCf * CFrame.new(0, 2.0, 0), Color3.fromRGB(26, 18, 38), Enum.Material.SmoothPlastic)
		for _, ex in { -0.35, 0.35 } do
			part(model, "Eye", Vector3.new(0.28, 0.22, 0.16), baseCf * CFrame.new(ex, 2.05, -0.74), Color3.fromRGB(196, 92, 255), nil, { neon = true })
		end
		for _, side in { -1, 1 } do
			part(model, "Arm", Vector3.new(0.7, 2.4, 0.7), baseCf * CFrame.new(side * 1.45, 0.2, -0.2) * CFrame.Angles(0.3, 0, side * 0.2), Color3.fromRGB(38, 26, 56), Enum.Material.SmoothPlastic)
			part(model, "FloatShard", Vector3.new(0.4, 0.9, 0.4), baseCf * CFrame.new(side * 2.1, 1.2, 0.3) * CFrame.Angles(0.4, 0.6, 0.2), Color3.fromRGB(162, 74, 240), nil, { neon = true })
		end
		addSmokeOrGlow(body, Color3.fromRGB(128, 56, 200), 8, 0.9)
		model.PrimaryPart = body
	elseif enemyId == "defiled" then
		-- Corrupted demon knight with iron spikes & mutated claw arm
		local groundCf = CFrame.new(position.X, position.Y - 2.4, position.Z)
		local body, _ = buildHumanoidShell(model, groundCf, 1.05, Color3.fromRGB(64, 52, 54), Color3.fromRGB(66, 58, 60), Color3.fromRGB(92, 82, 86), Color3.fromRGB(52, 46, 48), Color3.fromRGB(36, 30, 32), {
			hooded = true,
			hoodColor = Color3.fromRGB(58, 52, 56),
			glowEyes = Color3.fromRGB(255, 58, 48),
		})
		-- Crimson spikes on shoulders & helm
		for _, side in { -1, 1 } do
			part(model, "Spike", Vector3.new(0.45, 1.2, 0.45), groundCf * CFrame.new(side * 1.6, 4.6, 0) * CFrame.Angles(0, 0, side * -0.45), Color3.fromRGB(190, 42, 48), Enum.Material.SmoothPlastic)
		end
		part(model, "HelmHorn", Vector3.new(0.35, 1.3, 0.35), groundCf * CFrame.new(0.55, 6.1, -0.2) * CFrame.Angles(-0.2, 0, -0.25), Color3.fromRGB(190, 42, 48), Enum.Material.SmoothPlastic)
		model.PrimaryPart = body
	elseif enemyId == "breacher" then
		-- Agile horned clawed raider (~6.5 studs)
		local groundCf = CFrame.new(position.X, position.Y - 2.4, position.Z)
		local body, _ = buildHumanoidShell(model, groundCf, 1.15, Color3.fromRGB(118, 92, 98), Color3.fromRGB(88, 68, 56), Color3.fromRGB(108, 86, 68), Color3.fromRGB(68, 54, 46), Color3.fromRGB(48, 38, 38), {
			hooded = true,
			hoodColor = Color3.fromRGB(92, 74, 58),
			glowEyes = Color3.fromRGB(255, 68, 48),
		})
		for _, side in { -1, 1 } do
			part(model, "Horn", Vector3.new(0.32, 1.6, 0.32), groundCf * CFrame.new(side * 0.65, 6.8, -0.2) * CFrame.Angles(0.25, 0, side * -0.35), Color3.fromRGB(58, 48, 44), Enum.Material.SmoothPlastic)
			part(model, "Claws", Vector3.new(0.22, 1.5, 0.7), groundCf * CFrame.new(side * 1.75, 1.6, -0.45) * CFrame.Angles(0.35, 0, 0), Color3.fromRGB(152, 158, 166), Enum.Material.Metal)
		end
		model.PrimaryPart = body
	elseif enemyId == "cindermote" then
		-- Towering Volcanic Magma Golem (~11 studs tall)
		local groundCf = CFrame.new(position.X, position.Y - 2.8, position.Z)
		local body = part(model, "Body", Vector3.new(5.4, 5.2, 3.6), groundCf * CFrame.new(0, 5.6, 0), Color3.fromRGB(52, 46, 48), Enum.Material.Basalt, { collide = true })
		local core = part(model, "MoltenCore", Vector3.new(2.2, 2.2, 3.85), groundCf * CFrame.new(0, 5.8, -0.1), Color3.fromRGB(255, 128, 32), nil, { neon = true })
		addLight(core, Color3.fromRGB(255, 118, 36), 34, 1.8)
		part(model, "Head", Vector3.new(2.8, 2.4, 2.8), groundCf * CFrame.new(0, 9.2, -0.2), Color3.fromRGB(48, 42, 44), Enum.Material.Basalt)
		for _, ex in { -0.65, 0.65 } do
			part(model, "Eye", Vector3.new(0.5, 0.35, 0.2), groundCf * CFrame.new(ex, 9.4, -1.62), Color3.fromRGB(255, 180, 52), nil, { neon = true })
		end
		for _, side in { -1, 1 } do
			part(model, "Leg", Vector3.new(2.0, 3.2, 2.2), groundCf * CFrame.new(side * 1.6, 1.6, 0), Color3.fromRGB(46, 40, 42), Enum.Material.Basalt)
			part(model, "Shoulder", Vector3.new(2.4, 2.6, 2.6), groundCf * CFrame.new(side * 3.6, 7.6, 0), Color3.fromRGB(62, 50, 48), Enum.Material.Basalt)
			local vent = part(model, "LavaVent", Vector3.new(1.1, 1.1, 1.1), groundCf * CFrame.new(side * 3.6, 9.1, 0), Color3.fromRGB(255, 112, 34), nil, { neon = true })
			addSmokeOrGlow(vent, Color3.fromRGB(255, 124, 40), 10, 1.1)
			part(model, "Arm", Vector3.new(2.1, 4.4, 2.2), groundCf * CFrame.new(side * 3.9, 4.4, -0.3), Color3.fromRGB(50, 44, 46), Enum.Material.Basalt)
		end
		model.PrimaryPart = body
	elseif enemyId == "rift_commander" then
		-- Mal'Kazar, Harbinger of Ruin (~10 studs tall Dread Demon General + Battle Staff)
		local groundCf = CFrame.new(position.X, position.Y - 4.0, position.Z)
		local body, _ = buildHumanoidShell(model, groundCf, 1.75, Color3.fromRGB(44, 34, 38), Color3.fromRGB(42, 42, 48), Color3.fromRGB(72, 68, 76), Color3.fromRGB(36, 36, 42), Color3.fromRGB(28, 24, 28), {
			glowEyes = Color3.fromRGB(255, 52, 42),
			capeColor = Color3.fromRGB(118, 30, 32),
			staffColor = Color3.fromRGB(54, 42, 38),
			staffCrystal = Color3.fromRGB(255, 48, 56),
		})
		-- Huge curved demonic horns + glowing chest fissure
		for _, side in { -1, 1 } do
			part(model, "DemonHornLower", Vector3.new(0.65, 2.2, 0.65), groundCf * CFrame.new(side * 1.4, 10.2, 0) * CFrame.Angles(0, 0, side * -0.55), Color3.fromRGB(48, 32, 36), Enum.Material.Slate)
			part(model, "DemonHornUpper", Vector3.new(0.45, 2.0, 0.45), groundCf * CFrame.new(side * 2.1, 11.8, -0.1) * CFrame.Angles(0.15, 0, side * 0.15), Color3.fromRGB(168, 42, 46), nil, { neon = true })
		end
		local fissure = part(model, "ChestRiftRune", Vector3.new(1.8, 1.1, 2.15), groundCf * CFrame.new(0, 5.6, -0.1), Color3.fromRGB(255, 58, 52), nil, { neon = true })
		addLight(fissure, Color3.fromRGB(255, 58, 52), 28, 1.5)
		model.PrimaryPart = body
	elseif enemyId == "training_dummy" then
		-- Reinforced straw/timber training dummy
		local groundCf = CFrame.new(position.X, position.Y - 2.25, position.Z)
		part(model, "Base", Vector3.new(3.0, 0.4, 3.0), groundCf * CFrame.new(0, 0.2, 0), Color3.fromRGB(92, 66, 44), Enum.Material.Wood)
		part(model, "Post", Vector3.new(0.6, 4.6, 0.6), groundCf * CFrame.new(0, 2.3, 0), Color3.fromRGB(84, 58, 38), Enum.Material.Wood)
		local body = part(model, "Body", Vector3.new(2.1, 2.4, 1.6), groundCf * CFrame.new(0, 2.8, 0), Color3.fromRGB(186, 152, 98), Enum.Material.Fabric, { collide = true })
		part(model, "CrossArms", Vector3.new(3.8, 0.55, 0.55), groundCf * CFrame.new(0, 3.5, 0), Color3.fromRGB(108, 76, 48), Enum.Material.Wood)
		part(model, "Head", Vector3.new(1.2, 1.2, 1.2), groundCf * CFrame.new(0, 4.5, 0), Color3.fromRGB(196, 162, 108), Enum.Material.Fabric, { shape = Enum.PartType.Ball })
		model.PrimaryPart = body
	else
		local body = part(model, "Body", Vector3.new(3, 3, 3), baseCf, Color3.fromRGB(235, 96, 36), nil, { collide = true })
		model.PrimaryPart = body
	end

	return model
end

return CharacterModelBuilder
