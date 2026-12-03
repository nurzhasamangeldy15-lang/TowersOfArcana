# Towers Of Arcana — AI Guide

Version: 0.1
Status: First draft

This file tells an AI assistant how to work in this repository without fighting the design. Read it before writing gameplay code. If a chat instruction conflicts with `GDD.md` on player-facing rules, follow the chat for that task and update the GDD in the same change. If the chat conflicts with server-authority rules in `Architecture.md`, keep server authority and say so.

## 1. Read order

1. `docs/GDD.md` — what the game is
2. `docs/Architecture.md` — how systems split and who decides outcomes
3. `docs/ROADMAP.md` — what to build next
4. `default.project.json` — what Rojo currently syncs
5. The service or config file you are about to change

Do not invent a parallel progression system (weapon levels, card packs, skill trees) while Modules, towers, and level are the design.

## 2. Project facts

- Name: Towers Of Arcana
- Genre: Roblox MMORPG
- Engine sync: Rojo
- Language: Luau
- Hub: Aetherhold
- Elements: Ember, Tide, Stone, Gale, Arcane
- Core systems: Elemental Towers, Modules, Achievements, Trading, World Bosses, Quests
- Current code: Rojo tree under `src/`, with `Bootstrap.server.lua` as the only server Script. Services and controllers are typed placeholders. `DataService:Load` returns false, so profiles are not saved and gameplay requests stay `not_implemented`.
- There is no git repository in this workspace unless one is created later

The first playable target is in GDD section 19: a new player can clear The Cinder Ascent through Floor 5, use modules, and see an achievement and a world-boss timer. Trading and the other towers are later phases.

## 3. Terminology

Use the GDD words exactly in code ids and docs.

| Write | Do not invent instead |
| --- | --- |
| Module | gem, rune, relic, card (unless the user renames it) |
| Loadout slots `core`, `offense`, `defense`, `utility`, `signature` | arbitrary equipment slots |
| Arcana | gold, coins, credits |
| Shard | ore, dust, tokens, as the material name |
| Floor | stage, wave, as the tower unit name |
| Aetherhold | lobby, as the place’s proper name |
| Bound | soulbound, as the field name (`bound` boolean) |

Ids are snake_case strings: `cinder_spark`, `cinder_ascent`, `first_spark`. Display names can have spaces.

## 4. Where code goes

| Change | Location |
| --- | --- |
| Numbers, names, floor lists, quest text ids | `src/ReplicatedStorage/Shared/Config/` |
| Grant, save, spend | `DataService` |
| Hit, cooldown, Focus, enemy health | `CombatService` |
| Equip, bind, set bonus, inventory guid | `ModuleService` |
| Run state, floor clear | `TowerService` |
| Objectives and turn-in | `QuestService` |
| Earn and claim | `AchievementService` |
| Session, lock, commit | `TradeService` |
| Schedule, contribution, boss rewards | `WorldBossService` |
| Buttons and local visuals | `StarterPlayerScripts/Controllers/` |

Server scripts end in `.server.lua`. Client scripts end in `.client.lua`. Shared modules are `.lua` ModuleScripts. Rojo maps those suffixes; do not put server logic in a shared module in a way that trusts the client.

`Bootstrap.server.lua` is the server entry. Do not add another `.server.lua` beside it.

## 5. Implementation rules

- The client asks. The server decides. Quest progress, damage, loot, pity, and trade contents are server state.
- Rewards go through `DataService` and `ModuleService` with a reason. Do not increment Arcana from a controller or a remote handler body that bypasses those services.
- Profiles that failed to load are not saved.
- Item requests use inventory `guid`, not a client-filled definition that could mint an item.
- Equipping a module sets `bound`. Bound items cannot enter a trade offer.
- A trade commit moves both sides or neither side.
- Achievement claim is separate from earning the achievement.
- Floor rewards are granted when that floor clears and are not revoked if a later floor fails.
- Config ids, once shipped in a saved profile, are not renamed. Add a new id and migrate if a rename is required.
- Keep the effect `kind` set small. Extend `CombatService` instead of special-casing one module in a remote.
- Studio-only debug grants must call service methods and must not compile into a path that runs on a live server by default.
- Comments explain a non-obvious rule (pity, lock clearing, checkpoint). Do not comment obvious assignments.
- Match the file’s existing style when editing. New Luau uses typed tables where the architecture already sketched a type.

## 6. How to take a task

1. Name the roadmap phase it belongs to. If it is later than the current phase, implement only what the user asked and avoid pulling the whole future phase in.
2. If the task changes player rules, update `GDD.md` in the same change. If it changes service boundaries or remotes, update `Architecture.md`.
3. Prefer config rows over new services. A new module or quest should be data first.
4. Wire the server signal from Architecture section 6 if another system must react. Do not have Quests poll inventory every frame.
5. Leave the client thin: render snapshots, send requests, show the error code.

## 7. Remote and validation habits

When adding a remote:

- Add the name to `Net.lua` and create it on the server.
- Validate profile readiness, ownership, distance or party role, and config ids.
- Return a short error code on reject.
- Push a state update after success so the client does not have to assume the grant happened.

Do not add a remote that accepts a damage amount, a currency delta, a quest step number, or a rarity and then applies it.

## 8. Content minimums

When a phase says a system is “in,” it includes the first-version content from the GDD, not an empty service.

- Ember tower: floors 1–5, including Cindermote, as in the GDD table.
- Modules: starter `cinder_spark` plus enough Ember modules to fill Core, Offense, and Defense.
- Quests: the first main quest completable without a second player.
- Achievements: the ten in the GDD list can be data early; each must actually fire when its system exists.
- Trading: unbound modules, shards, and Arcana only.
- World boss: Hollow Pyre, 60-minute interval, 15-minute despawn, contribution floor.

Solo players must be able to finish the Ember main path. The trade tutorial step has a vendor fallback in the GDD. Do not soft-lock a quest on another human.

## 9. What not to build unless asked

- PvP, guilds, mail, auction house, crafting, floors 6–10, paid power
- A second currency
- Client-authoritative hit registration
- New Rojo services beyond ReplicatedStorage, ServerScriptService, and StarterPlayer, unless the project file is updated and the reason is recorded in `Architecture.md`
- Rewriting this guide into code comments

## 10. Definition of done

A gameplay change is done when:

- Server rules match the GDD for the cases you touched.
- A fresh profile can reach the feature without a debug command, or the roadmap phase still marks it incomplete and the gap is stated.
- Failed requests do not change inventory or currency.
- Docs that the change made wrong are updated.
- The Rojo project still maps the folders you used.

## 11. Documentation versions

Bump the version line on a doc when you change player-facing rules or service boundaries. A typo fix does not need a bump. Keep `0.x` until the first playable target in the GDD is actually playable, then set that doc to `1.0` in the same change that finishes the target.

## 12. Voice in this repo

Write ids and docs in plain English. Prefer the existing element names and place names over new lore. Add lore only when it labels a place the player can walk to or a boss they can fight.
