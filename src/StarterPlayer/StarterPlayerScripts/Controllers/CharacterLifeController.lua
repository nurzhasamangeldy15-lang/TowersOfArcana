--!strict

--[[
	Client-side procedural character animation controller (Stage B+ visual polish):
	Brings all Refuge NPCs, Siege defenders, Enemies, and Bosses to life at 60 FPS using articulated sub-models:
	  - RigHead: subtle idle look + smooth tracking toward the nearby player (NPCs look at you!).
	  - RigTorso: natural breathing rise/fall & subtle torso twist.
	  - RigLeftArm / RigRightArm: relaxed combat/idle arm sway + staff/lantern motion.
	  - RigCape: gentle wind ripple.
	  - RigOrbits: continuous rotation of floating shards (Shadow / Cindermote).
	  - RigRootHover: smooth hovering bob for spectral enemies (Shadow).
	Purely visual (client-only PivotTo on anchored parts; never alters server positions or hitboxes).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CharacterLifeController = {}

local MAX_ANIMATE_DISTANCE = 150
local LOOK_AT_PLAYER_DISTANCE = 26

type RigPart = {
	model: Model,
	basePivot: CFrame,
}

type MotorJoint = {
	motor: Motor6D,
	baseC0: CFrame,
}

type TrackedRig = {
	rootModel: Model,
	kind: string,
	phaseSeed: number,
	baseModelPivot: CFrame,
	head: RigPart?,
	torso: RigPart?,
	leftArm: RigPart?,
	rightArm: RigPart?,
	cape: RigPart?,
	orbits: RigPart?,
	crystal: RigPart?,
	r15Head: BasePart?,
	neck: MotorJoint?,
	waist: MotorJoint?,
	leftShoulder: MotorJoint?,
	rightShoulder: MotorJoint?,
	rightElbow: MotorJoint?,
}

local tracked: { [Model]: TrackedRig } = {}

local function wrapRigPart(parent: Model, childName: string): RigPart?
	local child = parent:FindFirstChild(childName)
	if child and child:IsA("Model") and child.PrimaryPart then
		return {
			model = child,
			basePivot = child:GetPivot(),
		}
	end
	return nil
end

local function wrapMotor(parent: Model, motorName: string): MotorJoint?
	for _, desc in parent:GetDescendants() do
		if desc:IsA("Motor6D") and (desc.Name == motorName or string.find(desc.Name, motorName, 1, true) ~= nil) then
			return {
				motor = desc,
				baseC0 = desc.C0,
			}
		end
	end
	return nil
end

local function findR15Head(instance: Model): BasePart?
	local attr = instance:GetAttribute("HeadPartName")
	if typeof(attr) == "string" then
		local byAttr = instance:FindFirstChild(attr, true)
		if byAttr and byAttr:IsA("BasePart") then
			return byAttr
		end
	end
	local direct = instance:FindFirstChild("Head", true)
	if direct and direct:IsA("BasePart") then
		return direct
	end
	return nil
end

local function registerModel(instance: Instance)
	if not instance:IsA("Model") then
		return
	end
	local rigKind = instance:GetAttribute("AnimatedRig")
	if typeof(rigKind) ~= "string" then
		return
	end
	if tracked[instance] then
		return
	end

	-- Compute deterministic phase offset from world position so nearby characters don't breathe in unison
	local pivot = instance:GetPivot()
	local seed = (pivot.Position.X * 0.37 + pivot.Position.Z * 0.71) % (math.pi * 2)

	tracked[instance] = {
		rootModel = instance,
		kind = rigKind,
		phaseSeed = seed,
		baseModelPivot = pivot,
		head = wrapRigPart(instance, "RigHead"),
		torso = wrapRigPart(instance, "RigTorso"),
		leftArm = wrapRigPart(instance, "RigLeftArm"),
		rightArm = wrapRigPart(instance, "RigRightArm"),
		cape = wrapRigPart(instance, "RigCape"),
		orbits = wrapRigPart(instance, "RigOrbits"),
		crystal = wrapRigPart(instance, "RigCrystal"),
		r15Head = if rigKind == "r15_npc" then findR15Head(instance) else nil,
		neck = if rigKind == "r15_npc" then wrapMotor(instance, "Neck") else nil,
		waist = if rigKind == "r15_npc" then wrapMotor(instance, "Waist") else nil,
		leftShoulder = if rigKind == "r15_npc" then wrapMotor(instance, "LeftShoulder") else nil,
		rightShoulder = if rigKind == "r15_npc" then wrapMotor(instance, "RightShoulder") else nil,
		rightElbow = if rigKind == "r15_npc" then wrapMotor(instance, "RightElbow") else nil,
	}
end

local function unregisterModel(instance: Instance)
	if instance:IsA("Model") and tracked[instance] then
		tracked[instance] = nil
	end
end

local function scanFolder(container: Instance)
	for _, desc in container:GetDescendants() do
		if desc:IsA("Model") and desc:GetAttribute("AnimatedRig") ~= nil then
			registerModel(desc)
		end
	end
end

local function applyOffset(rigPart: RigPart?, offset: CFrame)
	if rigPart and rigPart.model.Parent then
		rigPart.model:PivotTo(rigPart.basePivot * offset)
	end
end

function CharacterLifeController.Start(_remotes: Folder)
	local localPlayer = Players.LocalPlayer

	scanFolder(Workspace)

	Workspace.DescendantAdded:Connect(function(desc: Instance)
		if desc:IsA("Model") then
			if desc:GetAttribute("AnimatedRig") ~= nil then
				registerModel(desc)
			end
			desc:GetAttributeChangedSignal("AnimatedRig"):Connect(function()
				registerModel(desc)
			end)
			desc:GetAttributeChangedSignal("RigCalibrated"):Connect(function()
				tracked[desc] = nil
				registerModel(desc)
			end)
		end
	end)

	Workspace.DescendantRemoving:Connect(unregisterModel)

	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local camera = Workspace.CurrentCamera
		local camPos = if camera then camera.CFrame.Position else nil

		local playerChar = localPlayer.Character
		local playerHead = if playerChar then (playerChar:FindFirstChild("Head") or playerChar:FindFirstChild("HumanoidRootPart")) else nil
		local playerPos = if playerHead and playerHead:IsA("BasePart") then playerHead.Position else nil

		for model, rig in tracked do
			if not model.Parent then
				tracked[model] = nil
				continue
			end

			local originPos = rig.baseModelPivot.Position
			if camPos and (camPos - originPos).Magnitude > MAX_ANIMATE_DISTANCE then
				continue
			end

			local t = now + rig.phaseSeed
			local breath = math.sin(t * 2.0)
			local sway = math.sin(t * 1.15)
			local swayCos = math.cos(t * 1.35)

			-- Authentic Roblox R15 NPC animation via Motor6D joints (breathing, staff pose, head tracking)
			if rig.kind == "r15_npc" then
				if rig.waist and rig.waist.motor.Parent then
					rig.waist.motor.C0 = rig.waist.baseC0 * CFrame.new(0, breath * 0.025, 0) * CFrame.Angles(math.rad(breath * 1.4), math.rad(sway * 1.5), 0)
				end
				if rig.leftShoulder and rig.leftShoulder.motor.Parent then
					rig.leftShoulder.motor.C0 = rig.leftShoulder.baseC0 * CFrame.Angles(math.rad(sway * 2.8), 0, math.rad(-3 + swayCos * 1.5))
				end
				if rig.rightShoulder and rig.rightShoulder.motor.Parent then
					rig.rightShoulder.motor.C0 = rig.rightShoulder.baseC0 * CFrame.Angles(math.rad(16 - sway * 1.5), 0, math.rad(6 + swayCos * 1.0))
				end
				if rig.rightElbow and rig.rightElbow.motor.Parent then
					rig.rightElbow.motor.C0 = rig.rightElbow.baseC0 * CFrame.Angles(math.rad(18 + breath * 1.5), 0, 0)
				end
				if rig.neck and rig.neck.motor.Parent then
					local headYaw = math.rad(math.sin(t * 0.65) * 7)
					local headPitch = math.rad(breath * 1.8)
					if playerPos and rig.r15Head and rig.r15Head.Parent then
						local headCf = rig.r15Head.CFrame
						local delta = playerPos - headCf.Position
						local flatDist = Vector3.new(delta.X, 0, delta.Z).Magnitude
						if flatDist > 1.5 and flatDist <= LOOK_AT_PLAYER_DISTANCE then
							local localDelta = rig.baseModelPivot:VectorToObjectSpace(delta.Unit)
							headYaw = math.clamp(math.atan2(-localDelta.X, -localDelta.Z), math.rad(-46), math.rad(46))
							headPitch = math.clamp(math.asin(math.clamp(localDelta.Y, -0.5, 0.5)), math.rad(-20), math.rad(20))
						end
					end
					rig.neck.motor.C0 = rig.neck.baseC0 * CFrame.Angles(headPitch, headYaw, 0)
				end
				continue
			end

			local isHovering = rig.kind == "hovering"
			local isGolem = rig.kind == "golem"
			local isBoss = rig.kind == "boss"

			local breathSpeed = if isGolem then 1.4 elseif isBoss then 1.6 elseif isHovering then 2.4 else 2.0
			local breathAmp = if isGolem then 0.14 elseif isBoss then 0.12 elseif isHovering then 0.38 else 0.055
			breath = math.sin(t * breathSpeed)

			local rootDy = if isHovering then breath * breathAmp else 0
			local torsoDy = if isHovering then rootDy else breath * breathAmp
			local torsoPitch = math.rad(breath * (if isGolem then 2.2 else 1.2))
			local torsoYaw = math.rad(sway * (if isBoss then 2.5 else 1.5))

			applyOffset(rig.torso, CFrame.new(0, torsoDy, 0) * CFrame.Angles(torsoPitch, torsoYaw, 0))

			-- Head animation: smooth tracking toward player for NPCs + subtle ambient glance
			if rig.head and rig.head.model.Parent then
				local headYaw = math.rad(math.sin(t * 0.65) * 8)
				local headPitch = math.rad(breath * 2.0)

				if rig.kind == "npc" and playerPos then
					local headPos = rig.head.basePivot.Position
					local delta = playerPos - headPos
					local flatDist = Vector3.new(delta.X, 0, delta.Z).Magnitude
					if flatDist > 1.5 and flatDist <= LOOK_AT_PLAYER_DISTANCE then
						local localDelta = rig.head.basePivot:VectorToObjectSpace(delta.Unit)
						-- Head local forward is -Z
						local targetYaw = math.clamp(math.atan2(-localDelta.X, -localDelta.Z), math.rad(-48), math.rad(48))
						local targetPitch = math.clamp(math.asin(math.clamp(localDelta.Y, -0.5, 0.5)), math.rad(-22), math.rad(22))
						headYaw = targetYaw
						headPitch = targetPitch
					end
				end

				rig.head.model:PivotTo(rig.head.basePivot * CFrame.new(0, torsoDy * 1.05, 0) * CFrame.Angles(headPitch, headYaw, 0))
			end

			-- Arms: opposite natural idle sway + subtle lift
			local armAmp = if isHovering then 7 else (if isGolem then 4 else 3.2)
			applyOffset(rig.leftArm, CFrame.new(0, torsoDy * 0.85, 0) * CFrame.Angles(math.rad(sway * armAmp), 0, math.rad(-2.5 + swayCos * 1.8)))
			applyOffset(rig.rightArm, CFrame.new(0, torsoDy * 0.85, 0) * CFrame.Angles(math.rad(-sway * armAmp * 0.6), 0, math.rad(2.5 - swayCos * 1.4)))

			-- Cape wind ripple
			applyOffset(rig.cape, CFrame.new(0, torsoDy * 0.7, 0) * CFrame.Angles(math.rad(2.5 + math.sin(t * 2.6) * 3.0), math.rad(swayCos * 2.0), 0))

			-- Rotating orbiting crystal shards (Shadow / Cindermote)
			if rig.orbits and rig.orbits.model.Parent then
				rig.orbits.model:PivotTo(rig.orbits.basePivot * CFrame.new(0, torsoDy * 0.5, 0) * CFrame.Angles(0, t * 1.4, math.sin(t) * 0.12))
			end

			-- Spinning staff / golem crystals
			if rig.crystal and rig.crystal.model.Parent then
				rig.crystal.model:PivotTo(rig.crystal.basePivot * CFrame.new(0, torsoDy * 0.85 + math.sin(t * 3.2) * 0.08, 0) * CFrame.Angles(0, t * 1.6, 0))
			end
		end
	end)
end

return CharacterLifeController
