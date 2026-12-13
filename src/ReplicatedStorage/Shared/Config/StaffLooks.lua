--!strict

--[[
	Looks of staves (placeholder greybox, replaced by real models later). Data only.
	A real model can replace a look without code changes: put a Model named like the staff id
	(e.g. "starter_staff") with a PrimaryPart called "Handle" into ReplicatedStorage/Assets/Staves.
	castAnimationId: Roblox animation asset id played when a spell is cast ("" = no animation yet).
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

StaffLooks.castAnimationId = ""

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
