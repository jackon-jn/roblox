# MVP spec: server/client contract

Sources of truth for game design: the Ability System GDD and the Affinity System GDD (PDFs kept outside this repo by omivie). Values in data tables are starting proposals, not final balance.

**PvP rule (2026-12-09):** players hit each other only in a duel or with the Test-panel PvP toggle on both. Every target query takes the caster (`owner`) and goes through `Core.hostileTo`; a held player can only be hit by the holder.

## Affinity + Ability test build (issue #11, owner omivie)

Scope: all 64 affinities and all 144 techniques usable from a test panel (everything unlocked), per-affinity looks built from parts, a boy/girl body chosen on first join, training dummies and simple bandits. Not yet: skill tree, mastery, trials, awakening odds, shrines, PvP.

### Systems and owners

| Side | System | Owner | Job |
|---|---|---|---|
| server | `PlayerData` | omivie | ProfileStore sessions; `get(player)`, `whenLoaded(player)`. Store name scoped per `game.PlaceId`. |
| server | `Avatar` | omivie | Body choice, spawning with a fixed body (own avatar ignored), affinity looks. |
| server | `Combat` | omivie | Casts, frames, statuses, reactions, damage, energy/stamina, entities (fields, walls, traps, summons). |
| server | `Affinity` | omivie | Equip rules, attributes, effect primitives hooked to Combat events. |
| server | `Enemies` | omivie | Training dummies, boss dummy, bandits at tagged spawns. |
| client | `Avatar`, `TestPanel`, `Hud`, `Fx` | omivie | Body picker, test panel, combat HUD, visual effects. |
| shared | `Abilities/*`, `Affinity/*` | omivie | Data tables + specs. |

### Saved data (one key per system)

`Avatar = { Body = "Boy" | "Girl" | nil, Look = { Skin = 1..8, Face = 1..6, Hair = 1..7, HairColor = 1..10, Outfit = <outfit id> } | nil, Outfits = { [<outfit id>] = true } }` (`Look` is nil until the creator is finished; starter outfits are always owned; earned outfits are added by the server), `Affinity = { Active = "Unbound" | <id> }`, `Abilities = { Loadout = { [1..4] = techniqueId | "" } }`.

### Remotes (client to server). All arguments checked on the server; bad calls are dropped.

| Remote | Args | Server checks | Rate/s |
|---|---|---|---|
| `Avatar.ChooseBody` | `body: string` | `"Boy"` or `"Girl"`; first choice any time; later changes only in the test build (`TEST_MODE` in Avatar) and out of combat | 1 |
| `Avatar.SaveLook` | `look: table` | Body `"Boy"`/`"Girl"`; Skin, Face, Hair, HairColor integers in range (`src/shared/Avatar/Options.luau`); Outfit owned (starter or in `Outfits`); allowed on first join (no `Look` yet) or while the player is within 12 studs of a part tagged `Mirror`; out of combat; alive. Re-dresses in place (no respawn) | 1 |
| `Affinity.Equip` | `id: string` | known id (or `"Unbound"`); not in combat (no damage dealt or taken for 5 s); alive | 3 |
| `Combat.SetSlot` | `slot: number, techniqueId: string` | integer 1-10 (`Frames.SLOTS`); known id or `""`; no duplicate in another slot; at most 2 movement techniques (`Mechanics.MAX_MOVE`); refused in combat, mid-cast, mid-hold or while the slot's recast window is open. Cooldowns belong to the technique, so re-slotting never resets one | 10 |
| `Combat.Cast` | `slot: number, aim: Vector3` | integer 1-10; finite Vector3; alive; slot has a technique; cooldown; energy; range clamp; line of sight. A second press of the same technique during its own windup is the **perfect press**: from 0.1 s before to 0.1 s (plus up to 0.25 s of round trip) after the cue at 70% of a windup of at least 0.25 s it adds +25% outgoing bonus (inside the +35% clamp), once per cast | 15 |
| `Combat.Release` | `slot: number, aim: Vector3, lob: boolean?` | integer 1-10; finite Vector3; boolean or nil. Ends a Hold technique's charge (key up after a hold, a click, a second press, or a right click with `lob` = throw close); the server clamps the hold to the mechanic's `maxHold` and fires anyway at the limit | 15 |
| `Combat.Aim` | `aim: Vector3` | finite Vector3. The pointer a steered technique follows (Cinder Rain); stored only while one runs, the server limits how fast and how far the effect follows it | 15 |
| `Combat.Cast` / `Combat.Basic` predicted flag | an optional last `predicted: boolean` | the client already started the move itself (Sky Strike rise, hover and dive; Fuse sprint; chase flight, numbers in `Shared.Abilities.Predict`). The server runs the same move without sending `Combat.Move`, and sends `Combat.Halt` if it refused the cast or chase | (same as the remote) |
| `Duel.Invite` | `target: Player` | a Player in the game, not the sender, within 60 studs, neither in a duel; an invite lasts 12 s | 1 |
| `Duel.Respond` | `from: Player, accept: boolean` | only answers a live invite from that player; accept starts the duel (both become each other's PvP opponents) | 2 |
| `Duel.Forfeit` | (none) | ends the sender's duel; the opponent wins | 1 |
| `Duel.TestPvP` | `on: boolean` | Test-panel toggle: sets the player attribute `PvP`; every toggled player can fight every other toggled player | 2 |
| `Combat.Basic` | `aim: Vector3` | finite Vector3; alive; can act. A 4-hit string (recovery 0.3/0.3/0.35/0.75 s; the string resets after 1 s): each hit steps in (stopping 3.2 studs from the enemy ahead), the 4th hits 1.6x and knocks back 14 studs (a wall behind adds 30 stagger). If an enemy the player launched (Lifted) is within 40 studs and 1.2 s, the press is the **chase** instead (fly up, grab, dive, slam: 1x + 2x basic damage, 40 stagger, 1x to others within 8 studs); it may cancel the player's own recovery, never a windup or hold | 5 |
| `Combat.Dodge` | `direction: Vector3` | finite Vector3; alive; can act (not frozen, staggered or held); 0.6 s lockout; 20 stamina, +15 when it cancels a cast's windup (the cast never fires; its cooldown stays) or recovery. The client starts the dodge itself on key press (`Frames.DODGE_DISTANCE/TIME`); a refused dodge gets `Combat.Halt` | 3 |

### Server to client

| Remote | Payload | Meaning |
|---|---|---|
| `Avatar.PickBody` | none | (replaced by `Avatar.OpenCreator`) |
| `Avatar.OpenCreator` | `look: table?` | open the character creator: on first join (`nil`), or at a `Mirror` with the current look |
| `Combat.Cooldown` | `slot: number, seconds: number` | start the slot's cooldown sweep |
| `Combat.Move` | `direction: Vector3, distance: number, duration: number, steer: boolean?, stop: boolean?` | the owning client moves its own character (Dash, dodge, chase); `steer` follows the movement input, `stop` brakes at the end in any direction |
| `Combat.Fx` | `fx: table` (below) | transient visual effect, all clients |
| `Combat.Popup` | `position: Vector3, text: string, color: Color3` | floating text: damage, heals, reaction names |
| `Combat.Notice` | `text: string` | short message to one player ("Not enough energy") |
| `Combat.Recast` | `slot: number, seconds: number` | a press-again window opened on that slot for `seconds` (0 = closed); the HUD shows it instead of the cooldown |
| `Combat.Halt` | none | stop the move this client is running (a predicted dodge the server refused) |
| `Combat.Chase` | `target: Model, seconds: number` | an enemy this player launched can be chased with the basic attack for `seconds` (the client marks it) |
| `Combat.Displace` | `kind: "launch"/"shove"/"hold"/"release", data` | PvP only: the server moves a player's body through that player's own client. launch `{velocity}` (capped 110 studs/s up), shove `{displacement}`, hold `{grip: Attachment, seconds}` (at most 1.2 s; a dodge in the first 0.15 s breaks free), release `{velocity?}` (the throw) |
| `Duel.Invited` / `Duel.Started` / `Duel.Ended` | `from: Player` / `opponent: Player` / `result: "won"/"lost"/reason` | the duel card, banner and result on the player's screen |
| `Combat.Reaction` | `{name: string, position: Vector3, caster: number (UserId, 0 = none), target: Model?}` | a reaction (combo) fired: all clients draw its effect and label; the caster and the hit player also see the big banner. `name` matches `Abilities/Reactions` `byName` |

`Combat.Fx` tables (`color: Color3` on all; optional tags `domain` (domain id, or "Basic"), `technique` (technique id) and `reaction` (reaction id) pick the effect style):
`{kind="Bolt", id, origin, direction, speed, range, size}`, `{kind="BoltEnd", id}`, `{kind="Slash", origin, direction, range}`, `{kind="Telegraph", position, radius, duration}`, `{kind="Blast", position, radius}`, `{kind="Beam", from, to}`, `{kind="Ring", position, radius}`. `{kind="Cast", caster: Model, frame, windup, point}` (windup tell, sent when a cast starts). `{kind="Hit", target: Model, attacker: Model?, position, crit, heavy}` (impact feel, every non-DoT hit).
Interaction kinds (drawn by `Fx/Interact`): `{kind="Chase", caster, target, flight, hang}` (fly up for `flight` s, grab, hoist for `hang` s), `{kind="Throw", caster, target}` (the chased body hurled down), `{kind="Slam", caster?, target?, position}` (a body driven into the ground: crater, slabs, quake), `{kind="Perfect", caster}`, `{kind="Cancel", caster}`, `{kind="WallSlam", position, normal, delay}`, `{kind="Rain", caster, seconds, radius, reach}` (Cinder Rain: the caster's client shows its steering ring and streams `Combat.Aim`), `{kind="SkyAim", caster, rise, seconds, reach, radius, technique}` (Skystride: the caster's own client shows the bird's-eye view and the ground circle; its recast aim is the circle), `{kind="SummonStrike", summon: BasePart, target, grab: bool}`, `{kind="SummonCommand", summon, target?, point}`. `Cast` may carry `perfectAt` (seconds into the windup of the perfect-press cue) and `Slash` may carry `caster`, `step` (1-4, the basic string) and `finisher`.
Persistent things (fields, walls, traps, summons, decoys, gates) are real server parts in `workspace.CombatEntities`, so every client sees them without extra messages.

### Replicated state (attributes, read-only for clients)

- Player: `Body`, `Affinity`, `Loadout` (`"id|id|id|id"`, empty slots are `""`), `InCombat` (bool).
- Character and enemy models: `Energy`, `Stamina` (players), `Shield`, `Stagger` (0-100), `Statuses` (comma list of status ids, then affinity marks prefixed `~`, e.g. `"Wet,Scorch,~BloodMark"`), `Concealed` (bool).
- Enemy models carry the CollectionService tag `Enemy`; bosses have attribute `IsBoss = true`.
- Combat entity parts (`workspace.CombatEntities`): `Domain`, `EntityKind`, `OwnerId`; summons also `Summon` (Melee / Ranged / Shield / Repair / Decoy / Turret / Plant); Orbit Guard stones `OrbitIndex`, `OrbitCount` (welded to the caster, the client animates the orbit); the caster carries `OrbitStones` (stones left), `Blocking`, `Phasing`.
- `Combat.Fx` Slash for Steel Rend carries `step` (1-3).
- Grabs (`Combat/Hold`): a held model is pinned to its holder for at most 1.5 s, put in the `Held` collision group (touches nothing) and cannot act; NPC victims only until PvP worlds exist. Melee summons climb out of the ground for 1.1 s; `Minion` is a Recast mechanic: each press during the summon's life commands it (enemy near the aim: sprint, strike at 1.5x, hold it 1.2 s; ground: go there), and the owner's basic hits point idle summons at the target. Technique option `hpCost` (fraction of max HP) replaces the energy cost.

### World tags read by code

| Tag | Read by | Meaning |
|---|---|---|
| `TrainingDummySpawn` | Enemies | a training dummy stands here (big HP, regenerates) |
| `BossDummySpawn` | Enemies | a boss dummy (immune to hard control; control becomes stagger) |
| `BanditSpawn` | Enemies | a bandit spawns here, chases and hits players, respawns |
| `BanditCamp` | Enemies | three enemies spawn around this part and respawn. Optional string attribute `Kind` (`"Bandit"` default, or `"Scrapper"`): see "First camp" below |
| `Mirror` | Avatar | standing within 12 studs (ProximityPrompt) opens the character creator to change the look for free |

### Data table schemas (shared, code-free, checked by specs)

- `Abilities/Domains`, `Frames`, `Statuses`, `Reactions`: hand-written from the GDD.
- `Abilities/Techniques`: `list` of 144 `{ id = "Domain.PascalName", name, domain, rank = 1|2|3, frame, text, synergy, options = {...} }`, exactly 2 per rank per domain, in GDD order. `options` keys only from `Abilities/TechniqueOptions`.
- `Affinity/Affinities`: `list` of 65 entries (Unbound + 64): `{ id, name, family, tier = 0..4, parents = {ids}, level, text, objective, attributes = {key = fraction}, effects = { {p = "<Primitive>", ...} } }`. Attribute keys from `Affinity/Attributes`, primitives from `Affinity/Primitives`. A normal node also gets its parents' effects (own lineage only); a hybrid (tier 4) gets only its own list.
- `Affinity/Looks`: per family and per affinity, part specs welded to the body (see the module header).

### Combat rules used by the server (from the GDD)

Techniques run by their mechanic (`Abilities/Mechanics`: windup, recovery, input Tap / Hold / Recast); a Recast press inside the window is free; Silenced blocks casting, Sealed blocks movement techniques. Controls (PC): number keys 1-9 and 0 cast slots 1-10 (hold the key for Hold techniques; the Roblox tool backpack is off), Shift dodge, click basic attack, T Test panel; Roblox Shift Lock is rebound to Ctrl. Power 100, player max HP 600 (test value). Changing affinity re-dresses the living character in place (no respawn, no refill). An interrupted windup refunds 50% of the energy. The default Roblox health regen script is removed; regen comes only from affinity stats. Energy 100, +7/s out of combat, +4/s in combat. Stamina 100, +10/s, dodge costs 20. Basic attack 0.40, no mark. Status refresh up to 8 s; one reaction per target per cast, at most 3 per cast; reaction damage capped at 0.60 x Power per target per 2 s. Reactions, echoes and damage over time never trigger reactions or affinity on-hit effects. Clamps: coefficient at most 1.35x base before reactions, cooldown at least 65% of base and 1 s, cost at least 60%. Entity caps per player: 2 fields, 3 traps, 2 walls, 2 summon slots, 1 gate pair; the oldest is replaced.

### Character looks (decided 2026-12-08, `decisions.md`)

Every player wears one blocky base built from their `Look`:
- **skin:** the body parts' Color;
- **outfit:** SurfaceAppearance Overlay layers with transparent skin;
- **face:** a sticker Decal on the head;
- **hair:** a tinted kit mesh.

On top, the active affinity's **signature** (data in `src/shared/Avatar/Signatures.luau`): a skin tint, an eye overlay, and kit pieces by tier. Hair, face and outfit stay the player's.

Templates live in `ReplicatedStorage.CharacterKit` in each place (installed by `tools/looks`):
- 15 body MeshParts;
- outfit SurfaceAppearances per part;
- kit pieces (hair styles, signature pieces).

The server clones them, because scripts cannot set SurfaceAppearance maps. Robux items: none until both developers agree; if ever, only fixed-price, previewed, permanent, non-random cosmetics.

## Progression, items, quests, dungeon (issues #52-#56, owner jackon-jn)

Decided by jackon-jn on 2026-12-09. omivie keeps the ability side. These four parts are built in parallel against this contract.
- **Gear:** gives stats only, no new moves.
- **Death:** costs nothing in the open world. In the dungeon it costs the run's unbanked gold and items; XP is kept.
- **Levels:** small stat growth, a level gate on gear, and skill points. The skill tree (omivie, not built) spends the points.
- **Players:** no trading between players. Killing a player (duel, PvP toggle) gives nothing.
- **Numbers:** values in the data tables are starting proposals.

### Systems and owners

| Side | System | Issue | Job |
|---|---|---|---|
| server | `Progression` | #52 | XP, level, gold, skill points; XP and gold for kills |
| server | `Stats` | #52 | level and gear bonuses, as `Combat/Core` `Stats` fractions |
| server | `Inventory` | #53 | items, equip, upgrade at a forge, item drops for kills |
| server | `Quests` | #54 | quest board; Bounty, Survival and Rescue quests; the bandit raid event |
| server | `Dungeon` | #55 | endless floors, the run bag, bank or lose |
| client | `Progression`, `Inventory`, `Quests`, `Dungeon` | same as server | each feature's own screen, built from `Theme.luau` and checked at phone size; no edits to `Hud` |
| shared | `Progression/*`, `Items/*`, `Quests/*`, `Dungeon/*` | same | code-free data tables with specs |

### Server functions between systems

A caller whose callee has not merged yet uses a stub with the same signature.

- `Progression.addXp(player, amount: number, source: string)`, `Progression.addGold(player, amount: number, source: string)`, `Progression.spendGold(player, amount: number, reason: string): boolean`. `spendGold` returns false when the player is short; gold never goes negative.
- `Progression.level(player): number`, `Progression.spendSkillPoint(player): boolean` (for the skill tree).
- `Inventory.add(player, itemId: string, count: number): boolean` (adds up to the stack limit; false if nothing fits), `Inventory.remove(player, itemId, count): boolean` (false if short; takes nothing then), `Inventory.count(player, itemId): number`.
- `Inventory.rollLoot(kind: string, luck: number?): { [string]: number }`: a pure roll on the loot table, with no side effects.
- `Inventory.bonuses(player)`: the equipped gear's stats, upgrades included.
- `Inventory.onEquipChanged(callback: (player) -> ())`: fires after an equip, an unequip, an upgrade of an equipped item, losing an equipped item, and once when the player's data loads. `Stats` subscribes to rebuild combat stats; `Inventory` never requires `Stats`.
- `Stats.bonuses(player): { [string]: number }`: level growth plus `Inventory.bonuses`. Keys are `Combat/Core` `Stats` keys; values are fractions added to the affinity's own.
- `Stats.onChanged(callback: (player) -> ())`: fires on a level-up or an equip change.
- `Progression.onLevelChanged(callback: (player) -> ())`: a change callback that `Stats` subscribes to in its `start()`. Dependencies run one way: `Stats` requires `Progression`; `Progression` never requires `Stats` (a require cycle breaks `Loader`).
- `Progression.grant(player, xp: number, gold: number, source: string, items: { [string]: number }?)`: gives XP and gold together and fires the `Progression.Reward` popup (`items` is only shown; the caller adds them). Quests and kills use it.
- `Dungeon.inRun(player): boolean`.
- Quest enemies: `Quests` spawns them with the attributes `QuestId` (string) and `QuestOwner` (the owner's UserId); they count for the owner whoever lands the last hit. Raid bandits carry `Raid = true`.
- `RunId` enemies: an enemy spawned by `Dungeon` carries the attribute `RunId`. `Progression` gives its XP as usual. Its gold and items go to the run bag (rolled by `Dungeon`), not to the player; `Progression` and `Inventory` skip them.

### First camp (#68, part 1: code)

The first fight is a small camp of weak enemies just outside the Havenrest gate plaza. Owner decision 2026-12-10.

- **New enemy kind `Scrapper`** in `Enemies` (a small separate PR to omivie's system): 60 HP, speed 12, damage 10, one swing every 2.2 s. The Bandit has 300 HP, speed 14, damage 30 and swings every 1.5 s. A basic hit does 40 (0.4 x 100 power), so a Scrapper dies in 2 hits. Per-kind `damage` and `attackTime` move into `SETTINGS`; Bandit values stay exactly as they are.
- **`BanditCamp` attribute `Kind`** (string, optional). `Enemies` reads it once when the part is tagged and spawns that kind. Missing, not a string, or not a kind in the allowed list (`Bandit`, `Scrapper`) falls back to `Bandit`. `Dummy` and `Boss` are not allowed through this attribute. A client cannot set attributes on world parts, so no remote is involved.
- **Rewards (`Progression/Rewards`):** `Scrapper = { xp = 25, gold = { min = 1, max = 3 }, fadeAbove = 3 }`. Four kills give 100 XP, which is level 2.
- **No farming next to town:** an optional `fadeAbove` on a reward means a player above that level gets `xp` and gold times `max(0, 1 - 0.25 * (level - fadeAbove))`. A level-4 player gets 75%, level 7 and above get 0. Amounts round down to whole numbers, and a reward of 0 XP and 0 gold is skipped without a popup. Bandit has no `fadeAbove`, so it pays as before.
- **What the server validates:** the kind comes only from the closed list above; XP and gold come only from the table; the fade uses the player's saved level on the server.
- **Cheater view:** nothing new is sent by the client. Leaving the camp area makes the enemies leash back home (existing `BANDIT_LEASH`); there is no way to raise a Scrapper's reward.

### Hooks in omivie's systems (#56; omivie adds them or reviews a small PR)

1. `PlayerData` TEMPLATE gets the four saved-data keys below.
2. `Enemies.spawn(kind: string, at: CFrame, opts: { respawn: boolean?, level: number?, attributes: { [string]: any }? }): Model?`: a one-off enemy for quests and dungeon floors, scaled by `level`.
3. `Enemies.onKilled(callback: (kind: string, model: Model, credit: { [Player]: number }) -> ())`. `credit` is each player's share (0-1) of the damage dealt to that enemy. With no damage tracking, the last hitter gets 1.
4. `Affinity` adds `Stats.bonuses(player)` to the stats it passes to `Combat.applyStats` (its `Affinity/Attributes` caps still apply to the sum), and rebuilds them on `Stats.onChanged`.
5. `Test` gets a map area for jackon-jn's world objects: quest board, forge, dungeon entrance, quest sites. Its name is agreed with omivie.

### Saved data (one key per system)

- `Progression = { Xp = 0, Level = 1, Gold = 0, SkillPoints = 0 }`
- `Inventory = { Items = { [itemId] = count }, Equipped = { Weapon = "", Armor = "", Relic = "" }, Upgrades = { [itemId] = level } }`
- `Quests = { Active = { [questId] = progress }, Done = { [questId] = completion os.time() } }`
- `Dungeon = { BestFloor = 0 }`

### Remotes (client to server). All arguments checked on the server; bad calls are dropped.

| Remote | Args | Server checks | Rate/s |
|---|---|---|---|
| `Inventory.Request` | (none) | data loaded (ignored before); the client sends it once on start to get an `Inventory.Sync` | 1 |
| `Inventory.Equip` | `itemId: string` | known gear id; owned (count at least 1); level at least the item's level; alive; not in combat | 3 |
| `Inventory.Unequip` | `slot: string` | `"Weapon"`, `"Armor"` or `"Relic"`; alive; not in combat | 3 |
| `Quests.Accept` | `questId: string` | known id; within 12 studs of a `QuestBoard`; level at least the quest's level; not already active; at most 3 active; repeat cooldown passed (from the saved `Done` time) | 2 |
| `Quests.Abandon` | `questId: string` | active. Abandoning starts the quest's repeat cooldown, as a completion does, so Abandon/Accept cannot farm enemies | 2 |
| `Dungeon.Enter` | (none) | within 12 studs of a `DungeonEntrance`; alive; not in combat, a duel or a run | 1 |
| `Dungeon.Continue` | (none) | in a run; the current floor is cleared | 1 |
| `Dungeon.Leave` | (none) | in a run; the current floor is cleared. Banks the bag (`Progression.addGold`, `Inventory.add`) and returns the player to the entrance | 1 |

### Server to client

| Remote | Payload | Meaning |
|---|---|---|
| `Progression.Reward` | `{ xp: number, gold: number, items: { [string]: number }?, levelUp: number? }` | reward popup |
| `Inventory.Sync` | `{ items, equipped, upgrades }` | full snapshot after any change and on join |
| `Quests.Sync` | `{ active = { [questId] = { progress, goal } }, available = { questId } }` | after any change and on join |
| `Dungeon.State` | `{ floor, cleared: boolean, bag = { gold, items } }` or `nil` | run state; `nil` means no run |

Player attributes (read-only for clients): `Level`, `Xp`, `Gold`, `SkillPoints`, `InDungeon`.

### World tags

| Tag | Read by | Meaning |
|---|---|---|
| `QuestBoard` | Quests | quests are offered here (ProximityPrompt) |
| `BountySpawn` | Quests | a named bounty target can appear here |
| `SurvivalArena` | Quests | centre of a survival-waves quest |
| `RescueSite` | Quests | a captive guarded by bandits; free them with a ProximityPrompt once the guards are down |
| `RaidPoint` | WorldDirector | a village the director's Raid event attacks |
| `Forge` | Inventory | the upgrade station |
| `DungeonEntrance` | Dungeon | entry to the endless dungeon |

Dungeon floors are built by code in a region far from the map (greybox for now), so they need no map edits beyond the entrance.

### Data tables (shared, code-free, checked by specs)

- `Progression/Levels`:
  - `xpToNext` list per level, with `MAX_LEVEL`
  - `growth = { <stat key> = fraction per level }`
  - `skillPointsPerLevel`
- `Progression/Rewards`: per enemy kind, `{ xp, gold = { min, max } }`.
- `Items/Items`: `list` of entries `{ id, name, slot = "Weapon"|"Armor"|"Relic"|"Material", level, stats = { <stat key> = fraction }, maxUpgrade, upgrade = { gold, materials = { [itemId] = n } }, maxStack }`.
  - Stat keys come from `Items/StatKeys`, which matches `Combat/Core` `Stats`.
- `Items/Loot`: per enemy kind, a list of `{ item, chance, min, max }`.
- `Quests/Quests`: `list` of entries `{ id, name, type = "Bounty"|"Survival"|"Rescue", level, goal, rewards = { xp, gold, items }, repeatAfter }`.
  - also per entry: `kind` (the enemy kind to spawn), `enemyLevel`, and `target` (the name of a Bounty's one named enemy).
  - rejoin shortcut: enemies are not saved, so on rejoin each active quest restarts its encounter with progress 0.
- `Dungeon/Floors`: per floor range,
  - enemy kinds and count
  - the enemy level per floor
  - the loot `luck` per floor

### How a cheater would try it, and the answer

- **Amounts:** every amount comes from a data table on the server. The client sends only ids and intent.
- **Gold:** gold changes only through `Progression`; it never goes negative and is capped at 1e9.
- **Kill rewards:** nothing for killing players or for enemies the player did not damage.
- **Dungeon:** Solo only: one player per run; other players cannot enter, damage run enemies or add to its bag. Rooms are 600 studs apart (the longest ability reach is the Bolt range of 300), so no hit crosses rooms. One run per player. Banking happens only between floors. Death or leaving the game mid-run loses the bag.
- **Quests:** one reward per completion. The repeat cooldown is saved, so rejoining does not reset it.
- **Upgrades:** check every cost first, then take it all; no partial take on failure.

## Forge: heat, strike and quench (issue #92, owner jackon-jn, decided 2026-12-10)

Replaces the always-succeeds `Inventory.Upgrade` of #53 (that remote and its row are removed; the cost, the 12-stud `Forge` check and `Inventory.bonuses` stay). Built after PR #69 merges. Owner decisions: upgrades are chance-based with pity. **A failed attempt loses all of that attempt's materials and gold, never the item, never Robux.** Nothing here is sold for Robux and nothing expires. The numbers are starting proposals; the Forge table is code-free and spec-checked like the others.

### How an attempt runs

1. **Begin.** The player at a forge picks an item (and optionally one essence and/or one charm). The server checks everything, takes the whole cost at once (gold, materials, essence, charm), adds 1 to the item's pity bar in that same step (so an autosave can never hold "materials gone, pity unchanged"), and starts the attempt. Whether the bar was already full is read just before the +1 and kept with the attempt. The cost of reaching level N is the #53 cost: `upgrade.gold * N` gold and `materials * N` of each material.
2. **Heat.** The server runs a heat clock on its own time (`workspace:GetServerTimeNow()`): heat falls from 1 to 0 over `HEAT_SECONDS = 8`. The hot window is heat at least 0.35, about the first 5.2 s. Every bellows pump adds 0.8 s to the hot window (see below); the heat bar shows the hot window.
3. **Strike.** The client sends `Forge.Strike` with no timing; the server judges it by its own clock, at `receiveTime - min(ping, 0.1)` s, where `ping = player:GetNetworkPing()` (round-trip seconds per the Roblox docs, read in a `pcall`; 0 if it errors). This gives phone players at 150-200 ms back most of the Perfect window; a macro gains at most what the +15% cap allows. Beats fall every `BEAT = 0.9` s from the start. A strike within `PERFECT = 0.12` s of a beat is Perfect (+3% success), within `GOOD = 0.25` s is Good (+1.5%), anything else, or any strike after the hot window, is a Miss (+0%). The strike bonus is capped at +15% in total.
4. **Crack.** The first `SAFE_STRIKES = 3` strikes can never crack the metal. From the 4th strike on, each strike rolls a crack: `6% * (strikes - 3)`, plus 4% more on a Miss. A crack ends the attempt at once as a failure. A charm lowers every crack chance by a quarter. The server shows the current crack chance after every strike, so the push-your-luck choice is visible.
5. **Quench.** The player can quench at any time. The server rolls once: success chance = `min(0.95, base + strike bonus + charm)`, or 1.0 when the bar was full at Begin. A base of 100% (+1) stays 100%. At most `MAX_STRIKES = 12` strikes count; a 13th is dropped.
6. **Timeout.** 20 s after Begin the server quenches for the player. Moving more than 12 studs from the forge, dying, or leaving the game does the same (it resolves, it does not cancel; walking away is never a way to dodge a loss).

On success the item gains one upgrade level (`Inventory.Upgrades`), the pity bar for it resets, and `Inventory.Sync` and the stat rebuild run as in #53. On a failure (roll lost or crack) the item stays at its level; the pity bar already took its +1 at Begin.

### Odds and pity

| Reach | +1 | +2 | +3 | +4 | +5 | +6 | +7 | +8 | +9 | +10 |
|---|---|---|---|---|---|---|---|---|---|---|
| Base chance | 100% | 95% | 90% | 80% | 70% | 60% | 50% | 40% | 30% | 20% |
| Failures for a guaranteed next try | 0 | 2 | 2 | 2 | 2 | 2 | 2 | 3 | 4 | 5 |

- Pity: `needed = if base >= 1 then 0 else max(2, ceil(1 / base))`. The bar is per item id and counts attempts at the item's next level since the last success; `Begin` adds 1, a success resets it to 0. When `fails >= needed` at Begin the attempt's quench succeeds (a crack still fails: strike carefully on a full bar and quench early).
- The client sees the exact chance (`base + bonus + charm`, capped) and the bar before and during every attempt.
- `maxUpgrade` per item still applies, at most 10.

### Essences, charms, bellows, history

- **Essences** (`essence_<element>`, dropped by dungeons; an item in `Items/Items`, slot `Material`): optional, one per attempt. On success the weapon's element becomes the essence's (`Inventory.Forge.Elements[itemId]`, read by `Affinity`/Combat when it wants an element; only `Weapon` slot items accept one). Consumed at Begin, lost on a failure.
- **Charms** (`charm_forge`, dropped by dungeons): optional, one per attempt; +5% success and the crack reduction above. Consumed at Begin, lost on a failure.
- **Bellows:** a second player within 12 studs of the same forge pumps with a "Pump bellows" button on a small panel that shows while someone else's attempt is within 40 studs; the button is greyed out beyond 12 studs of the station sent in `Forge.State` (`Forge.Bellows(owner)`; the owner's id comes in `Forge.State`). A pump adds 0.8 s to the hot window; pumps from one helper are 1.5 s apart, at most 4 count per attempt. The attempt's owner cannot pump their own forge. Each helper whose pump counted gets `Progression.addXp(helper, 5, "ForgeBellows")` once per attempt, and the owner gets the same, so it is never worth farming (an attempt costs real materials).
- **History:** `Forge.History[itemId] = { Attempts, Best }`. Reaching +7 or higher (a success only) is announced to every player in the server with `Forge.Announce`.
- **Gate Surge (#91):** `GateSurge.isForgeCold(): boolean` (server). While it is true, `Forge.Begin` is refused with the message "The forge is cold". Until #91 merges the code uses a stub that returns false.

### Saved data (under the existing `Inventory` key, written only by `Inventory`)

`Inventory.Upgrades = { [itemId] = level }` (unchanged) and new `Inventory.Forge = { Pity = { [itemId] = attempts since the last success }, History = { [itemId] = { Attempts, Best } }, Elements = { [itemId] = element } }`. The attempt in progress (heat, strikes) is never saved. Missing keys read as empty, so older saves load.

### Remotes (client to server). All arguments checked on the server; bad calls are dropped.

| Remote | Args | Server checks | Rate/s |
|---|---|---|---|
| `Forge.Begin` | `itemId: string, essenceId: string?, useCharm: boolean?` | strings and a boolean only; known gear id owned; below its `maxUpgrade`; within 12 studs of a `Forge`; alive; not in combat; no attempt in progress for this player; forge not cold (`GateSurge`); the essence is a known `essence_*` id owned and the item is a Weapon; a charm owned if asked; gold and every material owned. Takes it all or nothing | 1 |
| `Forge.Strike` | (none) | an attempt in progress; at least `0.25` s since the last counted strike (faster calls are dropped and change nothing); fewer than `MAX_STRIKES`; the attempt not over | 6 |
| `Forge.Quench` | (none) | an attempt in progress. Makes the one roll | 2 |
| `Forge.Bellows` | `ownerUserId: number` | a number; that player has an attempt in progress at a forge; the caller is a different player, alive, within 12 studs of that forge; their 1.5 s cooldown passed; under 4 counted pumps this attempt | 2 |

### Server to client

| Remote | Payload | Meaning |
|---|---|---|
| `Forge.State` | `{ itemId, owner: number, reach: number, chance: number, pityFails: number, pityNeeded: number, station: Vector3, startAt: number, heatEndsAt: number, hotSeconds: number, charm: boolean, essence: string? }` or `{ owner: number, over: true }` | an attempt began (times are server time), and again after each counted pump (`hotSeconds` grew); `over` when that owner's attempt ended. `owner` is the attempt owner's UserId, so a watcher keeps their own attempt apart from others'. `chance` is 1 on a guaranteed attempt, else the base chance. `pityFails` is the count before this attempt's +1, so `pityFails >= pityNeeded` means guaranteed. Sent to the owner and to players within 40 studs of the forge (they see the glow and can help) |
| `Forge.Hit` | `{ quality: "Perfect"|"Good"|"Miss", strikes: number, bonus: number, chance: number, crackChance: number }` | after each counted strike. `chance` is what the quench will roll with: 1 if guaranteed, else base + bonus, capped; the client shows exactly this |
| `Forge.Result` | `{ itemId, success: boolean, reach: number, reason: "Quench"|"Crack"|"Timeout"|"Left", chance: number, pity: boolean }` | the attempt ended. `pity` is true when the pity bar made it succeed |
| `Forge.Announce` | `{ name: string, itemId, reach: number }` | server-wide, for +7 or higher |

Player attributes are unchanged. Inventory screens keep reading `Inventory.Sync`, which now also carries `forge = { pity, history, elements }`.

### How a cheater would try it, and the answer

- **Strike spam or macro timing:** the client sends no timing; the server uses its own clock and a 0.25 s minimum gap. Spam beyond that is dropped and changes nothing. Past the safe strikes every strike raises the crack chance, so spam makes failure more likely. The total bonus is capped at +15%.
- **High latency or lag:** the Perfect and Good windows are judged on the server's receive time. Each strike is judged at receive time minus `min(ping, 0.1)` s (ping measured by the server), so a phone at 150-200 ms still lands Perfects; beyond 0.1 s a slower player gets worse quality. The 20 s timeout is counted from the server, not the client.
- **Leaving mid-attempt:** the server resolves the attempt (a quench roll) before the profile is released, so a disconnect is never a free reroll. If the server itself crashes, the data returns to the last autosave. The cost and the pity +1 are taken together at Begin, so a save never holds one without the other: either the attempt never happened, or the materials are gone and the bar is filled (never worse than a plain failure). Nothing is duplicated.
- **Two attempts at once:** one attempt per player (a second `Begin` is dropped). Two clients of a hacker cannot split one inventory: the take is done on the server in one step.
- **Reconnect:** the attempt was resolved on leave, so a rejoining player gets the saved result and `Forge.State = nil`. Pity, history and elements are saved and survive.
- **Forged inputs:** item, essence and station are checked by id on the server; the odds, caps and costs come from the data table only. The client cannot send a chance, a timing, a quality or a result.
- **Pity abuse:** the bar is per item and per level and written only by the forge. `Begin` fills it by one and costs the whole attempt, so it is never free; leaving resolves the attempt like any other.
- **Bellows farming:** XP is paid once per attempt to the helper and the owner, the attempt costs real materials, and the owner cannot be their own helper. A bot pair gains nothing a player does not.
- **Refunds:** there are none. A failure keeps the item and loses the attempt's materials, gold, essence and charm. A cheater cannot cancel to get them back: `Forge.Quench` is the only way out and it rolls.

## Story, variety and clans (owner jackon-jn, decided 2026-12-10)

Design and build order: `docs/LONG-TERM.md`. Numbers are starting proposals.

### Systems and owners

| Side | System | Issue | Job |
|---|---|---|---|
| server + client | `Story` | new | personal story chapters: steps, dialogue, the objective line, the "what next" card |
| server + client | `Bestiary` | new | per-enemy journal: kills, milestones, small rewards |
| server + client | `Clans` | new | phase 1: create, invite, roles, banner, the weekly clan bar |
| client | `Hud` | #75 | readability pass (equipped slots, bar weight, input-aware hints, fade out of combat). `Hud`, `Theme` and `PlayerData` are omivie's: a PR omivie may review. While jackon-jn works alone, the owner waived waiting for that review (2026-12-10). |
| shared | `Story/Chapters`, `Bestiary/Entries`, `Clans/Config`, `Variety/Modifiers`, `Variety/Weekly`, `Variety/Week` | same | code-free tables with specs; `Variety/Week` is one pure function |

### Server functions between systems

- `Progression.onXp(callback: (player, amount: number, source: string) -> ())`:
  - Fires on every `addXp` with the whole amount earned, at any level, including `MAX_LEVEL`, where `addXp` stores nothing.
  - `Clans` subscribes. It ignores sources that start with `clan:`, so tier rewards never count toward the next tier.
  - The Clans PR adds it to `Progression`.
- Each system's PR adds its own saved key to the `PlayerData` template. Add one line each; the PR that merges second rebases.
- `Story.progress(player, event: string, key: string?)`: other systems report a player's action (`"equip"`, `"upgrade"`, `"questDone"`, `"floor"`). Callers add it after `Story` merges. Until then, chapter steps use only the events `Story` sees by itself: `talk`, `reach`, `kill`, `level`, `enterDungeon`. `Story` requires `Enemies` and `Progression` only; it never requires `Inventory`, `Quests`, `Dungeon` or `Clans`, so the callers can require it without a cycle.
- `Bestiary` and `Story` count kills through `Enemies.onKilled`. A player counts when their credit is above 0. An enemy's `Variant` attribute, once #68 adds it, is recorded too.
- `Variety/Week.weekNumber(t: number): number`: whole weeks since Monday 2024-01-01 00:00 UTC. Every server agrees, so weekly rotations and clan weeks need no server-to-server sync.

### Saved data (one key per system)

- `Story = { Chapter = "", Step = 0, Count = 0, Done = { [chapterId] = os.time() } }`
- `Bestiary = { Kills = { [kind] = n }, Milestone = { [kind] = highest reached index }, Variants = { [kind .. "/" .. variant] = true } }`
- `Clans = { ClanId = "", Week = 0, Points = 0, Claimed = { Week = 0, Tier = 0 } }`.
  - `ClanId` is a display cache. The truth is the `member_<userId>` key below.
  - `Week` and `Points` are the player's own weekly cap. They follow the player across clans, so leaving and joining another clan does not reset it.
  - `Claimed` is per player and per week, so switching clans mid-week cannot claim a tier twice.

Clan records live outside PlayerData, in DataStore `Clans` (`Clans_Dev_<PlaceId>` in Studio and dev places, the same rule as PlayerData):
- `clan_<clanId>`, with fields:
  - `Name`, `Tag`
  - `Banner = { Primary, Secondary, Emblem }` (indexes into `Clans/Config`)
  - `Leader` (userId)
  - `Members = { [userId string] = "Leader" | "Officer" | "Member" }`
  - `Week`, `WeekPoints = { [userId string] = points }`, `Reached` (highest tier this week), `LastWeek`
  - `Created`
- `name_<name>` → clanId. The name is trimmed, runs of spaces become one, and it is lowercased. Claimed with `UpdateAsync` only when empty, so two servers cannot create the same name.
- `member_<userId>` → clanId:
  - Claimed with `UpdateAsync` only when empty, before any create or join.
  - Released on leave, kick or disband.
  - A key is released only if it still holds this clanId.
  - On join the server reads this key, not the profile cache, and loads that clan. So a player is in at most one clan even across servers and crashes.

Writes:
- **Updates:** `UpdateAsync` only, wrapped in `pcall`, with retry and backoff. Every rule (role, member cap, membership, tier) is re-checked inside the clan record's transform, against the stored record, never against a server's copy. A write that would change nothing is skipped.
- **Create order:** member key, then name, then record, then gold. Any failure undoes the earlier steps.
- **Points:**
  - Points are buffered on the server, per clan and tagged with their week.
  - The buffer is flushed every 60 s, on the player's leave and in `BindToClose`.
  - A failed flush keeps the buffer, and points from a past week are dropped.
- **Cross-server messages:**
  - Membership, role, banner and `Reached` changes publish `{ clanId }` on MessagingService topic `Clans` (`Clans_Dev_<PlaceId>` in Studio and dev places), only after `UpdateAsync` has returned. Servers with members online reload the record.
  - Messages can be lost: every server also reloads the records of its online clans each minute.
- **Write cooldown:** each player has one 10 s cooldown across all clan writes (`os.clock` in the handlers; `RateLimiter` cannot go below 1 per second). Each clan has one pending invite per target.

### Story rules

- One chapter per world, as data in `Story/Chapters`:
  - `{ id, world, name, steps, unlocks? }`
  - each step: `{ id, text, event, key?, count, dialogue = { { speaker, line } }?, reward = { xp, gold }? }`. Step rewards are XP and gold only: `Progression.grant` only shows items, and giving items would make Story require Inventory, which reports `"equip"` to Story (a cycle).
- The server advances a step only when its own check passes:
  - `talk`: a `StoryNpc` ProximityPrompt whose `StoryId` equals `key`, triggered by this player on the server
  - `reach`: the root part within the `Radius` attribute (default 12) of the `StoryPoint` whose `StoryId` equals `key`, checked every 0.5 s and only for players on a reach step
  - `kill`: credit above 0 on an enemy of kind `key`
  - `level`: `Progression.level` at least `count`
  - `enterDungeon`: the player's `InDungeon` attribute is true (the Dungeon PR sets it)
- A step's condition is checked when it becomes the current step (and on join), then on each change. So a player who is already level 5 passes a "level 2" step at once.
- Rewards go through `Progression.grant`, once per step, saved before they are given.
- Chapter 1 (Mortalis) is a placeholder plot. It covers: the captain at the plaza, the wild gate, 3 bandits, level 2, back to the captain, the cave mouth, entering the dungeon. It ends with "to be continued" and the what-next card. Its last step becomes the boss dungeon when that exists.

### Clans phase 1 rules

Limits come from `Clans/Config`:
- create: level 10 and 5000 gold
- 20 members
- weekly cap of 2000 points per member
- tier goals of 300, 900 and 1800 points per active member
- banner palette and emblem list

The rules:
- **Create:** the name is 3-20 letters, digits or spaces and the tag 2-4 characters A-Z or 0-9. Both are filtered with `TextService:FilterStringAsync(text, userId, Enum.TextFilterContext.PublicChat)` then `GetNonChatStringForBroadcastAsync()`, inside `pcall`. The name is rejected if the call errors or the filtered text differs from what was sent. The create order and the undo are in "Writes" above.
- **Invite:**
  - phase 1 works within the same server only
  - Officer or Leader sends it; the target is not in a clan and the clan is below the cap
  - pending invites live in server memory for 60 s
- **Roles:**
  - The Leader promotes, demotes and transfers leadership.
  - An Officer kicks Members.
  - The Leader kicks anyone.
  - A Leader with other members must transfer before leaving. A Leader alone disbands, which frees the name.
- **Points:**
  - Every XP a member earns (`Progression.onXp`) adds the same number of points, up to the player's own weekly cap (`Clans.Points` in their profile).
  - When `Variety/Week` changes, the `UpdateAsync` transform first copies the old week to `LastWeek = { Week, Reached, WeekPoints }`, then resets `WeekPoints` and `Reached`.
- **Weekly bar:**
  - A tier is reached when the week's total reaches the tier goal times the active members. Every userId in `WeekPoints` counts as active, including members who have left.
  - To collect, a player needs at least 300 points (the tier-1 goal) in that clan's `WeekPoints` for that week.
  - One collect routine checks last week first, then this week, against `Claimed`, and grants through `Progression.grant` with source `clan:tier`. It runs on join, on every `Clans` message and after each successful flush.
- Player attributes (read-only for clients): `ClanId`, `ClanTag`.

### Remotes (client to server). All arguments checked on the server; bad calls are dropped.

| Remote | Args | Server checks | Rate/s |
|---|---|---|---|
| `Clans.Create` | `name: string, tag: string` | not in a clan; level and gold from config; name and tag rules and filter; the name claim | 1 |
| `Clans.Invite` | `userId: number` | the sender is Officer or Leader; the target is in this server and not in a clan; the clan is below the cap | 1 |
| `Clans.Respond` | `clanId: string, accept: boolean` | a pending invite from that clan to this player; the member key is empty (claimed before the record write); still below the cap inside the transform | 1 |
| `Clans.Leave` | (none) | in a clan; the Leader-transfer rule | 1 |
| `Clans.Kick` | `userId: number` | the role rule; the target is in the same clan | 1 |
| `Clans.SetRole` | `userId: number, role: string` | the sender is Leader; `"Officer"`, `"Member"` or `"Leader"` (transfer); the target is in the same clan | 1 |
| `Clans.SetBanner` | `primary: number, secondary: number, emblem: number` | the sender is Leader; whole numbers inside the config lists | 1 |

Rates are at least 1: `RateLimiter` holds at most `perSecond` tokens, so a rate below 1 would refuse every call. Every clan remote that writes also has the 10 s per-player cooldown from "Writes".

`Story` and `Bestiary` have no client-to-server remotes. Prompts are handled on the server, and dialogue paging happens on the client only.

### Server to client

| Remote | Payload | Meaning |
|---|---|---|
| `Story.State` | `{ chapter, step, text, count, goal, dialogue? }` or `nil` | the current objective line; dialogue to show; `nil` when no chapter is active |
| `Story.ChapterDone` | `{ chapter, next = { { id, text } } }` | the what-next card (next Ascension tier, clans, endless dungeon) |
| `Bestiary.Sync` | `{ kills, milestone, variants }` | full snapshot on join; then batched at most every 5 s while counts change |
| `Clans.Sync` | `{ id, name, tag, banner, role, members = { { userId, role, points } }, week = { total, goals, reached } }` or `nil` | full clan view after any change and on join |
| `Clans.Invited` | `{ clanId, name, tag, fromUserId }` | an invite card |

### World tags

| Tag | Read by | Meaning |
|---|---|---|
| `StoryNpc` | Story | a story character with a ProximityPrompt; attribute `StoryId` |
| `StoryPoint` | Story | a place a step sends the player to; attributes `StoryId`, `Radius` |

The map builder places the chapter 1 tags in `Test`. To test in a dev place, place throwaway tagged parts there.

### Shared tables for variety (built by their first user)

- `Variety/Modifiers`: entries `{ id, name, text, kind = "Warning" | "Boon", rewardMult, effect = { <key> = fraction } }`. An activity rolls at most 2 modifiers, at most 1 of them a Boon. Each list of offers always has one option without modifiers. Modifiers are shown before accepting. Reward = base times the product of the Warning `rewardMult` values, capped at 2.0. The server applies the effects.
- `Variety/Weekly`: a `rotation` list of `{ enemy, material, element }`. This week's entry is `rotation[weekNumber % #rotation + 1]`.

### Dungeon and open world bridges (follow-up to #55; does not change the #55 contract)

- `Dungeon.onFloorCleared(callback: (player, floor: number) -> ())`: fires on the server when a run's floor is cleared. Quests (Delve contracts) and Story (`"floor"`) subscribe.
- **Sigils** are items with `slot = "Sigil"` and `modifiers = { modifierId }` (ids from `Variety/Modifiers`), with stack counts like any item. `Inventory.Equip` refuses them, like materials.
  - `Dungeon.Enter` takes an optional `sigil: string?`.
  - The server checks that the id is a Sigil item and that `Inventory.count` is at least 1.
  - It removes one when the run starts, so a refused entry keeps the sigil.
  - The run's modifiers come only from the item's data.
  - Sigils drop through `Items/Loot` like other items.
- **Deep materials:** `Dungeon/Floors` loot lists materials that no open-world `Items/Loot` entry has. The top upgrade levels in `Items/Items` need them.
- **Rifts:**
  - The world director places a temporary entrance tagged `DungeonEntrance` with attributes `Length` (floors, 3-5) and `Closes` (`os.time()` when it closes).
  - Dungeon reads both on the server: no entry after `Closes`, and the run banks and ends after `Length` floors.
  - The director destroys the entrance when it closes. A run already inside goes on.
- **Breach:** the world director spawns enemy kinds from the first `Dungeon/Floors` range around a `BreachSite` part (tag; outside the safe zone) through `Enemies.spawn`. Their drops are normal open-world drops, plus sigils from `Items/Loot`.

| Tag | Read by | Meaning |
|---|---|---|
| `BreachSite` | World director | where Breach enemies appear, near the cave mouth |
| `RiftSite` | World director | places a rift entrance may open (wild only, outside the safe zone) |

### Gate Surge (issue #91, owner jackon-jn)

A server-wide co-op defence. The dormant World Gate in the plaza surges and a rift spills monsters. Only the gate's ring is a combat area; the rest of the plaza stays safe, so a new player is never attacked at spawn. Not the same as the Breach and Rift events above. Owner decisions 2026-12-10: on failure nobody loses anything, and no reward is exclusive or time-limited. Numbers are proposals.

**Parts and files.** Server system `GateSurge` (state machine, spawns, rewards), client system `GateSurge` (a small banner from `Theme`), shared `GateSurge/Waves` (code-free table) and `GateSurge/Rules` (pure scaling and reward maths), both with a lune spec. There is **no remote**: clients only read attributes.

**Server function:** `GateSurge.isForgeCold(): boolean` (for the forge, #92). The forge also reads the `ForgeCold` attribute.

**State machine** (server only, not saved): `idle` -> `warning` (60 s) -> `active` (at most 360 s) -> back to `idle` (won) or `failed` (lost).
- A surge starts at a random 40-60 minute interval while at least one player is online. One at a time. The timer restarts after each surge.
- Dev places (matched by `PlaceId`, never `IsStudio`) also start one when the `WorldGate` attribute `SurgeTrigger` is set to `true` from a server-side `execute_luau`. The server clears it. Test and the live game ignore it.

**Fight.**
- Three waves, then a rift guardian as wave 4. The next wave starts when the last enemy of the current one dies, and enemies come from `Enemies.spawn` at `RiftSpawn` parts (spread round-robin).
- `Waves` data per wave: `kind`, `base` count, `perPlayer` extra count, `cap`, `level`, `healthPerPlayer`. Starting values: Bandit 6 / 8 / 10 (+2 per extra player, cap 24), guardian x1 with 10 times the health.
- Scaling reads `n` = players inside `WorldGate.Radius` at the start of each wave (alive, Humanoid root inside the ring): count `min(cap, base + perPlayer * (n - 1))`; health multiplier `1 + healthPerPlayer * (n - 1)` capped at 3 (guardian base multiplier on top). A solo player (`n = 1`) gets the base numbers and can win. `n = 0` counts as 1.
- The server sets the multiplier on the spawned model's Humanoid `MaxHealth` and `Health`.
- Enemies carry the attribute `SurgeId`. Enemies the server cannot spawn (cap of 40) do not count toward a wave; a wave with none spawned is skipped.
- The surge is won when all four waves are down within the time limit; when the time runs out it is lost. Leftover enemies are destroyed at the end either way.

**Safe edge (server checks).**
- **Follow-up, requested from the `Enemies` owner (omivie, #11), not a blocker:** `Enemies.spawn` option `leash: { center: Vector3, radius: number }?` (an enemy with a leash never targets or moves outside the circle, and `Combat.enemyHit` refuses a target outside it). GateSurge ships without it.
- GateSurge's own move-back: every 0.5 s, a `SurgeId` enemy outside `Radius + 5` is moved back to its spawn marker. The map's numbers: `Radius` 36, `PlazaRadius` 85, 8 `RiftSpawn` inside r36, 3 `RepairPoint` at about r55.
- Contribution only counts while the damaging player's root is inside the ring (`Radius + 10`) when the enemy dies, so a ranged hit from the safe plaza earns nothing.

**Rewards (win only, computed on the server).**
- Contribution of a player = the sum of `credit` shares from `Enemies.onKilled` over every `SurgeId` enemy, counted as above. Someone who only stood in the ring has 0.
- Every player with contribution above 0 gets `minimum` (XP 60, gold 40) plus a pool part of at most `poolXp` XP and `poolGold` gold (120 / 80): `part = min(contribution / total * participants, 1)`. A solo player earns `minimum + pool` (180 XP, 120 gold), an equal group earns the same per head, and an alt that lands one hit next to a strong player gains almost nothing and never raises that player's pay.
- Material chance per participant, from the `Waves` table (`material = { item, chance, min, max }`), added through `Inventory.add`. XP and gold go through `Progression.grant(player, xp, gold, "GateSurge", items)`. One payout per player per surge, even if they leave and rejoin the ring.
- Players who left the server get nothing (no save).
- A win also warms the forge (`ForgeCold` false) and clears the plaza damage.

**Failure.** Nobody loses gold, items or XP. `SurgeState = "failed"`: the server sets `Damaged = true` on every `PlazaDamage` part and `ForgeCold` on the `WorldGate` becomes true. The server turns each `RepairPoint` into a repair station (a server `ProximityPrompt`; progress is the total seconds players hold it, `PromptButtonHoldBegan` and `Ended` on the server, summed over all holders, a point needs 20 s in total). When all 3 points are done, or the next surge is won, or 30 minutes pass, damage and cold end and the state returns to `idle`. A new surge can start while the forge is still cold; the cold state is kept until one of those three things.

**Attributes on the `WorldGate` part (read-only for clients).** `SurgeState` (`"idle" | "warning" | "active" | "failed"`), `SurgeWave` (0-4), `SurgeEndsAt` (`workspace:GetServerTimeNow()` of the current phase end; 0 when idle), `ForgeCold` (boolean). On `PlazaDamage` parts: `Damaged` (boolean); the client shows the part only while it is true. On `RepairPoint` parts: `RepairLeft` (seconds still needed).

| Tag | Read by | Meaning |
|---|---|---|
| `WorldGate` | GateSurge | the gate; attributes `Radius` (the fight ring), `PlazaRadius` (the safe plaza, for the client's banner) |
| `RiftSpawn` | GateSurge | where surge enemies appear (inside the ring) |
| `PlazaDamage` | GateSurge, client | decoration that appears while the plaza is damaged; built by the map builder, no collision needed |
| `RepairPoint` | GateSurge | a repair station (3 of them) |

**How a cheater would try it.**
- **Reward without a hit:** nothing is paid without contribution above 0 from `onKilled` credit.
- **Damage from outside the ring:** counts nothing (checked when the enemy dies).
- **Pulling enemies out of the ring:** the 0.5 s move-back (plus the leash once Enemies has it).
- **AFK in the ring:** no hit, no reward. They also add to `n`, so a stack of idle alts only makes the fight harder; the cap (24 enemies, health x3) bounds it.
- **Triggering a surge:** only the server timer, or the attribute in a dev place; no remote.
- **Repair spam:** progress is summed from server hold events and counts only while the holder's root is within the prompt's `MaxActivationDistance + 2` (checked when the hold begins and on every tick); a holder who leaves stops counting.

### How a cheater would try it, and the answer

- **Sigils and rifts:**
  - The client names a sigil id only. Ownership, slot and count are checked on the server, and the item is taken when the run starts.
  - Rift length and closing time are server attributes.
  - Entry keeps the 12-stud check against the entrance's position on the server.
- **Story:**
  - Every step is checked on the server from its own sources: prompts, positions, kill credit, level, attributes. The client sends nothing.
  - Rewards are saved once per step.
- **Bestiary:** counts come only from `Enemies.onKilled` credit. Killing players counts nothing.
- **Clans, client input:** the client sends only names, tags, ids and choices. Roles are checked on the server for every action, and text is filtered.
- **Clans, points:**
  - Points come only from server XP.
  - Each member has a weekly cap, and goals scale per active member, so a big clan or an alt army gains no edge.
  - Tier rewards are claimed once per player per week.
- **Clans, data:**
  - Names and member keys are claimed atomically, so a player is never in two clans and two clans never share a name.
  - Gold is taken last and every failed step is undone.
  - A failed write keeps the buffered points.
  - The weekly cap lives in the player's own profile, so switching clans does not reset it, and joining late cannot collect tiers without 300 points of one's own.
- **Clans, invites:** an invite expires after 60 s and needs both people in the same server, so there is no invite spam from outside.

## Audio (issue #81, owner jackon-jn)

Client system `Audio` plays area ambience, UI, combat and reward sounds with the Audio API (AudioPlayer, Wire, AudioFader). Its server half only saves the three volume sliders.

- **Saved data:** `Audio = { Master, Music, Effects }`, each a number 0-1, default 1. Written only by the server `Audio` system.
- **Replicated state (read-only):** player attributes `MasterVolume`, `MusicVolume`, `EffectsVolume`, set from the saved values when the profile loads and after every accepted save.
- **Remote (client to server):** `Audio.SetVolumes(master, music, effects)`, sent only when a slider is released. Check: exactly 3 arguments, each a finite number in 0..1. Rate limit 2 per second per player. Bad calls are dropped.
- **World tags read (client only):** `SafeZone` (town bed), `BanditCamp` (camp bed, 50 studs), `DungeonEntrance` (cave bed, 60 studs); anywhere else plays the fields bed.
- **Cheater:** a client can only change its own three volumes. Nothing else is writable.

## LiveConfig (issue #104, owner jackon-jn, decided 2026-12-10)

Live tuning with ConfigService. The values in the data tables stay the defaults; configs only scale them. Forge odds are excluded: they are published odds and change only with code.

- **System:** server `LiveConfig` (`src/server/Systems/LiveConfig/init.luau`), keys in `src/shared/LiveConfig/Keys.luau` (with a spec).
  - `LiveConfig.number(key): number` and `LiveConfig.flag(key): boolean` return the published value clamped to the key's range. They return the key's default when the value is missing, of the wrong type, NaN, or when configs failed to load. An unknown key is an error, and so is `number` on a flag or `flag` on a number key.
  - Numeric keys are multipliers with default 1. At most 100 keys.
- **Keys (default, range, read when):**

  | Key | Default | Range | Read when |
  |---|---|---|---|
  | `GateSurge.enabled` | true | flag | before scheduling a surge |
  | `Dungeon.enabled` | true | flag | on `Dungeon.Enter`; a run in progress continues |
  | `GateSurge.intervalMult` | 1 | 0.25..4 | when scheduling the next surge |
  | `GateSurge.enemyCountMult` | 1 | 0.5..2 | at wave start |
  | `GateSurge.rewardMult` | 1 | 0..3 | at payout |
  | `Rewards.xpMult`, `Rewards.goldMult` | 1 | 0..3 | at each kill reward |
  | `Enemies.healthMult`, `Enemies.damageMult` | 1 | 0.5..2 | at spawn / at hit (not dummies) |
  | `Loot.chanceMult` | 1 | 0..3 | at each loot roll; the final chance is capped at 1 |

- **Loading:** `GetConfigAsync()` in `pcall`; on failure every read gives the default and the load retries in the background with backoff (5 s, doubling to 120 s). `UpdateAvailable` calls `Refresh()`. Callers read at the moment of use, never mid-wave.
- **Dev vs live:** configs belong to the universe, so the dev places, Test and live share them. Staged (draft) values show only in Studio Play; `ConfigService:SetTestingValue` is for local tests. A config is published only with the owner's yes, every time.
- **Cheater:** no remote and no client input; ConfigService is server-only. Every number is clamped, so even a wrong publish cannot pay out 1e9.
- **Hooks (not in this PR):** GateSurge (#98), Dungeon (#97), Progression kill rewards, Inventory loot rolls, Enemies. Each is one small PR after this merges.

## Co-op: party, downed and revive, scaling, together bonus (issue #66, owner jackon-jn)

Retention pillar 2. Friends group up, a downed player can be revived, enemies get tougher with company, playing together pays a little more, and solo play stays clearable. Contract first; code follows. Numbers are starting proposals; every one lives in `src/shared/Party/Rules.luau` (code-free, with a spec).

### Systems and owners

| Side | System | Job |
|---|---|---|
| server | `Party` (`src/server/Systems/Party/`) | in-game party, Roblox-party auto-join, downed and revive, `bonusFor` |
| client | `Party` (`src/client/Systems/Party/`) | party list with invite and leave, invite popup, downed overlay and revive bar; built from `Theme.luau`, no edits to `Hud` |
| shared | `Party/Rules`, `Party/Scaling` | the numbers and the pure formulas (health multiplier, bonus, party cap), with a spec |

Dependencies run one way: `Party` requires `Combat` and `Net`; `Enemies` and `Progression` never require `Party`: Party plugs in from its `start()` through `Enemies.setHealthScaler` and `Progression.setRewardMultiplier` (no-ops when Party is not loaded). Parties live in server memory only: nothing is saved.

### Party

- **In-game party:** at most `PARTY_SIZE = 4` members. The leader is the founder; if the leader leaves, the longest-standing member leads.
- **Invite:** only the leader (or a player with no party, who becomes leader on the first accept) can invite. The target must be in the same server, not in a party, and not the inviter. An invite expires after 60 s. A target holds at most 5 pending invites and an inviter has at most one per target.
- **Accept** needs a live invite from that player and room in the party. **Leave** works any time; a party left with one member dissolves.
- **Roblox Party auto-join:** the server reads `Player.PartyId` (server only) on join and when it changes. Players in this server with the same non-empty `PartyId` (`SocialService:GetPlayersByPartyId`) are put in one in-game party, up to the cap; extra players stay out. Leaving the in-game party by hand sets an opt-out that lasts until that player's `PartyId` changes. Auto-join never kicks anyone.
- **Not covered here:** teleporting a Roblox party between servers. Dungeon runs stay solo (see Open points).

### Downed and revive

- **When a player is downed:** an enemy hit would take a player to 0 health, the player is not in a duel, is not PvP-flagged, is not in a dungeon run (`InDungeon`), the lethal hit is not from another player, the player was not revived within `REDOWN_PROTECT`, and at least one other party member is alive, not downed, and within `TEAM_RANGE = 80` studs. Otherwise the player dies exactly as today (open-world death costs nothing). Existing death-defy effects (`preventDeath`) run first and win.
- **While downed** (`DOWN_TIME = 20` s): health is 1, the character has an invisible `ForceField` (Combat already ignores damage on a `ForceField`), walk speed 4, attribute `Downed = true` and `DownedUntil` (server time), and `Core.canAct` returns false (casts, basics and dodges are refused). Enemies skip a downed player when picking a target.
- **Revive:** a party member who is alive and not downed, within `REVIVE_RANGE = 8` studs, holds for `REVIVE_TIME = 3` s. One reviver per downed player at a time. The hold breaks if the reviver takes damage, moves beyond `REVIVE_RANGE + 2`, is downed or dies, the target dies or leaves, or the reviver cancels. The server re-checks every 0.2 s.
- **Revived:** health is `REVIVE_HEALTH = 30%` of max, the `ForceField` stays 3 s, and the player cannot be downed again for `REDOWN_PROTECT = 10` s (a lethal hit then kills as in solo).
- **Down timer ends:** the `ForceField` goes and the player dies normally (respawn through `Avatar`).
- **Wipe:** when no party member is able to revive (all others dead, downed or gone), every downed party member dies at once.
- **Duels, PvP and the SafeZone:** a duel or PvP kill is never downed; the duel ends as it does now. Town is not hostile, so a downing there does not come up; if it did, the same rules apply.
- **Solo:** no party, or no capable teammate nearby, means no downed state. Nothing about solo play changes.

### Enemy health scaling

- `healthMult = 1 + HEALTH_PER_EXTRA * (n - 1)` with `HEALTH_PER_EXTRA = 0.6`, where `n` is the number of players within `SCALE_RADIUS = 60` studs of the enemy who are alive, not downed and in combat (`Combat.inCombat`), capped at `SCALE_MAX = 4`, and at least 1. An enemy is never below its solo health. Enemy damage is not scaled.
- Recomputed on each Enemies AI tick (0.2 s) for every kind except `Dummy`, and never for an enemy with the attribute `EventId` (world-director event enemies already scale by count with nearby players; scaling them again would double it). `MaxHealth` becomes `baseMax * healthMult` and `Health` keeps the same fraction, so walking in or out cannot heal or shrink an enemy.
- `baseMax` is the `MaxHealth` at spawn (level scaling included), so `Enemies.healthMult` from LiveConfig stays a spawn-time factor and the two multiply.
- Anyone nearby who is fighting counts, party or not. An idle stranger or alt standing near does not.
- Two players face 1.6x health, so each needs 0.8x the time of solo: company helps without trivialising.

### Together bonus

- A kill gives each credited player `xp` and `gold` times `1 + min(BONUS_CAP, BONUS_PER_MEMBER * (m - 1))`, with `BONUS_PER_MEMBER = 0.10`, `BONUS_CAP = 0.30`. `m` counts that player's party members (self included) who are alive, within `BONUS_RADIUS = 40` studs of the enemy at its death, and in combat (`Combat.inCombat`).
- It boosts XP and gold only, applied after the `fadeAbove` fade. Drops, loot chances and the Forge are untouched.
- `Party.bonusFor(player: Player, position: Vector3): number` returns the multiplier (1 when solo). Party registers it with `Progression.setRewardMultiplier`; no client input.

### Server functions between systems

- `Party.members(player): { Player }`: the party, the player included; `{ player }` when solo.- `Party.bonusFor(player, position): number`; `Party.isDowned(player): boolean`.

### Hooks in omivie's systems (small separate PRs; jackon-jn works alone for now)

1. `Combat/Core`: `Core.downHooks: { (player: Player, humanoid: Humanoid, hit: Hit) -> boolean }`, run right after `preventDeath` in `Core.damage` when a player's health would reach 0. A hook that returns true has set the health itself and no lethal damage is applied. No other Combat change (plus a `Downed` gate in `Core.canAct`).
2. `Enemies`: `nearestTarget` skips a character with `Downed == true`; `think` applies the health scaling (about 15 lines, using `Shared/Party/Scaling`).
3. `Progression` (jackon-jn's own): `Progression.setRewardMultiplier(fn)`: the kill reward fraction is multiplied by `fn(player, position)`.

### Remotes (client to server). All arguments checked on the server; bad calls are dropped.

| Remote | Args | Server checks | Rate/s |
|---|---|---|---|
| `Party.Invite` | `userId: number` | integer; target in this server, not self, not in a party; caller is leader or partyless; party not full; one pending per target, target under 5 pending | 2 |
| `Party.Accept` | `userId: number` | integer; a live (under 60 s) invite from that player; caller not in a party; room left | 2 |
| `Party.Leave` | (none) | caller is in a party | 2 |
| `Party.ReviveStart` | `userId: number` | integer; same party; target `Downed`; caller alive, not downed, within `REVIVE_RANGE`; target has no reviver; caller not already reviving | 4 |
| `Party.ReviveCancel` | (none) | caller is reviving | 4 |

### Server to client

| Remote | Payload | Meaning |
|---|---|---|
| `Party.State` | `{ leader: number, members: { { userId, name } } }` or `nil` | full snapshot after any change and on join; `nil` means no party |
| `Party.Invited` | `{ userId, name, expires: number }` | someone invited you (server time `expires`) |
| `Party.Revive` | `{ target: number, reviver: number, duration: number }` or `nil` | a revive started or stopped, for the progress bar |

Character attributes (read-only for clients): `Downed`, `DownedUntil`. `PartyId` is not copied to clients.

### How a cheater would try it, and the answer

- **Alt accounts farming the bonus:** capped at +30%, and each teammate must be alive, within 40 studs and in combat. The 0.6 health added per extra player roughly cancels it, so a party of alts earns about what the main would alone. Reviving and being revived pay nothing.
- **Revive spam or infinite lives:** a revive takes 3 s with an unhurt reviver in range, one reviver per target, and the revived player cannot be downed for 10 s, so a loop cannot hold a fight. Downing needs real enemy damage.
- **Fake proximity:** the client sends only a user id. Distances, membership and damage come from server-side state. A teleporting exploiter next to a teammate gets at most the capped bonus a walker would, and only makes enemies tougher, and only while in combat.
- **Idle bystander or alt toughening a solo player's enemies:** only players in combat count for scaling, so standing nearby does nothing. An alt must fight to count, and then it fights for you.
- **Invite spam:** leader-only, 2 calls/s, one pending per target, 5 pending cap, 60 s expiry, same server only.
- **Spoofed `PartyId`:** read on the server only, set by Roblox.
- **Forged downed state:** `Downed`, `DownedUntil`, health and the `ForceField` are set by the server only.
- **Leaving while downed:** the player just leaves; nothing is paid or lost differently from leaving mid-fight today.

### Open points

- Dungeon runs stay solo (owner decision 2026-12-10); `Party.members` is not used by `Dungeon`. A friend must not clear floors or earn loot for a run owner. A player in a run (`InDungeon`) is never downed, so no downed state exists inside a run.

## World director (issue #65, owner jackon-jn, draft 2026-12-10)

The server picks living-world events on a timer, so every session's world differs. Server only; the same events for every player on the server. Numbers are proposals. **No night:** the day cycle stays afternoon to dusk (client `Ambience`), so "night-only enemies" become **storm** events (weather). No required dailies: events are optional, rewards are capped, skipping one costs little.

**Parts and files.** Server `WorldDirector` (scheduler, event runners), client `WorldDirector` (a small banner from `Theme`), shared `src/shared/WorldEvents.luau` (code-free table: per event `id`, `weight`, `duration`, `cooldown`, `kinds`, `count`, `perPlayer`, `cap`, `level`, `reward`) with a lune spec for the pure picker and scaling maths. It calls only what exists: `Enemies.spawn`, `Enemies.onKilled`, `Progression.grant`.

### v1 events (4) and why

| Event | What happens | Why in v1 |
|---|---|---|
| **Raid** | Bandits attack a village (`RaidPoint`) for a few minutes. | Cheapest: Bandit exists and #62 already proved the loop. The director takes over its scheduling (open fork). |
| **Growing camp** | A `GrowCamp` site starts with 2 enemies and gains one every 150 s while the event lasts (up to 12). Clearing them all pays the reward. | "Ignore it and it gets worse" with no new enemy kind; sends players back to the wild. |
| **Storm** | Weather for up to 4 minutes (`workspace` attribute `Weather`; no sky tint in this PR). Extra Scrappers appear around `StormSite` parts. | The no-night replacement for night-only enemies. The look is client-only; the enemies are existing kinds. |
| **Breach** | Dungeon-range enemies spill out around a `BreachSite` (outside the safe zone) for about 5 minutes; anyone can fight them. | Already promised in "Dungeon and open world bridges". Sigil drops arrive when sigils exist; until then it pays XP and gold only. |

Deferred, with the reason: **wandering boss** needs a mobile boss kind (roster issue #68; `Boss` is a stationary dummy). **Caravan ambush** needs an escort or path NPC that does not exist. **Rifts** (a temporary `DungeonEntrance`) need the Dungeon floors follow-up. Tracked in #110 (wandering boss and caravan ambush).

### Scheduling (server only, not saved)

- One loop, every 10 s. It does nothing while no player is online, and starts nothing in a server's first 3 minutes.
- At most **1 big event at a time** (Breach, Storm) plus at most **1 small event** (Raid, Growing camp). Gate Surge (#91) is a separate system: while a surge is `warning` or `active` the director starts nothing and only finishes what is already on.
- Start: when the global gap (random 6-10 minutes after the last start) has passed, pick by weight among events whose own cooldown has passed (Raid 8 min, Breach 20 min, Storm 25 min) and whose site tag has at least one part. A tag with no part means that event is never picked (one console warning).
- The same event never runs twice in a row. Each event has a hard `duration`; leftovers are destroyed when it ends.
- Dev places (matched by `PlaceId`, never `IsStudio`) also run an event when the `workspace` attribute `DirectorTrigger` is set to an event id from a server-side `execute_luau`. The server clears it. In dev places the attribute `DirectorGap` (seconds) also drops the warm-up and shortens the next gap to that value, so a test need not wait minutes; it is never in data. Test and the live game ignore it.
- Later LiveConfig (#104) keys: `WorldDirector.enabled`, `.intervalMult`, `.rewardMult`, read at the moment of use, never mid-event.

### How it uses what exists

- **Spawning:** `Enemies.spawn(kind, cframe, { respawn = false, level = L, attributes = { EventId = <id> } })`. A `nil` return (cap of 40 or unknown kind) means that enemy does not exist. An event that spawned none is skipped and its cooldown is not used. The director never edits Enemies or Combat.
- **Scaling:** `n` = players whose root is within 150 studs of the site when the event starts (0 counts as 1). Count = `min(cap, count + perPlayer * (n - 1))`, at most 12 per event. A solo player can win. Every event enemy carries the attributes `EventId` and `EventRun`; other systems that scale enemy health by nearby players (`coop`) must skip enemies with `EventId`, because event counts already scale with players.
- **Kills:** one `Enemies.onKilled` subscription adds `credit` shares of `EventId` enemies to that event's contribution table. Normal kill XP and gold come from Progression's own kill path, unchanged.
- **Event reward (win only):** each player with contribution above 0 gets one `Progression.grant(player, xp, gold, "WorldEvent:<id>", items)` from the event's `reward` row . Same pool maths as Gate Surge: `part = min(contribution / total * participants, 1)`. Items later through `Inventory.add`.
- **Contribution counts only** while the player's root is within the event's `Radius + 10` when the enemy dies, so ranged hits from the safe zone count nothing.
- **Safe zone:** a site inside a `SafeZone` is refused (round: distance on the ground from the part to its `Radius` attribute, 240 when missing) at start (read from the part, not by name). Enemies have no leash yet, so every 1 s an event enemy found inside the safe zone is moved back to its spawn point. `shortcut: manual move-back, replace with the Enemies leash option when it exists.`

### Remotes and replicated state

- **No client-to-server remote.** Clients cannot start, skip or influence an event, so no `Net.on` check exists in v1. A future one must check types, ranges and ownership like every other remote. No `Net.fire` either: the banner reads the attributes.
- Attributes on `workspace` (read-only for clients): `DirectorEvent` (event id or `""`), `DirectorEndsAt`, `Weather` (`"clear" | "storm"`). The storm sky tint in the client `Ambience` system is a separate small PR after the story builder's Ambience change lands; until then a storm is extra Scrappers and the banner only.

### World tags

| Tag | Read by | Meaning |
|---|---|---|
| `RaidPoint` | WorldDirector | a village a raid attacks (same tag #62 uses) |
| `GrowCamp` | WorldDirector | a camp that grows if left alone; attribute `Radius` |
| `StormSite` | WorldDirector | where storm Scrappers appear, wild only |
| `BreachSite` | WorldDirector | where Breach enemies appear, near the cave mouth (also listed above) |
| `SafeZone` | WorldDirector | no event enemy is placed or allowed inside it |

### Edge cases

- **No players near** at the start: pick another site; none left means the event is skipped. If every player near it leaves but others stay on the server, it runs to its end and is destroyed; nothing is paid to absent players.
- **Player leaves mid-event:** their contribution stays in the pool maths but the payout is skipped. Rejoining does not restore it.
- **Server empty (0 players on the server):** open events are destroyed at once, unpaid, and nothing starts.
- **Enemy cap (40, shared with every system):** check the `nil` return; never retry in a loop.
- **Two systems, one tag:** `RaidPoint` is also read by the #62 raid. Only one of them may run the raid (open fork).
- **Shutdown mid-event:** nothing is saved, so nothing is lost.

### How a cheater would try it, and the answer

- **Starting or repeating an event to farm:** no remote exists. Only the server timer (or the attribute in a dev place) starts one; cooldowns and one-at-a-time are server state.
- **Payout without a fight:** nothing is paid without contribution above 0 from `onKilled` credit. One payout per player per event.
- **Hits from outside the ring:** count nothing (checked when the enemy dies).
- **Alt that lands one hit:** the pool maths pay it almost nothing and never raise another player's pay.
- **Idle alts to inflate `n`:** `n` counts only players near the site and `cap` bounds the count; the reward does not scale with `n`.
- **Dragging enemies into the safe zone:** the 1 s move-back; damage rules in the safe zone stay Combat's.
- **Forged announcements or weather:** clients send nothing; their copy of `Weather` is visual only.

### Where Gate Surge and Rifts plug in later

- **Gate Surge (#91):** a separate state machine with no shared code. The director reads the `WorldGate` attribute `SurgeState` to stay quiet, and exposes `WorldDirector.isBusy(): boolean` so a surge can pick a quiet moment.
- **Rifts:** one more `WorldEvents` row with tag `RiftSite`. The director places a temporary `DungeonEntrance` with attributes `Length` and `Closes` as already specified and destroys it at `Closes`. The scheduler does not change.
- **Sigils and the weekly featured family:** `reward.items` and the family pick read `Variety/Weekly` once those tables exist.

## World interactions (issue #129, owner jackon-jn, draft 2026-12-10)

Decided by jackon-jn on 2026-12-10: gathering nodes (mining, woodcutting, herbs; each hitter gets their own yield; the node respawns), an NPC merchant (buys materials for gold, sells basics), treasure chests (once per player per day, at points of interest) and waystones (fast travel; story #125 places them). The server owns every number. All numbers below are proposals. Not in this design: hunger, thirst, spoilage, tool tiers (ask before adding any).

**Parts and files.** Four small server systems, each with a client half only where a panel is needed:

| System | Server | Client | Saved key |
|---|---|---|---|
| `Gathering` | node state, hits, yield, respawn | hides a depleted node (reads an attribute) | none (nodes are not saved) |
| `Shop` | buy and sell | shop panel | none (it only moves gold and items) |
| `Chests` | daily claim, reward | greys an opened chest | `Chests` |
| `Waystones` | discover, travel | map list panel | `Waystones` |

Shared, code-free tables with specs: `src/shared/World/Nodes.luau`, `Shop.luau`, `Chests.luau`, `Waystones.luau`. The systems call only what exists: `Progression.addGold`, `Progression.spendGold`, `Progression.grant`, `Inventory.add`, `Inventory.remove`, `Inventory.count`, `Dungeon.inRun`. Two new item ids go into `Items/Items.luau` as plain materials (`maxStack` 99): `timber` (Timber) and `healing_herb` (Healing Herb). Until bases (#130) use them, they only sell to the merchant. The specs check that every item id named in these tables exists in `Items`.

### Gathering nodes

- **Tag** `GatherNode` on an Anchored part; attribute `NodeKind` = `"Ore"`, `"Wood"` or `"Herb"`. The server adds a ProximityPrompt (`Gather`, `HoldDuration` 0.8, `MaxActivationDistance` 10). No remote: the prompt's server `Triggered` event is the hit.
- **Data (`World/Nodes`)**, per kind: `hits` (hits to deplete), `minHits` (hits one player needs to earn a yield), `respawn` seconds, `yield = { item, min, max }`, optional `bonus = { item, chance }`.

| Kind | hits | minHits | respawn | yield per hitter | bonus |
|---|---|---|---|---|---|
| Ore | 6 | 2 | 90 s | `iron_ore` 2-3 | `spirit_shard` 10% |
| Wood | 4 | 2 | 60 s | `timber` 2-3 | none |
| Herb | 3 | 1 | 45 s | `healing_herb` 1-2 | none |

- **State per node (server, not saved):** `hitsLeft`, `hitters = { [userId] = hits }`, `depletedUntil`. A hit is accepted when: the player is alive, not in a dungeon run, within 14 studs of the part (the prompt allows 10; the server re-checks with the root position), the node is not depleted, the player's last hit on any node was at least 0.5 s ago and on this node at least 1.0 s ago. `HoldDuration` is client-side only, so these server cooldowns are what limit speed.
- **Depletion:** at `hitsLeft` 0 the node sets attribute `Depleted = true` (the client hides it, the prompt is disabled) and starts its respawn. Each hitter with at least `minHits` (most hits first, up to `MAX_HITTERS` = 3) rolls their own yield, so nobody can steal another player's share. A full stack turns the overflow into gold at the item's merchant sell price, so nothing is lost. The reward popup goes through `Progression.grant(player, 0, 0, "Gather:<kind>", items)`.
- **Respawn** is a server timer; players leaving do not change it. A node whose part is destroyed or untagged drops its state.
- **Balance target** (assumption: a fight loop of about 4 kills a minute, to be measured in a playtest): fighting earns about 22 gold plus 3 ore a minute (about 31 gold with ore sold at 3). Four ore nodes in reach earn about 6.7 ore a minute (about 20 gold). Gathering is a break worth about 65% of fighting, never the best grind. (Overflow rule: see "Room, not trust" under the merchant.)

### NPC merchant

- **Tag** `Merchant` on the NPC's part (ProximityPrompt `Trade`). The prompt makes the server fire `Shop.Open` to that player. Every buy and sell also re-checks the distance, so an open panel is not trusted.
- **Data (`World/Shop`):** `sell = { [itemId] = gold }` and `buy = { [itemId] = gold }`. Proposal for sells: `iron_ore` 3, `spirit_shard` 12, `essence_fire` 10, `essence_frost` 10, `timber` 2, `healing_herb` 2, and gear `iron_sword` 25, `leather_vest` 25. `charm_forge` is not sellable (it is a pity item). `Shop.Sell` accepts only ids that have an explicit entry in `sell`; gear without one (`steel_blade`, `chain_mail`, `ember_katana`, `warden_plate`, charms, beads) cannot be sold. The merchant sells the basics: `iron_sword` 100, `leather_vest` 100, `iron_ore` 12, `timber` 8, `healing_herb` 8.
- **Rule:** for every id that can be both bought and sold, `sell <= buy / 4`, checked by the spec, so buying and selling back always loses at least 75%.
- **Gear:** gear is stored as a count per id (`Items[id] = count`), upgrades per id (`Upgrades[id]`) and equipped per slot (`Equipped[slot] = id`). Only an id whose `Upgrades[id]` is 0 can be sold, so forge investment is never sold by mistake. While an id is equipped, one copy must stay: the sellable count is `count - 1` (so a player with 2 and 1 equipped sells 1; with 1 equipped sells 0).
- **Room, not trust:** `Inventory.add` (src/server/Systems/Inventory/init.luau:79) clamps to `maxStack` and still returns true, dropping the rest. So every system computes `room = maxStack - Inventory.count(player, id)` before it adds: `Shop.Buy` refuses when `count > room`, and node and chest overflow becomes gold for the part above `room`, never a silent loss. Overflow value per unit is the item's `sell` price; an item that is not in `sell` (gear such as `steel_blade` and `chain_mail`, every gear id has `maxStack` 1) must carry an explicit `overflowGold` in the `World/Chests` or `World/Nodes` entry that can drop it (proposal: 60 for each of those two). The spec fails if any item a node or chest can give has neither a `sell` price nor `overflowGold` above 0, so an overflow can never pay 0. `overflowGold` is not a sell price: the merchant still refuses those ids.
- **Atomic:** a sell checks the count, removes, then adds gold. A buy checks gold and room, spends, then adds. All in one server step with no yield, so either all of it happens or none. Gold is capped at 1e9 by `Progression`; a sell that would cross the cap is refused.

### Treasure chests

- **Tag** `TreasureChest`; attributes `ChestId` (string, unique, never renamed once placed), `Tier` (1, 2 or 3), optional `Region`. ProximityPrompt `Open` (`HoldDuration` 1.0, distance 10). No remote to open.
- **Once a day:** `Chests.Opened[chestId] = <day number>`, where day number = `os.time() // 86400` (UTC), from the server clock only. A chest opens when today's number differs from the saved one. On join, entries from earlier days are dropped, so the save holds at most one entry per tagged chest.
- **Reward (`World/Chests`)**, per tier: a gold range plus a list of `{ item, chance, min, max }`. Proposal: Tier 1 gold 10-20, `iron_ore` 1-2; Tier 2 gold 30-50, `iron_ore` 2-3, `spirit_shard` 40%; Tier 3 gold 80-120, `spirit_shard` 1-2, an essence 50%, `steel_blade` or `chain_mail` 4%. It goes through `Progression.grant`, so the usual reward popup shows it. Items that do not fit turn into gold as above.
- **Day total:** at most 24 tagged chests are active (the first 24 by `ChestId`; more gives one console warning). With about 15 Tier 1, 5 Tier 2 and 2 Tier 3, a whole day pays about 625 gold, which is about 20 minutes of fighting. Chests are a reason to walk the map, not a job.
- **Order:** `Progression.grant` (src/server/Systems/Progression/init.luau:121) only shows the reward popup and returns nothing; it does not add items. So `Chests` itself, in one server step with no yield: compute room per item, `Inventory.add` the items that fit, `Progression.addGold` the gold (plus overflow as gold), then write the claim. The same applies to `Gathering`. A player who is gone or has no loaded profile is refused before any of it.
- **Sync:** `Chests.Sync { opened = { chestId } }` on join and after each open, so the client greys the chest.

### Waystones

- **Tag** `Waystone`, one Anchored part per waystone on a high point; attributes `WaystoneId` (string, unique, PascalCase, **never renamed**, because players save it) and `Region` (display only). The server reads the position from the part and derives the arrival spot itself (a few studs beside it, raycast to the ground). The part carries no cost or destination data. Names agreed with story on 2026-12-10.
- **Discover:** ProximityPrompt `Attune` (hold 0.5, distance 10). The server writes `Waystones.Found[id] = true` and fires `Waystone.Found { id }`.
- **Travel:** the prompt of an attuned waystone makes the server fire `Waystone.Open { here, found = { id } }`. The player picks one and the client sends `Waystone.Travel`. Travel goes from one waystone to another the player has found.
- **Fare and cooldown (`World/Waystones`):** `FARE` 10 gold (a small sink; refused with a message when short) and a personal cooldown of 30 s after a trip. Both are proposals.
- **Not allowed:** in a dungeon run, in combat (damage dealt or taken within 5 s, the same rule as `Affinity.Equip`), dead, in a duel, in a trade (once #130 exists), or to the waystone the player stands at.

### Remotes (client to server). All arguments checked on the server.

| Remote | Args | Server checks | Rate/s |
|---|---|---|---|
| `Shop.Sell` | `itemId: string, count: number` | string of at most 40 chars that is in `sell`; integer 1-99; within 14 studs of a `Merchant` part; alive; not in a dungeon run; the player owns `count` (gear: `Upgrades[id]` is 0 and one copy stays while equipped); gold would not pass the cap | 5 |
| `Shop.Buy` | `itemId: string, count: number` | string of at most 40 chars that is in `buy`; integer 1-99; within 14 studs of a `Merchant`; alive; not in a dungeon run; enough gold; the result fits `maxStack` | 5 |
| `Waystone.Travel` | `waystoneId: string` | string of at most 32 chars; found by this player; within 14 studs of any `Waystone` part and not the target; the not-allowed list above; fare; cooldown | 1 |

Server to client (the client sends nothing for these): `Shop.Open {}`, `Shop.Result { action, ok, reason?, gold }`, `Waystone.Open { here, found }`, `Waystone.Found { id }`, `Chests.Sync { opened }`. `Inventory.Sync` and `Progression.Reward` carry item and gold changes as they do today. Attribute on a node part: `Depleted` (boolean, read-only for clients).

### Saved data (one key per system, written only by that system)

- `Chests = { Opened = { [chestId: string] = dayNumber: number } }`.
- `Waystones = { Found = { [waystoneId: string] = true } }`.
- **Size:** ids are at most 32 characters. `Chests` holds today's claims only (at most 24 entries, under 1 KB). `Waystones` holds at most 32 entries (about 1 KB; extra ids are ignored with one warning). Both are far below the 4 MB limit of one DataStore key.
- **Hook:** adding both keys to the `PlayerData` TEMPLATE is a two-line change in omivie's system. The two TEMPLATE keys go into the code PR as their own commit and are named in its body; this spec edits nothing in `PlayerData`. Until it merges, a missing key is treated as empty and nothing is saved.

### World tags

| Tag | Read by | Meaning |
|---|---|---|
| `GatherNode` | Gathering | a node; attribute `NodeKind` |
| `Merchant` | Shop | the merchant NPC; buy and sell distance is measured from this part |
| `TreasureChest` | Chests | a daily chest; attributes `ChestId`, `Tier`, `Region` |
| `Waystone` | Waystones | a fast-travel point; attributes `WaystoneId`, `Region` |

### Sources and sinks

| | Gold | Materials |
|---|---|---|
| Sources | kills (existing), merchant sells, chests | kills (existing), nodes, chests |
| Sinks | forge upgrades (existing), merchant purchases, waystone fare, base building (#130) | forge upgrades (existing), merchant sells (turn them into gold), base building (#130) |

Every new source has a sink: node and chest materials go to the forge, the merchant or bases; chest gold goes to the forge and the merchant. The 4:1 buy to sell rule keeps the merchant from being a money machine.

### Edge cases

- **Player leaves mid-hit:** their hits stay counted until the node depletes; the payout is skipped if they are gone. Nothing is saved.
- **Two players, last hit:** the server handles `Triggered` one at a time. Everyone with `minHits` (up to 3) gets a yield when the node empties.
- **Node or chest destroyed while open:** the prompt goes with it; no state to clean up.
- **Server shutdown:** nodes are not saved. Chest claims and waystones are saved with the player's profile as usual.
- **Profile not loaded:** every action is refused until `PlayerData.whenLoaded`.
- **Item removed from the data later:** a saved id that no longer exists is ignored when read, never an error.

### How a cheater would try it, and the answer

- **Faster hits** (firing the prompt without the hold): the server cooldowns (0.5 s per player, 1.0 s per node) and `hits` per node bound it, and the respawn bounds the yield.
- **Gathering from far away:** the server re-checks the distance from the root position.
- **Many alts on one node:** only 3 hitters per node are paid, each needs `minHits`, and the node respawns on its own timer.
- **Inventing item ids or counts:** ids are looked up in data; counts are integers 1-99; amounts are never sent by the client.
- **Buy and sell loop:** sell is at most a quarter of buy, so every loop loses gold.
- **Selling gear that is equipped or upgraded:** refused.
- **Opening a chest twice or after rejoining:** the claim is saved in the session-locked profile and written in the same step as the reward. Changing the PC clock does nothing: only server time counts.
- **Calling Travel from anywhere:** it needs a nearby waystone, a found target and the cooldown. The arrival spot is chosen by the server, never sent.
- **Travel to dodge combat or a dungeon:** refused while in combat, in a run or in a duel.
- **Spam:** every remote has a `Net` rate limit.

### Forks: decided by jackon-jn, 2026-12-10

1. **Nodes:** shared, one node for everyone, each real hitter paid.
2. **Fast travel:** only while standing at a waystone.
3. **Fare:** a flat 10 gold.
4. **Chest reset:** one shared UTC day boundary.
5. **Timber and herbs:** merchant only until the bases spec (#130) gives them recipes.

## Weather (issue #116, owner jackon-jn, decided 2026-12-10; numbers are proposals)

A server-wide weather rotates through three types. Everyone on the server gets the same one. Outdoor monsters killed during it can drop weather items. No Robux weather, nothing time-limited or sold, no required play. No night: the day cycle stays afternoon to dusk, so a weather is the "something different is happening" moment.

**Parts and files.** Server `Weather` (cycle, attributes, dev trigger), shared `src/shared/Weather.luau` (code-free table plus pure picker and drop maths, with a lune spec), client `Weather` (banner, particles, sounds only), client `Ambience` (the lighting blend; the only writer of Lighting, Atmosphere, Sky and post effects). Server `Inventory` calls the weather roll in its kill path. No new remote.

### The three types

| id | Name | Look (client) | Sound (client) |
|---|---|---|---|
| `Storm` | Storm | Darker, cooler grade; rain around the camera; a lightning flash (a white screen overlay for 0.15 s, so only `Ambience` writes Lighting) every 8-20 s. | Rain bed; thunder 0.5-2.5 s after each flash. |
| `Mist` | Mist | Thick low fog (Atmosphere density and haze up, grey-blue), shorter fog end, a few slow mist puffs. | Wind bed; the normal ambience is muffled with a low-pass (`AudioEqualizer`). |
| `SpiritTide` | Spirit Tide | Dusk deepens to teal and violet; slow glowing wisps rise from the ground. | Soft choir pad and chimes. |

Sounds use the Audio API (`AudioPlayer`, wires), never `Sound`. Asset ids come from the Creator Store through the `roblox-sfx` flow and are proven to load in Studio before they go in the data table. If an id fails to load, that type plays without it.

Phone budgets: particle rates are scaled by a phone factor the Weather system works out itself (touch without keyboard); phones get about one third of the PC particle rate. A weather changes no gameplay number except drops, so quality tiers cannot change fairness.

### Cycle (server only, not saved)

- `phase` is `"clear"`, `"warning"` or `"active"`.
- First weather **8-12 min after server boot**. After one ends, the next warning starts **20-30 min** later (random in range, per cycle).
- **Warning 30 s:** `Weather` is already the coming type (so the banner can name it); no drops yet.
- **Active 300 s.** The client fades in over the first 10 s and out over the last 10 s, computed from `WeatherEndsAt`; the server has no separate fade phase. Drops roll for the whole active phase.
- The next type is random from the three, **never the same as the last one** (the first pick is free).
- The timer pauses while no player is online, and a server with 0 players ends an active weather at once.
- Gate Surge (#91) and the weather are independent.
- Dev places (matched by `PlaceId`, never `IsStudio`): the `workspace` attribute `WeatherTrigger` set to `Storm`, `Mist`, `SpiritTide` or `clear` from a server-side `execute_luau` starts that weather at once (30 s warning skipped; `clear` ends the current one). The server clears the attribute. `WeatherGap` (seconds) in a dev place replaces the first-weather delay and the clear gap so a cold-join test need not wait. Test and the live game ignore both.
- Later LiveConfig (#104) keys: `Weather.enabled`, `Weather.dropMult`, read at the moment of use.

### Replicated state

Attributes on `workspace`, written only by the server, read-only for clients:

| Attribute | Value |
|---|---|
| `Weather` | `"clear"`, or the type id from the warning on |
| `WeatherPhase` | `"clear"`, `"warning"` or `"active"` |
| `WeatherEndsAt` | `workspace:GetServerTimeNow()` value when the current phase ends (0 while clear) |

No remote, no `Net.fire`. A client that never reads them only misses the look.

### Data table `src/shared/Weather.luau` (code-free, checked by `Weather.spec.luau`)

```
types = { Storm = { id, name, banner, color, material, weapon, armor, ... }, Mist = ..., SpiritTide = ... }
order = { "Storm", "Mist", "SpiritTide" }
timing = { firstMin = 480, firstMax = 720, gapMin = 1200, gapMax = 1800, warning = 30, active = 300, fade = 10 }
drops = { material = { chance = 0.2, min = 1, max = 2 }, gear = 0.005 } -- boss rows come with #68
```

Pure functions: `Weather.pickNext(last, rand01)`, `Weather.gap(rand01, first)`, `Weather.drops(typeId, kind, hasRunId, rand01)`. The spec proves: the pick never repeats and every type appears; gaps stay inside their ranges; `Dummy` and kinds without a `Rewards` row get nothing; a dungeon enemy gets nothing; every item id exists in `Items.byId`.

### Drops

- **Who rolls:** in `Inventory`'s existing kill path, each player in the `credit` table with share above 0 and still in game rolls on their own, the same as normal loot. Only when `workspace.WeatherPhase == "active"`, the enemy model has no `RunId`, and the kind is one of `Weather.kinds` (Bandit, Scrapper, Boss; never Dummy).
- **Dungeon marker:** dungeon enemies carry the attribute `RunId` (from `Enemies.spawn` in #97; `Inventory.onKilled` already uses it to send their loot to the run bag). The weather roll skips any model with `RunId`. Director events (Breach, Storm, camps) carry `EventId`, not `RunId`, so they count as outdoors.
- **Common material** (one per type: `storm_shard`, `mist_pearl`, `tide_wisp`): **20% per contributor per kill, 1-2.** Boss rows below apply to a real boss only (#68); today's stationary `Boss` dummy uses the normal rates (see Forge hooks).
- **Rare gear** (one weapon and one armour per type, each rolled separately): **0.5% per contributor per kill; real bosses 5%.**
- LiveConfig `dropMult` multiplies the chances at the moment of use, capped at 1.
- Dev only: attribute `WeatherDropBoost` (number, default 1) multiplies the chances in dev places so a test kill can prove a drop. Test and the live game ignore it.

### Items (appended at the end of the `Items.luau` list)

Materials, `maxStack` 99: `storm_shard` "Storm Shard", `mist_pearl` "Mist Pearl", `tide_wisp` "Tide Wisp".

Rare gear is steel tier (level 5 gear) plus one twist, under the top current gear (`ember_katana`, `warden_plate`, level 9). Starting proposals:

| Id | Slot | Level | Stats |
|---|---|---|---|
| `stormcaller_blade` | Weapon | 6 | power 0.08, crit 0.03 |
| `stormhide_mail` | Armor | 6 | defense 0.06, maxHealth 0.06, speed 0.02 |
| `veilfang` | Weapon | 6 | power 0.08, stamina 0.04 |
| `veil_cloak` | Armor | 6 | defense 0.06, maxHealth 0.05, speed 0.03 |
| `tidecaller_staff` | Weapon | 6 | power 0.07, regen 0.003 |
| `tidewoven_robe` | Armor | 6 | defense 0.05, maxHealth 0.06, healing 0.06 |

Upgrade cost: the steel gear row (gold 120, iron_ore 4) plus the rule below. If `dungeon` gear is added later it must stay above these.

### Weather material in upgrades

- New optional field `upgrade.anyWeather: number`. Reaching upgrade level N costs `anyWeather * max(0, N - 3)` pieces **of any weather material, in any mix** (levels 4 and 5 cost 1 and 2 with `anyWeather = 1`). Levels 1-3 never need it.
- Set `anyWeather = 1` on gear of level 5 and above (steel blade, chain mail, ember katana, warden plate, the six weather items). Starter gear is unchanged.
- The server takes it from the player's weather materials, largest stack first, in the same all-or-nothing check as the other costs.
- Because any type counts, no single weather is a must-not-miss.

### Forge hooks (decided by lead 2026-12-10, against the merged `Forge.luau`)

- **Cost.** `nextCost` is unchanged; `Forge.Begin` computes `anyWeather = item.upgrade.anyWeather * max(0, target - 3)` itself and the client label shows it. `Forge.Begin` takes that many weather materials in any mix, most plentiful stack first, in the same step as the other materials.
- **Chance bonus.** `Forge.Begin` gets a 4th argument `weatherMaterials`, an **integer 0-4** (nil = 0), checked in the same `check`. The player must own that many weather materials beyond the cost. Each adds `Forge.WEATHER_BONUS = 0.05` inside the existing `CHANCE_CAP` (0.95): `Forge.chance(reach, bonus, charm, weatherMaterials)`. Taken most plentiful first, consumed with the attempt and lost on a failure like the other materials. On a pity (guaranteed) attempt they are **not consumed** (the server ignores the count). The panel gets a small 0-4 stepper in `Theme` style; the shown chance already comes from `Forge.chance`.
- Files touched: `src/shared/Items/Forge.luau` (+spec), `src/server/Systems/Inventory/Forge.luau`, `src/server/Systems/Inventory/init.luau`, `src/client/Systems/Inventory/ForgePanel.luau` (lead OK'd the panel).
- **Boss (until a real boss roster exists, #68):** the stationary `Boss` dummy rolls the normal enemy weather rates (material 20%, 1-2; gear 0.5%), not the boss rates above. The boss rows are added with #68.

### WorldDirector change

- The director **stops writing `Weather`**: the `weather` field of the `WorldEvents` defs and the `Weather` write in its state refresh are removed.
- **Storm** keeps its enemies but is picked only while `workspace.Weather == "Storm"` and `WeatherPhase == "active"` with at least 90 s left. Its duration becomes `min(duration, WeatherEndsAt - now)`, so it ends with the weather. Everything else in the scheduling is unchanged. `WorldEvents` gets the field `needsWeather = "Storm"` on the Storm row and one pure helper `WorldEvents.allowed(def, weather, phase, secondsLeft)` with a spec.

### Edge cases

- Player joins mid-weather: reads the attributes and starts the fade at the right point.
- Server shutdown mid-weather: nothing is saved, so nothing is lost.
- A weather ends while enemies live: only kills during `active` roll; the phase is checked at the moment of death.
- A dev trigger in the live game is ignored (PlaceId gate).

### How a cheater would try it, and the answer

- **Forcing or extending a weather to farm:** no remote exists. Only the server timer (or the dev attribute in dev places) changes the phase. A client writing its own `Weather` attribute changes nothing the server reads.
- **Fake drops:** rolled on the server in the kill path with chances from the data table; the client sends nothing.
- **Farming dummies or the dungeon for weather items:** `Dummy` and kinds outside `Weather.kinds` roll nothing; dungeon enemies (`RunId`) are skipped.
- **Alt that lands one hit on every kill:** each contributor rolls independently, so alts only multiply their own rolls, the same limit normal loot has. Credit rules stay Combat's.
- **Skipping the forge or upgrade cost:** the server checks and takes the material in the same all-or-nothing step as every other cost.
- **Spamming the forge hook:** it rides the existing `Forge.Begin` rate limit and check.
