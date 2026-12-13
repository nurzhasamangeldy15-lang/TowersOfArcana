--!strict

--[[
	Looks of staves (placeholder greybox, replaced by real models later). Data only.
	A real model can replace a look without code changes: put a Model named like the staff id
	(e.g. "starter_staff") with a PrimaryPart called "Handle" into ReplicatedStorage/Assets/Staves.
	animations: Roblox animation asset ids (idle, cast, run, equip); "" = not made yet, a temporary procedural pose is used.
]]

export type Look = {
	length: number,
	shaftColor: Color3,
	capColor: Color3,
	crystalColor: Color3,
	glowRange: number,
	glowBrightness: number,
}

local StaffLooks = {}

-- Grip: the hand holds the staff this far from its lower end (studs), and it leans slightly forward.
StaffLooks.gripFromBottom = 2
StaffLooks.gripTiltDegrees = 12

-- Animation asset ids (made in the Animation Editor). "" = not made yet; the temporary procedural pose is used.
StaffLooks.animations = {
	idle = "", -- looped, holding the staff
	cast = "",
	run = "", -- looped while moving
	equip = "", -- drawing the staff from the back
}

-- Temporary pose until the real animations exist: the right arm holds the staff a little forward
-- and thrusts forward when a spell is cast. Angles in degrees around the shoulder.
StaffLooks.proceduralPose = { enabled = true, holdDegrees = 28, castDegrees = 78, castSeconds = 0.16 }

-- Where the staff rests on the back (stowed): offset from the torso and a diagonal tilt.
StaffLooks.back = { offset = Vector3.new(0.4, 0.2, 0.75), tiltDegrees = 35 }

StaffLooks.defs = {
	-- Neutral beginner staff: wooden shaft, metal cap, small blue crystal, faint glow. No Order symbols.
	starter_staff = {
		length = 6,
		shaftColor = Color3.fromRGB(102, 70, 44),
		capColor = Color3.fromRGB(150, 152, 158),
		crystalColor = Color3.fromRGB(110, 190, 255),
		glowRange = 7,
		glowBrightness = 0.8,
	},
} :: { [string]: Look }

StaffLooks.fallbackId = "starter_staff"

return StaffLooks
