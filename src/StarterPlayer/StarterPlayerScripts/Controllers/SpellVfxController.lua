--!strict

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local sharedFolder = ReplicatedStorage:WaitForChild("Shared")
sharedFolder:WaitForChild("Types")

local Types = require(ReplicatedStorage.Shared.Types)
local HitFeedbackController = require(script.Parent:WaitForChild("HitFeedbackController"))

type CombatSnapshot = Types.CombatSnapshot
type ElementId = Types.ElementId
type SpellVfxHit = Types.SpellVfxHit
type SpellVfxLink = Types.SpellVfxLink
type SpellVfxPayload = Types.SpellVfxPayload

type ElementPalette = {
	primary: Color3,
	secondary: Color3,
	core: Color3,
	beamSequence: ColorSequence,
	coreSequence: ColorSequence,
}

type ActiveEffect = {
	step: (now: number) -> boolean,
	cleanup: () -> (),
}

type WardHandle = {
	cancel: () -> (),
	startedAt: number,
	sawShieldActive: boolean,
}

local MAX_RENDER_DISTANCE = 260
local WARD_SEGMENTS = 16

local PALETTES: { [string]: ElementPalette } = {
	ember = {
		primary = Color3.fromRGB(255, 96, 24),
		secondary = Color3.fromRGB(218, 38, 16),
		core = Color3.fromRGB(255, 206, 96),
		beamSequence = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 192, 72)),
			ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 92, 24)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(210, 36, 16)),
		}),
		coreSequence = ColorSequence.new(Color3.fromRGB(255, 234, 168)),
	},
	gale = {
		primary = Color3.fromRGB(72, 214, 255),
		secondary = Color3.fromRGB(48, 148, 255),
		core = Color3.fromRGB(242, 252, 255),
		beamSequence = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(245, 252, 255)),
			ColorSequenceKeypoint.new(0.4, Color3.fromRGB(96, 224, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(52, 152, 255)),
		}),
		coreSequence = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(196, 248, 255)),
		}),
	},
	arcane = {
		primary = Color3.fromRGB(186, 108, 255),
		secondary = Color3.fromRGB(122, 64, 236),
		core = Color3.fromRGB(240, 214, 255),
		beamSequence = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(236, 204, 255)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(180, 104, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(122, 64, 236)),
		}),
		coreSequence = ColorSequence.new(Color3.fromRGB(248, 232, 255)),
	},
	stone = {
		primary = Color3.fromRGB(204, 152, 78),
		secondary = Color3.fromRGB(124, 92, 54),
		core = Color3.fromRGB(248, 224, 170),
		beamSequence = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(244, 214, 146)),
			ColorSequenceKeypoint.new(0.45, Color3.fromRGB(204, 152, 78)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(124, 92, 54)),
		}),
		coreSequence = ColorSequence.new(Color3.fromRGB(252, 234, 192)),
	},
}

local TRAIL_TRANSPARENCY = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.15),
	NumberSequenceKeypoint.new(1, 1),
})

local SpellVfxController = {}

local activeEffects: { ActiveEffect } = {}
local activeWards: { [number]: WardHandle } = {}
local renderConn: RBXScriptConnection? = nil
local vfxFolder: Folder? = nil

local function getPalette(element: ElementId): ElementPalette
	return PALETTES[element] or PALETTES.ember
end

local function getVfxFolder(): Folder
	if vfxFolder and vfxFolder.Parent == Workspace then
		return vfxFolder
	end
	local existing = Workspace:FindFirstChild("SpellVfx")
	if existing and existing:IsA("Folder") then
		vfxFolder = existing
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "SpellVfx"
	folder.Parent = Workspace
	vfxFolder = folder
	return folder
end

local function createVfxPart(shape: Enum.PartType, size: Vector3, color: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Transparency = transparency
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

local function createAnchorPart(position: Vector3): Part
	local part = createVfxPart(Enum.PartType.Block, Vector3.new(0.2, 0.2, 0.2), Color3.new(1, 1, 1), 1)
	part.CFrame = CFrame.new(position)
	return part
end

local function stepEffects()
	local now = os.clock()
	local index = 1
	while index <= #activeEffects do
		local entry = activeEffects[index]
		local keep = entry.step(now)
		if keep then
			index += 1
		else
			entry.cleanup()
			local last = #activeEffects
			activeEffects[index] = activeEffects[last]
			activeEffects[last] = nil
		end
	end
	if #activeEffects == 0 and renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end
end

local function addEffect(stepFn: (now: number) -> boolean, cleanupFn: () -> ())
	table.insert(activeEffects, {
		step = stepFn,
		cleanup = cleanupFn,
	})
	if not renderConn then
		renderConn = RunService.RenderStepped:Connect(stepEffects)
	end
end

local function spawnImpactFlash(position: Vector3, palette: ElementPalette, maxDiameter: number?)
	local folder = getVfxFolder()
	local targetDiameter = maxDiameter or 2.8
	local orb = createVfxPart(Enum.PartType.Ball, Vector3.new(0.9, 0.9, 0.9), palette.core, 0.1)
	orb.CFrame = CFrame.new(position)
	orb.Parent = folder
	Debris:AddItem(orb, 0.3)

	local startedAt = os.clock()
	local duration = 0.16

	addEffect(function(now: number): boolean
		if not orb.Parent then
			return false
		end
		local alpha = math.clamp((now - startedAt) / duration, 0, 1)
		local eased = 1 - (1 - alpha) * (1 - alpha)
		local diameter = 0.9 + (targetDiameter - 0.9) * eased
		orb.Size = Vector3.new(diameter, diameter, diameter)
		orb.Transparency = 0.1 + 0.9 * alpha
		orb.Color = palette.core:Lerp(palette.primary, alpha)
		return alpha < 1
	end, function()
		if orb.Parent then
			orb:Destroy()
		end
	end)
end

local function spawnExplosion(center: Vector3, radius: number, palette: ElementPalette)
	local folder = getVfxFolder()
	local maxRingDiameter = math.max(8, radius * 2)
	local maxCoreDiameter = math.clamp(radius * 0.95, 3.8, 10)

	local ring = createVfxPart(Enum.PartType.Cylinder, Vector3.new(0.18, 2.4, 2.4), palette.primary, 0.35)
	ring.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = folder
	Debris:AddItem(ring, 0.45)

	local core = createVfxPart(Enum.PartType.Ball, Vector3.new(1.6, 1.6, 1.6), palette.core, 0.12)
	core.CFrame = CFrame.new(center)
	core.Parent = folder
	Debris:AddItem(core, 0.45)

	local startedAt = os.clock()
	local duration = 0.28

	addEffect(function(now: number): boolean
		if not ring.Parent or not core.Parent then
			return false
		end
		local alpha = math.clamp((now - startedAt) / duration, 0, 1)
		local eased = 1 - (1 - alpha) * (1 - alpha)

		local ringDiam = 2.4 + (maxRingDiameter - 2.4) * eased
		ring.Size = Vector3.new(0.18, ringDiam, ringDiam)
		ring.Transparency = 0.35 + 0.65 * alpha
		ring.Color = palette.primary:Lerp(palette.secondary, alpha)

		local coreAlpha = math.clamp(alpha / 0.85, 0, 1)
		local coreDiam = 1.6 + (maxCoreDiameter - 1.6) * eased
		core.Size = Vector3.new(coreDiam, coreDiam, coreDiam)
		core.Transparency = 0.12 + 0.88 * coreAlpha
		core.Color = palette.core:Lerp(palette.primary, coreAlpha)

		return alpha < 1
	end, function()
		if ring.Parent then
			ring:Destroy()
		end
		if core.Parent then
			core:Destroy()
		end
	end)
end

local function spawnBeam(startPos: Vector3, endPos: Vector3, palette: ElementPalette, widthScale: number?)
	local folder = getVfxFolder()
	local scale = widthScale or 1
	local container = createAnchorPart(startPos)
	container.Parent = folder
	Debris:AddItem(container, 0.55)

	local att0 = Instance.new("Attachment")
	att0.Position = Vector3.zero
	att0.Parent = container

	local att1 = Instance.new("Attachment")
	att1.Position = endPos - startPos
	att1.Parent = container

	local outerBeam = Instance.new("Beam")
	outerBeam.Attachment0 = att0
	outerBeam.Attachment1 = att1
	outerBeam.Color = palette.beamSequence
	outerBeam.LightEmission = 1
	outerBeam.LightInfluence = 0
	outerBeam.FaceCamera = true
	outerBeam.Segments = 1
	outerBeam.Width0 = 1.4 * scale
	outerBeam.Width1 = 2.6 * scale
	outerBeam.Transparency = NumberSequence.new(0.05)
	outerBeam.Parent = container

	local innerBeam = Instance.new("Beam")
	innerBeam.Attachment0 = att0
	innerBeam.Attachment1 = att1
	innerBeam.Color = palette.coreSequence
	innerBeam.LightEmission = 1
	innerBeam.LightInfluence = 0
	innerBeam.FaceCamera = true
	innerBeam.Segments = 1
	innerBeam.Width0 = 0.55 * scale
	innerBeam.Width1 = 0.95 * scale
	innerBeam.Transparency = NumberSequence.new(0)
	innerBeam.Parent = container

	-- Directional pulse traveling along the beam so hit direction is unmistakable
	local pulseOrb = createVfxPart(
		Enum.PartType.Ball,
		Vector3.new(1.1 * scale, 1.1 * scale, 1.1 * scale),
		palette.core,
		0.05
	)
	pulseOrb.CFrame = CFrame.new(startPos)
	pulseOrb.Parent = container

	local startedAt = os.clock()
	local duration = 0.35
	local pulseDuration = 0.16

	addEffect(function(now: number): boolean
		if not container.Parent then
			return false
		end
		local elapsed = now - startedAt
		local alpha = math.clamp(elapsed / duration, 0, 1)
		local widthFactor = 1 - 0.5 * alpha
		outerBeam.Transparency = NumberSequence.new(0.05 + 0.95 * alpha)
		outerBeam.Width0 = 1.4 * scale * widthFactor
		outerBeam.Width1 = 2.6 * scale * widthFactor

		local coreAlpha = math.clamp(alpha * 1.1, 0, 1)
		innerBeam.Transparency = NumberSequence.new(coreAlpha)
		innerBeam.Width0 = 0.55 * scale * widthFactor
		innerBeam.Width1 = 0.95 * scale * widthFactor

		if pulseOrb.Parent then
			local pAlpha = math.clamp(elapsed / pulseDuration, 0, 1)
			pulseOrb.CFrame = CFrame.new(startPos:Lerp(endPos, pAlpha))
			pulseOrb.Transparency = if pAlpha >= 1 then 1 else 0.05 + 0.5 * pAlpha
		end

		return alpha < 1
	end, function()
		if container.Parent then
			container:Destroy()
		end
	end)
end

local function spawnChainArc(
	fromPos: Vector3,
	toPos: Vector3,
	palette: ElementPalette,
	delaySeconds: number,
	hopIndex: number,
	onArrive: (() -> ())?
)
	local folder = getVfxFolder()
	local startPos = fromPos + Vector3.new(0, 0.6, 0)
	local endPos = toPos + Vector3.new(0, 0.6, 0)
	local delta = endPos - startPos
	local dist = delta.Magnitude
	local dir = if dist > 1e-4 then delta.Unit else Vector3.new(0, 0, 1)
	local up = Vector3.new(0, 1, 0)
	local side = dir:Cross(up)
	if side.Magnitude <= 1e-4 then
		side = Vector3.new(1, 0, 0)
	else
		side = side.Unit
	end

	local arcOffset = math.clamp(dist * 0.14, 0.8, 2.2)
	local sign1 = if hopIndex % 2 == 0 then 1 else -1
	local sign2 = -sign1
	local points = {
		startPos,
		startPos:Lerp(endPos, 0.33) + side * (arcOffset * sign1) + up * (arcOffset * 0.65),
		startPos:Lerp(endPos, 0.67) + side * (arcOffset * sign2) + up * (arcOffset * 0.85),
		endPos,
	}

	local container = createAnchorPart(startPos)
	container.Parent = folder
	Debris:AddItem(container, math.max(0.5, delaySeconds + 0.45))

	local attachments: { Attachment } = {}
	for _, point in points do
		local att = Instance.new("Attachment")
		-- Parent first: WorldPosition on an unparented attachment is stored as a local offset, which put
		-- the arc far away from the enemies (container sits at startPos, so the offset doubled).
		att.Parent = container
		att.WorldPosition = point
		table.insert(attachments, att)
	end

	local outerBeams: { Beam } = {}
	local coreBeams: { Beam } = {}
	for index = 1, #attachments - 1 do
		local outer = Instance.new("Beam")
		outer.Attachment0 = attachments[index]
		outer.Attachment1 = attachments[index + 1]
		outer.Color = palette.beamSequence
		outer.LightEmission = 1
		outer.LightInfluence = 0
		outer.FaceCamera = true
		outer.Width0 = 0.75
		outer.Width1 = 0.75
		outer.Transparency = NumberSequence.new(0.08)
		outer.Enabled = delaySeconds <= 0
		outer.Parent = container
		table.insert(outerBeams, outer)

		local inner = Instance.new("Beam")
		inner.Attachment0 = attachments[index]
		inner.Attachment1 = attachments[index + 1]
		inner.Color = palette.coreSequence
		inner.LightEmission = 1
		inner.LightInfluence = 0
		inner.FaceCamera = true
		inner.Width0 = 0.28
		inner.Width1 = 0.28
		inner.Transparency = NumberSequence.new(0)
		inner.Enabled = delaySeconds <= 0
		inner.Parent = container
		table.insert(coreBeams, inner)
	end

	local createdAt = os.clock()
	local activeAt = createdAt + math.max(0, delaySeconds)
	local duration = 0.22
	local flashed = false

	addEffect(function(now: number): boolean
		if not container.Parent then
			return false
		end
		if now < activeAt then
			return true
		end
		if not flashed then
			flashed = true
			for _, b in outerBeams do
				b.Enabled = true
			end
			for _, b in coreBeams do
				b.Enabled = true
			end
			spawnImpactFlash(endPos, palette, 2.2)
			if onArrive then
				onArrive()
			end
		end

		local alpha = math.clamp((now - activeAt) / duration, 0, 1)
		local outerTrans = NumberSequence.new(0.08 + 0.92 * alpha)
		local innerTrans = NumberSequence.new(alpha)
		for _, b in outerBeams do
			b.Transparency = outerTrans
			b.Width0 = 0.75 * (1 - 0.4 * alpha)
			b.Width1 = 0.75 * (1 - 0.4 * alpha)
		end
		for _, b in coreBeams do
			b.Transparency = innerTrans
		end
		return alpha < 1
	end, function()
		if container.Parent then
			container:Destroy()
		end
	end)
end

local function spawnProjectile(
	origin: Vector3,
	targetPos: Vector3,
	palette: ElementPalette,
	speed: number?,
	arcOffset: number?,
	onArrive: (() -> ())?
): number
	local folder = getVfxFolder()
	local startPos = origin + Vector3.new(0, 1.0, 0)
	local endPos = targetPos + Vector3.new(0, 0.4, 0)
	local delta = endPos - startPos
	local distance = delta.Magnitude
	local effectiveSpeed = math.max(40, speed or 135)
	local duration = math.clamp(distance / effectiveSpeed, 0.06, 0.45)
	local lateral = arcOffset or 0
	local sideVec = if distance > 1e-4 then delta.Unit:Cross(Vector3.new(0, 1, 0)) else Vector3.new(1, 0, 0)
	if sideVec.Magnitude <= 1e-4 then
		sideVec = Vector3.new(1, 0, 0)
	else
		sideVec = sideVec.Unit
	end

	local orb = createVfxPart(Enum.PartType.Ball, Vector3.new(1.65, 1.65, 1.65), palette.primary, 0.05)
	orb.CFrame = CFrame.lookAt(startPos, if distance > 1e-4 then endPos else startPos + Vector3.new(0, 0, -1))
	orb.Parent = folder
	Debris:AddItem(orb, duration + 0.3)

	local core = createVfxPart(Enum.PartType.Ball, Vector3.new(0.88, 0.88, 0.88), palette.core, 0)
	core.Anchored = false
	core.CFrame = orb.CFrame
	core.Parent = orb

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = orb
	weld.Part1 = core
	weld.Parent = orb

	local glow = Instance.new("PointLight")
	glow.Color = palette.primary
	glow.Brightness = 1.6
	glow.Range = 9
	glow.Parent = orb

	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.6, 0)
	a0.Parent = orb

	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.6, 0)
	a1.Parent = orb

	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = palette.beamSequence
	trail.Transparency = TRAIL_TRANSPARENCY
	trail.LightEmission = 1
	trail.Lifetime = 0.14
	trail.MinLength = 0.08
	trail.Parent = orb

	local startedAt = os.clock()
	local arrived = false

	addEffect(function(now: number): boolean
		if not orb.Parent then
			return false
		end
		local alpha = math.clamp((now - startedAt) / duration, 0, 1)
		local arcCurve = if lateral ~= 0 then sideVec * (lateral * math.sin(alpha * math.pi)) else Vector3.zero
		local pos = startPos:Lerp(endPos, alpha) + arcCurve
		local lookAhead = math.min(1, alpha + 0.05)
		local nextCurve = if lateral ~= 0 then sideVec * (lateral * math.sin(lookAhead * math.pi)) else Vector3.zero
		local nextPos = startPos:Lerp(endPos, lookAhead) + nextCurve
		if (nextPos - pos).Magnitude > 1e-4 then
			orb.CFrame = CFrame.lookAt(pos, nextPos)
		elseif (endPos - pos).Magnitude > 1e-4 then
			orb.CFrame = CFrame.lookAt(pos, endPos)
		else
			orb.CFrame = CFrame.new(pos)
		end
		if alpha >= 1 then
			if not arrived then
				arrived = true
				spawnImpactFlash(endPos, palette, 2.6)
				if onArrive then
					onArrive()
				end
			end
			return false
		end
		return true
	end, function()
		if orb.Parent then
			orb:Destroy()
		end
	end)

	return duration
end

local function resolveCasterGroundPosition(casterUserId: number, fallbackOrigin: Vector3): (Vector3, boolean)
	local caster = Players:GetPlayerByUserId(casterUserId)
	local character = if caster then caster.Character else nil
	if not character then
		return fallbackOrigin - Vector3.new(0, 2.8, 0), false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health <= 0 then
		return fallbackOrigin - Vector3.new(0, 2.8, 0), false
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not rootPart or not rootPart:IsA("BasePart") then
		return fallbackOrigin - Vector3.new(0, 2.8, 0), true
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local folder = getVfxFolder()
	params.FilterDescendantsInstances = { folder, character }

	local hit = Workspace:Raycast(rootPart.Position, Vector3.new(0, -14, 0), params)
	if hit then
		return hit.Position + Vector3.new(0, 0.08, 0), true
	end
	return rootPart.Position - Vector3.new(0, 2.8, 0), true
end

local function spawnWard(casterUserId: number, origin: Vector3, radius: number, duration: number, palette: ElementPalette)
	local previous = activeWards[casterUserId]
	if previous then
		previous.cancel()
		activeWards[casterUserId] = nil
	end

	local folder = getVfxFolder()
	local groundPos = resolveCasterGroundPosition(casterUserId, origin)

	local ringRoot = createAnchorPart(groundPos)
	ringRoot.Parent = folder
	Debris:AddItem(ringRoot, duration + 0.6)

	local disc = createVfxPart(
		Enum.PartType.Cylinder,
		Vector3.new(0.08, radius * 2, radius * 2),
		palette.primary,
		0.84
	)
	disc.CFrame = CFrame.new(groundPos) * CFrame.Angles(0, 0, math.rad(90))
	disc.Parent = folder
	Debris:AddItem(disc, duration + 0.6)

	local attachments: { Attachment } = {}
	for index = 1, WARD_SEGMENTS do
		local theta = ((index - 1) / WARD_SEGMENTS) * math.pi * 2
		local att = Instance.new("Attachment")
		att.Position = Vector3.new(math.cos(theta) * radius, 0.06, math.sin(theta) * radius)
		att.Parent = ringRoot
		table.insert(attachments, att)
	end

	local ringBeams: { Beam } = {}
	for index = 1, WARD_SEGMENTS do
		local nextIndex = if index == WARD_SEGMENTS then 1 else index + 1
		local beam = Instance.new("Beam")
		beam.Attachment0 = attachments[index]
		beam.Attachment1 = attachments[nextIndex]
		beam.Color = palette.beamSequence
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.FaceCamera = true
		beam.Width0 = 0.34
		beam.Width1 = 0.34
		beam.Transparency = NumberSequence.new(0.18)
		beam.Parent = ringRoot
		table.insert(ringBeams, beam)
	end

	local startedAt = os.clock()
	local totalDuration = math.max(0.5, duration)
	local fadeSeconds = 0.25
	local cancelled = false

	local handle: WardHandle = {
		startedAt = startedAt,
		sawShieldActive = false,
		cancel = function()
			cancelled = true
		end,
	}
	activeWards[casterUserId] = handle

	addEffect(function(now: number): boolean
		if cancelled or not ringRoot.Parent or not disc.Parent then
			return false
		end
		local elapsed = now - startedAt
		if elapsed >= totalDuration then
			return false
		end

		local nextGround, alive = resolveCasterGroundPosition(casterUserId, origin)
		if not alive then
			return false
		end

		local angle = elapsed * 0.45
		ringRoot.CFrame = CFrame.new(nextGround) * CFrame.Angles(0, angle, 0)
		disc.CFrame = CFrame.new(nextGround) * CFrame.Angles(0, 0, math.rad(90))

		local remaining = totalDuration - elapsed
		local fadeRatio = if remaining < fadeSeconds then math.clamp(remaining / fadeSeconds, 0, 1) else 1
		local pulse = 0.03 * math.sin(elapsed * 4)

		disc.Transparency = 1 - (0.16 + pulse) * fadeRatio
		local beamTrans = NumberSequence.new(1 - 0.82 * fadeRatio)
		for _, beam in ringBeams do
			beam.Transparency = beamTrans
		end

		return true
	end, function()
		if activeWards[casterUserId] == handle then
			activeWards[casterUserId] = nil
		end
		if ringRoot.Parent then
			ringRoot:Destroy()
		end
		if disc.Parent then
			disc:Destroy()
		end
	end)
end

local function triggerHitFeedback(hit: SpellVfxHit, palette: ElementPalette)
	HitFeedbackController.TriggerHit(hit.targetId, hit.position, hit.damage, hit.isCrit, palette.core)
end

local function isWithinRenderDistance(origin: Vector3): boolean
	local camera = Workspace.CurrentCamera
	if not camera then
		return true
	end
	return (camera.CFrame.Position - origin).Magnitude <= MAX_RENDER_DISTANCE
end

local function playSpellVfx(payload: SpellVfxPayload)
	if not isWithinRenderDistance(payload.origin) then
		return
	end

	local palette = getPalette(payload.element)

	if payload.deliveryMode == "self" then
		spawnWard(
			payload.casterUserId,
			payload.origin,
			payload.wardRadius or 6,
			payload.wardDuration or 6,
			palette
		)
		return
	end

	local chainLinks: { SpellVfxLink } = payload.chainLinks or {}
	local aoeRadius = payload.aoeRadius or 0
	local hits: { SpellVfxHit } = payload.hits or {}
	local hitFired: { [number]: boolean } = {}

	local function fireHitsNear(pos: Vector3, maxDist: number, maxCount: number?)
		local fired = 0
		for index, hit in hits do
			if not hitFired[index] and (hit.position - pos).Magnitude <= maxDist then
				hitFired[index] = true
				triggerHitFeedback(hit, palette)
				fired += 1
				if maxCount and fired >= maxCount then
					break
				end
			end
		end
	end

	local function fireRemainingHits()
		for index, hit in hits do
			if not hitFired[index] then
				hitFired[index] = true
				triggerHitFeedback(hit, palette)
			end
		end
	end

	local function triggerChains(baseDelay: number)
		for hopIndex, link in chainLinks do
			spawnChainArc(link.from, link.to, palette, baseDelay + (hopIndex - 1) * 0.07, hopIndex, function()
				fireHitsNear(link.to, 0.5)
				if aoeRadius > 0 then
					spawnExplosion(link.to + Vector3.new(0, 0.2, 0), aoeRadius, palette)
					fireHitsNear(link.to, aoeRadius + 1)
				end
				if hopIndex == #chainLinks then
					fireRemainingHits()
				end
			end)
		end
	end

	if payload.deliveryMode == "line" then
		local startPos = payload.origin + Vector3.new(0, 1.0, 0)
		local endPos = (payload.lineEnd or payload.origin) + Vector3.new(0, 0.4, 0)
		spawnBeam(startPos, endPos, palette, 1)

		if payload.directTargets then
			for _, splitPos in payload.directTargets do
				spawnBeam(startPos, splitPos + Vector3.new(0, 0.4, 0), palette, 0.65)
				spawnImpactFlash(splitPos + Vector3.new(0, 0.4, 0), palette, 2.2)
				fireHitsNear(splitPos, 0.5)
			end
		end

		if payload.lineHits then
			for _, hitPos in payload.lineHits do
				spawnImpactFlash(hitPos + Vector3.new(0, 0.4, 0), palette, 2.6)
				fireHitsNear(hitPos, 0.5)
			end
		end

		if aoeRadius > 0 then
			if payload.lineHits then
				for _, hitPos in payload.lineHits do
					spawnExplosion(hitPos + Vector3.new(0, 0.2, 0), aoeRadius, palette)
					fireHitsNear(hitPos, aoeRadius + 1)
				end
			end
			if payload.directTargets then
				for _, splitPos in payload.directTargets do
					spawnExplosion(splitPos + Vector3.new(0, 0.2, 0), aoeRadius, palette)
					fireHitsNear(splitPos, aoeRadius + 1)
				end
			end
		end

		if #chainLinks > 0 then
			triggerChains(0.05)
		else
			fireRemainingHits()
		end
		return
	end

	-- Payload events (Ward, Projectile, Beam): no flying bullet, only impact, explosion and chain arcs.
	if payload.skipProjectile then
		for _, pos in payload.directTargets or {} do
			spawnImpactFlash(pos + Vector3.new(0, 0.4, 0), palette, 2.4)
			if aoeRadius > 0 then
				spawnExplosion(pos + Vector3.new(0, 0.2, 0), aoeRadius, palette)
				fireHitsNear(pos, aoeRadius + 1)
			else
				fireHitsNear(pos, 0.5)
			end
		end
		if #chainLinks > 0 then
			triggerChains(0)
		else
			fireRemainingHits()
		end
		return
	end

	-- Projectile delivery ("single")
	local targets = payload.directTargets or {}
	if #targets == 0 then
		fireRemainingHits()
		return
	end

	local chainsTriggered = false
	local remainingProjectiles = #targets
	local speed = payload.projectileSpeed or 135
	for index, targetPos in targets do
		local isPrimary = index == 1
		local fanSpread = if #targets > 1 then (index - ((#targets + 1) / 2)) * 2.2 else 0
		spawnProjectile(payload.origin, targetPos, palette, speed, fanSpread, function()
			remainingProjectiles -= 1
			fireHitsNear(targetPos, 0.5, 1)
			if aoeRadius > 0 then
				spawnExplosion(targetPos + Vector3.new(0, 0.2, 0), aoeRadius, palette)
				fireHitsNear(targetPos, aoeRadius + 1)
			end
			if isPrimary and #chainLinks > 0 and not chainsTriggered then
				chainsTriggered = true
				triggerChains(0)
			elseif remainingProjectiles <= 0 and #chainLinks == 0 then
				fireRemainingHits()
			end
		end)
	end
end

function SpellVfxController.Start(remotes: Folder)
	local spellVfxRemote = remotes:WaitForChild("SpellVfx") :: RemoteEvent
	local combatStateRemote = remotes:WaitForChild("CombatState") :: RemoteEvent
	local localPlayer = Players.LocalPlayer

	spellVfxRemote.OnClientEvent:Connect(function(payload: SpellVfxPayload)
		if typeof(payload) ~= "table" then
			return
		end
		playSpellVfx(payload)
	end)

	combatStateRemote.OnClientEvent:Connect(function(state: CombatSnapshot)
		local ward = activeWards[localPlayer.UserId]
		if not ward then
			return
		end
		if state.shield > 0 and state.shieldRemaining > 0 then
			ward.sawShieldActive = true
		elseif ward.sawShieldActive or (os.clock() - ward.startedAt) > 0.35 then
			ward.cancel()
		end
	end)
end

return SpellVfxController
