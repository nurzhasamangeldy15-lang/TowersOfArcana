--!strict

--[[
	Ultra-detailed sculpted & articulated 3D character, enemy, and boss builders (Stage B+ visual craft).
	Every model exposes articulated sub-models (RigHead, RigTorso, RigLeftArm, RigRightArm, RigCape, RigCrystal, RigOrbits)
	animated smoothly at 60 FPS by CharacterLifeController (breathing, head-tracking player, cape ripple, orbiting shards).
	Uses SpecialMesh (Head, Sphere, Cylinder) + WedgePart sculpting for realistic, layered silhouettes.
	Automatic Studio override: if ReplicatedStorage/Assets/Models/(Npcs|Enemies)/<id> exists, clones it instead.
]]

local Players = game:GetService("Players")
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
	options: {
		shape: Enum.PartType?,
		meshType: Enum.MeshType?,
		meshScale: Vector3?,
		neon: boolean?,
		transparency: number?,
		collide: boolean?,
		wedge: boolean?,
	}?
): BasePart
	local p: BasePart
	if options and options.wedge then
		p = Instance.new("WedgePart")
	else
		local reg = Instance.new("Part")
		if options and options.shape then
			reg.Shape = options.shape
		end
		p = reg
	end
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Anchored = true
	p.CanCollide = if options and options.collide ~= nil then options.collide else false
	p.Material = if options and options.neon then Enum.Material.Neon else (material or Enum.Material.SmoothPlastic)
	p.Color = color
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if options and options.transparency then
		p.Transparency = options.transparency
	end
	if options and options.meshType then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = options.meshType
		if options.meshScale then
			mesh.Scale = options.meshScale
		end
		mesh.Parent = p
	end
	p.Parent = parent
	return p
end

local function makeSubRig(parent: Model, name: string, pivotCf: CFrame): (Model, Part)
	local sub = Instance.new("Model")
	sub.Name = name
	sub.Parent = parent

	local pivot = Instance.new("Part")
	pivot.Name = "Pivot"
	pivot.Size = Vector3.new(0.2, 0.2, 0.2)
	pivot.CFrame = pivotCf
	pivot.Anchored = true
	pivot.CanCollide = false
	pivot.CanQuery = false
	pivot.CanTouch = false
	pivot.Transparency = 1
	pivot.Parent = sub

	sub.PrimaryPart = pivot
	return sub, pivot
end

local function addLight(parent: Instance, color: Color3, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = parent
end

local function addParticleFx(parent: Instance, color: Color3, rate: number, sizeNum: number, speedRange: NumberRange?)
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(color)
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, sizeNum),
		NumberSequenceKeypoint.new(1, 0.08),
	})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Lifetime = NumberRange.new(0.7, 1.4)
	pe.Speed = speedRange or NumberRange.new(1, 2.8)
	pe.Rate = rate
	pe.LightEmission = 0.75
	pe.Parent = parent
end

local NPC_ALIASES: { [string]: { string } } = {
	talia = { "talia", "talya", "Talya", "Talya_R15", "Talia_R15" },
	archivist = { "archivist", "irven", "Irven", "Irven_R15", "Archivist_Irven" },
	miro = { "miro", "Miro", "Miro_R15" },
	kai_ember = { "kai_ember", "kai", "Kai", "Kai_R15" },
	laris_veil = { "laris_veil", "laris", "Laris", "Laris_R15" },
	orm_dolmen = { "orm_dolmen", "orm", "Orm", "Orm_R15" },
}

local function findImportedPart(model: Model, suffixNames: { string }): BasePart?
	for _, exact in suffixNames do
		local direct = model:FindFirstChild(exact, true)
		if direct and direct:IsA("BasePart") then
			return direct
		end
	end
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			local lower = string.lower(desc.Name)
			for _, sfx in suffixNames do
				local needle = "_" .. string.lower(sfx)
				if string.sub(lower, -#needle) == needle then
					return desc
				end
			end
		end
	end
	return nil
end

local function hasActiveRigMotors(model: Model): boolean
	return model:FindFirstChildWhichIsA("Motor6D", true) ~= nil
end

local function findCustomAssetTemplate(category: "Npcs" | "Enemies", id: string): Instance?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	if not assets then
		return nil
	end
	local containers: { Instance } = {}
	local models = assets:FindFirstChild("Models")
	if models then
		local group = models:FindFirstChild(category)
		if group then
			table.insert(containers, group)
		end
	end
	local directGroup = assets:FindFirstChild(category)
	if directGroup then
		table.insert(containers, directGroup)
	end
	if models then
		table.insert(containers, models)
	end

	local candidates = if category == "Npcs" then (NPC_ALIASES[id] or { id }) else { id }
	for _, container in containers do
		for _, candidateName in candidates do
			local found = container:FindFirstChild(candidateName)
			if found and found:IsA("Model") then
				return found
			end
		end
	end
	return nil
end

local TARGET_NPC_HEAD_HEIGHT = 6.15

local function partWorldHalfY(part: BasePart): number
	local cf = part.CFrame
	local sz = part.Size
	return (math.abs(cf.XVector.Y) * sz.X + math.abs(cf.YVector.Y) * sz.Y + math.abs(cf.ZVector.Y) * sz.Z) * 0.5
end

local function lowestFootBottomY(model: Model): number?
	local leftFoot = findImportedPart(model, { "LeftFoot" })
	local rightFoot = findImportedPart(model, { "RightFoot" })
	local minY: number? = nil
	for _, foot in { leftFoot, rightFoot } do
		if foot then
			local y = foot.Position.Y - partWorldHalfY(foot)
			if minY == nil or y < minY then
				minY = y
			end
		end
	end
	return minY
end

local function highestHeadTopY(model: Model, head: BasePart?): number?
	if head then
		return head.Position.Y + partWorldHalfY(head)
	end
	return nil
end

function CharacterModelBuilder.GetNpcHeightBounds(model: Model): (number, number, number)
	local bbCf, bbSize = model:GetBoundingBox()
	local headTag = model:GetAttribute("HeadPartName")
	local head = if typeof(headTag) == "string"
		then findImportedPart(model, { headTag })
		else findImportedPart(model, { "Head" })
	local bottomY = lowestFootBottomY(model) or (bbCf.Position.Y - bbSize.Y * 0.5)
	local headTopY = highestHeadTopY(model, head) or (bbCf.Position.Y + bbSize.Y * 0.5)
	return bottomY, headTopY, headTopY - bottomY
end

local function tryStudioOverride(category: "Npcs" | "Enemies", id: string, targetCf: CFrame): Model?
	local custom = findCustomAssetTemplate(category, id)
	if not custom or not custom:IsA("Model") then
		return nil
	end

	local clone = custom:Clone()
	local humanoid = clone:FindFirstChildOfClass("Humanoid")
	local hrp = findImportedPart(clone, { "HumanoidRootPart" })
	local torso = findImportedPart(clone, { "UpperTorso", "Torso", "LowerTorso", "Body" })
	local head = findImportedPart(clone, { "Head" })
	if not (torso or hrp or clone:FindFirstChildWhichIsA("BasePart", true)) then
		clone:Destroy()
		return nil
	end

	-- Auto-scale imported NPCs whose Import 3D unit scale came in smaller/larger than player height (~6.15 studs)
	if category == "Npcs" then
		local _, _, currentHeight = CharacterModelBuilder.GetNpcHeightBounds(clone)
		if currentHeight > 0.1 and (currentHeight < 5.75 or currentHeight > 6.55) then
			clone:ScaleTo(clone:GetScale() * (TARGET_NPC_HEAD_HEIGHT / currentHeight))
		end
	end

	local isRiggedR15 = humanoid ~= nil and hasActiveRigMotors(clone)
	if isRiggedR15 and humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		humanoid.NameDisplayDistance = 0
		humanoid.BreakJointsOnDeath = false
		humanoid.RequiresNeck = false
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
		humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
		clone:SetAttribute("AnimatedRig", if category == "Npcs" then "r15_npc" else "enemy")
	else
		clone:SetAttribute("AnimatedRig", if category == "Npcs" then "static_npc" else "static_enemy")
	end

	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") then
			if isRiggedR15 and hrp then
				d.Anchored = (d == hrp)
			else
				d.Anchored = true
			end
			if category == "Npcs" then
				d.CanCollide = (d == torso)
			end
			local lowerName = string.lower(d.Name)
			-- Remove blinding Neon glare on NPC staves/gems/potions
			if category == "Npcs" and d.Material == Enum.Material.Neon then
				d.Material = if string.find(lowerName, "glow", 1, true) or string.find(lowerName, "lantern", 1, true) or string.find(lowerName, "crystal", 1, true)
					then Enum.Material.Glass
					else Enum.Material.SmoothPlastic
				if d.Material == Enum.Material.Glass then
					d.Reflectance = 0.2
					d.Transparency = 0.15
				end
			end
			if string.find(lowerName, "_lantern", 1, true) and not d:FindFirstChildOfClass("PointLight") then
				local l = Instance.new("PointLight")
				l.Color = Color3.fromRGB(255, 200, 118)
				l.Range = 9
				l.Brightness = 0.45
				l.Shadows = false
				l.Parent = d
			end
		end
	end

	-- Measure model upright in its original Studio-imported pose BEFORE assigning PrimaryPart/PivotTo,
	-- because Blender FBX child meshes inherit [90,0,180] local rotation and setting PrimaryPart = torso would tilt them 90°.
	local origBbCf, origBbSize = clone:GetBoundingBox()
	local origBottomY = lowestFootBottomY(clone) or (origBbCf.Position.Y - origBbSize.Y * 0.5)

	local rootAnchor: BasePart
	if isRiggedR15 and hrp and hrp.CFrame.UpVector.Y > 0.85 then
		rootAnchor = hrp
	else
		local chestHeight = math.min(3.0, origBbSize.Y * 0.48)
		local anchor = Instance.new("Part")
		anchor.Name = "NpcRoot"
		anchor.Size = Vector3.new(2.0, 2.2, 1.2)
		anchor.CFrame = CFrame.new(origBbCf.Position.X, origBottomY + chestHeight, origBbCf.Position.Z)
		-- Put pivot at the soles (Y = origBottomY) while keeping the prompt/collision part at chest height
		anchor.PivotOffset = CFrame.new(0, -chestHeight, 0)
		anchor.Transparency = 1
		anchor.Anchored = true
		anchor.CanCollide = (category == "Npcs")
		anchor.CanQuery = true
		anchor.CanTouch = false
		anchor.Parent = clone
		rootAnchor = anchor
	end

	-- Pivot stays strictly at the soles (Y = origBottomY) with upright (0, 0, 0) rotation
	clone.PrimaryPart = rootAnchor
	clone:PivotTo(targetCf)

	-- Final floor clamp: ensure soles / bottom rest exactly on targetCf.Position.Y
	local postBbCf, postBbSize = clone:GetBoundingBox()
	local postBottomY = lowestFootBottomY(clone) or (postBbCf.Position.Y - postBbSize.Y * 0.5)
	if math.abs(targetCf.Position.Y - postBottomY) > 0.005 then
		clone:PivotTo(clone:GetPivot() + Vector3.new(0, targetCf.Position.Y - postBottomY, 0))
	end

	if head and head.Name ~= "Head" then
		-- Tag actual head reference via attribute for NpcService & CharacterLifeController lookups
		clone:SetAttribute("HeadPartName", head.Name)
	end
	return clone
end

type HumanoidSpec = {
	scale: number,
	skin: Color3,
	tunic: Color3,
	tunicTrim: Color3,
	armor: Color3,
	metal: Color3,
	pants: Color3,
	boots: Color3,
	hair: Color3,
	eyeIris: Color3,
	glowEyes: boolean?,
	hooded: boolean?,
	hoodColor: Color3?,
	beard: boolean?,
	circlet: boolean?,
	headband: Color3?,
	braid: boolean?,
	capeColor: Color3?,
	staffColor: Color3?,
	staffMetal: Color3?,
	staffCrystal: Color3?,
	potionBottles: Color3?,
	scrolls: boolean?,
	spellbookBelt: boolean?,
	lantern: boolean?,
	backpack: boolean?,
	spikes: Color3?,
	horns: { color: Color3, glowTip: Color3? }?,
	claws: Color3?,
	chestRuneGlow: Color3?,
}

local function buildSculptedHumanoid(model: Model, baseCf: CFrame, spec: HumanoidSpec, rigKind: string): (BasePart, BasePart)
	model:SetAttribute("AnimatedRig", rigKind)
	local s = spec.scale

	-- Legs & sculpted boots (grounded firmly)
	local legGroup = Instance.new("Model")
	legGroup.Name = "RigLegs"
	legGroup.Parent = model
	for _, side in { -0.52, 0.52 } do
		local lx = side * s
		part(legGroup, "Thigh", Vector3.new(0.92 * s, 1.15 * s, 0.96 * s), baseCf * CFrame.new(lx, 1.55 * s, 0), spec.pants, Enum.Material.Fabric, { meshType = Enum.MeshType.Head, meshScale = Vector3.new(1.06, 1.04, 1.06) })
		part(legGroup, "KneePad", Vector3.new(0.68 * s, 0.42 * s, 0.25 * s), baseCf * CFrame.new(lx, 1.1 * s, -0.45 * s), spec.armor, Enum.Material.Metal, { meshType = Enum.MeshType.Sphere })
		part(legGroup, "BootShaft", Vector3.new(0.94 * s, 1.0 * s, 0.96 * s), baseCf * CFrame.new(lx, 0.68 * s, 0), spec.boots, Enum.Material.Leather, { meshType = Enum.MeshType.Cylinder })
		part(legGroup, "BootCuff", Vector3.new(1.02 * s, 0.22 * s, 1.04 * s), baseCf * CFrame.new(lx, 1.15 * s, 0), spec.armor, Enum.Material.Leather)
		part(legGroup, "BootSole", Vector3.new(0.96 * s, 0.24 * s, 1.24 * s), baseCf * CFrame.new(lx, 0.12 * s, -0.1 * s), Color3.fromRGB(30, 26, 26), Enum.Material.Leather)
		part(legGroup, "BootToe", Vector3.new(0.90 * s, 0.36 * s, 0.55 * s), baseCf * CFrame.new(lx, 0.32 * s, -0.52 * s) * CFrame.Angles(0, math.pi, 0), spec.boots, Enum.Material.Leather, { wedge = true })
	end

	-- Articulated Torso
	local torsoPivotCf = baseCf * CFrame.new(0, 3.05 * s, 0)
	local torsoRig, _ = makeSubRig(model, "RigTorso", torsoPivotCf)
	local body = part(torsoRig, "Body", Vector3.new(2.0 * s, 2.05 * s, 1.15 * s), torsoPivotCf, spec.tunic, Enum.Material.Fabric, { collide = true, meshType = Enum.MeshType.Head, meshScale = Vector3.new(1.05, 1.02, 1.06) })

	part(torsoRig, "ChestLayer", Vector3.new(2.08 * s, 1.35 * s, 1.24 * s), torsoPivotCf * CFrame.new(0, 0.25 * s, 0), spec.armor, Enum.Material.Leather, { meshType = Enum.MeshType.Head, meshScale = Vector3.new(1.02, 1.0, 1.04) })
	part(torsoRig, "Collar", Vector3.new(1.48 * s, 0.38 * s, 1.26 * s), torsoPivotCf * CFrame.new(0, 1.02 * s, 0.04 * s), spec.tunicTrim, Enum.Material.Fabric, { meshType = Enum.MeshType.Cylinder })
	part(torsoRig, "StrapA", Vector3.new(0.24 * s, 2.25 * s, 1.29 * s), torsoPivotCf * CFrame.new(0, 0.05 * s, 0) * CFrame.Angles(0, 0, math.rad(34)), Color3.fromRGB(76, 52, 36), Enum.Material.Leather)
	part(torsoRig, "StrapB", Vector3.new(0.24 * s, 2.25 * s, 1.29 * s), torsoPivotCf * CFrame.new(0, 0.05 * s, 0) * CFrame.Angles(0, 0, math.rad(-34)), Color3.fromRGB(76, 52, 36), Enum.Material.Leather)

	if spec.chestRuneGlow then
		local rune = part(torsoRig, "ChestRune", Vector3.new(1.1 * s, 0.65 * s, 1.32 * s), torsoPivotCf * CFrame.new(0, 0.32 * s, -0.02 * s), spec.chestRuneGlow, nil, { neon = true })
		addLight(rune, spec.chestRuneGlow, 22 * s, 1.3)
	end

	part(torsoRig, "RobeSkirt", Vector3.new(2.14 * s, 1.35 * s, 1.26 * s), torsoPivotCf * CFrame.new(0, -1.25 * s, 0.02 * s), spec.tunic, Enum.Material.Fabric, { meshType = Enum.MeshType.Head, meshScale = Vector3.new(1.04, 1.05, 1.06) })
	part(torsoRig, "SkirtTrim", Vector3.new(2.18 * s, 0.22 * s, 1.30 * s), torsoPivotCf * CFrame.new(0, -1.85 * s, 0.02 * s), spec.tunicTrim, Enum.Material.Fabric)
	part(torsoRig, "WaistBelt", Vector3.new(2.16 * s, 0.36 * s, 1.30 * s), torsoPivotCf * CFrame.new(0, -0.78 * s, 0), Color3.fromRGB(68, 46, 32), Enum.Material.Leather)
	part(torsoRig, "BeltBuckle", Vector3.new(0.55 * s, 0.44 * s, 1.36 * s), torsoPivotCf * CFrame.new(0, -0.78 * s, -0.02 * s), spec.metal, Enum.Material.Metal)

	if spec.potionBottles then
		for i, bx in { -0.72, -0.45 } do
			part(torsoRig, "Potion_" .. tostring(i), Vector3.new(0.24 * s, 0.42 * s, 0.24 * s), torsoPivotCf * CFrame.new(bx * s, -1.05 * s, -0.68 * s), spec.potionBottles, Enum.Material.Glass, { transparency = 0.2, meshType = Enum.MeshType.Cylinder })
		end
	end
	if spec.spellbookBelt then
		part(torsoRig, "BeltTome", Vector3.new(0.32 * s, 0.85 * s, 0.68 * s), torsoPivotCf * CFrame.new(-1.08 * s, -1.08 * s, -0.15 * s) * CFrame.Angles(0, 0, 0.15), Color3.fromRGB(118, 66, 38), Enum.Material.Leather)
	end
	if spec.scrolls then
		part(torsoRig, "ScrollRoll", Vector3.new(0.25 * s, 0.9 * s, 0.25 * s), torsoPivotCf * CFrame.new(0.95 * s, -0.98 * s, -0.35 * s) * CFrame.Angles(math.pi / 2, 0.4, 0), Color3.fromRGB(224, 206, 168), Enum.Material.Fabric, { meshType = Enum.MeshType.Cylinder })
	end
	if spec.backpack then
		part(torsoRig, "Backpack", Vector3.new(1.5 * s, 1.65 * s, 0.72 * s), torsoPivotCf * CFrame.new(0, 0.1 * s, 0.92 * s), Color3.fromRGB(92, 64, 42), Enum.Material.Leather, { meshType = Enum.MeshType.Head })
		part(torsoRig, "Bedroll", Vector3.new(0.45 * s, 1.65 * s, 0.45 * s), torsoPivotCf * CFrame.new(0, 1.05 * s, 0.92 * s) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(132, 118, 92), Enum.Material.Fabric, { meshType = Enum.MeshType.Cylinder })
	end

	-- Articulated Cape
	if spec.capeColor then
		local capePivot = baseCf * CFrame.new(0, 3.85 * s, 0.65 * s)
		local capeRig, _ = makeSubRig(model, "RigCape", capePivot)
		part(capeRig, "CapeClasp", Vector3.new(1.85 * s, 0.45 * s, 0.5 * s), capePivot * CFrame.new(0, 0.05 * s, 0), spec.tunicTrim, Enum.Material.Fabric)
		part(capeRig, "CapeBody", Vector3.new(2.05 * s, 2.85 * s, 0.22 * s), capePivot * CFrame.new(0, -1.4 * s, 0.18 * s) * CFrame.Angles(0.08, 0, 0), spec.capeColor, Enum.Material.Fabric, { wedge = true })
		part(capeRig, "CapeBack", Vector3.new(2.15 * s, 2.75 * s, 0.16 * s), capePivot * CFrame.new(0, -1.35 * s, 0.26 * s) * CFrame.Angles(0.1, 0, 0), spec.capeColor, Enum.Material.Fabric)
	end

	-- Articulated Head (rounded mesh, detailed eyes, eyebrows, nose, hair/beard/hood/horns)
	local headPivot = baseCf * CFrame.new(0, 4.78 * s, 0)
	local headRig, _ = makeSubRig(model, "RigHead", headPivot)
	local head = part(headRig, "Head", Vector3.new(1.44 * s, 1.44 * s, 1.44 * s), headPivot, spec.skin, Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Head, meshScale = Vector3.new(1.04, 1.02, 1.04) })

	for _, side in { -1, 1 } do
		local ex = side * 0.29 * s
		if spec.glowEyes then
			part(headRig, "EyeGlow", Vector3.new(0.26 * s, 0.18 * s, 0.12 * s), headPivot * CFrame.new(ex, 0.08 * s, -0.71 * s), spec.eyeIris, nil, { neon = true, meshType = Enum.MeshType.Sphere })
		else
			part(headRig, "EyeWhite", Vector3.new(0.26 * s, 0.22 * s, 0.10 * s), headPivot * CFrame.new(ex, 0.08 * s, -0.69 * s), Color3.fromRGB(246, 246, 248), nil, { meshType = Enum.MeshType.Sphere })
			part(headRig, "EyeIris", Vector3.new(0.15 * s, 0.16 * s, 0.12 * s), headPivot * CFrame.new(ex, 0.08 * s, -0.72 * s), spec.eyeIris, nil, { meshType = Enum.MeshType.Sphere })
			part(headRig, "EyePupil", Vector3.new(0.08 * s, 0.09 * s, 0.13 * s), headPivot * CFrame.new(ex, 0.08 * s, -0.73 * s), Color3.fromRGB(16, 16, 22), nil, { meshType = Enum.MeshType.Sphere })
		end
		part(headRig, "Brow", Vector3.new(0.32 * s, 0.08 * s, 0.14 * s), headPivot * CFrame.new(ex, 0.28 * s, -0.71 * s) * CFrame.Angles(0, 0, side * -0.1), spec.hair, Enum.Material.SmoothPlastic)
	end
	part(headRig, "Nose", Vector3.new(0.16 * s, 0.22 * s, 0.18 * s), headPivot * CFrame.new(0, -0.06 * s, -0.72 * s), spec.skin:Lerp(Color3.new(0, 0, 0), 0.08), Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Sphere })

	if spec.beard then
		part(headRig, "BeardMain", Vector3.new(1.12 * s, 0.72 * s, 0.48 * s), headPivot * CFrame.new(0, -0.48 * s, -0.56 * s), spec.hair, Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Sphere })
		part(headRig, "Mustache", Vector3.new(0.86 * s, 0.22 * s, 0.26 * s), headPivot * CFrame.new(0, -0.24 * s, -0.68 * s), spec.hair, Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Sphere })
	end

	if spec.hooded then
		local hCol = spec.hoodColor or spec.tunic
		part(headRig, "HoodCrown", Vector3.new(1.74 * s, 0.56 * s, 1.82 * s), headPivot * CFrame.new(0, 0.62 * s, 0.06 * s), hCol, Enum.Material.Fabric, { meshType = Enum.MeshType.Sphere })
		part(headRig, "HoodCowl", Vector3.new(1.72 * s, 1.48 * s, 0.65 * s), headPivot * CFrame.new(0, 0, 0.65 * s), hCol, Enum.Material.Fabric)
		for _, side in { -1, 1 } do
			part(headRig, "HoodSide", Vector3.new(0.3 * s, 1.38 * s, 1.25 * s), headPivot * CFrame.new(side * 0.78 * s, 0.02 * s, 0.1 * s), hCol, Enum.Material.Fabric)
		end
	else
		part(headRig, "HairCrown", Vector3.new(1.56 * s, 0.54 * s, 1.58 * s), headPivot * CFrame.new(0, 0.58 * s, 0.05 * s), spec.hair, Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Sphere })
		part(headRig, "HairBack", Vector3.new(1.50 * s, 1.22 * s, 0.48 * s), headPivot * CFrame.new(0, -0.05 * s, 0.64 * s), spec.hair, Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Head })
		if spec.braid then
			for b = 1, 3 do
				part(headRig, "Braid_" .. tostring(b), Vector3.new(0.38 * s, 0.48 * s, 0.38 * s), headPivot * CFrame.new(0.45 * s, (-0.35 - b * 0.36) * s, 0.55 * s), spec.hair, Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Sphere })
			end
		end
		if spec.circlet then
			part(headRig, "Circlet", Vector3.new(1.58 * s, 0.16 * s, 1.60 * s), headPivot * CFrame.new(0, 0.38 * s, 0), spec.metal, Enum.Material.Metal)
			part(headRig, "CircletGem", Vector3.new(0.22 * s, 0.28 * s, 0.18 * s), headPivot * CFrame.new(0, 0.4 * s, -0.78 * s), Color3.fromRGB(82, 168, 224), Enum.Material.Glass, { transparency = 0.15 })
		end
		if spec.headband then
			part(headRig, "Headband", Vector3.new(1.58 * s, 0.2 * s, 1.60 * s), headPivot * CFrame.new(0, 0.36 * s, 0), spec.headband, Enum.Material.Fabric)
		end
	end

	if spec.horns then
		for _, side in { -1, 1 } do
			part(headRig, "HornBase", Vector3.new(0.34 * s, 1.0 * s, 0.34 * s), headPivot * CFrame.new(side * 0.72 * s, 0.85 * s, -0.05 * s) * CFrame.Angles(0, 0, side * -0.52), spec.horns.color, Enum.Material.Slate, { meshType = Enum.MeshType.Cylinder })
			local tipCol = spec.horns.glowTip or spec.horns.color
			part(headRig, "HornTip", Vector3.new(0.24 * s, 0.95 * s, 0.24 * s), headPivot * CFrame.new(side * 1.08 * s, 1.62 * s, -0.1 * s) * CFrame.Angles(0.18, 0, side * 0.14), tipCol, Enum.Material.Slate, { neon = spec.horns.glowTip ~= nil, meshType = Enum.MeshType.Sphere })
		end
	end

	-- Articulated Left & Right Arms (shoulder pivot)
	for _, side in { -1, 1 } do
		local isRight = side == -1
		local armPivot = baseCf * CFrame.new(side * 1.44 * s, 3.8 * s, 0)
		local armRig, _ = makeSubRig(model, if isRight then "RigRightArm" else "RigLeftArm", armPivot)

		part(armRig, "Pauldron", Vector3.new(1.18 * s, 0.72 * s, 1.28 * s), armPivot * CFrame.new(side * 0.04 * s, 0.12 * s, 0) * CFrame.Angles(0, 0, side * -0.18), spec.armor, Enum.Material.Metal, { meshType = Enum.MeshType.Sphere })
		part(armRig, "PauldronTrim", Vector3.new(1.22 * s, 0.16 * s, 1.32 * s), armPivot * CFrame.new(side * 0.04 * s, -0.15 * s, 0) * CFrame.Angles(0, 0, side * -0.18), spec.metal, Enum.Material.Metal)
		if spec.spikes then
			part(armRig, "ShoulderSpike", Vector3.new(0.28 * s, 0.85 * s, 0.28 * s), armPivot * CFrame.new(side * 0.35 * s, 0.55 * s, 0) * CFrame.Angles(0, 0, side * -0.45), spec.spikes, Enum.Material.Slate, { wedge = true })
		end

		part(armRig, "UpperArm", Vector3.new(0.84 * s, 1.0 * s, 0.86 * s), armPivot * CFrame.new(0, -0.45 * s, 0), spec.tunic, Enum.Material.Fabric, { meshType = Enum.MeshType.Head })
		part(armRig, "ForearmBracer", Vector3.new(0.88 * s, 0.85 * s, 0.90 * s), armPivot * CFrame.new(0, -1.25 * s, -0.05 * s), spec.armor, Enum.Material.Leather, { meshType = Enum.MeshType.Cylinder })
		part(armRig, "Hand", Vector3.new(0.76 * s, 0.52 * s, 0.76 * s), armPivot * CFrame.new(0, -1.85 * s, -0.08 * s), spec.skin, Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Sphere })

		if spec.claws then
			for cIdx = -1, 1 do
				part(armRig, "Claw_" .. tostring(cIdx), Vector3.new(0.1 * s, 0.85 * s, 0.16 * s), armPivot * CFrame.new(cIdx * 0.2 * s, -2.35 * s, -0.22 * s) * CFrame.Angles(0.35, 0, 0), spec.claws, Enum.Material.Metal, { wedge = true })
			end
		end

		if isRight and spec.staffColor then
			local staffPos = armPivot * CFrame.new(-0.28 * s, -0.8 * s, -0.42 * s) * CFrame.Angles(0.08, 0, 0)
			part(armRig, "StaffShaft", Vector3.new(0.24 * s, 5.5 * s, 0.24 * s), staffPos, spec.staffColor, Enum.Material.Wood, { meshType = Enum.MeshType.Cylinder })
			part(armRig, "StaffGripWrap", Vector3.new(0.30 * s, 1.0 * s, 0.30 * s), staffPos * CFrame.new(0, -0.2 * s, 0), Color3.fromRGB(72, 46, 32), Enum.Material.Leather, { meshType = Enum.MeshType.Cylinder })
			if spec.staffCrystal then
				local sm = spec.staffMetal or spec.metal
				local headBase = staffPos * CFrame.new(0, 2.75 * s, 0)
				part(armRig, "StaffCollar", Vector3.new(0.54 * s, 0.36 * s, 0.54 * s), headBase, sm, Enum.Material.Metal, { meshType = Enum.MeshType.Cylinder })
				part(armRig, "StaffProngA", Vector3.new(0.18 * s, 0.9 * s, 0.18 * s), headBase * CFrame.new(-0.32 * s, 0.45 * s, 0) * CFrame.Angles(0, 0, -0.28), sm, Enum.Material.Metal)
				part(armRig, "StaffProngB", Vector3.new(0.18 * s, 0.9 * s, 0.18 * s), headBase * CFrame.new(0.32 * s, 0.45 * s, 0) * CFrame.Angles(0, 0, 0.28), sm, Enum.Material.Metal)

				local crystalPivot = headBase * CFrame.new(0, 0.65 * s, 0)
				local crysRig, _ = makeSubRig(model, "RigCrystal", crystalPivot)
				local crys = part(crysRig, "StaffCrystal", Vector3.new(0.46 * s, 0.96 * s, 0.46 * s), crystalPivot * CFrame.Angles(0, math.pi / 4, 0), spec.staffCrystal, Enum.Material.Glass, { transparency = 0.18 })
				crys.Reflectance = 0.25
			end
		end

		if not isRight and spec.lantern then
			local lPos = armPivot * CFrame.new(0.18 * s, -2.25 * s, -0.35 * s)
			part(armRig, "LanternFrame", Vector3.new(0.64 * s, 0.22 * s, 0.64 * s), lPos * CFrame.new(0, 0.4 * s, 0), spec.metal, Enum.Material.Metal)
			part(armRig, "LanternBase", Vector3.new(0.62 * s, 0.16 * s, 0.62 * s), lPos * CFrame.new(0, -0.38 * s, 0), spec.metal, Enum.Material.Metal)
			local flame = part(armRig, "LanternFlame", Vector3.new(0.48 * s, 0.68 * s, 0.48 * s), lPos, Color3.fromRGB(248, 194, 108), Enum.Material.Glass, { transparency = 0.2 })
			addLight(flame, Color3.fromRGB(255, 194, 102), 12, 0.55)
		end
	end

	model.PrimaryPart = body
	return body, head
end

local function weldAcc(
	equipParent: Instance,
	targetLimb: BasePart,
	name: string,
	size: Vector3,
	localOffset: CFrame,
	color: Color3,
	material: Enum.Material?,
	options: {
		shape: Enum.PartType?,
		meshType: Enum.MeshType?,
		meshScale: Vector3?,
		neon: boolean?,
		transparency: number?,
		wedge: boolean?,
	}?
): BasePart
	local p = part(equipParent, name, size, targetLimb.CFrame * localOffset, color, material, {
		shape = if options then options.shape else nil,
		meshType = if options then options.meshType else nil,
		meshScale = if options then options.meshScale else nil,
		neon = if options then options.neon else nil,
		transparency = if options then options.transparency else nil,
		collide = false,
		wedge = if options then options.wedge else nil,
	})
	p.Anchored = false
	p.Massless = true
	p.CanQuery = false
	p.CanTouch = false
	local w = Instance.new("WeldConstraint")
	w.Part0 = targetLimb
	w.Part1 = p
	w.Parent = p
	return p
end

local function buildR15Talia(facing: CFrame, parent: Instance): (Model?, BasePart?, BasePart?)
	local skin = Color3.fromRGB(238, 200, 174)
	local coatGreen = Color3.fromRGB(58, 88, 62)
	local coatDark = Color3.fromRGB(36, 56, 40)
	local coatWeathered = Color3.fromRGB(48, 52, 42)
	local cowlGreen = Color3.fromRGB(46, 74, 52)
	local underDark = Color3.fromRGB(34, 34, 38)
	local trousers = Color3.fromRGB(46, 44, 42)
	local leather = Color3.fromRGB(116, 76, 48)
	local leatherMid = Color3.fromRGB(92, 58, 36)
	local leatherDark = Color3.fromRGB(64, 40, 26)
	local brass = Color3.fromRGB(194, 162, 102)
	local steel = Color3.fromRGB(172, 178, 186)
	local hairColor = Color3.fromRGB(44, 34, 30)
	local hairHi = Color3.fromRGB(62, 46, 38)
	local hairBind = Color3.fromRGB(134, 92, 56)
	local staffWood = Color3.fromRGB(96, 66, 40)
	local staffWoodDark = Color3.fromRGB(68, 46, 28)

	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = skin
	desc.TorsoColor = coatGreen
	desc.LeftArmColor = skin
	desc.RightArmColor = skin
	desc.LeftLegColor = trousers
	desc.RightLegColor = trousers
	desc.BodyTypeScale = 0
	desc.ProportionScale = 0
	desc.WidthScale = 1.0
	desc.DepthScale = 1.0
	desc.HeightScale = 1.0
	desc.HeadScale = 1.0

	local ok, rig = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok or not rig or not rig:IsA("Model") then
		return nil, nil, nil
	end

	local humanoid = rig:FindFirstChildOfClass("Humanoid")
	local hrp = rig:FindFirstChild("HumanoidRootPart")
	local upperTorso = rig:FindFirstChild("UpperTorso")
	local lowerTorso = rig:FindFirstChild("LowerTorso")
	local head = rig:FindFirstChild("Head")
	local leftUpperArm = rig:FindFirstChild("LeftUpperArm")
	local leftLowerArm = rig:FindFirstChild("LeftLowerArm")
	local leftHand = rig:FindFirstChild("LeftHand")
	local rightUpperArm = rig:FindFirstChild("RightUpperArm")
	local rightLowerArm = rig:FindFirstChild("RightLowerArm")
	local rightHand = rig:FindFirstChild("RightHand")
	local leftUpperLeg = rig:FindFirstChild("LeftUpperLeg")
	local rightUpperLeg = rig:FindFirstChild("RightUpperLeg")
	local leftLowerLeg = rig:FindFirstChild("LeftLowerLeg")
	local rightLowerLeg = rig:FindFirstChild("RightLowerLeg")
	local leftFoot = rig:FindFirstChild("LeftFoot")
	local rightFoot = rig:FindFirstChild("RightFoot")

	if
		not humanoid
		or not (hrp and hrp:IsA("BasePart"))
		or not (upperTorso and upperTorso:IsA("BasePart"))
		or not (lowerTorso and lowerTorso:IsA("BasePart"))
		or not (head and head:IsA("BasePart"))
	then
		rig:Destroy()
		return nil, nil, nil
	end

	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.NameDisplayDistance = 0
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)

	for _, d in rig:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = (d == upperTorso or d == lowerTorso)
		end
	end
	hrp.Anchored = true
	hrp.CanCollide = false

	-- Seat feet cleanly onto facing.Position.Y using exact R15 HipHeight instead of unsimulated limb coordinates
	rig.Name = "Npc_talia"
	rig.PrimaryPart = hrp
	local rootOffsetY = humanoid.HipHeight + hrp.Size.Y * 0.5
	rig:PivotTo(facing * CFrame.new(0, rootOffsetY, 0))

	local equip = Instance.new("Folder")
	equip.Name = "TaliaOutfit"
	equip.Parent = rig

	-- 1. Head: Determined Brows, Parted Hair, Braided Crown Band & Woven Back Braid
	local hs = head.Size
	for _, side in { -1, 1 } do
		weldAcc(equip, head, "Brow_" .. side, Vector3.new(hs.X * 0.22, 0.05, 0.07), CFrame.new(side * hs.X * 0.18, hs.Y * 0.14, -hs.Z * 0.49) * CFrame.Angles(0, 0, math.rad(-side * 10)), hairColor)
	end
	weldAcc(equip, head, "HairCrown", Vector3.new(hs.X * 1.14, hs.Y * 0.56, hs.Z * 1.16), CFrame.new(0, hs.Y * 0.36, hs.Z * 0.05), hairColor, Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Sphere })
	weldAcc(equip, head, "HairPartLeft", Vector3.new(hs.X * 0.64, hs.Y * 0.32, hs.Z * 1.08), CFrame.new(-hs.X * 0.25, hs.Y * 0.38, -hs.Z * 0.06) * CFrame.Angles(math.rad(6), 0, math.rad(14)), hairColor, Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Sphere })
	weldAcc(equip, head, "HairPartRight", Vector3.new(hs.X * 0.64, hs.Y * 0.32, hs.Z * 1.08), CFrame.new(hs.X * 0.25, hs.Y * 0.38, -hs.Z * 0.06) * CFrame.Angles(math.rad(6), 0, math.rad(-14)), hairColor, Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Sphere })
	-- Side bangs + temple locks framing face
	weldAcc(equip, head, "HairBangL", Vector3.new(hs.X * 0.38, hs.Y * 0.36, hs.Z * 0.26), CFrame.new(-hs.X * 0.38, hs.Y * 0.22, -hs.Z * 0.45) * CFrame.Angles(math.rad(-8), math.rad(22), math.rad(-18)), hairColor, Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Sphere })
	weldAcc(equip, head, "HairBangR", Vector3.new(hs.X * 0.38, hs.Y * 0.36, hs.Z * 0.26), CFrame.new(hs.X * 0.38, hs.Y * 0.22, -hs.Z * 0.45) * CFrame.Angles(math.rad(-8), math.rad(-22), math.rad(18)), hairColor, Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Sphere })
	weldAcc(equip, head, "HairSideL", Vector3.new(hs.X * 0.26, hs.Y * 0.88, hs.Z * 0.64), CFrame.new(-hs.X * 0.50, -hs.Y * 0.02, hs.Z * 0.14), hairColor, Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Sphere })
	weldAcc(equip, head, "HairSideR", Vector3.new(hs.X * 0.26, hs.Y * 0.88, hs.Z * 0.64), CFrame.new(hs.X * 0.50, -hs.Y * 0.02, hs.Z * 0.14), hairColor, Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Sphere })
	weldAcc(equip, head, "HairBackCurtain", Vector3.new(hs.X * 1.12, hs.Y * 0.96, hs.Z * 0.46), CFrame.new(0, -hs.Y * 0.04, hs.Z * 0.44), hairColor, Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Sphere })
	-- Braided crown headband wrap on sides & back (matches reference back view)
	for i = 1, 7 do
		local ang = math.rad(-75 + (i - 1) * 25)
		local rX = hs.X * 0.54 * math.sin(ang)
		local rZ = hs.Z * 0.52 * math.cos(ang)
		local col = if i % 2 == 0 then hairHi else hairColor
		weldAcc(equip, head, "CrownBraid_" .. i, Vector3.new(0.24, 0.20, 0.22), CFrame.new(rX, hs.Y * 0.16, rZ) * CFrame.Angles(0, ang, math.rad(15)), col, Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Sphere })
	end
	-- Thick woven back braid (interlaced beads)
	for i = 1, 7 do
		local t = (i - 1) / 6
		local sz = 0.30 - t * 0.09
		local sideOff = if i % 2 == 0 then 0.05 else -0.05
		local col = if i % 2 == 0 then hairHi else hairColor
		weldAcc(equip, head, "BackBraid_" .. i, Vector3.new(sz * 1.18, sz * 1.25, sz), CFrame.new(sideOff, -hs.Y * 0.14 - t * 0.92, hs.Z * 0.58 + math.sin(t * 1.4) * 0.05), col, Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Sphere })
	end
	weldAcc(equip, head, "BackBraidTie", Vector3.new(0.22, 0.09, 0.20), CFrame.new(0, -hs.Y * 0.14 - 0.86, hs.Z * 0.60), hairBind)

	-- 2. Upper Torso: Cowl Scarf, Laced V-Neck Tunic, Lapels, Crossed Strap & Front Shoulder Braid
	local uts = upperTorso.Size
	-- Multi-fold green cowl scarf around collar & upper shoulders
	weldAcc(equip, upperTorso, "CowlCollar", Vector3.new(uts.X * 1.02, 0.38, uts.Z * 1.32), CFrame.new(0, uts.Y * 0.44, 0), cowlGreen, Enum.Material.Fabric, { meshType = Enum.MeshType.Sphere })
	weldAcc(equip, upperTorso, "CowlFoldL", Vector3.new(uts.X * 0.56, 0.34, 0.30), CFrame.new(-uts.X * 0.22, uts.Y * 0.26, -uts.Z * 0.48) * CFrame.Angles(math.rad(16), 0, math.rad(-14)), cowlGreen, Enum.Material.Fabric, { meshType = Enum.MeshType.Sphere })
	weldAcc(equip, upperTorso, "CowlFoldR", Vector3.new(uts.X * 0.56, 0.34, 0.30), CFrame.new(uts.X * 0.22, uts.Y * 0.26, -uts.Z * 0.48) * CFrame.Angles(math.rad(16), 0, math.rad(14)), coatDark, Enum.Material.Fabric, { meshType = Enum.MeshType.Sphere })
	weldAcc(equip, upperTorso, "CowlBackHood", Vector3.new(uts.X * 0.94, 0.42, 0.46), CFrame.new(0, uts.Y * 0.34, uts.Z * 0.50) * CFrame.Angles(math.rad(-16), 0, 0), cowlGreen, Enum.Material.Fabric, { meshType = Enum.MeshType.Sphere })
	weldAcc(equip, upperTorso, "CowlBackFold", Vector3.new(uts.X * 0.80, 0.22, 0.22), CFrame.new(0, uts.Y * 0.20, uts.Z * 0.56) * CFrame.Angles(math.rad(-10), 0, 0), coatDark, Enum.Material.Fabric, { meshType = Enum.MeshType.Sphere })
	-- Laced V-neck dark inner shirt + folded green coat lapels
	weldAcc(equip, upperTorso, "InnerChestV", Vector3.new(uts.X * 0.36, uts.Y * 0.62, 0.08), CFrame.new(0, uts.Y * 0.08, -uts.Z * 0.50), underDark, Enum.Material.Fabric)
	for li = 1, 3 do
		local ly = uts.Y * (0.20 - (li - 1) * 0.14)
		weldAcc(equip, upperTorso, "ChestLaceA_" .. li, Vector3.new(0.28, 0.04, 0.05), CFrame.new(0, ly, -uts.Z * 0.53) * CFrame.Angles(0, 0, math.rad(24)), hairBind, Enum.Material.Leather)
		weldAcc(equip, upperTorso, "ChestLaceB_" .. li, Vector3.new(0.28, 0.04, 0.05), CFrame.new(0, ly, -uts.Z * 0.53) * CFrame.Angles(0, 0, math.rad(-24)), hairBind, Enum.Material.Leather)
	end
	weldAcc(equip, upperTorso, "CoatLapelL", Vector3.new(0.22, uts.Y * 0.86, 0.12), CFrame.new(-uts.X * 0.22, -0.02, -uts.Z * 0.50) * CFrame.Angles(0, 0, math.rad(-8)), coatDark, Enum.Material.Fabric)
	weldAcc(equip, upperTorso, "CoatLapelR", Vector3.new(0.22, uts.Y * 0.86, 0.12), CFrame.new(uts.X * 0.22, -0.02, -uts.Z * 0.50) * CFrame.Angles(0, 0, math.rad(8)), coatDark, Enum.Material.Fabric)
	weldAcc(equip, upperTorso, "CoatBackSeam", Vector3.new(0.10, uts.Y * 0.92, 0.08), CFrame.new(0, -0.02, uts.Z * 0.50), coatDark, Enum.Material.Fabric)
	-- Diagonal leather bandolier strap (Right shoulder +X/+Y -> Left hip -X/-Y) + chest buckle & studs
	weldAcc(equip, upperTorso, "StrapFront", Vector3.new(0.28, uts.Y * 1.32, 0.10), CFrame.new(0, 0, -uts.Z * 0.52) * CFrame.Angles(0, 0, math.rad(-38)), leatherMid, Enum.Material.Leather)
	weldAcc(equip, upperTorso, "StrapTrimF", Vector3.new(0.14, uts.Y * 1.30, 0.11), CFrame.new(0, 0, -uts.Z * 0.52) * CFrame.Angles(0, 0, math.rad(-38)), leatherDark, Enum.Material.Leather)
	weldAcc(equip, upperTorso, "StrapBack", Vector3.new(0.28, uts.Y * 1.32, 0.10), CFrame.new(0, 0, uts.Z * 0.52) * CFrame.Angles(0, 0, math.rad(-38)), leatherMid, Enum.Material.Leather)
	weldAcc(equip, upperTorso, "StrapBuckle", Vector3.new(0.24, 0.18, 0.12), CFrame.new(uts.X * 0.16, uts.Y * 0.14, -uts.Z * 0.54) * CFrame.Angles(0, 0, math.rad(-38)), brass, Enum.Material.Metal)
	weldAcc(equip, upperTorso, "StrapPouch", Vector3.new(0.22, 0.24, 0.12), CFrame.new(-uts.X * 0.14, -uts.Y * 0.14, -uts.Z * 0.54) * CFrame.Angles(0, 0, math.rad(-38)), leather, Enum.Material.Leather)
	-- Long front-left shoulder braid (-X side = viewer's right in front view)
	for i = 1, 7 do
		local t = (i - 1) / 6
		local sz = 0.26 - t * 0.08
		local weaveX = if i % 2 == 0 then 0.04 else -0.04
		local col = if i % 2 == 0 then hairHi else hairColor
		weldAcc(equip, upperTorso, "FrontBraid_" .. i, Vector3.new(sz, sz * 1.25, sz), CFrame.new(-uts.X * 0.36 + weaveX, uts.Y * 0.44 - t * 1.12, -uts.Z * 0.54 - math.sin(t * 1.2) * 0.05), col, Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Sphere })
	end
	weldAcc(equip, upperTorso, "FrontBraidTie", Vector3.new(0.20, 0.08, 0.20), CFrame.new(-uts.X * 0.36, uts.Y * 0.44 - 1.04, -uts.Z * 0.56), hairBind)

	-- 3. Lower Torso: Stitched Belt, Metal Buckle, Pouches, Potion Holster & Tattered Coat-Tails
	local lts = lowerTorso.Size
	weldAcc(equip, lowerTorso, "WaistBelt", Vector3.new(lts.X * 1.10, 0.34, lts.Z * 1.18), CFrame.new(0, lts.Y * 0.10, 0), leather, Enum.Material.Leather)
	weldAcc(equip, lowerTorso, "BeltStrap", Vector3.new(lts.X * 1.12, 0.14, lts.Z * 1.20), CFrame.new(0, lts.Y * 0.08, 0), leatherDark, Enum.Material.Leather)
	weldAcc(equip, lowerTorso, "BeltKeeper", Vector3.new(0.12, 0.36, 0.14), CFrame.new(-0.26, lts.Y * 0.08, -lts.Z * 0.60), leatherDark, Enum.Material.Leather)
	weldAcc(equip, lowerTorso, "BeltBuckle", Vector3.new(0.38, 0.30, 0.12), CFrame.new(0, lts.Y * 0.08, -lts.Z * 0.60), steel, Enum.Material.Metal)
	weldAcc(equip, lowerTorso, "BeltBuckleInner", Vector3.new(0.20, 0.16, 0.13), CFrame.new(0, lts.Y * 0.08, -lts.Z * 0.60), leatherDark, Enum.Material.Leather)
	weldAcc(equip, lowerTorso, "BeltProng", Vector3.new(0.18, 0.06, 0.14), CFrame.new(-0.06, lts.Y * 0.08, -lts.Z * 0.60), brass, Enum.Material.Metal)
	-- Left hip pouch (-X) & Back-right hip pouch (+X, back), mounted outside the coat belt
	weldAcc(equip, lowerTorso, "LeftHipPouch", Vector3.new(0.32, 0.44, 0.38), CFrame.new(-lts.X * 0.68, -0.10, -0.06) * CFrame.Angles(0, 0, math.rad(-10)), leather, Enum.Material.Leather)
	weldAcc(equip, lowerTorso, "LeftPouchFlap", Vector3.new(0.34, 0.20, 0.40), CFrame.new(-lts.X * 0.69, 0.04, -0.06) * CFrame.Angles(0, 0, math.rad(-10)), leatherDark, Enum.Material.Leather)
	weldAcc(equip, lowerTorso, "LeftPouchClasp", Vector3.new(0.10, 0.10, 0.10), CFrame.new(-lts.X * 0.82, -0.02, -0.06), brass, Enum.Material.Metal)
	weldAcc(equip, lowerTorso, "BackHipPouch", Vector3.new(0.42, 0.44, 0.30), CFrame.new(lts.X * 0.34, -0.10, lts.Z * 0.68) * CFrame.Angles(math.rad(12), 0, 0), leather, Enum.Material.Leather)
	weldAcc(equip, lowerTorso, "BackPouchFlap", Vector3.new(0.44, 0.20, 0.32), CFrame.new(lts.X * 0.34, 0.04, lts.Z * 0.70) * CFrame.Angles(math.rad(12), 0, 0), leatherDark, Enum.Material.Leather)
	weldAcc(equip, lowerTorso, "BackPouchClasp", Vector3.new(0.10, 0.10, 0.10), CFrame.new(lts.X * 0.34, -0.04, lts.Z * 0.84), brass, Enum.Material.Metal)
	-- Right hip potion holster & 2 glowing vials (+X, outside coat) (Roblox Cylinder axis is X -> rotate 90° on Z)
	weldAcc(equip, lowerTorso, "PotionHolster", Vector3.new(0.24, 0.20, 0.52), CFrame.new(lts.X * 0.66, -0.02, -0.04), leatherDark, Enum.Material.Leather)
	for vi, vCol in { Color3.fromRGB(224, 72, 72), Color3.fromRGB(86, 198, 238) } do
		local vz = -0.16 + (vi - 1) * 0.24
		weldAcc(equip, lowerTorso, "VialGlass_" .. vi, Vector3.new(0.32, 0.17, 0.17), CFrame.new(lts.X * 0.72, -0.12, vz) * CFrame.Angles(0, 0, math.rad(104)), Color3.fromRGB(224, 240, 248), Enum.Material.Glass, { shape = Enum.PartType.Cylinder, transparency = 0.25 })
		weldAcc(equip, lowerTorso, "VialFluid_" .. vi, Vector3.new(0.20, 0.12, 0.12), CFrame.new(lts.X * 0.72, -0.15, vz) * CFrame.Angles(0, 0, math.rad(104)), vCol, nil, { neon = true })
		weldAcc(equip, lowerTorso, "VialNeck_" .. vi, Vector3.new(0.10, 0.10, 0.10), CFrame.new(lts.X * 0.69, 0.04, vz) * CFrame.Angles(0, 0, math.rad(104)), Color3.fromRGB(224, 240, 248), Enum.Material.Glass, { shape = Enum.PartType.Cylinder, transparency = 0.2 })
		weldAcc(equip, lowerTorso, "VialCork_" .. vi, Vector3.new(0.08, 0.10, 0.10), CFrame.new(lts.X * 0.68, 0.10, vz) * CFrame.Angles(0, 0, math.rad(104)), staffWood, Enum.Material.Wood, { shape = Enum.PartType.Cylinder })
	end
	-- Flared & weathered dark-green split mage coat-tails
	weldAcc(equip, lowerTorso, "CoatSkirtBack", Vector3.new(lts.X * 1.24, 1.72, 0.18), CFrame.new(0, -0.82, lts.Z * 0.54) * CFrame.Angles(math.rad(-10), 0, 0), coatGreen, Enum.Material.Fabric)
	weldAcc(equip, lowerTorso, "CoatSkirtBackHem", Vector3.new(lts.X * 1.28, 0.18, 0.20), CFrame.new(0, -1.64, lts.Z * 0.68) * CFrame.Angles(math.rad(-10), 0, 0), coatWeathered, Enum.Material.Fabric)
	for ti = -1, 1 do
		weldAcc(equip, lowerTorso, "CoatTatter_" .. ti, Vector3.new(0.32, 0.22, 0.18), CFrame.new(ti * 0.44, -1.78, lts.Z * 0.70) * CFrame.Angles(math.rad(-10), 0, math.rad(ti * 10)), coatDark, Enum.Material.Fabric, { wedge = true })
	end
	weldAcc(equip, lowerTorso, "CoatSkirtLeft", Vector3.new(0.18, 1.66, lts.Z * 1.12), CFrame.new(-lts.X * 0.56, -0.78, 0.02) * CFrame.Angles(0, 0, math.rad(-10)), coatGreen, Enum.Material.Fabric)
	weldAcc(equip, lowerTorso, "CoatSkirtRight", Vector3.new(0.18, 1.66, lts.Z * 1.12), CFrame.new(lts.X * 0.56, -0.78, 0.02) * CFrame.Angles(0, 0, math.rad(10)), coatGreen, Enum.Material.Fabric)
	weldAcc(equip, lowerTorso, "CoatFrontFlapL", Vector3.new(lts.X * 0.46, 1.56, 0.16), CFrame.new(-lts.X * 0.36, -0.74, -lts.Z * 0.50) * CFrame.Angles(math.rad(8), math.rad(14), math.rad(-8)), coatGreen, Enum.Material.Fabric)
	weldAcc(equip, lowerTorso, "CoatFrontFlapR", Vector3.new(lts.X * 0.46, 1.56, 0.16), CFrame.new(lts.X * 0.36, -0.74, -lts.Z * 0.50) * CFrame.Angles(math.rad(8), math.rad(-14), math.rad(8)), coatGreen, Enum.Material.Fabric)
	weldAcc(equip, lowerTorso, "CoatFrontTrimL", Vector3.new(0.10, 1.54, 0.18), CFrame.new(-lts.X * 0.18, -0.74, -lts.Z * 0.52) * CFrame.Angles(math.rad(8), math.rad(14), math.rad(-8)), coatDark, Enum.Material.Fabric)
	weldAcc(equip, lowerTorso, "CoatFrontTrimR", Vector3.new(0.10, 1.54, 0.18), CFrame.new(lts.X * 0.18, -0.74, -lts.Z * 0.52) * CFrame.Angles(math.rad(8), math.rad(-14), math.rad(8)), coatDark, Enum.Material.Fabric)
	weldAcc(equip, lowerTorso, "InnerTabard", Vector3.new(lts.X * 0.36, 0.96, 0.12), CFrame.new(0, -0.44, -lts.Z * 0.50) * CFrame.Angles(math.rad(6), 0, 0), underDark, Enum.Material.Fabric)

	-- 4. Sleeves, 3-Lame Layered Shoulder Pauldrons, Bracers & Leather Gloves
	local function dressArm(uArm: Instance?, lArm: Instance?, hand: Instance?, side: number)
		if uArm and uArm:IsA("BasePart") then
			local us = uArm.Size
			weldAcc(equip, uArm, "Sleeve_" .. side, Vector3.new(us.X * 1.10, us.Y * 0.90, us.Z * 1.10), CFrame.new(0, us.Y * 0.04, 0), coatGreen, Enum.Material.Fabric)
			weldAcc(equip, uArm, "SleeveRoll_" .. side, Vector3.new(us.X * 1.16, 0.16, us.Z * 1.16), CFrame.new(0, -us.Y * 0.36, 0), coatDark, Enum.Material.Fabric)
			-- 3 overlapping leather shoulder lames
			weldAcc(equip, uArm, "PauldronTop_" .. side, Vector3.new(us.X * 1.44, us.Y * 0.48, us.Z * 1.44), CFrame.new(side * 0.10, us.Y * 0.36, 0) * CFrame.Angles(0, 0, math.rad(-10 * side)), leather, Enum.Material.Leather, { meshType = Enum.MeshType.Sphere })
			weldAcc(equip, uArm, "PauldronMid_" .. side, Vector3.new(us.X * 1.38, us.Y * 0.34, us.Z * 1.38), CFrame.new(side * 0.12, us.Y * 0.18, 0) * CFrame.Angles(0, 0, math.rad(-14 * side)), leatherMid, Enum.Material.Leather, { meshType = Enum.MeshType.Sphere })
			weldAcc(equip, uArm, "PauldronLow_" .. side, Vector3.new(us.X * 1.28, us.Y * 0.24, us.Z * 1.30), CFrame.new(side * 0.14, us.Y * 0.02, 0) * CFrame.Angles(0, 0, math.rad(-16 * side)), leatherDark, Enum.Material.Leather)
			for ri, rz in { -0.26, 0.26 } do
				weldAcc(equip, uArm, "PauldronRivet_" .. side .. "_" .. ri, Vector3.new(0.11, 0.11, 0.11), CFrame.new(side * (us.X * 0.72), us.Y * 0.28, us.Z * rz), brass, Enum.Material.Metal, { meshType = Enum.MeshType.Sphere })
			end
		end
		if lArm and lArm:IsA("BasePart") then
			local ls = lArm.Size
			weldAcc(equip, lArm, "CuffSleeve_" .. side, Vector3.new(ls.X * 1.08, ls.Y * 0.34, ls.Z * 1.08), CFrame.new(0, ls.Y * 0.34, 0), coatGreen, Enum.Material.Fabric)
			weldAcc(equip, lArm, "Bracer_" .. side, Vector3.new(ls.X * 1.14, ls.Y * 0.74, ls.Z * 1.14), CFrame.new(0, -ls.Y * 0.08, 0), leather, Enum.Material.Leather)
			weldAcc(equip, lArm, "BracerRim_" .. side, Vector3.new(ls.X * 1.20, 0.12, ls.Z * 1.20), CFrame.new(0, ls.Y * 0.24, 0), leatherDark, Enum.Material.Leather)
			weldAcc(equip, lArm, "BracerStrap_" .. side, Vector3.new(ls.X * 1.18, 0.10, ls.Z * 1.18), CFrame.new(0, -ls.Y * 0.16, 0), leatherDark, Enum.Material.Leather)
			weldAcc(equip, lArm, "BracerStud_" .. side, Vector3.new(0.09, 0.09, 0.09), CFrame.new(side * (ls.X * 0.56), 0, -ls.Z * 0.18), brass, Enum.Material.Metal)
		end
		if hand and hand:IsA("BasePart") then
			local hndS = hand.Size
			weldAcc(equip, hand, "HalfGlove_" .. side, Vector3.new(hndS.X * 1.08, hndS.Y * 0.62, hndS.Z * 1.08), CFrame.new(0, hndS.Y * 0.14, 0), leatherDark, Enum.Material.Leather)
		end
	end
	dressArm(leftUpperArm, leftLowerArm, leftHand, -1)
	dressArm(rightUpperArm, rightLowerArm, rightHand, 1)

	-- 5. Trousers, Knee Guards & Tall Cuffed Laced Boots
	local function dressLeg(uLeg: Instance?, lLeg: Instance?, foot: Instance?, side: number)
		if uLeg and uLeg:IsA("BasePart") then
			local us = uLeg.Size
			weldAcc(equip, uLeg, "KneeGuard_" .. side, Vector3.new(us.X * 0.96, 0.34, us.Z * 0.26), CFrame.new(0, -us.Y * 0.34, -us.Z * 0.46), leatherDark, Enum.Material.Leather, { meshType = Enum.MeshType.Sphere })
			weldAcc(equip, uLeg, "BootTopFlare_" .. side, Vector3.new(us.X * 1.08, 0.24, us.Z * 1.10), CFrame.new(0, -us.Y * 0.42, 0), leatherMid, Enum.Material.Leather)
		end
		if lLeg and lLeg:IsA("BasePart") then
			local ls = lLeg.Size
			weldAcc(equip, lLeg, "BootShaft_" .. side, Vector3.new(ls.X * 1.14, ls.Y * 1.02, ls.Z * 1.16), CFrame.new(0, 0, 0), leather, Enum.Material.Leather)
			weldAcc(equip, lLeg, "BootCuff_" .. side, Vector3.new(ls.X * 1.24, 0.28, ls.Z * 1.26), CFrame.new(0, ls.Y * 0.38, 0), leatherDark, Enum.Material.Leather)
			weldAcc(equip, lLeg, "BootAnkleStrap_" .. side, Vector3.new(ls.X * 1.20, 0.14, ls.Z * 1.22), CFrame.new(0, -ls.Y * 0.32, 0), leatherDark, Enum.Material.Leather)
			weldAcc(equip, lLeg, "BootBuckle_" .. side, Vector3.new(0.08, 0.14, 0.14), CFrame.new(side * ls.X * 0.58, -ls.Y * 0.32, 0), brass, Enum.Material.Metal)
			for bi = 1, 2 do
				weldAcc(equip, lLeg, "BootLace_" .. side .. "_" .. bi, Vector3.new(0.26, 0.06, 0.10), CFrame.new(0, ls.Y * (0.14 - bi * 0.18), -ls.Z * 0.58), hairBind, Enum.Material.Leather)
			end
		end
		if foot and foot:IsA("BasePart") then
			local fs = foot.Size
			weldAcc(equip, foot, "BootShoe_" .. side, Vector3.new(fs.X * 1.12, fs.Y * 1.04, fs.Z * 1.16), CFrame.new(0, 0, -0.04), leatherMid, Enum.Material.Leather)
			weldAcc(equip, foot, "BootSole_" .. side, Vector3.new(fs.X * 1.16, fs.Y * 0.32, fs.Z * 1.20), CFrame.new(0, -fs.Y * 0.36, -0.04), underDark, Enum.Material.Leather)
		end
	end
	dressLeg(leftUpperLeg, leftLowerLeg, leftFoot, -1)
	dressLeg(rightUpperLeg, rightLowerLeg, rightFoot, 1)

	-- 6. Tall Gnarled Wooden Combat Staff in Right Hand (Cylinder axis is X -> rotate 90° on Z)
	if rightHand and rightHand:IsA("BasePart") then
		local staffBaseCf = CFrame.new(0.06, 0.04, -0.22) * CFrame.Angles(math.rad(-10), 0, 0)
		weldAcc(equip, rightHand, "TaliaStaffShaft", Vector3.new(5.7, 0.21, 0.21), staffBaseCf * CFrame.new(0, 1.05, 0) * CFrame.Angles(0, 0, math.rad(90)), staffWood, Enum.Material.Wood, { shape = Enum.PartType.Cylinder })
		weldAcc(equip, rightHand, "TaliaStaffFerrule", Vector3.new(0.24, 0.23, 0.23), staffBaseCf * CFrame.new(0, -1.80, 0) * CFrame.Angles(0, 0, math.rad(90)), steel, Enum.Material.Metal, { shape = Enum.PartType.Cylinder })
		weldAcc(equip, rightHand, "TaliaStaffGrip", Vector3.new(0.92, 0.26, 0.26), staffBaseCf * CFrame.Angles(0, 0, math.rad(90)), leatherDark, Enum.Material.Leather, { shape = Enum.PartType.Cylinder })
		weldAcc(equip, rightHand, "TaliaStaffRingTop", Vector3.new(0.10, 0.28, 0.28), staffBaseCf * CFrame.new(0, 0.48, 0) * CFrame.Angles(0, 0, math.rad(90)), brass, Enum.Material.Metal, { shape = Enum.PartType.Cylinder })
		weldAcc(equip, rightHand, "TaliaStaffRingBot", Vector3.new(0.10, 0.28, 0.28), staffBaseCf * CFrame.new(0, -0.48, 0) * CFrame.Angles(0, 0, math.rad(90)), brass, Enum.Material.Metal, { shape = Enum.PartType.Cylinder })
		-- Organic gnarled bends near top of staff (rises above head like reference)
		weldAcc(equip, rightHand, "TaliaStaffBend1", Vector3.new(0.74, 0.23, 0.23), staffBaseCf * CFrame.new(0.08, 4.08, -0.06) * CFrame.Angles(math.rad(-14), 0, math.rad(76)), staffWood, Enum.Material.Wood, { shape = Enum.PartType.Cylinder })
		weldAcc(equip, rightHand, "TaliaStaffBend2", Vector3.new(0.68, 0.21, 0.21), staffBaseCf * CFrame.new(0.04, 4.62, -0.18) * CFrame.Angles(math.rad(-18), 0, math.rad(104)), staffWoodDark, Enum.Material.Wood, { shape = Enum.PartType.Cylinder })
		weldAcc(equip, rightHand, "TaliaStaffTip", Vector3.new(0.46, 0.16, 0.16), staffBaseCf * CFrame.new(-0.08, 5.02, -0.26) * CFrame.Angles(math.rad(14), 0, math.rad(78)), staffWood, Enum.Material.Wood, { shape = Enum.PartType.Cylinder })
		weldAcc(equip, rightHand, "TaliaStaffTwig", Vector3.new(0.38, 0.13, 0.13), staffBaseCf * CFrame.new(0.16, 4.82, -0.20) * CFrame.Angles(math.rad(-10), 0, math.rad(48)), staffWoodDark, Enum.Material.Wood, { shape = Enum.PartType.Cylinder })
	end

	rig:SetAttribute("AnimatedRig", "r15_npc")
	rig.PrimaryPart = upperTorso
	rig.Parent = parent
	return rig, upperTorso, head
end

function CharacterModelBuilder.BuildNpcModel(npcId: string, _name: string, _title: string, facing: CFrame, parent: Instance): (Model, BasePart, BasePart)
	local custom = tryStudioOverride("Npcs", npcId, facing)
	if custom then
		custom.Name = "Npc_" .. npcId
		custom.Parent = parent
		local body = custom.PrimaryPart :: BasePart
		local headTag = custom:GetAttribute("HeadPartName")
		local foundHead = if typeof(headTag) == "string"
			then custom:FindFirstChild(headTag, true)
			else custom:FindFirstChild("Head", true)
		local head = if foundHead and foundHead:IsA("BasePart") then foundHead else body
		return custom, body, head
	end

	if npcId == "talia" then
		local r15Rig, r15Body, r15Head = buildR15Talia(facing, parent)
		if r15Rig and r15Body and r15Head then
			return r15Rig, r15Body, r15Head
		end
	end

	local model = Instance.new("Model")
	model.Name = "Npc_" .. npcId
	model.Parent = parent

	local skin = Color3.fromRGB(234, 196, 168)
	local body: BasePart
	local head: BasePart

	if npcId == "talia" then
		body, head = buildSculptedHumanoid(model, facing, {
			scale = 1.0,
			skin = skin,
			tunic = Color3.fromRGB(56, 86, 66),
			tunicTrim = Color3.fromRGB(98, 72, 50),
			armor = Color3.fromRGB(108, 74, 52),
			metal = Color3.fromRGB(178, 162, 132),
			pants = Color3.fromRGB(48, 44, 42),
			boots = Color3.fromRGB(82, 54, 38),
			hair = Color3.fromRGB(42, 32, 28),
			eyeIris = Color3.fromRGB(64, 118, 86),
			braid = true,
			capeColor = Color3.fromRGB(44, 70, 54),
			staffColor = Color3.fromRGB(98, 68, 44),
			potionBottles = Color3.fromRGB(88, 196, 232),
		}, "npc")
	elseif npcId == "archivist" then
		body, head = buildSculptedHumanoid(model, facing, {
			scale = 1.12,
			skin = skin,
			tunic = Color3.fromRGB(46, 58, 88),
			tunicTrim = Color3.fromRGB(178, 188, 204),
			armor = Color3.fromRGB(66, 78, 108),
			metal = Color3.fromRGB(196, 204, 218),
			pants = Color3.fromRGB(36, 42, 62),
			boots = Color3.fromRGB(66, 52, 44),
			hair = Color3.fromRGB(224, 228, 236),
			eyeIris = Color3.fromRGB(78, 164, 232),
			beard = true,
			circlet = true,
			capeColor = Color3.fromRGB(36, 46, 74),
			staffColor = Color3.fromRGB(84, 62, 46),
			staffMetal = Color3.fromRGB(196, 204, 218),
			staffCrystal = Color3.fromRGB(88, 208, 255),
			spellbookBelt = true,
			scrolls = true,
		}, "npc")
	elseif npcId == "miro" then
		body, head = buildSculptedHumanoid(model, facing, {
			scale = 1.06,
			skin = skin,
			tunic = Color3.fromRGB(108, 82, 58),
			tunicTrim = Color3.fromRGB(154, 126, 88),
			armor = Color3.fromRGB(88, 66, 46),
			metal = Color3.fromRGB(192, 164, 96),
			pants = Color3.fromRGB(58, 52, 44),
			boots = Color3.fromRGB(76, 54, 38),
			hair = Color3.fromRGB(88, 58, 38),
			eyeIris = Color3.fromRGB(96, 72, 48),
			headband = Color3.fromRGB(118, 74, 48),
			capeColor = Color3.fromRGB(82, 68, 50),
			staffColor = Color3.fromRGB(104, 76, 48),
			lantern = true,
			backpack = true,
		}, "npc")
	elseif npcId == "kai_ember" then
		body, head = buildSculptedHumanoid(model, facing, {
			scale = 1.14,
			skin = skin,
			tunic = Color3.fromRGB(142, 38, 32),
			tunicTrim = Color3.fromRGB(218, 154, 72),
			armor = Color3.fromRGB(64, 46, 46),
			metal = Color3.fromRGB(198, 146, 74),
			pants = Color3.fromRGB(46, 34, 34),
			boots = Color3.fromRGB(68, 42, 38),
			hair = Color3.fromRGB(38, 28, 28),
			eyeIris = Color3.fromRGB(255, 162, 64),
			glowEyes = true,
			hooded = true,
			hoodColor = Color3.fromRGB(128, 32, 28),
			capeColor = Color3.fromRGB(106, 26, 24),
			staffColor = Color3.fromRGB(72, 44, 36),
			staffMetal = Color3.fromRGB(168, 108, 62),
			staffCrystal = Color3.fromRGB(255, 96, 42),
			potionBottles = Color3.fromRGB(255, 76, 52),
		}, "npc")
	elseif npcId == "laris_veil" then
		body, head = buildSculptedHumanoid(model, facing, {
			scale = 1.12,
			skin = skin,
			tunic = Color3.fromRGB(224, 230, 242),
			tunicTrim = Color3.fromRGB(148, 188, 224),
			armor = Color3.fromRGB(164, 178, 198),
			metal = Color3.fromRGB(218, 226, 236),
			pants = Color3.fromRGB(196, 204, 218),
			boots = Color3.fromRGB(172, 182, 198),
			hair = Color3.fromRGB(240, 244, 250),
			eyeIris = Color3.fromRGB(136, 228, 255),
			glowEyes = true,
			hooded = true,
			hoodColor = Color3.fromRGB(214, 222, 234),
			capeColor = Color3.fromRGB(204, 214, 228),
			staffColor = Color3.fromRGB(168, 184, 204),
			staffMetal = Color3.fromRGB(222, 230, 242),
			staffCrystal = Color3.fromRGB(140, 228, 255),
		}, "npc")
	elseif npcId == "orm_dolmen" then
		body, head = buildSculptedHumanoid(model, facing, {
			scale = 1.18,
			skin = skin,
			tunic = Color3.fromRGB(98, 76, 54),
			tunicTrim = Color3.fromRGB(176, 146, 92),
			armor = Color3.fromRGB(132, 110, 82),
			metal = Color3.fromRGB(186, 152, 88),
			pants = Color3.fromRGB(66, 54, 42),
			boots = Color3.fromRGB(88, 68, 48),
			hair = Color3.fromRGB(76, 54, 38),
			eyeIris = Color3.fromRGB(168, 128, 64),
			hooded = true,
			beard = true,
			hoodColor = Color3.fromRGB(84, 66, 48),
			capeColor = Color3.fromRGB(74, 56, 42),
			staffColor = Color3.fromRGB(86, 66, 46),
			staffMetal = Color3.fromRGB(168, 140, 84),
			staffCrystal = Color3.fromRGB(224, 168, 68),
		}, "npc")
	else
		body, head = buildSculptedHumanoid(model, facing, {
			scale = 1.12,
			skin = skin,
			tunic = Color3.fromRGB(66, 84, 112),
			tunicTrim = Color3.fromRGB(178, 184, 198),
			armor = Color3.fromRGB(118, 126, 138),
			metal = Color3.fromRGB(186, 194, 204),
			pants = Color3.fromRGB(50, 56, 66),
			boots = Color3.fromRGB(74, 62, 52),
			hair = Color3.fromRGB(52, 42, 38),
			eyeIris = Color3.fromRGB(88, 144, 196),
			staffColor = Color3.fromRGB(92, 68, 46),
			staffCrystal = Color3.fromRGB(96, 196, 255),
		}, "npc")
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

	if enemyId == "shadow" then
		model:SetAttribute("AnimatedRig", "hovering")

		local torsoRig, _ = makeSubRig(model, "RigTorso", baseCf)
		local body = part(torsoRig, "Body", Vector3.new(2.0, 2.8, 1.3), baseCf, Color3.fromRGB(30, 20, 46), Enum.Material.SmoothPlastic, { collide = true, meshType = Enum.MeshType.Head })
		part(torsoRig, "TailWispA", Vector3.new(1.3, 1.4, 1.1), baseCf * CFrame.new(0, -1.6, 0.2) * CFrame.Angles(0.28, 0, 0), Color3.fromRGB(46, 28, 70), Enum.Material.SmoothPlastic, { transparency = 0.2, meshType = Enum.MeshType.Sphere })
		part(torsoRig, "TailWispB", Vector3.new(0.7, 1.2, 0.7), baseCf * CFrame.new(0, -2.5, 0.45) * CFrame.Angles(0.4, 0, 0), Color3.fromRGB(64, 36, 98), Enum.Material.SmoothPlastic, { transparency = 0.35, meshType = Enum.MeshType.Sphere })
		addParticleFx(body, Color3.fromRGB(132, 62, 212), 10, 0.9)

		local headPivot = baseCf * CFrame.new(0, 1.95, 0)
		local headRig, _ = makeSubRig(model, "RigHead", headPivot)
		part(headRig, "Head", Vector3.new(1.42, 1.48, 1.42), headPivot, Color3.fromRGB(24, 16, 36), Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Head })
		for _, side in { -1, 1 } do
			part(headRig, "ShadowCrown", Vector3.new(0.32, 0.75, 0.32), headPivot * CFrame.new(side * 0.4, 0.85, 0.1) * CFrame.Angles(-0.2, 0, side * -0.2), Color3.fromRGB(48, 28, 74), Enum.Material.SmoothPlastic, { wedge = true })
			part(headRig, "Eye", Vector3.new(0.32, 0.2, 0.14), headPivot * CFrame.new(side * 0.34, 0.05, -0.68) * CFrame.Angles(0, 0, side * 0.22), Color3.fromRGB(204, 102, 255), nil, { neon = true })
		end

		for _, side in { -1, 1 } do
			local armPivot = baseCf * CFrame.new(side * 1.25, 0.85, 0)
			local armRig, _ = makeSubRig(model, if side == -1 then "RigRightArm" else "RigLeftArm", armPivot)
			part(armRig, "ShadowArm", Vector3.new(0.65, 2.2, 0.65), armPivot * CFrame.new(side * 0.18, -0.95, -0.2) * CFrame.Angles(0.35, 0, side * 0.18), Color3.fromRGB(36, 22, 56), Enum.Material.SmoothPlastic, { meshType = Enum.MeshType.Head })
			part(armRig, "ShadowClaw", Vector3.new(0.24, 0.9, 0.4), armPivot * CFrame.new(side * 0.24, -2.05, -0.45) * CFrame.Angles(0.5, 0, 0), Color3.fromRGB(168, 84, 240), nil, { neon = true, wedge = true })
		end

		local orbitRig, _ = makeSubRig(model, "RigOrbits", baseCf)
		for i = 1, 4 do
			local ang = (i - 1) * math.pi / 2
			part(orbitRig, "OrbitShard_" .. tostring(i), Vector3.new(0.36, 0.85, 0.36), baseCf * CFrame.new(math.cos(ang) * 2.2, 0.4 + (i % 2) * 0.7, math.sin(ang) * 2.2) * CFrame.Angles(0.4, ang, 0.25), Color3.fromRGB(166, 78, 246), nil, { neon = true })
		end

		model.PrimaryPart = body
	elseif enemyId == "defiled" then
		local groundCf = CFrame.new(position.X, position.Y - 2.4, position.Z)
		local body, _ = buildSculptedHumanoid(model, groundCf, {
			scale = 1.05,
			skin = Color3.fromRGB(54, 42, 46),
			tunic = Color3.fromRGB(62, 54, 56),
			tunicTrim = Color3.fromRGB(132, 38, 42),
			armor = Color3.fromRGB(84, 76, 80),
			metal = Color3.fromRGB(122, 114, 118),
			pants = Color3.fromRGB(48, 44, 46),
			boots = Color3.fromRGB(64, 58, 60),
			hair = Color3.fromRGB(32, 26, 28),
			eyeIris = Color3.fromRGB(255, 58, 48),
			glowEyes = true,
			hooded = true,
			hoodColor = Color3.fromRGB(58, 52, 58),
			spikes = Color3.fromRGB(186, 40, 46),
			horns = { color = Color3.fromRGB(168, 42, 46) },
			claws = Color3.fromRGB(148, 42, 46),
		}, "enemy")
		model.PrimaryPart = body
	elseif enemyId == "breacher" then
		local groundCf = CFrame.new(position.X, position.Y - 2.4, position.Z)
		local body, _ = buildSculptedHumanoid(model, groundCf, {
			scale = 1.15,
			skin = Color3.fromRGB(122, 92, 98),
			tunic = Color3.fromRGB(84, 64, 52),
			tunicTrim = Color3.fromRGB(142, 112, 84),
			armor = Color3.fromRGB(102, 82, 66),
			metal = Color3.fromRGB(148, 152, 158),
			pants = Color3.fromRGB(64, 50, 44),
			boots = Color3.fromRGB(76, 58, 48),
			hair = Color3.fromRGB(44, 34, 34),
			eyeIris = Color3.fromRGB(255, 68, 48),
			glowEyes = true,
			hooded = true,
			hoodColor = Color3.fromRGB(88, 68, 54),
			spikes = Color3.fromRGB(194, 178, 146),
			horns = { color = Color3.fromRGB(58, 46, 42) },
			claws = Color3.fromRGB(168, 174, 182),
		}, "enemy")
		model.PrimaryPart = body
	elseif enemyId == "cindermote" then
		model:SetAttribute("AnimatedRig", "golem")
		local groundCf = CFrame.new(position.X, position.Y - 2.8, position.Z)

		local legGroup = Instance.new("Model")
		legGroup.Name = "RigLegs"
		legGroup.Parent = model
		for _, side in { -1.65, 1.65 } do
			part(legGroup, "GolemLeg", Vector3.new(2.1, 3.2, 2.3), groundCf * CFrame.new(side, 1.6, 0), Color3.fromRGB(46, 40, 42), Enum.Material.Basalt, { meshType = Enum.MeshType.Head })
			part(legGroup, "GolemLavaCrack", Vector3.new(2.16, 0.35, 2.36), groundCf * CFrame.new(side, 1.6, 0), Color3.fromRGB(255, 108, 32), nil, { neon = true })
		end

		local torsoPivot = groundCf * CFrame.new(0, 5.6, 0)
		local torsoRig, _ = makeSubRig(model, "RigTorso", torsoPivot)
		local body = part(torsoRig, "Body", Vector3.new(5.2, 5.0, 3.5), torsoPivot, Color3.fromRGB(50, 44, 46), Enum.Material.Basalt, { collide = true, meshType = Enum.MeshType.Head })
		local core = part(torsoRig, "MoltenCore", Vector3.new(2.1, 2.1, 3.72), torsoPivot * CFrame.new(0, 0.2, -0.08), Color3.fromRGB(255, 134, 34), nil, { neon = true, meshType = Enum.MeshType.Sphere })
		addLight(core, Color3.fromRGB(255, 118, 36), 36, 1.9)
		part(torsoRig, "ChestFissureA", Vector3.new(4.2, 0.35, 3.58), torsoPivot * CFrame.new(0, 0.5, 0) * CFrame.Angles(0, 0, 0.38), Color3.fromRGB(255, 96, 26), nil, { neon = true })
		part(torsoRig, "ChestFissureB", Vector3.new(4.2, 0.35, 3.58), torsoPivot * CFrame.new(0, 0.5, 0) * CFrame.Angles(0, 0, -0.38), Color3.fromRGB(255, 96, 26), nil, { neon = true })

		local headPivot = groundCf * CFrame.new(0, 9.2, -0.25)
		local headRig, _ = makeSubRig(model, "RigHead", headPivot)
		part(headRig, "Head", Vector3.new(2.7, 2.3, 2.7), headPivot, Color3.fromRGB(48, 42, 44), Enum.Material.Basalt, { meshType = Enum.MeshType.Head })
		for _, ex in { -0.62, 0.62 } do
			part(headRig, "Eye", Vector3.new(0.55, 0.34, 0.22), headPivot * CFrame.new(ex, 0.2, -1.34) * CFrame.Angles(0, 0, if ex < 0 then 0.22 else -0.22), Color3.fromRGB(255, 184, 54), nil, { neon = true })
		end

		for _, side in { -1, 1 } do
			local armPivot = groundCf * CFrame.new(side * 3.6, 7.2, 0)
			local armRig, _ = makeSubRig(model, if side == -1 then "RigRightArm" else "RigLeftArm", armPivot)
			part(armRig, "ShoulderRock", Vector3.new(2.5, 2.5, 2.5), armPivot, Color3.fromRGB(60, 48, 48), Enum.Material.Basalt, { meshType = Enum.MeshType.Sphere })
			local vent = part(armRig, "LavaVent", Vector3.new(1.0, 1.0, 1.0), armPivot * CFrame.new(0, 1.45, 0), Color3.fromRGB(255, 114, 34), nil, { neon = true })
			addParticleFx(vent, Color3.fromRGB(255, 128, 42), 12, 1.15)
			part(armRig, "ForearmRock", Vector3.new(2.15, 4.2, 2.2), armPivot * CFrame.new(side * 0.25, -2.5, -0.25), Color3.fromRGB(48, 42, 44), Enum.Material.Basalt, { meshType = Enum.MeshType.Head })
			part(armRig, "FistGlow", Vector3.new(2.22, 0.45, 2.26), armPivot * CFrame.new(side * 0.25, -3.9, -0.25), Color3.fromRGB(255, 108, 28), nil, { neon = true })
		end

		local orbitRig, _ = makeSubRig(model, "RigOrbits", torsoPivot)
		for i = 1, 5 do
			local ang = (i - 1) * (math.pi * 2 / 5)
			part(orbitRig, "OrbitStone_" .. tostring(i), Vector3.new(0.85, 1.05, 0.85), torsoPivot * CFrame.new(math.cos(ang) * 4.8, math.sin(i * 1.3) * 1.4, math.sin(ang) * 4.8) * CFrame.Angles(i, ang, 0), Color3.fromRGB(62, 46, 44), Enum.Material.Basalt, { meshType = Enum.MeshType.Sphere })
		end

		model.PrimaryPart = body
	elseif enemyId == "rift_commander" then
		-- Mal'Kazar, Harbinger of Ruin (~10 studs tall Dread Demon General)
		local groundCf = CFrame.new(position.X, position.Y - 4.0, position.Z)
		local body, _ = buildSculptedHumanoid(model, groundCf, {
			scale = 1.75,
			skin = Color3.fromRGB(42, 32, 36),
			tunic = Color3.fromRGB(38, 38, 44),
			tunicTrim = Color3.fromRGB(168, 44, 48),
			armor = Color3.fromRGB(68, 64, 74),
			metal = Color3.fromRGB(108, 104, 114),
			pants = Color3.fromRGB(34, 34, 40),
			boots = Color3.fromRGB(54, 46, 52),
			hair = Color3.fromRGB(28, 22, 26),
			eyeIris = Color3.fromRGB(255, 52, 42),
			glowEyes = true,
			capeColor = Color3.fromRGB(116, 28, 30),
			staffColor = Color3.fromRGB(52, 40, 36),
			staffMetal = Color3.fromRGB(92, 86, 94),
			staffCrystal = Color3.fromRGB(255, 48, 56),
			spikes = Color3.fromRGB(82, 76, 86),
			horns = { color = Color3.fromRGB(48, 32, 36), glowTip = Color3.fromRGB(196, 44, 48) },
			chestRuneGlow = Color3.fromRGB(255, 56, 52),
		}, "boss")
		model.PrimaryPart = body
	elseif enemyId == "training_dummy" then
		local groundCf = CFrame.new(position.X, position.Y - 2.25, position.Z)
		part(model, "Base", Vector3.new(3.2, 0.4, 3.2), groundCf * CFrame.new(0, 0.2, 0), Color3.fromRGB(92, 66, 44), Enum.Material.Wood)
		part(model, "Post", Vector3.new(0.6, 4.6, 0.6), groundCf * CFrame.new(0, 2.3, 0), Color3.fromRGB(84, 58, 38), Enum.Material.Wood, { meshType = Enum.MeshType.Cylinder })
		local body = part(model, "Body", Vector3.new(2.05, 2.45, 1.55), groundCf * CFrame.new(0, 2.8, 0), Color3.fromRGB(186, 152, 98), Enum.Material.Fabric, { collide = true, meshType = Enum.MeshType.Head })
		part(model, "TargetRing", Vector3.new(1.1, 1.1, 1.62), groundCf * CFrame.new(0, 2.85, -0.05), Color3.fromRGB(168, 58, 52), Enum.Material.Fabric, { meshType = Enum.MeshType.Sphere })
		part(model, "CrossArms", Vector3.new(3.8, 0.5, 0.5), groundCf * CFrame.new(0, 3.5, 0), Color3.fromRGB(108, 76, 48), Enum.Material.Wood)
		part(model, "Head", Vector3.new(1.25, 1.25, 1.25), groundCf * CFrame.new(0, 4.55, 0), Color3.fromRGB(196, 162, 108), Enum.Material.Fabric, { meshType = Enum.MeshType.Sphere })
		model.PrimaryPart = body
	else
		local body = part(model, "Body", Vector3.new(3, 3, 3), baseCf, Color3.fromRGB(235, 96, 36), nil, { collide = true })
		model.PrimaryPart = body
	end

	return model
end

return CharacterModelBuilder
