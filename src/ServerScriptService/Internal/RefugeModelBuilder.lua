--!strict

--[[
	Detailed modular 3D builders for The Refuge (Stage B visual upgrade).
	Matches the user's architectural blueprints:
	  - Building-03: Fortified Main Gate Complex (Archway, Timber Doors, Watchtowers, Ward Crystals, Palisade walls)
	  - Building-01: Awakening House (exterior + interior cots, healing crystal, apothecary shelf, worktable, hearth)
	  - Building-02: Arcane Archive (2-story exterior + interior bookshelves, lectern, desks, arcane orb crystal)
	  - Building-04: Ruined Tower + Ancient Magic Sigil
	Supports Studio override: any BuildingDef.id or named model placed in Studio replaces the generated one.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Refuge = require(ReplicatedStorage.Shared.Config.Refuge)
local BakedBuildingColliders = require(script.Parent.BakedBuildingColliders)

type BuildingDef = Refuge.BuildingDef

local RefugeModelBuilder = {}

local PALETTE = {
	stone = Color3.fromRGB(108, 112, 118),
	stoneDark = Color3.fromRGB(74, 78, 84),
	stoneTrim = Color3.fromRGB(136, 138, 142),
	wood = Color3.fromRGB(98, 68, 44),
	woodDark = Color3.fromRGB(64, 44, 30),
	woodLight = Color3.fromRGB(132, 94, 62),
	plaster = Color3.fromRGB(204, 192, 166),
	roof = Color3.fromRGB(54, 62, 74),
	iron = Color3.fromRGB(56, 60, 68),
	crystal = Color3.fromRGB(78, 152, 212),
	crystalCore = Color3.fromRGB(132, 192, 236),
	lanternWarm = Color3.fromRGB(255, 196, 108),
	emberFire = Color3.fromRGB(255, 134, 48),
	sigilViolet = Color3.fromRGB(154, 102, 245),
	banner = Color3.fromRGB(40, 56, 84),
	bannerGold = Color3.fromRGB(212, 174, 88),
	cloth = Color3.fromRGB(168, 152, 128),
	blanket = Color3.fromRGB(76, 98, 132),
	soot = Color3.fromRGB(32, 30, 34),
}

local function makePart(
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
	p.Parent = parent
	return p
end

local function addLight(parent: Instance, color: Color3, range: number, brightness: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
end

local function addFireFx(parent: Instance, color: Color3, sizeNumber: number)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "FireSparks"
	emitter.Color = ColorSequence.new(color, Color3.fromRGB(255, 224, 140))
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, sizeNumber),
		NumberSequenceKeypoint.new(1, 0.1),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(0.6, 1.2)
	emitter.Speed = NumberRange.new(2, 5)
	emitter.Rate = 12
	emitter.LightEmission = 0.8
	emitter.Parent = parent
end

local function normalizeAssetKey(name: string): string
	local s = string.lower(name)
	s = string.gsub(s, "%.glb$", "")
	s = string.gsub(s, "%.fbx$", "")
	s = string.gsub(s, "_node$", "")
	s = string.gsub(s, "[%s_%-%.]+", "")
	return s
end

local function collectBuildingContainers(): { Instance }
	local containers: { Instance } = {}
	local seen: { [Instance]: boolean } = {}
	local function push(inst: Instance?)
		if inst and not seen[inst] then
			seen[inst] = true
			table.insert(containers, inst)
		end
	end

	local assets = ReplicatedStorage:FindFirstChild("Assets")
	if not assets then
		return containers
	end
	local models = assets:FindFirstChild("Models")
	if models then
		for _, child in models:GetChildren() do
			if child.Name == "Buildings" or string.find(string.lower(child.Name), "building", 1, true) then
				push(child)
			end
		end
	end
	for _, child in assets:GetChildren() do
		if child.Name == "Buildings" or string.find(string.lower(child.Name), "building", 1, true) then
			push(child)
		end
	end
	push(models)
	push(assets)
	return containers
end

local loggedBuildingsInventory = false

local function logBuildingsInventoryOnce()
	if loggedBuildingsInventory then
		return
	end
	loggedBuildingsInventory = true
	local containers = collectBuildingContainers()
	local names: { string } = {}
	local seenRoots: { [Instance]: boolean } = {}
	for _, c in containers do
		if c.Name == "Buildings" or c.Name == "Models" or c.Name == "Assets" then
			for _, child in c:GetChildren() do
				if not seenRoots[child] and not child:IsA("Folder") then
					seenRoots[child] = true
					local subNames: { string } = {}
					if child:IsA("Model") then
						for _, sub in child:GetChildren() do
							if #subNames < 8 then
								table.insert(subNames, sub.Name)
							end
						end
					end
					if #subNames > 0 then
						table.insert(names, string.format("%s.%s (%s -> [%s])", c.Name, child.Name, child.ClassName, table.concat(subNames, ", ")))
					else
						table.insert(names, string.format("%s.%s (%s)", c.Name, child.Name, child.ClassName))
					end
				end
			end
		end
	end
	print(string.format("[RefugeModelBuilder] Imported building templates (%d): %s", #names, if #names > 0 then table.concat(names, "; ") else "<none>"))
end

local function isWrapperSceneModel(inst: Instance?): boolean
	if not inst or not inst:IsA("Model") then
		return false
	end
	local lower = string.lower(inst.Name)
	return lower == "scene" or string.sub(lower, 1, 5) == "scene"
end

local function buildingGroupTag(name: string): string?
	local lower = string.lower(name)
	local bNum = string.match(lower, "^building(%d+)")
	if bNum == "03" then
		local sub = string.match(lower, "^building03_([a-e])")
		return if sub then "b03_" .. sub else "b03"
	elseif bNum then
		return "b" .. bNum
	end
	if string.find(lower, "awakening", 1, true) then
		return "b01"
	elseif string.find(lower, "archive", 1, true) then
		return "b02"
	elseif string.find(lower, "ruinedtower", 1, true) then
		return "b04"
	end
	return nil
end

local function resolveImportedRoot(match: Instance, container: Instance): Instance
	-- Roblox Studio Import 3D names the root of every .glb "Scene" and puts child MeshParts inside it
	-- (e.g. Scene -> { Building01_Shell, Building01_Roof, Building01_Door }).
	local sceneRoot: Model? = nil
	local cur: Instance? = match.Parent
	while cur and cur ~= container do
		if isWrapperSceneModel(cur) and cur:IsA("Model") then
			sceneRoot = cur
		end
		cur = cur.Parent
	end
	if not sceneRoot then
		return match
	end

	-- If multiple buildings were dropped inside one Scene Model, extract only the children belonging to the matched building
	local matchTag = buildingGroupTag(match.Name)
	if matchTag then
		local otherTagsExist = false
		for _, child in sceneRoot:GetChildren() do
			local childTag = buildingGroupTag(child.Name)
			if childTag and childTag ~= matchTag then
				otherTagsExist = true
				break
			end
		end
		if otherTagsExist then
			local extracted = Instance.new("Model")
			extracted.Name = match.Name .. "_Group"
			for _, child in sceneRoot:GetChildren() do
				local childTag = buildingGroupTag(child.Name)
				if childTag == matchTag or child == match then
					child:Clone().Parent = extracted
				end
			end
			return extracted
		end
	end
	return sceneRoot
end

local function findBuildingAsset(aliases: { string }): Instance?
	logBuildingsInventoryOnce()
	local containers = collectBuildingContainers()
	if #containers == 0 then
		return nil
	end

	-- Pass 1: exact name match (inside Buildings folders first)
	for _, container in containers do
		for _, alias in aliases do
			local exact = container:FindFirstChild(alias, true)
			if exact and (exact:IsA("Model") or exact:IsA("BasePart")) then
				return resolveImportedRoot(exact, container)
			end
		end
	end

	-- Pass 2: case-insensitive / extension-insensitive normalized name match inside Buildings folders
	local wanted: { [string]: boolean } = {}
	for _, alias in aliases do
		wanted[normalizeAssetKey(alias)] = true
	end
	for _, container in containers do
		for _, desc in container:GetDescendants() do
			if desc:IsA("Model") or desc:IsA("BasePart") then
				local key = normalizeAssetKey(desc.Name)
				if wanted[key] then
					return resolveImportedRoot(desc, container)
				end
			end
		end
	end
	return nil
end

local function swingDoorOpen(doorPart: BasePart, swingDegrees: number, hingeSignX: number)
	local hinge = doorPart.CFrame * CFrame.new(hingeSignX * doorPart.Size.X * 0.48, 0, 0)
	local offsetFromHinge = hinge:ToObjectSpace(doorPart.CFrame)
	doorPart.CFrame = hinge * CFrame.Angles(0, math.rad(swingDegrees), 0) * offsetFromHinge
	doorPart.CanCollide = false
end

local PALETTE_LIGHT_BLUE = Color3.fromRGB(108, 176, 230)
local detectedImportFlipYaw: number = 0

local function makeGlassy(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	transparency: number?,
	options: { shape: Enum.PartType?, collide: boolean? }?
): Part
	local p = makePart(parent, name, size, cframe, color, Enum.Material.Glass, {
		shape = if options then options.shape else nil,
		transparency = transparency or 0.16,
		collide = if options then options.collide else false,
	})
	p.Reflectance = 0.22
	return p
end

type HollowDoorwaySpec = {
	kind: "house" | "archway" | "ruined_tower" | "watchtower",
	bakeKey: string?,
	roofBakeKey: string?,
	wallHeight: number?,
	doorWidth: number,
	doorHeight: number,
	insetLeftFrac: number?,
	insetRightFrac: number?,
	insetBackFrac: number?,
	insetFrontStuds: number?,
	centerOffsetX: number?,
}

local function hasNameInHierarchy(inst: Instance, stopAt: Instance, substr: string): boolean
	local cur: Instance? = inst
	while cur and cur ~= stopAt do
		local lname = string.lower(cur.Name)
		if lname == "autodoorwaycolliders" then
			return false
		end
		if string.find(lname, substr, 1, true) then
			return true
		end
		cur = cur.Parent
	end
	return false
end

local function addInvisibleCollider(parent: Instance, name: string, size: Vector3, cf: CFrame)
	if size.X <= 0.1 or size.Y <= 0.1 or size.Z <= 0.1 then
		return
	end
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide = true
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Parent = parent
end

local function computeDoorYawAdjustment(clone: Model, bbCenter: Vector3): (number, number)
	local sumX, sumZ, count = 0, 0, 0
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") and hasNameInHierarchy(d, clone, "door") then
			sumX += d.Position.X - bbCenter.X
			sumZ += d.Position.Z - bbCenter.Z
			count += 1
		end
	end
	if count == 0 then
		return 0, 0
	end
	local avgX, avgZ = sumX / count, sumZ / count
	if math.abs(avgZ) >= math.abs(avgX) then
		if avgZ < 0 then
			detectedImportFlipYaw = 180
			return 180, 180
		end
		return 0, 0
	elseif avgX > 0 then
		detectedImportFlipYaw = 90
		return -90, -90
	else
		detectedImportFlipYaw = -90
		return 90, 90
	end
end

local function computeShellExtents(clone: Model, baseCf: CFrame, fallbackSize: Vector3): (number, number, number, number)
	local minX, maxX = math.huge, -math.huge
	local minZ, maxZ = math.huge, -math.huge
	local found = false
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") then
			local isRoofOrDoor = hasNameInHierarchy(d, clone, "roof") or hasNameInHierarchy(d, clone, "door")
			if not isRoofOrDoor then
				local relCf = baseCf:ToObjectSpace(d.CFrame)
				local hs = d.Size * 0.5
				local hx = math.abs(relCf.XVector.X) * hs.X + math.abs(relCf.YVector.X) * hs.Y + math.abs(relCf.ZVector.X) * hs.Z
				local hz = math.abs(relCf.XVector.Z) * hs.X + math.abs(relCf.YVector.Z) * hs.Y + math.abs(relCf.ZVector.Z) * hs.Z
				minX = math.min(minX, relCf.Position.X - hx)
				maxX = math.max(maxX, relCf.Position.X + hx)
				minZ = math.min(minZ, relCf.Position.Z - hz)
				maxZ = math.max(maxZ, relCf.Position.Z + hz)
				found = true
			end
		end
	end
	if found and (maxX - minX) > 6 and (maxZ - minZ) > 6 then
		return minX, maxX, minZ, maxZ
	end
	local hw, hd = math.max(6, fallbackSize.X * 0.44), math.max(6, fallbackSize.Z * 0.44)
	return -hw, hw, -hd, hd
end

local function findPlacedDoorMetrics(clone: Model, baseCf: CFrame): (number?, number?, number?)
	local minX, maxX, sumZ, count = math.huge, -math.huge, 0, 0
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") and hasNameInHierarchy(d, clone, "door") then
			local relCf = baseCf:ToObjectSpace(d.CFrame)
			local hs = d.Size * 0.5
			local halfW = math.abs(relCf.XVector.X) * hs.X + math.abs(relCf.YVector.X) * hs.Y + math.abs(relCf.ZVector.X) * hs.Z
			minX = math.min(minX, relCf.Position.X - halfW)
			maxX = math.max(maxX, relCf.Position.X + halfW)
			sumZ += relCf.Position.Z
			count += 1
		end
	end
	if count == 0 then
		return nil, nil, nil
	end
	return (minX + maxX) * 0.5, sumZ / count, math.max(4, maxX - minX)
end

local function computeFilteredBounds3D(clone: Model, baseCf: CFrame, includeRoofOnly: boolean): (Vector3?, Vector3?)
	local minX, minY, minZ = math.huge, math.huge, math.huge
	local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge
	local found = false
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") then
			local isCol = hasNameInHierarchy(d, clone, "autodoorwaycolliders")
			local isRoof = hasNameInHierarchy(d, clone, "roof")
			local isDoorOrSigil = hasNameInHierarchy(d, clone, "door") or hasNameInHierarchy(d, clone, "sigil")
			local keep = if includeRoofOnly then (not isCol and isRoof) else (not isCol and not isRoof and not isDoorOrSigil)
			if keep then
				local relCf = baseCf:ToObjectSpace(d.CFrame)
				local hs = d.Size * 0.5
				local hx = math.abs(relCf.XVector.X) * hs.X + math.abs(relCf.YVector.X) * hs.Y + math.abs(relCf.ZVector.X) * hs.Z
				local hy = math.abs(relCf.XVector.Y) * hs.X + math.abs(relCf.YVector.Y) * hs.Y + math.abs(relCf.ZVector.Y) * hs.Z
				local hz = math.abs(relCf.XVector.Z) * hs.X + math.abs(relCf.YVector.Z) * hs.Y + math.abs(relCf.ZVector.Z) * hs.Z
				minX = math.min(minX, relCf.Position.X - hx)
				maxX = math.max(maxX, relCf.Position.X + hx)
				minY = math.min(minY, relCf.Position.Y - hy)
				maxY = math.max(maxY, relCf.Position.Y + hy)
				minZ = math.min(minZ, relCf.Position.Z - hz)
				maxZ = math.max(maxZ, relCf.Position.Z + hz)
				found = true
			end
		end
	end
	if found and (maxX - minX) > 1 and (maxY - minY) > 1 and (maxZ - minZ) > 1 then
		return Vector3.new(minX, minY, minZ), Vector3.new(maxX, maxY, maxZ)
	end
	return nil, nil
end

local function emitBakedBoxes(colFolder: Folder, prefix: string, bakedBoxes: { { number } }, baseCf: CFrame, sMin: Vector3, sMax: Vector3)
	local sSize = sMax - sMin
	for idx, box in bakedBoxes do
		local bx0 = sMin.X + box[1] * sSize.X
		local by0 = sMin.Y + box[2] * sSize.Y
		local bz0 = sMin.Z + box[3] * sSize.Z
		local bx1 = sMin.X + box[4] * sSize.X
		local by1 = sMin.Y + box[5] * sSize.Y
		local bz1 = sMin.Z + box[6] * sSize.Z
		local bSize = Vector3.new(bx1 - bx0, by1 - by0, bz1 - bz0)
		local bCf = baseCf * CFrame.new((bx0 + bx1) * 0.5, (by0 + by1) * 0.5, (bz0 + bz1) * 0.5)
		addInvisibleCollider(colFolder, prefix .. tostring(idx), bSize, bCf)
	end
end

local function addHollowDoorwayColliders(clone: Model, bottomPos: Vector3, meshYawDegrees: number, colliderYawDegrees: number, bbSize: Vector3, spec: HollowDoorwaySpec)
	local colFolder = Instance.new("Folder")
	colFolder.Name = "AutoDoorwayColliders"
	colFolder.Parent = clone

	local baseCf = CFrame.new(bottomPos) * CFrame.Angles(0, math.rad(colliderYawDegrees), 0)

	if spec.bakeKey then
		local bakedBoxes = BakedBuildingColliders[spec.bakeKey]
		if bakedBoxes and #bakedBoxes > 0 then
			local sMin, sMax = computeFilteredBounds3D(clone, baseCf, false)
			if not sMin or not sMax then
				sMin = Vector3.new(-bbSize.X * 0.5, 0, -bbSize.Z * 0.5)
				sMax = Vector3.new(bbSize.X * 0.5, bbSize.Y, bbSize.Z * 0.5)
			end
			emitBakedBoxes(colFolder, "BakedCol_", bakedBoxes, baseCf, sMin :: Vector3, sMax :: Vector3)
			local roofCount = 0
			if spec.roofBakeKey then
				local roofBoxes = BakedBuildingColliders[spec.roofBakeKey]
				if roofBoxes and #roofBoxes > 0 then
					local rMin, rMax = computeFilteredBounds3D(clone, baseCf, true)
					if rMin and rMax then
						emitBakedBoxes(colFolder, "BakedRoof_", roofBoxes, baseCf, rMin, rMax)
						roofCount = #roofBoxes
					end
				end
			end
			local sSize = (sMax :: Vector3) - (sMin :: Vector3)
			print(string.format("[RefugeModelBuilder] Baked colliders '%s' (%d+%d boxes) shell=(%.1f, %.1f, %.1f) meshYaw=%d colYaw=%d", spec.bakeKey, #bakedBoxes, roofCount, sSize.X, sSize.Y, sSize.Z, meshYawDegrees, colliderYawDegrees))
			return
		end
	end

	local w, d = bbSize.X, bbSize.Z
	local doorH = spec.doorHeight

	if spec.kind == "archway" then
		local openW = math.max(20.0, w * 0.48)
		local pillarW = math.max(2, (w - openW) * 0.5)
		local pillarD = math.min(7.2, math.max(4, d * 0.68))
		local totalH = bbSize.Y
		for _, side in { -1, 1 } do
			addInvisibleCollider(colFolder, "ArchCol_Pillar_" .. tostring(side), Vector3.new(pillarW, doorH, pillarD), baseCf * CFrame.new(side * (openW * 0.5 + pillarW * 0.5), doorH * 0.5, 0))
		end
		if totalH > doorH + 1 then
			addInvisibleCollider(colFolder, "ArchCol_Lintel", Vector3.new(w * 0.94, totalH - doorH, pillarD), baseCf * CFrame.new(0, doorH + (totalH - doorH) * 0.5, 0))
		end
		return
	elseif spec.kind == "watchtower" then
		addInvisibleCollider(colFolder, "WatchtowerCol_Shaft", Vector3.new(w * 0.90, bbSize.Y, d * 0.90), baseCf * CFrame.new(0, bbSize.Y * 0.5, 0))
		return
	elseif spec.kind == "ruined_tower" then
		local radius = math.min(w, d) * 0.42
		local cx = spec.centerOffsetX or 0
		local wallH = 20
		local segW = radius * 0.48
		for i = 2, 10 do
			local ang = (i / 12) * math.pi * 2
			local lx = math.sin(ang) * radius
			local lz = math.cos(ang) * radius
			local segCf = baseCf * CFrame.lookAt(Vector3.new(cx + lx, wallH * 0.5, lz), Vector3.new(cx, wallH * 0.5, 0))
			addInvisibleCollider(colFolder, "TowerCol_Seg_" .. tostring(i), Vector3.new(segW, wallH, 2.2), segCf)
		end
		-- Flanking door jambs aligned seamlessly along the 32-deg arc so corners join seg 2 / seg 10 with no gap
		for _, side in { -1, 1 } do
			local jAng = math.rad(side * 32)
			local lx = math.sin(jAng) * radius
			local lz = math.cos(jAng) * radius
			local jCf = baseCf * CFrame.lookAt(Vector3.new(cx + lx, wallH * 0.5, lz), Vector3.new(cx, wallH * 0.5, 0))
			addInvisibleCollider(colFolder, "TowerCol_Jamb_" .. tostring(side), Vector3.new(7.4, wallH, 2.2), jCf)
		end
		return
	end

	-- "house": place tight colliders just inside real exterior wall planes so nothing protrudes past porches/trim
	local minX, maxX, minZ, maxZ = computeShellExtents(clone, baseCf, bbSize)
	local doorCx, doorZ, measuredDoorW = findPlacedDoorMetrics(clone, baseCf)
	local rawW = maxX - minX
	local rawFrontZ = doorZ or (maxZ - 0.5)
	local rawD = rawFrontZ - minZ

	local t = 2.0
	local leftWallX = minX + rawW * (spec.insetLeftFrac or 0.04) + t * 0.5
	local rightWallX = maxX - rawW * (spec.insetRightFrac or 0.04) - t * 0.5
	local northWallZ = minZ + rawD * (spec.insetBackFrac or 0.04) + t * 0.5
	local frontWallZ = rawFrontZ - (spec.insetFrontStuds or 0.4) - t * 0.35

	local shellW = math.max(8, rightWallX - leftWallX)
	local shellD = math.max(8, frontWallZ - northWallZ)
	local centerX = (leftWallX + rightWallX) * 0.5
	local centerZ = (northWallZ + frontWallZ) * 0.5
	local openCx = math.clamp(doorCx or centerX, leftWallX + 5, rightWallX - 5)
	local doorW = math.clamp(if measuredDoorW then measuredDoorW + 1.4 else spec.doorWidth, spec.doorWidth, shellW * 0.48)
	local wallH = math.min(spec.wallHeight or (bbSize.Y * 0.55), bbSize.Y)

	addInvisibleCollider(colFolder, "HouseCol_Roof", Vector3.new(shellW, 1.4, shellD), baseCf * CFrame.new(centerX, wallH + 0.7, centerZ))
	addInvisibleCollider(colFolder, "HouseCol_North", Vector3.new(shellW + t, wallH, t), baseCf * CFrame.new(centerX, wallH * 0.5, northWallZ))
	addInvisibleCollider(colFolder, "HouseCol_West", Vector3.new(t, wallH, shellD + t), baseCf * CFrame.new(leftWallX, wallH * 0.5, centerZ))
	addInvisibleCollider(colFolder, "HouseCol_East", Vector3.new(t, wallH, shellD + t), baseCf * CFrame.new(rightWallX, wallH * 0.5, centerZ))

	local gapLeft = openCx - doorW * 0.5
	local gapRight = openCx + doorW * 0.5
	local leftW = gapLeft - (leftWallX - t * 0.5)
	if leftW > 0.5 then
		addInvisibleCollider(colFolder, "HouseCol_South_L", Vector3.new(leftW, wallH, t), baseCf * CFrame.new((leftWallX - t * 0.5 + gapLeft) * 0.5, wallH * 0.5, frontWallZ))
	end
	local rightW = (rightWallX + t * 0.5) - gapRight
	if rightW > 0.5 then
		addInvisibleCollider(colFolder, "HouseCol_South_R", Vector3.new(rightW, wallH, t), baseCf * CFrame.new((gapRight + rightWallX + t * 0.5) * 0.5, wallH * 0.5, frontWallZ))
	end
	if wallH > doorH + 0.5 then
		addInvisibleCollider(colFolder, "HouseCol_Header", Vector3.new(doorW, wallH - doorH, t), baseCf * CFrame.new(openCx, doorH + (wallH - doorH) * 0.5, frontWallZ))
	end
end

local function cloneAndNormalizeBuilding(
	template: Instance,
	targetBottomPos: Vector3,
	yawDegrees: number,
	expectedHeightY: number,
	options: {
		openDoors: boolean?,
		disableCollide: boolean?,
		nonCollideDoorsOnly: boolean?,
		scaleMultiplier: number?,
		hollowDoorway: HollowDoorwaySpec?,
		faceDoorSouth: boolean?,
	}?
): Model
	local clone: Model
	if template:IsA("Model") then
		clone = template:Clone()
	else
		clone = Instance.new("Model")
		clone.Name = template.Name
		local p = template:Clone()
		p.Parent = clone
	end

	-- Clear PrimaryPart so WorldPivot always governs bottom-center placement cleanly
	clone.PrimaryPart = nil

	local totalLights = 0
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			local lname = string.lower(d.Name)
			local isFire = string.find(lname, "fire", 1, true) ~= nil or string.find(lname, "flame", 1, true) ~= nil or string.find(lname, "brazier", 1, true) ~= nil
			-- Tone down glaring Roblox Neon blooms on imported Emissive/Crystal meshes into crisp Glass
			if d.Material == Enum.Material.Neon and not isFire then
				d.Material = Enum.Material.Glass
				d.Reflectance = 0.2
				if d.Color.B > 0.75 and d.Color.R < 0.5 then
					d.Color = PALETTE.crystal
				end
			end

			local isFxOnly = string.find(lname, "glow", 1, true) ~= nil
				or string.find(lname, "emissive", 1, true) ~= nil
				or string.find(lname, "crystal", 1, true) ~= nil
				or string.find(lname, "sigil", 1, true) ~= nil
				or string.find(lname, "rug", 1, true) ~= nil
				or string.find(lname, "flame", 1, true) ~= nil
			local isDoor = string.find(lname, "door", 1, true) ~= nil
			if options and options.disableCollide then
				d.CanCollide = false
			elseif isDoor and (options == nil or options.nonCollideDoorsOnly ~= false) then
				d.CanCollide = false
			else
				d.CanCollide = not isFxOnly
			end

			if totalLights < 2 and (string.find(lname, "emissive", 1, true) or string.find(lname, "crystal", 1, true) or string.find(lname, "runeglow", 1, true) or string.find(lname, "orb", 1, true) or string.find(lname, "sigil", 1, true)) then
				if not d:FindFirstChildOfClass("PointLight") then
					totalLights += 1
					local lCol = if string.find(lname, "rune", 1, true) or string.find(lname, "sigil", 1, true)
						then PALETTE.sigilViolet
						elseif string.find(lname, "b01_emissive", 1, true) or string.find(lname, "b02_emissive", 1, true) then PALETTE.lanternWarm
						else PALETTE_LIGHT_BLUE
					addLight(d, lCol, 18, 0.55)
				end
			end
		end
	end

	local _, bbSize = clone:GetBoundingBox()
	if bbSize.Y > 0.05 and expectedHeightY > 0.1 then
		local ratio = bbSize.Y / expectedHeightY
		if ratio < 0.55 or ratio > 1.65 then
			clone:ScaleTo(clone:GetScale() * (expectedHeightY / bbSize.Y))
		end
	end
	if options and options.scaleMultiplier and math.abs(options.scaleMultiplier - 1) > 0.02 then
		clone:ScaleTo(clone:GetScale() * options.scaleMultiplier)
	end

	local bbCf, finalSize = clone:GetBoundingBox()
	local effectiveYaw = yawDegrees
	local modelImportFlip = detectedImportFlipYaw
	if options and options.faceDoorSouth then
		local adjYaw, flipYaw = computeDoorYawAdjustment(clone, bbCf.Position)
		effectiveYaw += adjYaw
		modelImportFlip = flipYaw
	end

	-- Always replace V-HACD/Box mesh collision on hollow shells/archways/towers with exact doorway colliders
	local needsDoorwayColliders = (options ~= nil and options.hollowDoorway ~= nil)
	if needsDoorwayColliders then
		for _, d in clone:GetDescendants() do
			if d:IsA("BasePart") then
				d.CanCollide = false
			end
		end
	end

	-- Recompute bottom-center WorldPivot after scaling and seat cleanly on targetBottomPos
	clone.WorldPivot = CFrame.new(bbCf.Position.X, bbCf.Position.Y - finalSize.Y * 0.5, bbCf.Position.Z)
	clone:PivotTo(CFrame.new(targetBottomPos) * CFrame.Angles(0, math.rad(effectiveYaw), 0))

	if needsDoorwayColliders and options and options.hollowDoorway then
		local _, postSize = clone:GetBoundingBox()
		local colliderYaw = effectiveYaw - modelImportFlip
		addHollowDoorwayColliders(clone, targetBottomPos, effectiveYaw, colliderYaw, postSize, options.hollowDoorway)
	end

	if options and options.openDoors then
		local colFolder = clone:FindFirstChild("AutoDoorwayColliders")
		for _, d in clone:GetDescendants() do
			if d:IsA("BasePart") and (colFolder == nil or not d:IsDescendantOf(colFolder)) then
				if hasNameInHierarchy(d, clone, "doorright") then
					swingDoorOpen(d, 78, 1)
				elseif hasNameInHierarchy(d, clone, "doorleft") or hasNameInHierarchy(d, clone, "door") then
					swingDoorOpen(d, -78, -1)
				end
			end
		end
	end

	return clone
end

function RefugeModelBuilder.TryPlaceImportedBuilding(
	parentModel: Model,
	aliases: { string },
	targetBottomPos: Vector3,
	yawDegrees: number,
	expectedHeightY: number,
	options: {
		openDoors: boolean?,
		disableCollide: boolean?,
		nonCollideDoorsOnly: boolean?,
		scaleMultiplier: number?,
		hollowDoorway: HollowDoorwaySpec?,
		faceDoorSouth: boolean?,
	}?
): Model?
	local template = findBuildingAsset(aliases)
	if not template then
		return nil
	end
	local placed = cloneAndNormalizeBuilding(template, targetBottomPos, yawDegrees, expectedHeightY, options)
	placed.Parent = parentModel
	if template.Parent == nil then
		template:Destroy()
	end
	return placed
end

local function placeOptionalProp(parentModel: Model, aliases: { string }, pos: Vector3, yawDeg: number, expectedHeight: number)
	RefugeModelBuilder.TryPlaceImportedBuilding(parentModel, aliases, pos, yawDeg, expectedHeight)
end

local function worldPos(localPos: Vector3): Vector3
	return Refuge.origin + localPos
end

-- Modular Building-03 Sub-unit: Arcane Ward Crystal on Stone Pedestal
function RefugeModelBuilder.BuildWardCrystal(model: Model, baseCenter: Vector3, scaleFactor: number?)
	local s = scaleFactor or 1
	if RefugeModelBuilder.TryPlaceImportedBuilding(model, { "Building03_D_WardCrystal", "WardCrystal" }, baseCenter, 0, 10.4 * s) then
		local lAnchor = Instance.new("Part")
		lAnchor.Name = "WardCrystalLightAnchor"
		lAnchor.Size = Vector3.new(0.5, 0.5, 0.5)
		lAnchor.Position = baseCenter + Vector3.new(0, 7 * s, 0)
		lAnchor.Anchored = true
		lAnchor.CanCollide = false
		lAnchor.Transparency = 1
		lAnchor.Parent = model
		addLight(lAnchor, PALETTE.crystal, 28 * s, 1.5)
		return
	end
	-- If pedestal was imported inside a combined Scene (with Building03_D_Crystal) or separately, scale accurately
	local placedPed = RefugeModelBuilder.TryPlaceImportedBuilding(model, { "Building03_D_Pedestal" }, baseCenter, 0, 4.64 * s)
	if placedPed then
		local _, pedSize = placedPed:GetBoundingBox()
		if placedPed:FindFirstChild("Building03_D_Crystal", true) or placedPed:FindFirstChild("Crystal", true) then
			if pedSize.Y > 0.1 then
				placedPed:ScaleTo(placedPed:GetScale() * ((10.4 * s) / pedSize.Y))
				local bbCf, newSize = placedPed:GetBoundingBox()
				placedPed.WorldPivot = CFrame.new(bbCf.Position.X, bbCf.Position.Y - newSize.Y * 0.5, bbCf.Position.Z)
				placedPed:PivotTo(CFrame.new(baseCenter))
			end
		else
			RefugeModelBuilder.TryPlaceImportedBuilding(model, { "Building03_D_Crystal" }, baseCenter + Vector3.new(0, pedSize.Y - 0.15 * s, 0), 0, 6.0 * s)
		end
		local lAnchor = Instance.new("Part")
		lAnchor.Name = "WardCrystalLightAnchor"
		lAnchor.Size = Vector3.new(0.5, 0.5, 0.5)
		lAnchor.Position = baseCenter + Vector3.new(0, 7 * s, 0)
		lAnchor.Anchored = true
		lAnchor.CanCollide = false
		lAnchor.Transparency = 1
		lAnchor.Parent = model
		addLight(lAnchor, PALETTE.crystal, 28 * s, 1.5)
		return
	end
	-- Octagonal stepped stone pedestal
	makePart(model, "PedestalBase", Vector3.new(6.2 * s, 1.4 * s, 6.2 * s), CFrame.new(baseCenter + Vector3.new(0, 0.7 * s, 0)), PALETTE.stoneDark, Enum.Material.Slate)
	makePart(model, "PedestalCore", Vector3.new(4.8 * s, 2.4 * s, 4.8 * s), CFrame.new(baseCenter + Vector3.new(0, 2.6 * s, 0)), PALETTE.stone, Enum.Material.Cobblestone)
	makePart(model, "PedestalCap", Vector3.new(5.4 * s, 0.7 * s, 5.4 * s), CFrame.new(baseCenter + Vector3.new(0, 4.15 * s, 0)), PALETTE.stoneTrim, Enum.Material.Slate)
	-- Soft crystalline rune ring & crystal cluster (Glass instead of blinding Neon)
	makeGlassy(model, "RuneRing", Vector3.new(0.25 * s, 4.6 * s, 4.6 * s), CFrame.new(baseCenter + Vector3.new(0, 4.55 * s, 0)) * CFrame.Angles(0, 0, math.pi / 2), PALETTE.crystal, 0.14, { shape = Enum.PartType.Cylinder })
	local mainCrystal = makeGlassy(model, "CrystalMain", Vector3.new(2.2 * s, 5.6 * s, 2.2 * s), CFrame.new(baseCenter + Vector3.new(0, 7.6 * s, 0)) * CFrame.Angles(0, math.pi / 4, 0), PALETTE.crystal, 0.18)
	makeGlassy(model, "CrystalTip", Vector3.new(1.3 * s, 1.8 * s, 1.3 * s), CFrame.new(baseCenter + Vector3.new(0, 10.6 * s, 0)) * CFrame.Angles(math.rad(45), math.pi / 4, math.rad(45)), PALETTE.crystalCore, 0.15)
	makeGlassy(model, "CrystalSideA", Vector3.new(1.1 * s, 3.2 * s, 1.1 * s), CFrame.new(baseCenter + Vector3.new(-1.1 * s, 6.3 * s, 0.4 * s)) * CFrame.Angles(0.15, 0, 0.3), PALETTE.crystal, 0.2)
	makeGlassy(model, "CrystalSideB", Vector3.new(1.0 * s, 2.8 * s, 1.0 * s), CFrame.new(baseCenter + Vector3.new(1.0 * s, 6.0 * s, -0.5 * s)) * CFrame.Angles(-0.2, 0.4, -0.25), PALETTE.crystal, 0.2)
	addLight(mainCrystal, PALETTE_LIGHT_BLUE, 20 * s, 0.65)
end

-- Modular Building-03 Sub-unit: Watchtower with Ladder & Brazier
function RefugeModelBuilder.BuildWatchtower(model: Model, centerWorld: Vector3, groundY: number, footprint: Vector3)
	if RefugeModelBuilder.TryPlaceImportedBuilding(model, { "Building03_C_Watchtower", "Watchtower", "GateTower" }, Vector3.new(centerWorld.X, groundY, centerWorld.Z), 0, 40, {
		hollowDoorway = { kind = "watchtower", bakeKey = "b03_c", doorWidth = 0, doorHeight = 40 },
	}) then
		local lAnchor = Instance.new("Part")
		lAnchor.Name = "WatchtowerBrazierAnchor"
		lAnchor.Size = Vector3.new(1, 1, 1)
		lAnchor.Position = centerWorld + Vector3.new(0, groundY + 37, 0)
		lAnchor.Anchored = true
		lAnchor.CanCollide = false
		lAnchor.Transparency = 1
		lAnchor.Parent = model
		addLight(lAnchor, PALETTE.lanternWarm, 28, 0.85)
		addFireFx(lAnchor, PALETTE.emberFire, 1.4)
		return
	end
	local baseW = footprint.X
	local baseD = footprint.Z
	local stoneH = 22
	local deckH = 11

	-- Stone foundation & lower keep
	makePart(model, "Foundation", Vector3.new(baseW + 2, 3, baseD + 2), CFrame.new(centerWorld + Vector3.new(0, groundY + 1.5, 0)), PALETTE.stoneDark, Enum.Material.Cobblestone)
	makePart(model, "StoneShaft", Vector3.new(baseW, stoneH, baseD), CFrame.new(centerWorld + Vector3.new(0, groundY + stoneH / 2, 0)), PALETTE.stone, Enum.Material.Cobblestone)

	-- Wooden ladder up the north/inner face
	local ladderZ = centerWorld.Z - baseD / 2 - 0.6
	for _, lx in { -1.5, 1.5 } do
		makePart(model, "LadderRail", Vector3.new(0.4, stoneH, 0.4), CFrame.new(centerWorld.X + lx, groundY + stoneH / 2, ladderZ), PALETTE.woodDark, Enum.Material.Wood)
	end
	for r = 2, stoneH - 2, 2.5 do
		makePart(model, "LadderRung_" .. tostring(r), Vector3.new(3.2, 0.35, 0.35), CFrame.new(centerWorld.X, groundY + r, ladderZ), PALETTE.woodLight, Enum.Material.Wood)
	end

	-- Timber look-out deck
	local deckY = groundY + stoneH
	makePart(model, "TimberDeck", Vector3.new(baseW + 3, 1.5, baseD + 3), CFrame.new(centerWorld + Vector3.new(0, deckY + 0.75, 0)), PALETTE.woodDark, Enum.Material.WoodPlanks)

	-- 4 Timber corner posts
	for i, corner in { Vector3.new(-1, 0, -1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, 1) } do
		local px = centerWorld.X + corner.X * (baseW / 2)
		local pz = centerWorld.Z + corner.Z * (baseD / 2)
		makePart(model, "DeckPost_" .. tostring(i), Vector3.new(1.4, deckH, 1.4), CFrame.new(px, deckY + deckH / 2, pz), PALETTE.wood, Enum.Material.Wood)
	end

	-- Upper crenellated battlements
	local topY = deckY + deckH
	makePart(model, "TopPlatform", Vector3.new(baseW + 3.6, 1.4, baseD + 3.6), CFrame.new(centerWorld + Vector3.new(0, topY + 0.7, 0)), PALETTE.woodDark, Enum.Material.WoodPlanks)
	for _, offset in {
		Vector3.new(0, 0, (baseD + 3) / 2),
		Vector3.new(0, 0, -(baseD + 3) / 2),
	} do
		for m = -1, 1 do
			makePart(model, "MerlonZ", Vector3.new(3.5, 2.4, 1.2), CFrame.new(centerWorld + Vector3.new(m * 6, topY + 2.4, offset.Z)), PALETTE.wood, Enum.Material.Wood)
		end
	end
	for _, offset in {
		Vector3.new((baseW + 3) / 2, 0, 0),
		Vector3.new(-(baseW + 3) / 2, 0, 0),
	} do
		for m = -1, 1 do
			makePart(model, "MerlonX", Vector3.new(1.2, 2.4, 3.5), CFrame.new(centerWorld + Vector3.new(offset.X, topY + 2.4, m * 6)), PALETTE.wood, Enum.Material.Wood)
		end
	end

	-- Fire Brazier on top
	makePart(model, "BrazierBowl", Vector3.new(3.2, 1.4, 3.2), CFrame.new(centerWorld + Vector3.new(0, topY + 2.1, 0)), PALETTE.iron, Enum.Material.Metal)
	local flame = makePart(model, "BrazierFlame", Vector3.new(2.0, 1.8, 2.0), CFrame.new(centerWorld + Vector3.new(0, topY + 3.2, 0)), PALETTE.emberFire, nil, { neon = true, collide = false })
	addLight(flame, PALETTE.lanternWarm, 36, 1.5)
	addFireFx(flame, PALETTE.emberFire, 1.4)
end

-- Modular Building-03 Sub-unit: Palisade Wall Segment with Stone Footing & Catwalk
function RefugeModelBuilder.BuildPalisadeSegment(model: Model, centerWorld: Vector3, groundY: number, length: number, height: number, thickness: number, alongX: boolean)
	local template = findBuildingAsset({ "Building03_E_Palisade", "PalisadeSection", "Palisade" })
	if template then
		local yaw = if alongX then 0 else 90
		local sample = cloneAndNormalizeBuilding(template, Vector3.new(centerWorld.X, groundY, centerWorld.Z), yaw, math.max(height, 24))
		local _, sSize = sample:GetBoundingBox()
		local span = math.max(6, if alongX then sSize.X else sSize.Z)
		local count = math.max(1, math.floor(length / span + 0.5))
		local step = length / count
		local scaleXRatio = step / span
		sample:Destroy()

		for i = 0, count - 1 do
			local along = -length / 2 + step * (i + 0.5)
			local pos = if alongX
				then Vector3.new(centerWorld.X + along, groundY, centerWorld.Z)
				else Vector3.new(centerWorld.X, groundY, centerWorld.Z + along)
			RefugeModelBuilder.TryPlaceImportedBuilding(model, { "Building03_E_Palisade", "PalisadeSection", "Palisade" }, pos, yaw, math.max(height, 24), {
				disableCollide = true,
				scaleMultiplier = math.clamp(scaleXRatio, 0.82, 1.22),
			})
		end
		-- Tight collision core strictly along stone base / log fence (no invisible Box protruding in front of catwalk)
		local wallT = math.min(thickness, 5.4)
		local coreSize = if alongX
			then Vector3.new(length, height + 2, wallT)
			else Vector3.new(wallT, height + 2, length + 2.5)
		local core = makePart(model, "WallCore", coreSize, CFrame.new(centerWorld + Vector3.new(0, groundY + (height + 2) / 2, 0)), PALETTE.woodDark, Enum.Material.Wood, { transparency = 1 })
		core.CanQuery = false
		return
	end

	-- Cobblestone base footing
	local footSize = if alongX then Vector3.new(length, 4.5, thickness + 2) else Vector3.new(thickness + 2, 4.5, length)
	makePart(model, "StoneFooting", footSize, CFrame.new(centerWorld + Vector3.new(0, groundY + 2.25, 0)), PALETTE.stoneDark, Enum.Material.Cobblestone)

	-- Inner wall core so collision is seamless
	local coreSize = if alongX then Vector3.new(length, height - 3, thickness * 0.55) else Vector3.new(thickness * 0.55, height - 3, length)
	makePart(model, "WallCore", coreSize, CFrame.new(centerWorld + Vector3.new(0, groundY + height / 2, 0)), PALETTE.woodDark, Enum.Material.Wood)

	-- Pointed wooden palisade logs
	local logStep = 3.2
	local count = math.max(1, math.floor(length / logStep))
	for i = 0, count - 1 do
		local along = -length / 2 + logStep * (i + 0.5)
		local pos = if alongX
			then centerWorld + Vector3.new(along, groundY + height / 2 + 1, 0)
			else centerWorld + Vector3.new(0, groundY + height / 2 + 1, along)
		local logColor = if i % 3 == 0 then PALETTE.woodDark else PALETTE.wood
		makePart(model, "Log_" .. tostring(i), Vector3.new(2.2, height, 2.2), CFrame.new(pos), logColor, Enum.Material.Wood, { collide = false })
		local tipPos = pos + Vector3.new(0, height / 2 + 1.2, 0)
		makePart(model, "LogTip_" .. tostring(i), Vector3.new(1.5, 2.4, 1.5), CFrame.new(tipPos) * CFrame.Angles(0, math.pi / 4, 0), PALETTE.woodLight, Enum.Material.Wood, { collide = false })
	end

	-- Horizontal timber brace beam
	local braceSize = if alongX then Vector3.new(length, 1.4, thickness * 0.85) else Vector3.new(thickness * 0.85, 1.4, length)
	makePart(model, "CrossBeam", braceSize, CFrame.new(centerWorld + Vector3.new(0, groundY + height * 0.65, 0)), PALETTE.woodDark, Enum.Material.Wood, { collide = false })
end

-- Modular Building-03 Sub-unit: Main / North Gate Archway + Twin Doors + Flanking Ward Crystals
function RefugeModelBuilder.BuildGateArchComplex(model: Model, centerWorld: Vector3, groundY: number, gateWidth: number, outwardZSign: number)
	local yawDeg = if outwardZSign < 0 then 180 else 0
	local placedArch = RefugeModelBuilder.TryPlaceImportedBuilding(model, { "Building03_A_StoneArchway", "GateArchway" }, Vector3.new(centerWorld.X, groundY, centerWorld.Z), yawDeg, 31.6, {
		disableCollide = false,
		hollowDoorway = { kind = "archway", bakeKey = "b03_a", doorWidth = gateWidth, doorHeight = 22 },
	})
	if placedArch then
		local leafOffset = gateWidth * 0.56
		for _, side in { -1, 1 } do
			local doorAlias = if side < 0 then { "Building03_B_DoorLeft", "GateDoorLeft" } else { "Building03_B_DoorRight", "GateDoorRight" }
			local swing = side * -outwardZSign * 72
			RefugeModelBuilder.TryPlaceImportedBuilding(
				model,
				doorAlias,
				Vector3.new(centerWorld.X + side * leafOffset, groundY, centerWorld.Z + outwardZSign * 4.2),
				yawDeg + swing,
				22.0,
				{ disableCollide = true }
			)
		end
		for _, side in { -1, 1 } do
			local crystalPos = Vector3.new(centerWorld.X + side * (gateWidth / 2 + 8), groundY, centerWorld.Z + outwardZSign * 8)
			RefugeModelBuilder.BuildWardCrystal(model, crystalPos, 0.85)
		end
		return
	end

	-- Stone side pillars
	local pillarOffset = gateWidth / 2 + 3.5
	for _, side in { -1, 1 } do
		local px = centerWorld.X + side * pillarOffset
		makePart(model, "ArchPillar_" .. tostring(side), Vector3.new(7, 28, 9), CFrame.new(px, groundY + 14, centerWorld.Z), PALETTE.stone, Enum.Material.Cobblestone)
		makePart(model, "PillarBase_" .. tostring(side), Vector3.new(8.5, 4, 10.5), CFrame.new(px, groundY + 2, centerWorld.Z), PALETTE.stoneDark, Enum.Material.Slate)
		-- Carved runes on front face of pillar (soft crystal inlay, not glaring neon)
		for _, ry in { 10, 17 } do
			makeGlassy(model, "PillarRune", Vector3.new(2.2, 2.2, 0.3), CFrame.new(px, groundY + ry, centerWorld.Z + outwardZSign * 4.55), PALETTE.crystal, 0.14)
		end
	end

	-- Carved runic stone archway lintel & keystone
	makePart(model, "ArchLintel", Vector3.new(gateWidth + 14, 7.5, 9), CFrame.new(centerWorld.X, groundY + 27.5, centerWorld.Z), PALETTE.stone, Enum.Material.Cobblestone)
	makePart(model, "ArchKeystone", Vector3.new(6, 9, 10), CFrame.new(centerWorld.X, groundY + 28, centerWorld.Z), PALETTE.stoneTrim, Enum.Material.Slate)
	makeGlassy(model, "KeystoneRune", Vector3.new(2.4, 3.8, 0.35), CFrame.new(centerWorld.X, groundY + 28, centerWorld.Z + outwardZSign * 5.05), PALETTE.crystal, 0.14)

	-- Banners
	for idx, bx in { -pillarOffset, pillarOffset } do
		makePart(model, "GateBanner_" .. tostring(idx), Vector3.new(3.8, 9.5, 0.4), CFrame.new(centerWorld.X + bx, groundY + 20, centerWorld.Z + outwardZSign * 4.9), PALETTE.banner, Enum.Material.Fabric, { collide = false })
		makePart(model, "BannerTrim_" .. tostring(idx), Vector3.new(2.0, 2.0, 0.45), CFrame.new(centerWorld.X + bx, groundY + 20.5, centerWorld.Z + outwardZSign * 4.95) * CFrame.Angles(0, 0, math.pi / 4), PALETTE.bannerGold, nil, { collide = false })
	end

	-- Open fortified timber gate leaves swung outward/inward so player passes cleanly
	local leafW = gateWidth * 0.44
	for _, side in { -1, 1 } do
		local hingeX = centerWorld.X + side * (gateWidth / 2 - 0.5)
		local doorPivot = CFrame.new(hingeX, groundY + 10.5, centerWorld.Z) * CFrame.Angles(0, side * -outwardZSign * math.rad(72), 0)
		local leafCf = doorPivot * CFrame.new(-side * (leafW / 2), 0, 0)
		makePart(model, "DoorLeaf_" .. tostring(side), Vector3.new(leafW, 21, 1.4), leafCf, PALETTE.wood, Enum.Material.WoodPlanks)
		for _, bandY in { -6, 0, 6 } do
			makePart(model, "DoorIronBand", Vector3.new(leafW + 0.2, 1.0, 1.65), leafCf * CFrame.new(0, bandY, 0), PALETTE.iron, Enum.Material.Metal, { collide = false })
		end
	end

	-- Flanking Arcane Ward Crystals on pedestals
	for _, side in { -1, 1 } do
		local crystalPos = Vector3.new(centerWorld.X + side * (gateWidth / 2 + 8), groundY, centerWorld.Z + outwardZSign * 8)
		RefugeModelBuilder.BuildWardCrystal(model, crystalPos, 0.85)
	end
end

-- Building-01: Awakening House (Exterior + Interior furnishings)
function RefugeModelBuilder.BuildAwakeningHouse(model: Model, def: BuildingDef, groundY: number)
	local c = worldPos(def.center)
	local placed = RefugeModelBuilder.TryPlaceImportedBuilding(
		model,
		{ "AwakeningHouse", "Building01_AwakeningHouse_Full", "Building01_AwakeningHouse", "Building01_Shell" },
		Vector3.new(c.X, groundY - 0.1, c.Z),
		0,
		30.3,
		{
			openDoors = true,
			faceDoorSouth = true,
			hollowDoorway = {
				kind = "house",
				bakeKey = "b01",
				roofBakeKey = "b01_roof",
				wallHeight = 16,
				doorWidth = 9,
				doorHeight = 11,
			},
		}
	)
	if placed then
		-- Building01_Shell already contains interior beds, screens, fireplace, rug, crystal and shelves
		local warmAnchor = Instance.new("Part")
		warmAnchor.Name = "AwakeningHouseLight"
		warmAnchor.Size = Vector3.new(1, 1, 1)
		warmAnchor.Position = Vector3.new(c.X, groundY + 9.5, c.Z)
		warmAnchor.Anchored = true
		warmAnchor.CanCollide = false
		warmAnchor.Transparency = 1
		warmAnchor.Parent = model
		addLight(warmAnchor, PALETTE.lanternWarm, 36, 0.9)
		return
	end

	local w, h, d = def.size.X, def.size.Y, def.size.Z
	local wallT = 1.6
	local doorW = def.doorWidth or 8
	local doorH = 9.5

	-- Stone foundation recessed below floor level so interior wooden floor sits flush at groundY + 0.12
	makePart(model, "Foundation", Vector3.new(w + 2.4, 1.2, d + 2.4), CFrame.new(c + Vector3.new(0, groundY - 0.55, 0)), PALETTE.stoneDark, Enum.Material.Cobblestone)
	makePart(model, "InteriorFloor", Vector3.new(w - 0.6, 0.24, d - 0.6), CFrame.new(c + Vector3.new(0, groundY + 0.02, 0)), PALETTE.woodDark, Enum.Material.WoodPlanks)

	-- Walls (door on south face) + stone base skirt & rich half-timber framing inside/outside
	local sideW = (w - doorW) / 2
	makePart(model, "Wall_North", Vector3.new(w, h, wallT), CFrame.new(c + Vector3.new(0, groundY + h / 2, -d / 2)), PALETTE.plaster, Enum.Material.SmoothPlastic)
	makePart(model, "Wall_West", Vector3.new(wallT, h, d), CFrame.new(c + Vector3.new(-w / 2, groundY + h / 2, 0)), PALETTE.plaster, Enum.Material.SmoothPlastic)
	makePart(model, "Wall_East", Vector3.new(wallT, h, d), CFrame.new(c + Vector3.new(w / 2, groundY + h / 2, 0)), PALETTE.plaster, Enum.Material.SmoothPlastic)
	makePart(model, "Wall_South_W", Vector3.new(sideW, h, wallT), CFrame.new(c + Vector3.new(-(doorW / 2 + sideW / 2), groundY + h / 2, d / 2)), PALETTE.plaster, Enum.Material.SmoothPlastic)
	makePart(model, "Wall_South_E", Vector3.new(sideW, h, wallT), CFrame.new(c + Vector3.new(doorW / 2 + sideW / 2, groundY + h / 2, d / 2)), PALETTE.plaster, Enum.Material.SmoothPlastic)
	makePart(model, "Wall_South_Header", Vector3.new(doorW, h - doorH, wallT), CFrame.new(c + Vector3.new(0, groundY + doorH + (h - doorH) / 2, d / 2)), PALETTE.plaster, Enum.Material.SmoothPlastic)

	-- Stone wainscot skirt + horizontal & vertical timber beams visible inside and outside
	makePart(model, "StoneSkirt_N", Vector3.new(w + 0.8, 3.0, wallT + 0.6), CFrame.new(c + Vector3.new(0, groundY + 1.5, -d / 2)), PALETTE.stone, Enum.Material.Cobblestone)
	makePart(model, "StoneSkirt_W", Vector3.new(wallT + 0.6, 3.0, d + 0.8), CFrame.new(c + Vector3.new(-w / 2, groundY + 1.5, 0)), PALETTE.stone, Enum.Material.Cobblestone)
	makePart(model, "StoneSkirt_E", Vector3.new(wallT + 0.6, 3.0, d + 0.8), CFrame.new(c + Vector3.new(w / 2, groundY + 1.5, 0)), PALETTE.stone, Enum.Material.Cobblestone)
	makePart(model, "BeamRail_N", Vector3.new(w + 0.4, 0.9, wallT + 0.5), CFrame.new(c + Vector3.new(0, groundY + 7.2, -d / 2)), PALETTE.wood, Enum.Material.Wood)
	makePart(model, "BeamRail_W", Vector3.new(wallT + 0.5, 0.9, d + 0.4), CFrame.new(c + Vector3.new(-w / 2, groundY + 7.2, 0)), PALETTE.wood, Enum.Material.Wood)
	makePart(model, "BeamRail_E", Vector3.new(wallT + 0.5, 0.9, d + 0.4), CFrame.new(c + Vector3.new(w / 2, groundY + 7.2, 0)), PALETTE.wood, Enum.Material.Wood)

	for _, bx in { -w * 0.25, 0, w * 0.25 } do
		makePart(model, "Stud_N_" .. tostring(bx), Vector3.new(1.0, h, wallT + 0.4), CFrame.new(c + Vector3.new(bx, groundY + h / 2, -d / 2)), PALETTE.wood, Enum.Material.Wood)
	end
	for _, bz in { -d * 0.25, d * 0.25 } do
		makePart(model, "Stud_W_" .. tostring(bz), Vector3.new(wallT + 0.4, h, 1.0), CFrame.new(c + Vector3.new(-w / 2, groundY + h / 2, bz)), PALETTE.wood, Enum.Material.Wood)
		makePart(model, "Stud_E_" .. tostring(bz), Vector3.new(wallT + 0.4, h, 1.0), CFrame.new(c + Vector3.new(w / 2, groundY + h / 2, bz)), PALETTE.wood, Enum.Material.Wood)
	end
	for i, corner in { Vector3.new(1, 0, 1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, -1) } do
		makePart(model, "TimberPost_" .. tostring(i), Vector3.new(2.2, h, 2.2), CFrame.new(c + Vector3.new(corner.X * w / 2, groundY + h / 2, corner.Z * d / 2)), PALETTE.woodDark, Enum.Material.Wood)
	end
	-- Door frame architrave
	makePart(model, "DoorFrame_L", Vector3.new(1.2, doorH, wallT + 0.6), CFrame.new(c + Vector3.new(-doorW / 2 - 0.5, groundY + doorH / 2, d / 2)), PALETTE.woodDark, Enum.Material.Wood)
	makePart(model, "DoorFrame_R", Vector3.new(1.2, doorH, wallT + 0.6), CFrame.new(c + Vector3.new(doorW / 2 + 0.5, groundY + doorH / 2, d / 2)), PALETTE.woodDark, Enum.Material.Wood)
	makePart(model, "DoorFrame_Top", Vector3.new(doorW + 2.2, 1.2, wallT + 0.6), CFrame.new(c + Vector3.new(0, groundY + doorH, d / 2)), PALETTE.woodDark, Enum.Material.Wood)

	-- Pitched slate roof + chimney
	makePart(model, "Roof_SlopeN", Vector3.new(w + 5, 1.4, d * 0.62), CFrame.new(c + Vector3.new(0, groundY + h + 3.2, -d * 0.25)) * CFrame.Angles(-0.36, 0, 0), PALETTE.roof, Enum.Material.Slate)
	makePart(model, "Roof_SlopeS", Vector3.new(w + 5, 1.4, d * 0.62), CFrame.new(c + Vector3.new(0, groundY + h + 3.2, d * 0.25)) * CFrame.Angles(0.36, 0, 0), PALETTE.roof, Enum.Material.Slate)
	makePart(model, "Roof_Ridge", Vector3.new(w + 5.5, 1.8, 2.6), CFrame.new(c + Vector3.new(0, groundY + h + 6.4, 0)), PALETTE.woodDark, Enum.Material.Wood)
	makePart(model, "Chimney", Vector3.new(4, 12, 4), CFrame.new(c + Vector3.new(w * 0.35, groundY + h + 5, -d * 0.25)), PALETTE.stone, Enum.Material.Cobblestone)

	-- Porch canopy & crystalline front lanterns + crates
	makePart(model, "PorchRoof", Vector3.new(doorW + 6, 1.0, 7), CFrame.new(c + Vector3.new(0, groundY + doorH + 1.2, d / 2 + 3.5)), PALETTE.roof, Enum.Material.Slate)
	for _, px in { -(doorW / 2 + 2), doorW / 2 + 2 } do
		makePart(model, "PorchPost", Vector3.new(1.1, doorH + 1, 1.1), CFrame.new(c + Vector3.new(px, groundY + (doorH + 1) / 2, d / 2 + 6)), PALETTE.wood, Enum.Material.Wood)
		local lamp = makeGlassy(model, "PorchCrystal", Vector3.new(1.0, 1.8, 1.0), CFrame.new(c + Vector3.new(px, groundY + 6.5, d / 2 + 1.2)), PALETTE.lanternWarm, 0.18)
		addLight(lamp, PALETTE.lanternWarm, 18, 0.65)
	end
	makePart(model, "Crate_1", Vector3.new(3.2, 3.2, 3.2), CFrame.new(c + Vector3.new(-11, groundY + 1.6, d / 2 + 2.5)), PALETTE.woodLight, Enum.Material.WoodPlanks)
	makePart(model, "Crate_2", Vector3.new(2.8, 2.8, 2.8), CFrame.new(c + Vector3.new(12, groundY + 1.4, d / 2 + 2.5)), PALETTE.woodLight, Enum.Material.WoodPlanks)

	-- Interior Props matching Blueprint: 3 Recovery Cots + Fireplace + Healing Crystal + Worktable + Rug + Wall Shelf
	for idx, bx in { -14, -7, 0 } do
		local bedPos = c + Vector3.new(bx, groundY, -d / 2 + 6)
		makePart(model, "CotFrame_" .. tostring(idx), Vector3.new(4.2, 1.4, 8), CFrame.new(bedPos + Vector3.new(0, 0.7, 0)), PALETTE.wood, Enum.Material.Wood)
		makePart(model, "CotBlanket_" .. tostring(idx), Vector3.new(3.8, 0.6, 5.5), CFrame.new(bedPos + Vector3.new(0, 1.6, 1.0)), PALETTE.blanket, Enum.Material.Fabric)
		makePart(model, "CotPillow_" .. tostring(idx), Vector3.new(2.8, 0.5, 1.6), CFrame.new(bedPos + Vector3.new(0, 1.7, -2.5)), PALETTE.cloth, Enum.Material.Fabric)
	end
	-- Warm Hearth Fireplace on East wall with stone chimney mantle & glowing logs
	local hearthPos = c + Vector3.new(w / 2 - 2.6, groundY, -4)
	makePart(model, "Fireplace", Vector3.new(3.5, 9, 7.6), CFrame.new(hearthPos + Vector3.new(0, 4.5, 0)), PALETTE.stone, Enum.Material.Cobblestone)
	makePart(model, "FireplaceMantle", Vector3.new(4.2, 0.8, 8.4), CFrame.new(hearthPos + Vector3.new(-0.2, 4.8, 0)), PALETTE.woodDark, Enum.Material.Wood)
	local fireCore = makePart(model, "HearthFire", Vector3.new(1.5, 2.2, 3.6), CFrame.new(hearthPos + Vector3.new(-1.0, 1.3, 0)), PALETTE.emberFire, nil, { neon = true, collide = false })
	addLight(fireCore, PALETTE.lanternWarm, 32, 1.7)
	addFireFx(fireCore, PALETTE.emberFire, 0.9)

	-- Woven Rug & Mage Worktable with scrolls & potion bottles
	makePart(model, "CenterRug", Vector3.new(12, 0.08, 9), CFrame.new(c + Vector3.new(4, groundY + 0.16, 4)), Color3.fromRGB(98, 52, 48), Enum.Material.Fabric, { collide = false })
	local tblPos = c + Vector3.new(10, groundY, 5)
	makePart(model, "WorktableTop", Vector3.new(8, 0.5, 4.5), CFrame.new(tblPos + Vector3.new(0, 2.8, 0)), PALETTE.woodLight, Enum.Material.WoodPlanks)
	for _, lx in { -3.1, 3.1 } do
		for _, lz in { -1.6, 1.6 } do
			makePart(model, "TableLeg", Vector3.new(0.55, 2.6, 0.55), CFrame.new(tblPos + Vector3.new(lx, 1.3, lz)), PALETTE.woodDark, Enum.Material.Wood)
		end
	end
	makePart(model, "TableParchment", Vector3.new(2.2, 0.1, 1.6), CFrame.new(tblPos + Vector3.new(-1.2, 3.1, 0)) * CFrame.Angles(0, 0.25, 0), PALETTE.cloth, Enum.Material.Fabric)
	makeGlassy(model, "TablePotion", Vector3.new(0.5, 0.9, 0.5), CFrame.new(tblPos + Vector3.new(2.1, 3.5, 0.4)), Color3.fromRGB(78, 156, 214), 0.22)

	-- Apothecary Shelf on West wall
	local shelfPos = c + Vector3.new(-w / 2 + 2.2, groundY, -2)
	makePart(model, "ApothecaryShelf", Vector3.new(2.4, 8.5, 6.5), CFrame.new(shelfPos + Vector3.new(0, 4.25, 0)), PALETTE.woodDark, Enum.Material.Wood)
	for row = 1, 3 do
		makeGlassy(model, "PotionRow_" .. tostring(row), Vector3.new(0.6, 0.9, 4.4), CFrame.new(shelfPos + Vector3.new(0.7, row * 2.2, 0)), if row == 2 then PALETTE.crystal else PALETTE.emberFire, 0.22)
	end

	-- Healing Crystal Stand
	RefugeModelBuilder.BuildWardCrystal(model, c + Vector3.new(14, groundY, -10), 0.45)
end

-- Building-02: Arcane Archive (2-story Exterior + Interior Library & Arcane Orb)
function RefugeModelBuilder.BuildArcaneArchive(model: Model, def: BuildingDef, groundY: number)
	local c = worldPos(def.center)
	local placed = RefugeModelBuilder.TryPlaceImportedBuilding(
		model,
		{ "ArcaneArchive", "Building02_ArcaneArchive_Full", "Building02_ArcaneArchive", "Building02_Shell" },
		Vector3.new(c.X, groundY - 0.1, c.Z),
		0,
		46.4,
		{
			openDoors = true,
			faceDoorSouth = true,
			hollowDoorway = {
				kind = "house",
				bakeKey = "b02",
				roofBakeKey = "b02_roof",
				wallHeight = 30,
				doorWidth = 11,
				doorHeight = 14,
			},
		}
	)
	if placed then
		-- Building02_Shell already contains interior bookshelves, mezzanine, lectern, desks and orb stand
		local orbLight = Instance.new("Part")
		orbLight.Name = "ArcaneArchiveLight"
		orbLight.Size = Vector3.new(1, 1, 1)
		orbLight.Position = Vector3.new(c.X, groundY + 12, c.Z)
		orbLight.Anchored = true
		orbLight.CanCollide = false
		orbLight.Transparency = 1
		orbLight.Parent = model
		addLight(orbLight, PALETTE.lanternWarm, 40, 0.85)
		return
	end

	local w, h, d = def.size.X, def.size.Y, def.size.Z
	local wallT = 1.8
	local doorW = def.doorWidth or 10
	local doorH = 10.5

	makePart(model, "Foundation", Vector3.new(w + 3, 1.2, d + 3), CFrame.new(c + Vector3.new(0, groundY - 0.55, 0)), PALETTE.stoneDark, Enum.Material.Cobblestone)
	makePart(model, "InteriorFloor", Vector3.new(w - 0.6, 0.24, d - 0.6), CFrame.new(c + Vector3.new(0, groundY + 0.02, 0)), PALETTE.woodDark, Enum.Material.WoodPlanks)

	-- Lower stone + upper plaster walls
	local sideW = (w - doorW) / 2
	makePart(model, "Wall_North", Vector3.new(w, h, wallT), CFrame.new(c + Vector3.new(0, groundY + h / 2, -d / 2)), PALETTE.stone, Enum.Material.Cobblestone)
	makePart(model, "Wall_West", Vector3.new(wallT, h, d), CFrame.new(c + Vector3.new(-w / 2, groundY + h / 2, 0)), PALETTE.plaster, Enum.Material.SmoothPlastic)
	makePart(model, "Wall_East", Vector3.new(wallT, h, d), CFrame.new(c + Vector3.new(w / 2, groundY + h / 2, 0)), PALETTE.plaster, Enum.Material.SmoothPlastic)
	makePart(model, "Wall_South_W", Vector3.new(sideW, h, wallT), CFrame.new(c + Vector3.new(-(doorW / 2 + sideW / 2), groundY + h / 2, d / 2)), PALETTE.plaster, Enum.Material.SmoothPlastic)
	makePart(model, "Wall_South_E", Vector3.new(sideW, h, wallT), CFrame.new(c + Vector3.new(doorW / 2 + sideW / 2, groundY + h / 2, d / 2)), PALETTE.plaster, Enum.Material.SmoothPlastic)
	makePart(model, "Wall_South_Header", Vector3.new(doorW, h - doorH, wallT), CFrame.new(c + Vector3.new(0, groundY + doorH + (h - doorH) / 2, d / 2)), PALETTE.stoneTrim, Enum.Material.Slate)

	-- Timber pillars & Book Emblem over door
	for i, corner in { Vector3.new(1, 0, 1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, -1) } do
		makePart(model, "TimberCorner_" .. tostring(i), Vector3.new(2.5, h, 2.5), CFrame.new(c + Vector3.new(corner.X * w / 2, groundY + h / 2, corner.Z * d / 2)), PALETTE.woodDark, Enum.Material.Wood)
	end
	makePart(model, "BookPlaque", Vector3.new(8, 4.5, 0.8), CFrame.new(c + Vector3.new(0, groundY + doorH + 4, d / 2 + 1.1)), PALETTE.bannerGold, Enum.Material.Wood)

	-- Grand Roof + Dormer Wing
	makePart(model, "Roof_N", Vector3.new(w + 6, 1.8, d * 0.64), CFrame.new(c + Vector3.new(0, groundY + h + 5, -d * 0.25)) * CFrame.Angles(-0.38, 0, 0), PALETTE.roof, Enum.Material.Slate)
	makePart(model, "Roof_S", Vector3.new(w + 6, 1.8, d * 0.64), CFrame.new(c + Vector3.new(0, groundY + h + 5, d * 0.25)) * CFrame.Angles(0.38, 0, 0), PALETTE.roof, Enum.Material.Slate)

	-- Arched glass windows on front facade (no blinding neon)
	for _, wx in { -18, 18 } do
		for _, wy in { 8, 19 } do
			makeGlassy(model, "FrontWin", Vector3.new(4, 6, 0.4), CFrame.new(c + Vector3.new(wx, groundY + wy, d / 2 + 1.0)), Color3.fromRGB(132, 168, 204), 0.24)
		end
	end
	for _, px in { -(doorW / 2 + 2.5), doorW / 2 + 2.5 } do
		local lamp = makeGlassy(model, "ArchiveLamp", Vector3.new(1.4, 2.4, 1.4), CFrame.new(c + Vector3.new(px, groundY + 7.5, d / 2 + 1.5)), PALETTE.lanternWarm, 0.18)
		addLight(lamp, PALETTE.lanternWarm, 20, 0.65)
	end

	-- Interior: Central Arcane Orb Crystal Stand + Bookshelves + Lectern
	RefugeModelBuilder.BuildWardCrystal(model, c + Vector3.new(0, groundY, -4), 0.72)
	for idx, sx in { -20, -10, 10, 20 } do
		local shelfPos = c + Vector3.new(sx, groundY, -d / 2 + 2.5)
		makePart(model, "Bookshelf_" .. tostring(idx), Vector3.new(7, 11, 2.2), CFrame.new(shelfPos + Vector3.new(0, 5.5, 0)), PALETTE.woodDark, Enum.Material.Wood)
	end
	-- Research Lectern
	makePart(model, "LecternBase", Vector3.new(2.2, 4, 2.2), CFrame.new(c + Vector3.new(-8, groundY + 2, 5)), PALETTE.wood, Enum.Material.Wood)
	makePart(model, "LecternBook", Vector3.new(2.8, 0.4, 2.0), CFrame.new(c + Vector3.new(-8, groundY + 4.2, 5)) * CFrame.Angles(0.35, 0, 0), PALETTE.cloth, Enum.Material.Fabric)
end

-- Building-04: The Ruined Tower & Interactive Ancient Magic Sigil
function RefugeModelBuilder.BuildRuinedTower(model: Model, groundY: number)
	local tower = Refuge.ruinedTower
	local c = worldPos(tower.center)
	local placed = RefugeModelBuilder.TryPlaceImportedBuilding(
		model,
		{ "RuinedTower", "Building04_RuinedTower_Full", "Building04_Tower", "Building04_RuinedTower" },
		Vector3.new(c.X, groundY - 0.1, c.Z),
		detectedImportFlipYaw,
		73.2,
		{
			hollowDoorway = { kind = "ruined_tower", bakeKey = "b04", doorWidth = math.max(tower.doorWidth, 10.8), doorHeight = 16, centerOffsetX = -1.2 },
		}
	)
	if placed then
		-- Ensure interactive Sigil visuals/glow sit at exact center even if Building04_Tower was imported without Building04_Sigil
		if not placed:FindFirstChild("Sigil", true) and not placed:FindFirstChild("Building04_Sigil", true) then
			RefugeModelBuilder.TryPlaceImportedBuilding(model, { "Building04_Sigil", "AncientSigil" }, Vector3.new(c.X, groundY + 0.1, c.Z), 0, 1.3, { disableCollide = true })
		end
		placeOptionalProp(model, { "Prop_A_CollapsedWall" }, Vector3.new(c.X - 24, groundY, c.Z + 12), 25, 6.8)
		placeOptionalProp(model, { "Prop_C_RunicStoneSlab" }, Vector3.new(c.X + 20, groundY, c.Z + 16), -35, 1.2)
		placeOptionalProp(model, { "Prop_D_TimberDebris" }, Vector3.new(c.X - 16, groundY, c.Z + 22), 12, 1.8)

		local sigilLight = Instance.new("Part")
		sigilLight.Name = "RuinedTowerSigilLight"
		sigilLight.Size = Vector3.new(1, 1, 1)
		sigilLight.Position = Vector3.new(c.X, groundY + 3, c.Z)
		sigilLight.Anchored = true
		sigilLight.CanCollide = false
		sigilLight.Transparency = 1
		sigilLight.Parent = model
		addLight(sigilLight, PALETTE.sigilViolet, 24, 0.7)
		return
	end

	local radius = tower.footprint.X / 2
	local segCount = 12
	local doorZ = c.Z + radius

	-- Ring of weathered stone wall sections (with open south entrance and jagged collapsed heights)
	for i = 0, segCount - 1 do
		local angle = (i / segCount) * math.pi * 2
		local x = math.sin(angle) * radius
		local z = math.cos(angle) * radius
		-- Leave south doorway open (angle near 0 => +Z)
		if math.abs(x) < tower.doorWidth / 2 + 1.5 and z > 0 then
			continue
		end
		local wallH = tower.height * (0.42 + 0.55 * math.abs(math.sin(i * 1.9 + 0.6)))
		if i == 5 or i == 6 then
			wallH = tower.height * 0.94 -- tallest landmark wall on north side
		end
		local segCf = CFrame.lookAt(c + Vector3.new(x, groundY + wallH / 2, z), c + Vector3.new(0, groundY + wallH / 2, 0))
		makePart(model, "TowerSeg_" .. tostring(i), Vector3.new(10.5, wallH, 3.4), segCf, if i % 2 == 0 then PALETTE.stone else PALETTE.stoneDark, Enum.Material.Cobblestone)
		-- Faint violet magical residue crack on inner stones
		if i % 3 == 0 then
			makeGlassy(model, "ResidueGlow_" .. tostring(i), Vector3.new(1.2, 5, 0.25), segCf * CFrame.new(0, -wallH * 0.2, 1.8), PALETTE.sigilViolet, 0.3)
		end
	end

	-- Arch doorway frame facing south road
	for _, side in { -1, 1 } do
		makePart(model, "DoorPillar_" .. tostring(side), Vector3.new(3.5, 16, 4.5), CFrame.new(c.X + side * (tower.doorWidth / 2 + 1.5), groundY + 8, doorZ), PALETTE.stoneDark, Enum.Material.Cobblestone)
	end
	makePart(model, "DoorArch", Vector3.new(tower.doorWidth + 6, 3.5, 4.8), CFrame.new(c.X, groundY + 16.5, doorZ), PALETTE.stone, Enum.Material.Slate)

	-- Broken spiral timber staircase steps along inside east wall
	for s = 1, 9 do
		local ang = math.rad(-40 + s * 22)
		local sx = math.sin(ang) * (radius - 3.8)
		local sz = math.cos(ang) * (radius - 3.8)
		makePart(model, "SpiralStep_" .. tostring(s), Vector3.new(4.2, 0.8, 2.6), CFrame.new(c + Vector3.new(sx, groundY + s * 2.4, sz)) * CFrame.Angles(0, ang, 0), PALETTE.woodDark, Enum.Material.WoodPlanks)
	end

	-- Scorched stone floor
	makePart(model, "ScorchedFloor", Vector3.new(0.3, radius * 1.9, radius * 1.9), CFrame.new(c + Vector3.new(0, groundY + 0.15, 0)) * CFrame.Angles(0, 0, math.pi / 2), PALETTE.soot, Enum.Material.Slate, { shape = Enum.PartType.Cylinder, collide = false })

	-- Interactive Ancient Magic Sigil centerpiece on floor
	local sigilBase = makePart(model, "AncientSigilStone", Vector3.new(0.35, 14, 14), CFrame.new(c + Vector3.new(0, groundY + 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2), PALETTE.stoneDark, Enum.Material.Slate, { shape = Enum.PartType.Cylinder, collide = false })
	makeGlassy(model, "SigilOuterGlow", Vector3.new(0.2, 12.5, 12.5), CFrame.new(c + Vector3.new(0, groundY + 0.3, 0)) * CFrame.Angles(0, 0, math.pi / 2), PALETTE.sigilViolet, 0.28, { shape = Enum.PartType.Cylinder })
	makeGlassy(model, "SigilInnerCore", Vector3.new(0.22, 6.2, 6.2), CFrame.new(c + Vector3.new(0, groundY + 0.34, 0)) * CFrame.Angles(0, 0, math.pi / 2), PALETTE.crystal, 0.22, { shape = Enum.PartType.Cylinder })
	addLight(sigilBase, PALETTE.sigilViolet, 20, 0.7)
end

return RefugeModelBuilder
