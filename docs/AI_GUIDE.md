# Towers Of Arcana: AI Guide

Version: 1.0
Status: Replaces the 0.1 draft (archived in `docs/archive/`).

Read `docs/PROJECT_CONTEXT.md` first. It is the single source of truth for design. If this guide and PROJECT_CONTEXT disagree, PROJECT_CONTEXT wins and this guide gets fixed.

## 1. What the project is

A Roblox MMORPG built around modular spell creation inspired by Noita. Players find Modules (permanent progression, never items) and combine them into spells. Never turn it into a traditional ability RPG.

Core loop: explore, find a module, expand the Spellbook, build new spell combinations, create a unique build.

## 2. Terminology (use exactly)

- **Order**: magic school / class (Red, White, Brown in the first release). Not "Tower".
- **Tower**: the place and PvE content. **Ascent**: a trial inside a Tower (code: `TowerService`, `cinder_ascent`).
- **Module**: part of a spell. Owned versus Usable are separate.
- **Spellbook**: collection of a character's modules.
- **Arcana**: common currency. **Shards**: valuable, per-element currency spent on Mastery.

## 3. Real code layout (Rojo, Luau strict)

- `src/ReplicatedStorage/Shared/Config/`: data (Modules, Towers, Levels, Mastery, Enemies, Elements).
- `src/ReplicatedStorage/Shared/`: `SpellCompiler`, `ModuleRegistry`, `ModuleDefinition`, `Types`, `Net`.
- `src/ServerScriptService/Services/`: `PlayerDataService` (profile, schema version 5, migrations), `CombatService`, `TowerService`, `ModuleService`, `UnlockService`, `MasteryService`, `SanctumService`.
- `src/StarterPlayer/StarterPlayerScripts/Controllers/`: UI (`SpellBuilderController`, `SpellbookController`, `LoadoutController`, `MasteryController`, `TowerController`, ...).
- `Trade`, `WorldBoss`, `Quest`, `Achievement`, `Party` services are thin stubs. Do not expand them unless asked.

## 4. Rules

- Server is authoritative. The client asks, the server decides.
- Rewards go through `PlayerDataService` (`AddArcana`, `AddShards`, `UnlockModule`) with a reason. Never from a controller.
- A profile that failed to load is never saved. Changing the profile shape means bumping `SCHEMA_VERSION` and adding a migration.
- Config ids already saved in a profile are never renamed. Add a new id and migrate.
- Developer unlocks (`ModuleRegistry.IsDevUnlockAll`) are never saved into player progression.
- Access module data through character-container accessors so character slots can be added later. Data is account-scoped for now.
- Read module, mastery, loadout, and spell data outside `PlayerDataService` only through `CharacterData`.
- Prefer data in Config over new services.
- Mobile and PC from day one: touch-friendly UI, no complex drag and drop.
- No attack versus defense split in player-facing text or logic. Spell slots are staff slots: "Staff 1", "Staff 2", ... Any staff can hold any modules. Internal slot ids (`primary`, `defense`) are legacy and will be replaced by staff slots; never show them to players.
- Current UI is functional placeholder. A full UI and visual polish pass is planned before release (do not spend effort on visual polish now, only on clarity and mobile usability).

## 5. Not now (do not build unless asked)

Full open world (a small open area around the Shelter for levels 5-10 is in scope, see PROJECT_CONTEXT 3.22), dungeons, world bosses, raids, PvP, equipment and random stats, economy, trading, auction, multiple character slots, Secret Registry, second Order (Twin Path) gameplay, the other four Orders.

## 6. Current priorities

1. Phase 1: Spellbook (registry, ownership, validation, dev overrides, Spell Builder integration).
2. Phase 1b: Compiler v2 (ordered module sequence like Noita, hotbar of 2-3 saved spells, power budget).
3. Phase 2: module acquisition. Phase 3: Order choice at level 10, Order-locked progression.

## 7. Working on a task

1. Name the phase the task belongs to. Later-phase work is limited to what was asked.
2. If a player-facing rule changes, update PROJECT_CONTEXT in the same change.
3. If the idea contradicts PROJECT_CONTEXT, ask the author first.
4. Done means: server rules enforced, failed requests change nothing, docs updated.

## Проверка синтаксиса до запуска Studio
Команда `tools/check-syntax.sh` (из папки проекта) проверяет синтаксис всех Lua-файлов в `src/` и за пару секунд находит опечатки. При первом запуске скачивает компилятор Luau в `.tools/` (в git не попадает). Ассистентам: запускать перед каждым PR.
