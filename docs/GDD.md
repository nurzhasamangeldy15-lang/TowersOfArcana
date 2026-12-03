# Towers Of Arcana — Game Design Document

Version: 0.1
Status: First draft
Genre: Roblox MMORPG
Platform: Roblox

## 1. High concept

Towers Of Arcana is a persistent multiplayer fantasy game. Players explore a shared hub world, take on quests, and climb instanced elemental towers. Combat builds come from **Modules** slotted into a loadout. Milestones are recorded as **Achievements**. Players exchange unbound rewards through **Trading**. On a schedule, the shared world gathers for **World Bosses**.

The fantasy is a world where magic is built, not born. Each tower is a living reserve of one element. Climbers bind fragments of that element into modules and carry them back into the world.

## 2. Design pillars

1. **Build expression.** Two players at the same level should feel different because of their modules.
2. **Vertical challenges.** Towers are the main skill-and-build test. Floors get harder; the top floor is a boss.
3. **A shared world.** Quests, trading, and world bosses happen where other players can be seen.
4. **Long goals.** Achievements and tower ranks give reasons to return after the first clear.
5. **Server truth.** Rewards, damage, trades, and quest progress are decided by the server.

## 3. Player fantasy and audience

The player is an Arcanist: a climber who enters the towers, binds elemental modules, and uses them in the open world.

Session length target: 15–40 minutes. A session can be one tower run, a quest circuit in the hub, a trade, or a world boss window.

The first version is for players who like Roblox RPG progression, build slots, and repeatable boss climbs. It is not a hardcore raid simulator and not a player-versus-player game.

## 4. Core loop

1. Accept a quest or read the world-boss schedule in the hub, **Aetherhold**.
2. Enter an elemental tower or patrol the hub for quest targets.
3. Fight with the current module loadout.
4. Earn Arcana (currency), Shards (element materials), and modules.
5. Equip, replace, or trade unbound rewards.
6. Turn in quests and unlock achievement milestones.
7. Spend power on a higher tower floor or the next world boss.

## 5. World

### 5.1 Aetherhold (shared hub)

Aetherhold is the only persistent map in the first version. It contains:

- The **Conclave**, where the main story is given.
- Five **Tower Gates**, one per element. Gates show the player’s best floor and whether the tower is unlocked.
- The **Exchange**, a plaza for opening trades.
- The **Chronicle**, the achievement and collection board.
- The **Spire Watch**, which posts the next world boss, its element, and the time until spawn.
- Vendors that buy materials and sell basic consumables. They do not sell best-in-slot modules.

Players in Aetherhold can see each other, chat with Roblox chat, emote, and inspect public loadout names. Full module lists are visible only during a trade or on the player’s own UI.

### 5.2 Tower instances

Each tower is a reserved server instance for a party of 1 to 4. The outside of the gate stays in Aetherhold. Entering teleports the party into the tower’s floor map and back to the gate on clear, wipe, or forfeit.

### 5.3 World boss arenas

Arenas sit at the edge of Aetherhold. They are part of the shared map, not a separate instance, so anyone present can join. The first version runs one world boss at a time per server.

## 6. Elements

Five elements define towers, modules, bosses, and shard types.

| Element | Identity | Combat bias | First tower |
| --- | --- | --- | --- |
| Ember | Heat, bursts, damage over time | Offense | The Cinder Ascent |
| Tide | Flow, healing, cleanses | Sustain | The Drowned Stair |
| Stone | Armor, control, stagger | Defense | The Granite Well |
| Gale | Speed, knockback, range | Mobility | The Wind Needle |
| Arcane | Mixed rules, amplification | Endgame synthesis | The Arcane Crown |

Ember, Tide, Stone, and Gale unlock through the main story. Arcane unlocks after each of the other four towers has been cleared at least once on Floor 5.

## 7. Progression

### 7.1 Arcanist level

Players have a single level from 1 to 30 in the first version. Experience comes from quests, tower floors, and world bosses. Level raises base health and unlocks loadout slots. It does not replace module power.

| Level | Unlocks |
| --- | --- |
| 1 | Core slot, Offense slot, hub quests, Ember gate |
| 5 | Defense slot, Tide gate |
| 8 | Stone gate |
| 12 | Utility slot, Gale gate |
| 18 | Signature slot |
| 24 | Arcane gate, if the four-tower requirement is met |
| 30 | Level cap for this version |

### 7.2 Tower rank

Each tower stores the highest floor cleared and a clear count. Floor clears are account-wide and persistent. A party’s clear credit uses the floor the party actually finished, and every member who was present at the boss defeat receives credit.

### 7.3 Power sources

- Level: base health and slot unlocks.
- Modules: abilities, stats, and set bonuses.
- Shards: crafting and upgrade material in a later phase. In this version they are quest items, trade goods, and vendor currency alongside Arcana.

## 8. Elemental Towers

### 8.1 Structure

Every tower has 10 floors in design. The first playable tower ships with floors 1–5. Floors 6–10 are reserved in data so the layout does not change later.

A run is a sequence of floors starting at floor 1, or at a checkpoint the party leader has unlocked. Checkpoints exist at floors 1, 5, and 10. Starting above floor 1 requires every party member to have cleared the previous checkpoint on that tower.

Each floor is one room:

- Floors that are not multiples of 5: a combat encounter with a short objective (defeat all enemies, survive a timed wave, or destroy a focus crystal).
- Floor 5 and floor 10: a tower boss.

Wiping on a floor returns the party to that floor’s entrance with the floor reset. Leaving the tower ends the run. Rewards are granted per floor the moment that floor is cleared, so a failed later floor does not revoke earlier rewards.

### 8.2 First tower: The Cinder Ascent (Ember)

| Floor | Encounter | Reward sketch |
| --- | --- | --- |
| 1 | Ember wisps in a ring. Teaches basic attack and dodge. | Arcana, Ember Shards |
| 2 | Shielded ash brutes. Teaches focusing one target. | Arcana, Ember Shards |
| 3 | Flame jets on a timer. Teaches movement. | Arcana, chance of a Common Ember module |
| 4 | Mixed wisps and a caster. | Arcana, Ember Shards |
| 5 | **Cindermote**, a boss that alternates a slam and a rotating fire lane. | Larger Arcana grant, Rare Ember module chance, tower-rank credit |

Later towers follow the same floor grammar with their own enemies, hazards, and bosses. Tide teaches sustain, Stone teaches holding a point, Gale teaches moving while attacking, and Arcane mixes two mechanics from earlier towers on every floor.

### 8.3 Party rules

- Solo play is fully supported. Enemies scale by party size: 1, 2, 3, or 4.
- Scaling changes health and count, not the mechanics.
- Loot is personal. Players do not roll against each other.
- A player more than 10 levels above the recommended floor still receives rewards, but module drop rates do not increase with level.

Recommended level for Cinder Ascent floors 1–5 is 1–8.

### 8.4 Failure and lockout

There is no daily lockout. Towers are repeatable. Boss module drops use a pity counter per player per tower: after 5 floor-5 clears without a Rare or better, the next floor-5 clear guarantees a Rare of that element. Pity resets when that drop happens.

## 9. Modules

Modules are the build system. A module is an item with an element, a slot, a rarity, stats, and one effect.

### 9.1 Slots

| Slot | Role | Unlocked |
| --- | --- | --- |
| Core | Defines the basic attack element and a passive | Level 1 |
| Offense | A damaging active ability | Level 1 |
| Defense | A defensive active or strong passive | Level 5 |
| Utility | Movement, cleanse, or crowd control | Level 12 |
| Signature | A long-cooldown ultimate tied to tower progress | Level 18 |

Empty slots still allow basic unarmed melee, which deals low physical damage and exists so a new character can clear Floor 1.

### 9.2 Rarity

Common, Rare, Epic, Legendary.

Higher rarity raises stat magnitude and, from Rare upward, can add a secondary condition (for example, “bonus damage against burning targets”). Legendary modules are world-boss and Arcane-tower rewards only. They are never sold by vendors.

### 9.3 Set bonuses

Equipping two modules of the same element grants a minor bonus. Equipping four grants a major bonus. The Signature slot counts.

| Element | Two-piece | Four-piece |
| --- | --- | --- |
| Ember | Attacks apply a short burn | Burn damage is increased and can jump once |
| Tide | Healing and shields are stronger | A heal also removes one negative effect |
| Stone | Damage taken is reduced | Being hit can briefly stagger the attacker |
| Gale | Move speed is increased | Dodge travels farther and shortens a cooldown |
| Arcane | All cooldowns are slightly shorter | The Signature starts with one charge when a tower boss fight begins |

Bonuses are fixed per element so players can plan a loadout without hidden rolls.

### 9.4 Binding

- A module dropped in a tower or from a world boss is **unbound** until equipped.
- Equipping binds it. Bound modules cannot be traded.
- Quest-reward modules are bound on receipt.
- Vendors can buy bound and unbound modules for Arcana. Selling is permanent.

### 9.5 Example modules

| Name | Element | Slot | Rarity | Effect |
| --- | --- | --- | --- | --- |
| Cinder Spark | Ember | Core | Common | Basic attack becomes a short fire bolt. |
| Ash Lance | Ember | Offense | Rare | Line attack that applies burn. |
| Kiln Ward | Ember | Defense | Rare | Briefly reduce damage taken and pulse burn around the player. |
| Tidewell | Tide | Core | Common | Basic attack heals the lowest-health ally for a small amount. |
| Bulwark Plate | Stone | Defense | Epic | Grant a shield and slow nearby enemies. |
| Arc Needle | Gale | Offense | Rare | Fast projectile that knocks a small enemy back. |
| Crown Sigil | Arcane | Signature | Legendary | Amplify the next three abilities. |

The first content pass needs at least four modules per element for Core, Offense, and Defense, plus two Utility and one Signature for Ember. Other elements can ship with fewer modules until their towers exist.

## 10. Combat

Combat is real-time and third person, using the Roblox character.

- **Basic attack** comes from the Core module and has a short cooldown.
- **Active skills** come from Offense, Defense, Utility, and Signature. Each has a cooldown and, where noted, a resource cost in **Focus**.
- Focus regenerates over time and fills faster while in combat. Maximum Focus is 100.
- Dodging has a short cooldown and is available even with an empty Utility slot. Gale bonuses improve it.
- Enemies telegraph ground shapes before heavy hits. Players can dodge or leave the shape.
- Other players’ damage is visible only as combat text on their own client. The server decides hit, damage, and death.

Player death in Aetherhold respawns at the Conclave with no item loss. Death in a tower respawns the player at the current floor entrance after a short delay. Death during a world boss respawns at the arena rim; the player can run back in.

There is no player-versus-player damage in this version.

## 11. Quests

Quests guide the unlock order and give predictable rewards between random drops.

### 11.1 Types

| Type | Repeat | Purpose |
| --- | --- | --- |
| Main | Once | Unlock gates, slots context, and the world-boss introduction |
| Side | Once | Optional characters and extra modules |
| Daily | Once per real-world day | Steady Arcana and shards |
| Bounty | Repeatable after turn-in | Short hunt objectives tied to the active world boss or a tower |

Three dailies are offered at a time. The daily list refreshes on a fixed UTC day boundary.

### 11.2 Quest structure

A quest has an id, a title, a giver, ordered objectives, rewards, and prerequisites. Objectives are one of: talk, defeat a specific enemy type, clear a tower floor, equip a module, collect a shard, enter a trade, or deal damage to a world boss.

The client shows objectives. The server advances them when the matching event happens. Talking to an NPC only completes a talk objective; it never grants items by itself.

### 11.3 Main story (first version)

1. **The Gate Is Open.** Arrive in Aetherhold, equip the starter Cinder Spark, enter Cinder Ascent, clear Floor 1.
2. **Ash and Order.** Clear Floor 3. Unlocks the Defense-slot explanation and a bound Rare choice of one Ember Defense module.
3. **A Second Element.** Reach level 5 and clear Cinder Floor 5. Unlocks the Tide gate.
4. **What the Watch Sees.** Deal damage to any world boss once. Unlocks bounties.
5. **Trade Fair.** Complete one trade, or sell one module to a vendor if the player has no trade partner. This step exists so solo players are not stuck.
6. **The Other Stairs.** Clear Tide, Stone, and Gale at Floor 5 as those gates unlock.
7. **Crown Approach.** With four Floor-5 clears and level 24, open the Arcane gate.

Side quests can wait until the main path through Ember and one daily board exist.

## 12. Achievements

Achievements are permanent records. They are not quests: quests are accepted and turned in; achievements complete silently when their condition is met, then appear in the Chronicle.

### 12.1 Categories

| Category | Examples |
| --- | --- |
| Tower | Clear each tower’s Floor 5. Clear Cinder Floor 5 ten times. |
| Combat | Defeat 100 enemies. Defeat a tower boss without being downed. |
| Quest | Finish the main story through Crown Approach. Complete 7 dailies. |
| Trade | Complete a trade. Trade an Epic module. |
| World Boss | Damage a world boss. Be present for a world-boss defeat. |
| Collection | Equip a four-piece set. Own one module of each element. |

### 12.2 Rewards

Achievement rewards are titles, small Arcana grants, and cosmetic auras. They do not grant Legendary modules or exclusive combat power. Titles display above the character name in Aetherhold.

Claiming is explicit. Completing the condition stores it as earned; the player claims the reward at the Chronicle so grants are visible and idempotent.

### 12.3 First achievement list

1. First Spark — clear Cinder Floor 1. Title: Spark.
2. Mote Breaker — defeat Cindermote. Title: Ashclimber.
3. Loaded — equip three modules at once. Arcana grant.
4. Open Hands — complete a trade. Title: Broker.
5. Witness — damage a world boss. Arcana grant.
6. Set Bound — activate any two-piece bonus. Cosmetic aura for that element.
7. Fourfold — activate any four-piece bonus. Title: Attuned.
8. Daily Hand — complete 7 dailies. Arcana grant.
9. Crown Key — unlock the Arcane gate. Title: Crownbound.
10. Chronicle Start — claim 5 achievements. Small Arcana grant.

## 13. Trading

Trading lets players move unbound modules, shards, and Arcana.

### 13.1 Rules

- Two players in Aetherhold, within range of each other or the Exchange, may start a trade.
- Each side places offers: modules, shard stacks, and an Arcana amount.
- Bound modules, quest items, and titles cannot be added.
- Both sides lock. After both locks, offers are frozen. Both sides must confirm. Either side can cancel before confirm.
- If the offered items are no longer in the inventory at confirm time, the trade fails and nothing moves.
- A player may have one open trade at a time.
- Trades have no tax in this version. Vendor sales are the Arcana sink.

### 13.2 Safety

- The UI shows item names, rarity, and whether an item is unbound before lock.
- Legendary offers show an extra confirm step.
- The server compares the locked snapshot to the confirm snapshot.
- There is no mail and no “trade while offline.”

## 14. World Bosses

World bosses are scheduled fights in Aetherhold.

### 14.1 Schedule

A boss spawns every 60 minutes of server uptime, on the hour boundary the server tracks. If the previous boss is still alive, the new spawn waits until it is defeated or it despawns. A boss despawns after 15 minutes if it has not been defeated.

The first boss is **Hollow Pyre**, an Ember world boss at the Spire Watch arena. Later bosses reuse Tide, Stone, Gale, and Arcane as those towers ship. The schedule rotates in that order once more than one boss exists. Until then, every spawn is Hollow Pyre.

### 14.2 Fight

- Hollow Pyre has a large health pool scaled by the number of players who have dealt damage in the last 20 seconds, with a minimum and a maximum.
- It uses a slam, a fire lane, and a add-spawn. These mirror Cindermote so tower practice matters.
- Players who die can return from the arena rim.
- Contribution is damage dealt plus healing done, each tracked per player.

### 14.3 Rewards

On defeat, every player above a small contribution floor receives Arcana, Ember Shards, and achievement credit. A separate roll can award an unbound Ember module of Rare or Epic quality. Legendary chance is very low and only starts after Arcane content exists; Hollow Pyre does not drop Legendaries in the first version.

Players under the contribution floor get a small Arcana consolation and no module roll. This blocks rewards for players who only arrive for the killing blow.

## 15. Economy

| Resource | Sources | Sinks |
| --- | --- | --- |
| Arcana | Quests, floors, bosses, selling modules | Vendor consumables, future repairs and upgrades |
| Shards | Floors, bosses, dailies | Future crafting; tradable now |
| Modules | Towers, bosses, quests | Equip (binds), vendor sale, trade if unbound |
| Titles and auras | Achievements | None; cosmetic |

Vendors sell healing draughts that restore health out of combat or between pulls. Draughts do not drop from bosses and are cheap. They are a convenience, not a required purchase.

No Robux products are part of this design version. If they are added later, they are cosmetic only and stay out of the trade window.

## 16. Social

- Parties of up to 4 for towers. Party leader selects the tower and the starting floor.
- World bosses need no party. Contribution is individual.
- Chat is Roblox default chat.
- Inspect shows level, title, and element set name (for example “Ember 4”), not every stat, except inside a trade.

## 17. User interface

- **Loadout:** five slots, set-bonus text, equip and unequip.
- **Inventory:** modules, shards, draughts. Bound items are marked.
- **Quest log:** main, side, daily, bounty.
- **Chronicle:** achievements, earned and claimed state.
- **Tower gate:** floors, best clear, party start.
- **Trade window:** two offer columns, lock, confirm, cancel.
- **Boss banner:** name, time until spawn or health while active.

UI is built after the server events for that system exist. Text and layout can be plain in the first playable pass.

## 18. Out of scope for this version

- Player versus player
- Guilds and housing
- Crafting and module upgrades
- Tower floors 6–10
- More than one hub map
- Auction house, mail, or cross-server trading
- Monetized power

## 19. First playable target

A new player can enter Aetherhold, finish “The Gate Is Open,” clear Cinder Ascent through Floor 5 with a module loadout, see at least one achievement become claimable, and find the world-boss timer. Trading and the other towers can follow in the order in `ROADMAP.md`.

## 20. Terminology

| Term | Meaning |
| --- | --- |
| Arcanist | The player character |
| Aetherhold | The shared hub |
| Element | Ember, Tide, Stone, Gale, or Arcane |
| Tower | Instanced multi-floor challenge for one element |
| Floor | One room inside a tower |
| Module | Equippable build piece with a slot, element, and effect |
| Loadout | The modules currently equipped |
| Focus | Combat resource spent by some actives |
| Arcana | Primary currency |
| Shard | Element material |
| Bound | Cannot be traded |
| Chronicle | Achievement board |
| Exchange | Trade area in the hub |
