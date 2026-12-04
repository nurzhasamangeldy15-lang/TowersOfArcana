--!strict

--[[
	Shared contracts. The server is the only writer of Profile, combat, and rewards.
	Clients may read these types to render snapshots.
]]

local Types = {}

export type ElementId = "ember" | "tide" | "stone" | "gale" | "arcane"
export type SlotId = "core" | "offense" | "defense" | "utility" | "signature"
export type Rarity = "common" | "rare" | "epic" | "legendary"
export type EffectKind = "projectile" | "line" | "heal" | "shield" | "burn" | "impulse"
export type QuestKind = "main" | "side" | "daily" | "bounty"
export type QuestState = "active" | "completed" | "turnedIn"
export type ObjectiveKind = "talk" | "defeat" | "floor" | "equip" | "shard" | "trade" | "boss_damage"
export type AchievementCategory = "tower" | "combat" | "quest" | "trade" | "world_boss" | "collection"

export type ErrorCode =
	"not_ready"
	| "not_implemented"
	| "bad_item"
	| "bad_module"
	| "bad_slot"
	| "not_unlocked"
	| "already_unlocked"
	| "not_equipped"
	| "on_cooldown"
	| "no_focus"
	| "no_target"
	| "bound"
	| "too_far"
	| "not_leader"

export type GrantReason =
	"floor_clear"
	| "quest_turn_in"
	| "boss_defeat"
	| "achievement_claim"
	| "trade_commit"
	| "vendor_sell"
	| "starter"
	| "debug"

export type ActionResult = {
	ok: boolean,
	error: ErrorCode?,
}

-- Real inventory items only (consumables, materials, rare non-module items). Modules are not items.
export type Item = {
	guid: string,
	defId: string,
	bound: boolean,
	count: number,
}

-- Equipped module IDs per slot (referencing unlockedModules / Config.Modules, not item GUIDs).
export type Loadout = {
	core: string?,
	offense: string?,
	defense: string?,
	utility: string?,
	signature: string?,
}

export type TowerRecord = {
	bestFloor: number,
	clears: { [string]: number },
	pity: number,
}

export type QuestRecord = {
	state: QuestState,
	step: number,
	progress: number,
}

export type AchievementRecord = {
	earned: boolean,
	claimed: boolean,
}

export type Profile = {
	schemaVersion: number,
	level: number,
	xp: number,
	arcana: number,
	shards: { [string]: number },
	inventory: { Item },
	unlockedModules: { [string]: boolean }, -- moduleId -> true; permanent, non-tradable unlocks
	loadout: Loadout,
	towers: { [string]: TowerRecord },
	quests: { [string]: QuestRecord },
	dailies: {
		dayKey: string,
		offered: { string },
		completed: { string },
	},
	achievements: { [string]: AchievementRecord },
	titles: {
		owned: { string },
		equipped: string?,
	},
	seenBosses: { [string]: boolean },
}

export type EffectDef = {
	kind: EffectKind,
	element: ElementId?,
	damage: number?,
	healing: number?,
	shield: number?,
	duration: number?,
}

export type CombatSnapshot = {
	focus: number,
	maxFocus: number,
	focusRegen: number,
	shield: number,
	shieldRemaining: number,
	cooldowns: { [string]: number },
}

export type ModuleDef = {
	name: string,
	element: ElementId,
	slot: SlotId,
	rarity: Rarity,
	focusCost: number,
	cooldown: number,
	effect: EffectDef,
}

export type FloorDef = {
	id: string,
	kind: "clear" | "boss",
	enemies: { string }?,
	boss: string?,
}

export type TowerDef = {
	name: string,
	element: ElementId,
	floors: { FloorDef },
}

export type ElementDef = {
	name: string,
	towerId: string,
}

export type QuestObjective = {
	kind: ObjectiveKind,
	targetId: string,
	count: number,
}

export type QuestDef = {
	name: string,
	giver: string,
	kind: QuestKind,
	objectives: { QuestObjective },
}

export type AchievementDef = {
	name: string,
	category: AchievementCategory,
	title: string?,
}

export type EnemyDef = {
	name: string,
	element: ElementId,
	boss: boolean,
}

export type WorldBossDef = {
	name: string,
	element: ElementId,
	intervalSeconds: number,
	despawnSeconds: number,
}

export type LevelSlot = {
	level: number,
	slot: SlotId,
}

export type LevelGate = {
	level: number,
	element: ElementId,
}

export type RemoteKind = "Event" | "Function"
export type RemoteDirection = "ServerToClient" | "ClientToServer"

export type RemoteSpec = {
	name: string,
	kind: RemoteKind,
	direction: RemoteDirection,
}

export type Service = {
	Name: string,
	Init: (self: any) -> (),
	Start: (self: any) -> (),
	OnPlayerReady: (self: any, player: Player) -> (),
}

return Types
