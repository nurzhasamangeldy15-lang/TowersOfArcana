--!strict

--[[
	Shared contracts. The server is the only writer of Profile, combat, and rewards.
	Clients may read these types to render snapshots.
]]

local Types = {}

export type ElementId = "neutral" | "ember" | "tide" | "stone" | "gale" | "arcane"
export type SlotId = "core" | "offense" | "defense" | "utility" | "signature"
export type Rarity = "common" | "rare" | "epic" | "legendary"
export type EffectKind = "projectile" | "line" | "heal" | "shield" | "burn" | "impulse"
export type ComponentKind = "delivery" | "element" | "augment"
export type SpellDeliveryMode = "self" | "single" | "line"
export type SpellTargeting =
	"self"
	| "single"
	| "multi"
	| "area"
	| "multi_area"
	| "line"
	| "chain"
	| "line_multi"
	| "line_area"
	| "line_chain"
	| "chain_area"
	| "multi_chain"
	| "line_multi_area"
	| "custom"
export type QuestKind = "main" | "side" | "trial" | "daily" | "bounty"
export type QuestState = "active" | "completed" | "turnedIn"
export type ObjectiveKind =
	| "kill"
	| "useModule"
	| "hitDummy"
	| "inspect"
	| "reach"
	| "talk"
	| "saveSpell"
	| "defeatBoss"
	| "reachLevel"
	| "chooseOrder"
	| "floor"
	| "equip"
	| "defeat"
	| "shard"
	| "trade"
	| "boss_damage"
export type AchievementCategory = "tower" | "combat" | "quest" | "trade" | "world_boss" | "collection"

export type ErrorCode =
	"not_ready"
	| "not_implemented"
	| "bad_item"
	| "bad_module"
	| "bad_slot"
	| "not_unlocked"
	| "not_usable"
	| "already_unlocked"
	| "not_equipped"
	| "on_cooldown"
	| "no_focus"
	| "no_target"
	| "in_run"
	| "not_in_run"
	| "locked_floor"
	| "bound"
	| "too_far"
	| "safe_zone"
	| "invalid_recipe"
	| "over_capacity"
	| "too_deep"
	| "too_many_shots"
	| "too_many_chains"
	| "not_leader"
	| "not_enough_xp"
	| "not_enough_shards"
	| "max_rank"
	| "bad_quest"
	| "rate_limited"
	| "no_npc"
	| "unknown_quest"
	| "already_active"
	| "already_done"
	| "requirements_not_met"
	| "level_too_low"
	| "quest_limit"
	| "cannot_accept"
	| "cannot_turn_in"
	| "bad_action"
	| "no_staff"
	| "staff_stowed"
	| "cannot_abandon"
	| "not_active"
	| "bad_order"
	| "already_in_order"

export type GrantReason =
	"floor_clear"
	| "quest_turn_in"
	| "boss_defeat"
	| "achievement_claim"
	| "trade_commit"
	| "vendor_sell"
	| "enemy_defeat"
	| "starter"
	| "order_choice"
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
	objectives: { [string]: number }, -- objectiveId -> counter
	acceptedAt: number,
	completedAt: number?,
	turnedInAt: number?,
	rewardClaimed: boolean, -- set in the same synchronous step as the reward (docs/QUEST_SYSTEM.md section 5)
	dayKey: string?, -- reserved for repeatable quests
	step: number?, -- legacy (schema <= 6), unused
	progress: number?, -- legacy (schema <= 6), unused
}

export type AchievementRecord = {
	earned: boolean,
	claimed: boolean,
}

export type SpellRecipe = {
	delivery: string?,
	element: string?,
	augments: { string }?,
	sequence: { string }?,
}

export type SpellSlotId = "primary" | "defense" | "slot3"

export type SpellBook = {
	primary: SpellRecipe?,
	defense: SpellRecipe?,
	slot3: SpellRecipe?,
}

export type MasteryCategoryId = "projectile" | "beam" | "ward" | "ember" | "wind"

export type MasteryRecord = {
	xp: number,
	rank: number,
}

export type MasteryBook = { [MasteryCategoryId]: MasteryRecord }

export type ModulesBook = {
	deliveries: { [string]: boolean },
	elements: { [string]: boolean },
	augments: { [string]: boolean },
}

export type Profile = {
	schemaVersion: number,
	level: number,
	xp: number,
	arcana: number,
	shards: { [string]: number },
	inventory: { Item },
	unlockedModules: { [string]: boolean }, -- moduleId -> true; permanent, non-tradable unlocks
	modules: ModulesBook,
	loadout: Loadout,
	spells: SpellBook,
	mastery: MasteryBook,
	towers: { [string]: TowerRecord },
	quests: { [string]: QuestRecord },
	questLedger: { [string]: number }, -- questId -> number of rewards already granted (second guard against double rewards)
	flags: { [string]: boolean }, -- story flags (cutscene seen, prologue done, ...)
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
	orderId: string?,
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
	health: number,
	maxHealth: number,
	focus: number,
	maxFocus: number,
	focusRegen: number,
	shield: number,
	shieldRemaining: number,
	cooldowns: { [string]: number },
}

export type SpellComponentSpec = {
	kind: ComponentKind,
	targeting: SpellTargeting?,
	deliveryMode: SpellDeliveryMode?,
	allowsAugments: boolean?,
	requiresTargetedDelivery: boolean?,
	baseDamage: number?,
	damageBonus: number?,
	damageMultiplier: number?,
	baseShield: number?,
	shieldBonus: number?,
	duration: number?,
	durationBonus: number?,
	focusCostDelta: number?,
	cooldownDelta: number?,
	cooldownMultiplier: number?,
	extraTargets: number?,
	chainCount: number?,
	chainRange: number?,
	aoeRadiusBonus: number?,
	lineWidth: number?,
	rangeBonus: number?,
	beamRangeBonus: number?,
	chainRangeBonus: number?,
	projectileSpeedMultiplier: number?,
	chainFalloff: { number }?,
}

export type BareCastSpec = {
	hasEffect: boolean,
	mode: "burst" | "throw",
	offset: number,
	radius: number,
	damage: number,
	hitsCaster: boolean,
	chain: boolean,
}

export type CompiledSpell = {
	recipeKey: string,
	displayName: string,
	delivery: string,
	deliveryMode: SpellDeliveryMode,
	element: ElementId,
	elementModule: string,
	augments: { string },
	targeting: SpellTargeting,
	focusCost: number,
	cooldown: number,
	damage: number,
	range: number,
	projectileSpeed: number,
	lineWidth: number,
	targetCount: number,
	chainCount: number,
	chainRange: number,
	chainFalloff: { number }?,
	aoeRadius: number,
	shield: number?,
	duration: number?,
	wardRadius: number?,
	bare: BareCastSpec?,
	igniteChance: number?,
	staggerDuration: number?,
}

export type SpellCompileResult = {
	ok: boolean,
	spell: CompiledSpell?,
	error: string?,
}

export type SpellVfxLink = {
	from: Vector3,
	to: Vector3,
}

export type SpellVfxHit = {
	targetId: string,
	position: Vector3,
	damage: number,
	isCrit: boolean,
}

export type SpellVfxPayload = {
	casterUserId: number,
	deliveryMode: SpellDeliveryMode,
	element: ElementId,
	origin: Vector3,
	lineEnd: Vector3?,
	lineHits: { Vector3 }?,
	directTargets: { Vector3 }?,
	projectileSpeed: number?,
	aoeRadius: number?,
	chainLinks: { SpellVfxLink }?,
	hits: { SpellVfxHit }?,
	wardDuration: number?,
	wardRadius: number?,
	skipProjectile: boolean?,
}

export type ModuleDef = {
	name: string,
	element: ElementId,
	slot: SlotId,
	rarity: Rarity,
	focusCost: number,
	cooldown: number,
	effect: EffectDef,
	component: SpellComponentSpec?,
}

export type FloorRewardDef = {
	arcana: number?,
	shards: number?,
	xp: number?,
	moduleId: string?,
}

export type FloorDef = {
	id: string,
	kind: "clear" | "boss",
	enemies: { string }?,
	boss: string?,
	rewards: FloorRewardDef?,
}

export type TowerRewardSummary = {
	arcana: number,
	shards: number,
	xp: number,
	bossXp: number?,
	moduleName: string?,
}

export type TowerSnapshot = {
	active: boolean,
	towerId: string?,
	towerName: string?,
	floorIndex: number,
	totalFloors: number,
	floorKind: ("clear" | "boss")?,
	enemiesRemaining: number,
	enemiesTotal: number,
	status: "idle" | "in_floor" | "floor_cleared" | "tower_cleared" | "failed" | "left",
	lastRewardText: string?,
	clearRewards: TowerRewardSummary?,
	nextFloorId: string?,
	nextFloorIndex: number?,
}

export type BossSnapshot = {
	active: boolean,
	bossId: string?,
	name: string?,
	health: number,
	maxHealth: number,
	phase: number,
	phaseName: string?,
	damage: number,
	attackInterval: number,
}

export type SiegeSnapshot = {
	active: boolean,
	phase: number,
	wave: number,
	totalWaves: number,
	enemiesRemaining: number,
	status: "idle" | "phase1_wave" | "phase1_cleared" | "boss_fight" | "completed" | "failed",
	title: string?,
	message: string?,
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
	id: string,
	label: string?, -- text shown in the tracker
	kind: ObjectiveKind,
	targetId: string,
	count: number,
}

export type QuestRewardKind = "xp" | "arcana" | "module" | "shards" | "flag"

export type QuestReward = {
	kind: QuestRewardKind,
	amount: number?, -- xp, arcana, shards
	id: string?, -- module id, flag id, element id (shards)
}

export type QuestRequires = {
	level: number?,
	quests: { string }?, -- must be turned in before this quest is offered
}

export type QuestDef = {
	name: string,
	giver: string,
	turnInTo: string?,
	kind: QuestKind,
	requires: QuestRequires?,
	objectives: { QuestObjective },
	sequential: boolean?,
	rewards: { QuestReward }?,
	abandonable: boolean?, -- only for kind "trial"; main never, side always
	repeatable: string?, -- reserved for later (daily / weekly); not accepted yet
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
	kind: ("dummy" | "enemy")?,
	countsForProgress: boolean?,
	maxHealth: number?,
	damage: number?,
	attackInterval: number?,
	phase2Threshold: number?,
	phase2Damage: number?,
	phase2AttackInterval: number?,
	xpReward: number?,
	respawnSeconds: number?, -- default CombatService ENEMY_RESPAWN_SECONDS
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

export type SpellWarningCode = "hits_caster" | "no_effect"

export type SpellNode = {
	carrier: string?,
	element: { string },
	augments: { string },
	augmentWeights: { [string]: number },
	stats: CompiledSpell,
	payload: SpellNode?,
}

export type SpellCompileV2Result = {
	ok: boolean,
	root: SpellNode?,
	focusCost: number?,
	cooldown: number?,
	warnings: { SpellWarningCode }?,
	error: string?,
}

return Types
