# Towers Of Arcana — Roadmap

Version: 0.1
Status: First draft
Design source: `GDD.md`
Technical source: `Architecture.md`

Phases are sequential. A later phase can have config stubs earlier, but its service is not the focus until the previous phase meets its exit criteria. Solo play is always possible.

## 1. Where the project is

The repository is a Rojo place named Towers Of Arcana.

- `default.project.json` maps ReplicatedStorage, ServerScriptService, StarterPlayerScripts, and StarterCharacterScripts.
- `src/` has the service, config, and controller tree. Entry points are `Bootstrap.server.lua` and `Bootstrap.client.lua`.
- `docs/` holds the GDD, architecture, this roadmap, and the AI guide.
- Services are placeholders. `DataService:Load` does not save, and remote calls return `not_implemented`.
- There is no saved-data layer and no combat resolution yet. Config tables hold the first Ember ids.

This is the start of Phase 0: the sync path and service boundaries exist, and persistence is still the next deliverable.

## 2. Shipping principles

- Server decides rewards, combat results, quests, achievements, and trades.
- The first shippable slice is Ember only: hub, one tower through Floor 5, modules, one quest line start, one achievement, one boss timer.
- Other elements stay in config as locked gates until their phase.
- No paid power, PvP, mail, or auction house in this roadmap.

## 3. Phase 0 — Foundation

**Goal:** A player joins a place, gets a persistent profile, and the server can grant and remove Arcana and items.

Deliverables:

- Keep the existing bootstrap and fill in `DataService` load, autosave, and save on leave. The `Init` / `Start` order is already wired.
- `DataService` with schema version 1, load, autosave, and save on leave.
- Shared config folder and `Net.lua` with remote creation.
- Profile snapshot to the client.
- Studio-only debug grant that goes through `DataService`.

Exit criteria:

- Two play sessions on the same account keep level, Arcana, and items.
- A failed load does not write an empty profile.
- Joining still prints a clear server log that bootstrap finished.

## 4. Phase 1 — Modules and combat

**Goal:** Combat exists and a loadout changes how the player fights.

Deliverables:

- `ModuleService` and `CombatService`.
- Config for Ember modules covering Core, Offense, and Defense, including `cinder_spark`.
- Equip and unequip, binding on equip, vendor sell for Arcana.
- Focus, cooldowns, one basic attack, and one active per filled slot.
- A training dummy in Aetherhold so combat can be tested without the tower.
- Loadout and inventory UI that rebuild from the profile snapshot.

Exit criteria:

- A new player can equip Cinder Spark and deal Ember damage to the dummy.
- Equipping binds the module.
- Selling removes the item and adds Arcana once.
- A second client cannot grant itself a module by firing a remote.

## 5. Phase 2 — Cinder Ascent

**Goal:** The Ember tower is playable solo through Floor 5.

Deliverables:

- `PartyService` with a party of one by default and up to four.
- `TowerService` and `Towers.lua` for `cinder_ascent` floors 1–5.
- Enemies and Cindermote using the mechanics in the GDD.
- Personal loot, floor-by-floor rewards, best floor, and Rare pity.
- Gate UI in Aetherhold and return to the gate on clear or leave.
- Health scaling for party size.

Exit criteria:

- A fresh profile can clear floors 1 through 5 without debug grants beyond what quests or floor loot give. Floor 1 must be clearable with the starter module from Phase 4’s first quest or a granted starter if Phase 4’s quest is not in yet. Prefer giving the starter from Phase 3’s first quest; if Phase 2 is tested before Phase 3, a one-time starter grant in `DataService` for empty inventories is acceptable and should be removed or routed through the quest when Phase 3 lands.
- Wiping resets the current floor and keeps earlier floor rewards.
- Pity guarantees a Rare on the sixth Floor-5 clear without one, then resets.

## 6. Phase 3 — Quests

**Goal:** The main path unlocks Ember play and points at the next systems.

Deliverables:

- `QuestService` and the main quests through “A Second Element,” plus the daily board structure.
- Objectives driven by combat, floor clear, and equip signals.
- Quest log UI and turn-in at the Conclave.
- Tide gate remains visible but locked until that quest’s rewards say it opens. The Tide tower itself is Phase 7.

Exit criteria:

- “The Gate Is Open” is completable solo and teaches Floor 1.
- Turning a quest in twice does not grant twice.
- Dailies refresh on the UTC day key and do not wipe main-quest progress.

## 7. Phase 4 — Achievements

**Goal:** The Chronicle records milestones and claims cosmetic or Arcana rewards.

Deliverables:

- `AchievementService` and the ten achievements listed in the GDD.
- Earn on the server, claim at the Chronicle.
- Title equip that replicates above the character in Aetherhold.
- Achievements whose systems are not live yet (trade, world boss, Arcane gate) stay in config and do not complete early.

Exit criteria:

- Clearing Floor 1 earns First Spark. Claiming it once grants the title and does not grant it again.
- Set bonuses from modules can earn Set Bound when two Ember modules are equipped.

## 8. Phase 5 — Trading

**Goal:** Two players can exchange unbound modules, shards, and Arcana safely.

Deliverables:

- `TradeService` with invite, offer, lock, confirm, and cancel.
- Range check at the Exchange or between nearby players.
- Commit that moves both inventories or neither.
- Quest step “Trade Fair,” including the vendor-sell fallback for solo players.
- Achievement Open Hands.

Exit criteria:

- A bound module cannot be inserted.
- Changing an offer after lock clears both locks and confirms.
- Disconnect during a trade cancels it and leaves both inventories as they were at the last save, with no duplicated items.

## 9. Phase 6 — World bosses

**Goal:** Hollow Pyre is a shared fight with a visible schedule.

Deliverables:

- `WorldBossService`, arena at Spire Watch, spawn every 60 minutes, despawn at 15 minutes.
- Contribution from damage and healing, scaled health, rewards above a contribution floor.
- Boss banner UI.
- Witness achievement and the “What the Watch Sees” quest step.

Exit criteria:

- A player who only arrives for the last hit and stays under the contribution floor does not get the module roll.
- Defeat pays Arcana and shards once per participating player.
- Two bosses are never active on the same server.

## 10. Phase 7 — The other towers

**Goal:** Tide, Stone, and Gale each have floors 1–5, then Arcane opens.

Deliverables, one element at a time in this order: Tide, Stone, Gale, Arcane.

- Tower config, enemies, Floor-5 boss, and a module set wide enough for a two-piece bonus.
- Main quests “The Other Stairs” and “Crown Approach.”
- Gate unlock rules from the GDD (level plus previous clears).
- World-boss rotation adds that element’s boss after its tower’s Floor 5 exists.

Exit criteria:

- Each new tower is clearable solo on Floor 5 with modules of that element plus anything the player already owns.
- Arcane stays locked until Ember, Tide, Stone, and Gale Floor 5 are cleared and the player is level 24.
- Crown Key can be earned only after that unlock.

## 11. Phase 8 — Live-ops baseline

**Goal:** The first version can be run repeatedly without new systems.

Deliverables:

- Tuning pass on damage, boss health, and Arcana payouts.
- Daily and bounty quests for the live towers and the active boss.
- Pity, trade, and boss reward logs that are good enough to debug a player report.
- Doc bump to 1.0 for GDD, Architecture, and Roadmap when the Phase 2 through 6 exit criteria hold in a full playthrough. Phase 7 can still be incomplete for a 1.0 of the Ember slice if the version note says “Ember slice.”

Exit criteria:

- A new player session of about 30 minutes can finish the Ember intro, equip a real loadout, and see the boss timer.
- A returning player keeps tower rank and claimed achievements.

## 12. Later, not scheduled

These are acknowledged by the GDD and are not phases yet:

- Tower floors 6–10 and checkpoints at 10
- Crafting and module upgrades that spend shards
- More than one hub
- Guilds, mail, auction house
- Cosmetic Robux items that stay out of the trade window

Start one of these only after Phase 6 is playable, and add a phase section here before building it.

## 13. Dependency overview

```text
Phase 0 Data
    -> Phase 1 Modules and combat
        -> Phase 2 Cinder Ascent
            -> Phase 3 Quests
                -> Phase 4 Achievements
        -> Phase 5 Trading
        -> Phase 6 World bosses
            -> Phase 7 Other towers
                -> Phase 8 Live-ops baseline
```

Phase 5 and Phase 6 can be built in either order after Phase 2. Phase 4 should land before Phase 7 so tower clears already write achievement state. Phase 3 should land before Phase 4 so quest turn-ins have a signal to listen to. If a phase is skipped on purpose, record the skip in this file.

## 14. Risks

| Risk | Why it matters | Mitigation in this roadmap |
| --- | --- | --- |
| Client-trusted rewards | Duplicated items and currency | Phases 0–1 make grants server-only before content |
| Trade duplication | Item loss or copies | Phase 5 requires an all-or-nothing commit |
| Scope of five towers | Delays a playable game | Ember ships in Phase 2; other elements wait |
| Data loss on load failure | Empty overwrite | Phase 0 exit criteria forbid saving a failed load |
| Solo soft-locks | Quests that need a partner | Vendor fallback on the trade quest |

## 15. Suggested first coding task

Implement Phase 0 persistence next: `DataService` load, autosave, and save on leave, using the bootstrap that is already in place. Do not start tower combat in that same change.
