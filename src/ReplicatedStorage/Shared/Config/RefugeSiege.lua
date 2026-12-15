--!strict

export type WaveDef = {
	waveNumber: number,
	enemies: { string },
	offsets: { Vector3 },
}

local RefugeSiege = {}

RefugeSiege.ARENA_SIZE = Vector3.new(160, 4, 160)
RefugeSiege.WALL_HEIGHT = 18
RefugeSiege.WALL_THICKNESS = 4
RefugeSiege.GATE_WIDTH = 28

RefugeSiege.PLAYER_SPAWN_OFFSET = Vector3.new(0, 3.5, -20)
RefugeSiege.GATE_CENTER_OFFSET = Vector3.new(0, 0, 60)
RefugeSiege.HUB_RETURN_CFRAME = CFrame.new(-520, 3.5, 0)

RefugeSiege.BOSS_ID = "rift_commander"
RefugeSiege.BOSS_SPAWN_OFFSET = Vector3.new(0, 4.2, 26)
RefugeSiege.BOSS_ATTACK_INTERVAL = 4.2
RefugeSiege.BOSS_CIRCLE_RADIUS = 13
RefugeSiege.BOSS_CIRCLE_TELEGRAPH = 1.3
RefugeSiege.BOSS_CIRCLE_DAMAGE = 28
RefugeSiege.BOSS_LINE_LENGTH = 46
RefugeSiege.BOSS_LINE_WIDTH = 8
RefugeSiege.BOSS_LINE_TELEGRAPH = 1.25
RefugeSiege.BOSS_LINE_DAMAGE = 34
RefugeSiege.BOSS_PHASE_INVULN_SECONDS = 3.0

RefugeSiege.DEFENDER_POSITIONS = {
	Vector3.new(-16, 0, -12),
	Vector3.new(16, 0, -12),
}

RefugeSiege.PHASE1_WAVES = {
	{
		waveNumber = 1,
		enemies = { "shadow", "shadow", "shadow" },
		offsets = {
			Vector3.new(-8, 0, 35),
			Vector3.new(0, 0, 40),
			Vector3.new(8, 0, 35),
		},
	},
	{
		waveNumber = 2,
		enemies = { "shadow", "defiled", "defiled", "shadow" },
		offsets = {
			Vector3.new(-12, 0, 38),
			Vector3.new(-4, 0, 42),
			Vector3.new(4, 0, 42),
			Vector3.new(12, 0, 38),
		},
	},
	{
		waveNumber = 3,
		enemies = { "defiled", "breacher", "breacher", "defiled" },
		offsets = {
			Vector3.new(-12, 0, 40),
			Vector3.new(-5, 0, 44),
			Vector3.new(5, 0, 44),
			Vector3.new(12, 0, 40),
		},
	},
} :: { WaveDef }

return RefugeSiege
