# Towers Of Arcana — Architecture

Version: 0.1
Status: First draft
Companion docs: `GDD.md`, `ROADMAP.md`, `AI_GUIDE.md`

This document describes how the Roblox game is structured in source, how authority is split, and how the six core systems talk to each other. It matches the current Rojo project and the design in `GDD.md`.

## 1. Stack

- Engine: Roblox
- Language: Luau
- Sync: Rojo, using `default.project.json`
- Persistence: DataStoreService, behind a single data service
- Matchmaking: parties are formed in the hub; towers run as reserved servers when that API is available. Until reserved servers are wired, a tower run can live in a server-side instance folder that other hub players cannot enter. The service boundary stays the same either way.

`default.project.json` maps three DataModel services:

| Roblox service | Path |
| --- | --- |
| `ReplicatedStorage` | `src/ReplicatedStorage` |
| `ServerScriptService` | `src/ServerScriptService` |
| `StarterPlayer` | `src/StarterPlayer` |

## 2. Principles

1. **The server owns outcomes.** Damage, loot, quest steps, achievement completion, trades, and boss contribution are computed on the server.
2. **Clients request actions.** The client sends an intent (equip this module, start this floor, lock this trade). It does not send the result.
3. **Config is data.** Tower floors, module definitions, quests, achievements, and boss stats live in shared tables, not in scattered literals inside services.
4. **One service per core system.** Services call each other through explicit methods. They do not reach into another service’s tables.
5. **Profiles load before gameplay.** Until `DataService` marks a player ready, other services ignore that player’s requests.
6. **Rewards are idempotent.** Floor clear, quest turn-in, achievement claim, and trade commit use a server-generated action id or a stored flag so a retry does not grant twice.

## 3. Repository layout

Target layout. Folders can be created when the phase that needs them starts. Empty Rojo paths already exist for the three services.

```text
src/
  ServerScriptService/
    Bootstrap.server.lua
    Remotes.lua
    Internal/
      Signal.lua
    Services/
      Registry.lua
      DataService.lua
      CombatService.lua
      ModuleService.lua
      PartyService.lua
      TowerService.lua
      QuestService.lua
      AchievementService.lua
      TradeService.lua
      WorldBossService.lua
  ReplicatedStorage/
    Shared/
      Config/
        Elements.lua
        Modules.lua
        Towers.lua
        Quests.lua
        Achievements.lua
        WorldBosses.lua
        Levels.lua
        Enemies.lua
      Types.lua
      Net.lua
      Util/
        Table.lua
  StarterPlayer/
    StarterPlayerScripts/
      Bootstrap.client.lua
      Controllers/
        Registry.lua
        LoadoutController.lua
        TowerController.lua
        QuestController.lua
        AchievementController.lua
        TradeController.lua
        BossController.lua
    StarterCharacterScripts/
      Placeholder.lua
```

`Bootstrap.server.lua` is the only server Script. It requires `Remotes.lua` and `Services/Registry.lua`, so startup order does not depend on which Script runs first. `StarterPlayerScripts/Bootstrap.client.lua` is the only client LocalScript.

`Net.lua` lists remote names and the direction of each message. `Remotes.lua` creates those RemoteEvents and RemoteFunctions under `ReplicatedStorage` at startup. Until a service replaces a handler, each RemoteFunction returns `not_implemented`. Clients look remotes up by the same names. Config modules do not create instances.

`default.project.json` maps `StarterPlayerScripts` and `StarterCharacterScripts` explicitly so Rojo parents client scripts under those services.

## 4. Startup

Server bootstrap order:

1. `Bootstrap.server.lua` builds remotes by calling `Remotes.Build()`.
2. Require services and call `Init` in this order: Data, Combat, Module, Party, Tower, Quest, Achievement, Trade, WorldBoss.
3. Call `Start` in the same order. `Start` connects players and schedules loops.
4. Bind `Players.PlayerAdded` and `PlayerRemoving`. For players already present (Studio), run the added path immediately.

`DataService:Load(player)` finishes before any other service’s `OnPlayerReady(player)` runs. If the load fails, the player stays in a waiting state and gameplay remotes return a failure. They do not fall back to an empty profile that could overwrite a later successful load.

Client bootstrap waits until remotes exist, then starts controllers. Controllers render replicated state. They do not keep a second copy of the profile that can grant rewards.

## 5. Profile

One profile per player, stored by `DataService`.

```lua
type Profile = {
    schemaVersion: number,
    level: number,
    xp: number,
    arcana: number,
    shards: { [string]: number }, -- element id -> count
    inventory: { Item },
    loadout: {
        core: string?,
        offense: string?,
        defense: string?,
        utility: string?,
        signature: string?,
    },
    towers: {
        [string]: {
            bestFloor: number,
            clears: { [string]: number }, -- floor id -> count
            pity: number,
        },
    },
    quests: {
        [string]: {
            state: "active" | "completed" | "turnedIn",
            step: number,
            progress: number,
        },
    },
    dailies: {
        dayKey: string,
        offered: { string },
        completed: { string },
    },
    achievements: {
        [string]: {
            earned: boolean,
            claimed: boolean,
        },
    },
    titles: {
        owned: { string },
        equipped: string?,
    },
    seenBosses: { [string]: boolean },
}
```

Items:

```lua
type Item = {
    guid: string,
    defId: string,
    bound: boolean,
    count: number, -- 1 for modules
}
```

`guid` is server-generated. Clients refer to items by `guid` in requests. Definition ids (`defId`) point at `Modules.lua` or a consumable table.

`schemaVersion` starts at 1. Migrations live only in `DataService`.

Session locks: a profile is not saved as a full overwrite from a stale server. Use an update that retries, and skip the final save if the session no longer owns the key. Autosave on an interval and on `PlayerRemoving`.

## 6. Cross-service events

Services communicate through direct method calls for queries and a small internal signal list for facts that several systems care about. Signals are server-only BindableEvents or plain callbacks owned by the emitting service. They are not client remotes.

| Signal | Emitter | Listeners |
| --- | --- | --- |
| `ProfileReady` | Data | All gameplay services |
| `EnemyDefeated` | Combat | Quest, Achievement |
| `DamageDealt` | Combat | WorldBoss, Quest, Achievement |
| `FloorCleared` | Tower | Quest, Achievement, Data (rewards applied by Tower via Data/Module) |
| `ModuleEquipped` | Module | Quest, Achievement |
| `QuestTurnedIn` | Quest | Achievement |
| `TradeCommitted` | Trade | Quest, Achievement |
| `BossDefeated` | WorldBoss | Quest, Achievement |

Reward grants go through `DataService:Grant` and `ModuleService:GiveItem`. Listeners do not edit the profile table themselves.

## 7. Networking

Client to server requests use RemoteFunctions when the client needs an immediate accept or reject, and RemoteEvents when the action is fire-and-forget and the replicated state will update. Server to client uses RemoteEvents for state snapshots and pushes.

Initial set:

| Name | Direction | Purpose |
| --- | --- | --- |
| `ProfileSnapshot` | S → C | Full profile after load and after major changes |
| `RequestEquip` | C → S | Equip or clear a loadout slot by item guid |
| `RequestSell` | C → S | Sell an item to a vendor |
| `RequestCast` | C → S | Ask the server to cast an equipped ability |
| `RequestTowerStart` | C → S | Party leader starts a tower at a floor |
| `RequestTowerLeave` | C → S | Leave the current run |
| `TowerState` | S → C | Floor, objective, party |
| `RequestQuestAccept` | C → S | Accept a quest that is available |
| `RequestQuestTurnIn` | C → S | Turn in a completed quest |
| `QuestState` | S → C | Objective progress |
| `RequestAchievementClaim` | C → S | Claim a earned achievement |
| `RequestTradeInvite` | C → S | Invite a nearby player |
| `TradeAction` | C → S | Offer, lock, confirm, or cancel |
| `TradeState` | S → C | Both offers and lock flags, sent to the two participants |
| `BossState` | S → C | Next spawn time, active boss health, personal contribution |

Payloads carry ids and counts. They do not carry damage numbers the client expects the server to trust, prices the client invented, or another player’s user id as proof of permission.

Validate every request:

- Player profile is loaded.
- Ids exist in config.
- The player owns the guid and the item is allowed in that slot or trade.
- Distances and party membership match the action.
- Cooldowns and one-active-trade rules hold.

On failure, return a short error code (`not_ready`, `bad_item`, `bound`, `too_far`, `not_leader`). Do not return server stack traces.

## 8. System designs

### 8.1 DataService

Owns load, save, grant, spend, and schema migration. Exposes read-only snapshots to other services. Currency and shard changes are functions (`AddArcana`, `TrySpendArcana`, `AddShards`) so callers cannot assign a negative balance by accident. Spend functions fail without changing state if the balance is too low.

### 8.2 CombatService

Owns enemy instances inside towers and the world-boss arena, hit detection, Focus, cooldowns, and player death. Module effects are looked up from the equipped defs at cast time.

A cast path:

1. Client sends an ability id.
2. Server checks the slot, cooldown, Focus, and life state.
3. Server applies the effect from config (damage, heal, shield, movement impulse, burn).
4. Server emits `DamageDealt` or `EnemyDefeated` with the target id and amounts it actually applied.

Burn and shields are server state with end times. Clients play animations from the resulting events.

Enemy definitions live next to tower and boss config. Health scaling by party size or nearby boss participants is a pure function in this service so designers can tune it in one place.

### 8.3 ModuleService

Owns inventory guids, equip rules, binding, set-bonus calculation, and vendor sell. `GetLoadoutBonuses(player)` returns the active two-piece and four-piece ids for Combat and for the client snapshot.

Equip rules from the GDD: slot unlocked by level, item slot matches, item is a module, item is in the inventory. Success sets `bound = true`.

### 8.4 PartyService

A party is a list of players, a leader, and an optional tower run id. Invites are server records. The leader is the only player who may start a tower. If the leader leaves, leadership passes to the next member. Tower runs store the party id they started with; disconnect during a floor follows the GDD respawn rule if they rejoin the same server before the run ends, and otherwise counts as a leave.

### 8.5 TowerService

Owns run state: tower id, floor index, party id, encounter state, checkpoint access. Starting a run checks every member’s level, unlock, and checkpoint. Clearing a floor calls reward helpers, updates `bestFloor`, increments pity or resets it, then emits `FloorCleared`.

Encounter scripts for a floor read `Towers.lua` and spawn through CombatService. TowerService does not compute damage.

### 8.6 QuestService

On `ProfileReady`, ensures the first main quest is acceptable. Objective handlers subscribe to the signals in section 6 and increment `progress` when the event’s ids match the active step. Turn-in checks `state == "completed"`, applies the reward table once, and sets `turnedIn`.

Daily refresh compares `dayKey` to the current UTC day. If they differ, it replaces `offered` and clears `completed` for dailies only. Main and side records stay.

### 8.7 AchievementService

Conditions are declarative entries in `Achievements.lua`: a signal name, a filter, and a target count, or a profile predicate checked when relevant signals fire (`level >= 18`, loadout set count, and similar). When a condition is met, set `earned = true`. Claim checks `earned` and not `claimed`, grants the reward, and sets `claimed = true`.

### 8.8 TradeService

A session:

```lua
type Trade = {
    id: string,
    a: Player,
    b: Player,
    offerA: Offer,
    offerB: Offer,
    lockedA: boolean,
    lockedB: boolean,
    confirmedA: boolean,
    confirmedB: boolean,
}
```

An offer is a list of item guids plus shard counts plus an Arcana amount. Lock freezes that side. Any change clears both locks and both confirms. Commit runs only when both confirms are set, both players are still present, and `DataService` can remove every offered stack from both profiles in one step. If either removal fails, nothing is removed and nothing is added. There is no halfway trade.

Range is checked at invite and again at commit.

### 8.9 WorldBossService

A single active boss record per server: def id, health, spawn end time, and a map of player to contribution. The scheduler uses `os.time` against the interval in config. Damage and healing signals add contribution. Defeat grants rewards through Data and Module services, then emits `BossDefeated`. Despawn clears the record without rewards.

Health scaling uses the contributor window in the GDD and stays inside this service.

## 9. Config shape

Configs are module scripts that return plain tables. Ids are stable strings. Display names can change; ids cannot, because profiles store them.

```lua
-- Modules.lua (sketch)
return {
    cinder_spark = {
        name = "Cinder Spark",
        element = "ember",
        slot = "core",
        rarity = "common",
        focusCost = 0,
        cooldown = 0.4,
        effect = { kind = "projectile", damage = 12, element = "ember" },
    },
}
```

```lua
-- Towers.lua (sketch)
return {
    cinder_ascent = {
        element = "ember",
        floors = {
            { id = "cinder_1", kind = "clear", enemies = { "ember_wisp" } },
            -- ...
            { id = "cinder_5", kind = "boss", boss = "cindermote" },
        },
    },
}
```

Effects use a closed set of `kind` values (`projectile`, `line`, `heal`, `shield`, `burn`, `impulse`). Adding a kind means updating CombatService once, not adding a new remote.

## 10. Client

Controllers subscribe to the matching state remote and send the matching requests. They may predict UI (close a button, show a pending state) but must rebuild from the next snapshot. Inventory icons and names resolve through the same config modules, which are shared, so the client does not keep a parallel item database.

StarterPlayerScripts is the only client entry. StarterGui layout can be created from code by controllers in the first playable version so the repo stays the source of truth.

## 11. Persistence and failure

- Autosave about every 60 seconds and on leave.
- If a grant is applied in memory and the process crashes before save, the player can lose the last interval. Keep the interval short and save immediately after trade commit, quest turn-in, and floor-5 rewards.
- Never save a profile that failed to load.
- Log schema version and user id on load failure. Do not log trade contents in public chat.

## 12. Security boundary

Trusted: server services, server-created remotes, DataStores, config required on the server.

Untrusted: anything in a remote argument, client-side cooldown displays, client-reported damage, client-reported quest progress, client-reported prices.

Exploit-specific procedures are out of scope for this document. The practical rule is that every grant is a server function with a reason code (`floor_clear`, `quest_turn_in`, `boss_defeat`, `achievement_claim`, `trade_commit`, `vendor_sell`).

## 13. Testing

Studio is the default test bed.

- A debug command, available only in Studio, can set level, grant a module by def id, and complete a quest step. It calls the same service methods as the game.
- Each phase in the roadmap should be playable from a fresh profile without using those commands, and also short-circuitable with them.
- Two-player checks (trade, party tower) need a local server with two clients.

## 14. What this version does not decide

- The exact reserved-server place id
- Animation and VFX asset ids
- Final numeric tuning for damage and boss health
- DataStore key prefix beyond a single `TowersOfArcana_Profile_v1` style name chosen when DataService is implemented

Those belong in config and service comments when the code is written, then a short note in this file if the boundary changes.
