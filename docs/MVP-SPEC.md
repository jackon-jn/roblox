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
- **Players:** items and gold move between players only through the trade window and base stalls (see "Bases, building, automation, trading and stalls"). Killing a player (duel, PvP toggle) gives nothing.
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

## Bases, building, automation, trading and stalls (issue #130, owner jackon-jn, draft 2026-12-10)

Decided by jackon-jn on 2026-12-10: a personal island per player in the same server, reached by a portal from the plaza (friends in the server can visit; rebuilt from the save on join); as much building freedom as possible within a part budget; automation for ore, herbs and so on, always slower than playing actively; friends can co-own a base and share resources; a two-sided, server-checked trade window (both confirm twice, no Robux) plus base stalls that sell while the owner is in the same server. The feel (not the blocks, names or art) is the Roblox game Islands. The server owns every number; all numbers below are proposals. No Robux anywhere: no paid slots, budget, machines or trade items.

**Critical items** (player data and dupes): the island save format and size cap, the atomic trade swap, and stall sales while the owner is busy. Their rules are exact and are the part to review first.

### Parts and files

| Side | System | Job |
|---|---|---|
| server + client | `Bases` | island slots, build, budget, save, machines, shared chest, co-owners, stalls |
| server + client | `Trade` | the trade window |
| shared | `Bases/Pieces`, `Bases/Codec`, `Bases/Automation`, `Trade/Session`, `Trade/Rules` | code-free tables and pure functions with specs |

`Trade/Session` is a pure state machine (no Roblox calls), so the confirm, leave and offer-change rules can be tested by `lune run test`. `Bases/Codec` is the pure encode and decode of a piece. Both systems call only what exists: `Progression.spendGold/addGold`, `Inventory.add/remove/count`, `Dungeon.inRun`, `PlayerData`. The server entry of each system is a `Systems/<Feature>/init.luau` as usual; `Bases` keeps its helpers (stalls, machines, chest) inside its own folder because only `Bases` may write the base record.

### Where things are saved (critical)

Two places, because a shared base cannot live in one player's profile (the session lock belongs to one player's server).

1. **Player profile** (`PlayerData`, two small keys, written only by their own systems):
   - `Bases = { Home = "", Own = "" }`: `Own` is the base this player created (`"b_<userId>"`), `Home` is the base they live in (`Own`, or another player's shared base). Both are strings of at most 24 characters. `Home` is only a pointer: the base record decides who may enter.
   - `Trade = { Day = 0, GoldSent = 0 }`: the day number (UTC, `os.time() // 86400`) and the gold this player has given away that day, for the daily cap below.
2. **Base record**: its own ProfileStore, store name `Bases` (`Bases_Dev_<PlaceId>` in Studio and dev places, the same rule as `PlayerData`), one key per base: `Base_<baseId>`. It is opened with `StartSessionAsync`, so the session lock, autosave and `EndSession` work as for players. Only the `Bases` system writes it.

Base record (`V` is the format version; the template is reconciled on load):

```
{
  V = 1,
  Owners = { [userIdString] = "Owner" | "Builder" },      -- at most 4
  Level = 1,                                               -- budget level, 1-5
  Access = "Friends" | "Everyone",                         -- who may visit
  Next = 1,                                                -- next piece id
  Pieces = { [pieceIdString] = { typeIdx, x, y, z, rot, sx, sy, sz, color, mat, state } },
  Chest = { [itemId] = count },                            -- shared storage, at most 64 ids
  Stalls = { [slot 1-8] = { item, count, price, seller } },-- escrowed stock
  Earnings = { [userIdString] = gold },                    -- stall income waiting to be collected
  Log = { { t, who, what } },                              -- last 20 chest and stall actions
}
```

- **Piece** is a flat array of 11 whole numbers: `typeIdx` (index into `Bases/Pieces`), `x, y, z` in quarter studs from the island centre (x, z from -256 to 256, y from 0 to 320, so 128 by 128 studs and 80 high), `rot` 0-23 (steps of 15 degrees around Y), `sx, sy, sz` size in half studs (limits per type), `color` 1-32, `mat` 1-8 (material list in data), `state` 0-255 (a type's own switch, for example a lamp on). `Codec.decode` rejects anything that is not a whole number in range, so a bad save entry is dropped, never run.
- **Size cap:** the budget has 5 levels: 400, 700, 1000, 1300, 1600 pieces (hard maximum 1600). One piece is at most about 70 bytes encoded, so a full island is about 112 KB; the record also holds at most 64 chest ids, 8 stall slots and 20 log lines, all under 10 KB. `MAX_BYTES` = 200,000 for the encoded record (checked on every place, never only on save) against the 4 MB limit of one DataStore key. A place that would pass either cap is refused. The pure spec encodes 1600 worst-case pieces and asserts the size.
- **Versions:** a record with a `V` higher than the server knows is not loaded and never overwritten: the player gets "Your base needs a newer version", and keeps their profile. A lower `V` is migrated in memory by a function per version, then saved.
- **When it saves:** edits change the in-memory record at once. The server calls `Save()` on a base at most once every 60 s while it is dirty, plus ProfileStore's own 5 minute autosave, plus on the last owner leaving and on `BindToClose`. A crash can lose up to the last 60 s of building. It never touches the player's profile.
- **Loading:** when an owner joins, the server reads their `Home` pointer, opens the base session and checks the player is in `Owners`. If not (they were kicked while offline), `Home` is set back to `Own`. The island is built from the record in the first portal use (not on join, to save server work), 40 pieces per frame so the server never stalls. A base nobody is on for 60 s is saved, its session ended and its instances destroyed.
- **One session at a time (known limit of v1):** a base is open in at most one server. If a co-owner joins another server while it is open elsewhere, they get "Your base is open in another server" and cannot enter it until it closes. They still keep their own island (`Own`). See the open forks.

### The island

- **Place:** island slots are computed by code, never edited by hand: slot `k` is centred at `(400 * (k % 5), 3000, 400 * (k // 5))`, far from the map and dungeon rooms, with a code-built 128 by 128 plate. At most 10 islands are loaded per server (the 11th owner gets "All islands are busy, try again in a minute"). At most 6 visitors per island.
- **Portal:** tag `BasePortal` at the plaza (a ProximityPrompt `Enter`). It opens a list of the player's own island plus friends' islands that are loaded on this server. An island above the visitor limit is not listed.
- **Who may enter:** owners always. Others only when the base's `Access` is `"Friends"` and `player:IsFriendsWith(owner)` for any owner (read on the server), or `Access` is `"Everyone"`. Visitors can walk, use stalls as buyers and nothing else.
- **Return:** a `BaseExit` tag part on the plate (ProximityPrompt `Leave`) teleports back to the `BasePortal`. Falling below Y 2900 also returns the player to the island spawn.
- **Safe:** the plate is tagged `SafeZone` (existing tag): no event enemies and no player damage on an island. The island has no enemy spawns.
- **Blocked:** entry is refused in combat (no damage dealt or taken for 5 s), in a dungeon run, in a duel, in a trade, and while another entry happened less than 5 s ago.

### Building

- Building is **free of cost for plain pieces** (blocks, walls, floors, ramps, fences, doors, lamps, decor): the user wants maximum freedom, so the only limits are the budget, the bounds and the per-type size range. Machines, stalls and budget levels cost gold and materials (below), which keeps gold and materials moving.
- **Catalog (`Bases/Pieces`)**, per type: `id`, `kind` (`Block`, `Wall`, `Floor`, `Ramp`, `Door`, `Light`, `Decor`, `Chest`, `Stall`, `Machine`), `minSize`, `maxSize` (half studs per axis), `limit` (per base, for example `Chest` 1, `Stall` 2, each `Machine` kind 2), `cost = { gold, materials }`, `slots` (stalls: 4 each, so 2 stalls = the 8 slots). About 24 types for v1. A type removed later leaves its saved entries ignored, not an error.
- **Rotation, size and colour** are free within the ranges, so almost anything can be built. Pieces can overlap; nothing is checked for physics, so a player cannot trap another one: the spawn area (12 studs around `BaseSpawn`, the plate centre) and the exit stay empty (pieces touching them are refused).
- **Who builds:** `Owner` and `Builder` roles on the base the player is standing on. The server derives the base from the player's position (which island slot), never from an argument.
- **Removing** a plain piece frees its budget and refunds nothing (it cost nothing). Removing a machine, chest or stall piece first needs it empty (stall slots, chest, machine buffer): the server returns the stored items to the remover's bag if they fit and refuses otherwise.

### Automation (always slower than playing)

- **Machines:** `Mine` makes `iron_ore`, `Sawmill` makes `timber`, `Garden` makes `healing_herb`. Spawners for monsters and automatic loot collection from the deck are not in v1 (they touch combat; see the forks). There is no food item in the game, so "food automation" is the Garden making herbs until a food item exists.
- **Rates (`Bases/Automation`)**, per machine, per minute: tier 1: 0.5, tier 2: 0.75, tier 3: 1.0. At most 2 machines of each kind per base, so at most 2 per minute of any one material.
- **The ratio, stated and tested:** in `World/Nodes` a player working 4 nodes earns about 6.7 ore, 10 timber or 8 herbs a minute (a node's average yield divided by its respawn, times 4). The maximum a base can make is 2 a minute, which is **30% of active ore play, 20% of active timber and 25% of active herbs**. The data rule is: the maximum passive rate of a kind must be at most 30% of its active rate, and the spec fails if a table change breaks it. Tiers are a gold and material sink (below).
- **Accrual:** no timer runs. Each machine stores `At` (`os.time()` of its last collect). Output = `min(elapsed, 3600) / 60 * rate`, so a machine stores at most **60 minutes** of work, whether the owner was online or not. Elapsed time below 0 (a clock that went back) counts as 0.
- **Collect:** remote `Base.Collect`; the amount is computed on the server at that moment, moved into the bag with `Inventory.add`, and `At` is set to now. If the bag stack is full, the part that fits moves and `At` advances only by the matching share of time. So passive income needs the player to come back and collect at least once an hour, and AFK for 8 hours pays 1 hour.
- **Cost (sinks), proposals:** buying a machine 200 gold + 10 timber + 10 iron ore; tier 2: 300 gold + 20 timber; tier 3: 800 gold + 40 timber + 10 spirit shards. Budget level 2: 500 gold + 20 timber; level 3: 1500 gold + 40 timber + 20 iron ore; level 4: 4000 gold + 60 timber + 30 spirit shards; level 5: 10000 gold + 100 timber + 60 spirit shards. At the fighting rate in #129 (about 1,900 gold an hour), the whole path is about 20 hours of play.

### Co-owned bases and shared resources

- **Roles:** the creator is the `Owner`; up to 3 others are `Builder`s (4 total). Both can build, collect machines and use the shared chest; only the Owner invites, kicks, changes `Access` and buys budget levels. Roles are saved in the base record.
- **Invite:** the Owner invites a player in the same server (`Base.Invite`); the target answers within 15 s. On accept the target's `Home` is set to this base and their personal island is kept (`Own`) untouched. An invite needs: both in this server, the target not already in a shared base, the base below 4 owners.
- **Leave or kick:** `Base.LeaveShared` or `Base.Kick` removes the player from `Owners` and sets their `Home` back to `Own` (when they are online; otherwise on their next load, see Loading). Their placed pieces stay. Nothing in the chest is theirs after that. If the Owner leaves, the longest-standing Builder becomes Owner; if the Owner wants the base back there is no undo (it is a fork).
- **Shared resources** are the base chest only: items, no gold. `Base.Chest Put` moves items out of the bag into the chest record; `Take` the other way. Each step is one server action: check the count, remove from one side, add to the other; a failed add undoes the remove. Every Put and Take is written to `Log` (who, what, when; last 20). There is no per-owner limit in v1; the Owner can kick a griefer.

### Trading: the trade window

Replaces the old rule "no trading between players". Killing a player (duel, PvP toggle) still gives nothing.

**Who can trade (`Trade/Rules`):** both players level 5 or higher and `Player.AccountAge` at least 7 days, in the same server, within 40 studs of each other, neither in a dungeon run, a duel, combat (5 s) or another trade. These gates make a throwaway account unable to move goods. No Robux, ever: only items and gold.

**What can be offered:** up to 8 item ids (1-99 each) and 0 to 100,000 gold per side. Materials and `charm_forge` yes. Gear only if it is not equipped and its upgrade level is 0 (forge progress cannot move). Each side's daily limit: the gold a player gives away through trades and stalls together is at most 200,000 per UTC day (`Trade.GoldSent`), checked when the swap runs.

**The window as a state machine (`Trade/Session`).** A session holds `{ a, b, offerA, offerB, version, step, confirmA, confirmB, ... }`.

1. **Invite:** `Trade.Invite(target)`. It lasts 15 s; one pending invite per target; 3 s cooldown for the sender. `Trade.Respond(true)` opens the window. Both players are frozen out of the other systems that touch their inventory (Forge, Shop, Waystone travel, base chest, dungeon entry refuse "you are trading").
2. **Edit:** each side sends its whole offer with `Trade.Offer`. The server checks it against what that player owns right now and replaces that side's offer. **Any change to any offer sets `version` to `version + 1` and clears both confirms** and returns to step 1 (edit). Offers are shown to both sides from the server's copy only.
3. **Confirm 1 ("Accept"):** `Trade.Confirm(1, version)`. It counts only if `version` equals the server's current version, so an Accept given to an old offer is ignored (the bait-and-switch rule). When both have accepted the same version, the step becomes `final` and a 3 second lock starts, during which the final button is disabled.
4. **Confirm 2 ("Final"):** `Trade.Confirm(2, version)`, accepted only after the 3 s lock, and only for the same version. The final screen lists exactly the items and gold from the server's copy.
5. **Execute** when both final confirms are in for the same version (below).

**Rules for leaving, disconnecting and changing the offer.** Nothing is taken from either player until step 5, so every one of these just cancels with nothing moved:

| Event | Result |
|---|---|
| Either player leaves the server, disconnects or their profile closes before step 5 | the session is cancelled; the other player is told; nothing moved |
| Either player edits the offer after any confirm | `version + 1`, all confirms cleared, back to edit |
| Either player confirms an old `version` | ignored; the client is sent the current state |
| One player presses Cancel, dies, enters a dungeon run, a duel or combat | cancelled |
| The players move more than 60 studs apart | cancelled |
| No action for 120 s | cancelled |
| A second `Trade.Invite` or a second session for the same player | refused |
| The server is shutting down (`BindToClose`) or `ProfileStore.IsCriticalState` is true | new trades refused; open ones cancelled |

**Step 5, the atomic swap, in this exact order:**

1. Freeze the session (`step = "executing"`; no more offers or confirms).
2. **Write a trade record** to DataStore `TradeLog` (`Trade_<id>`: both userIds, both offers, time, `SetAsync`, up to 3 tries 1 s apart). If it still fails, cancel with nothing moved ("try again"). This is the only yield; the record exists so support can find and repair a trade if a crash splits it.
3. **Without any yield from here to the end:** re-check everything against live data for both sides: both players are still in the server with loaded profiles; neither is in a dungeon run; each still owns every offered item and the gold (same equipped and upgrade rules); each receiver has room (`count + incoming <= maxStack` after their own outgoing items are removed); no gold passes the cap of 1e9; the daily gold limit holds. Any failure cancels the whole trade with nothing moved.
4. Execute with a journal: remove A's offer from A and B's from B, then add A's to B and B's to A. The validation makes every step succeed; if a step fails anyway, the journal is reversed in order and the trade is cancelled and logged as `TRADE_FAULT`.
5. Update `Trade.GoldSent` for each side, call `profile:Save()` on both profiles back to back, tell both clients, end the session.

Because step 3 and step 4 have no yield, no other system and no other remote can change inventory in between: it is one server step.

**Known residual risk:** two profiles are saved separately, so a server crash in the second or so between the two saves could keep one side's change and lose the other's (one side's items doubled). Mitigations in the spec: the trade is refused while the server is closing or ProfileStore is in a critical state, both saves start together, and the `TradeLog` record is the repair evidence. A fully crash-proof swap is not possible with two separate profiles; the user decides if this is acceptable (see the forks).

### Stalls

A stall is a `Stall` piece in a base (2 per base, 4 slots each, 8 slots in total).

- **List:** `Stall.Set(slot, itemId, count, price)` by an owner on their island: item tradable by the same rules (no equipped or upgraded gear), count 1-99, unit price a whole number 1 to 1,000,000. The listed items are **removed from the seller's bag at once and held in the base record** (`Stalls[slot]`, with `seller`). Listed items are in no bag, so the trade window, the forge and the merchant cannot touch them: that is why a stall and a trade can run at the same time without a dupe.
- **Clear:** `Stall.Clear(slot)` puts the stock back in the owner's bag if it fits; otherwise it stays listed and the owner is told.
- **Buy:** `Stall.Buy(slot, count, unitPrice)`; `unitPrice` is the price the buyer saw. One server step: the stall is open (its seller is in this server with a loaded profile, see below); the buyer is within 12 studs of that stall piece, is not the seller, is level 5+ with an account at least 7 days old, not in a dungeon run, not in a trade; `unitPrice` equals the listed price (so a last-moment price change refuses the buy); `count` is 1 up to what is listed; the buyer has `price * count` gold; the result fits their stack; the buyer's daily gold limit holds. Then: spend the buyer's gold, add the items to the buyer, reduce the stall slot, and add `price * count - fee` to `Earnings[seller]`. The fee is **5%, rounded up to at least 1 gold** (a gold sink).
- **Collect:** `Stall.Collect()` on the island: moves the caller's `Earnings` into their gold with `Progression.addGold`, then sets it to 0 in the record. Gold over the 1e9 cap stays in `Earnings`.
- **While the owner is busy:** a stall sells whenever its seller (the player in `seller`) is still in this server with a loaded profile. Being AFK, in a dungeon run, in a trade, forging, or on another island does not stop it, because the stock is escrowed and the payment goes to `Earnings` in the base record, never into a busy player's bag. The seller cannot edit a stall from the dungeon or from a trade: `Set`, `Clear` and `Collect` need the seller on their island and not in a trade. If the seller leaves the server, their slots close at once; the stock stays in the record and shows up for them on their next entry (take or relist).
- **Save order:** when a buy changes both a base record and the buyer's profile, the server saves the base record first and the buyer second (back to back). If a crash splits them, the likely result is a lost item (the buyer's profile rolls back to before the buy, the stock and the seller's earnings are already saved) and never a copy. This is an intentional bias: lose rather than duplicate.
- **Visitors:** buyers can be friends or anyone, depending on the base's `Access` (default `"Friends"`; `"Everyone"` lets strangers walk in and buy, nothing else).

### Remotes (client to server). All arguments checked on the server; bad calls are dropped.

| Remote | Args | Server checks | Rate/s |
|---|---|---|---|
| `Base.Enter` | `ownerUserId: number` | integer; the base is loaded; caller is an owner, or `Access` allows them; within 14 studs of a `BasePortal` part; not blocked (combat, dungeon, duel, trade, entry cooldown 5 s); island has visitor room | 1 |
| `Base.Leave` | none | caller is on an island; not in a trade | 1 |
| `Base.Place` | `typeId: string, x, y, z, rot, sx, sy, sz, color, mat: number` | caller is Owner or Builder of the base whose island they are on (from position); `typeId` known; all whole numbers in range; piece fully inside the bounds and outside the spawn and exit area; size inside the type's range; budget, `MAX_BYTES` and the type's `limit` not passed; cost paid (check first, then take, all or none) | 10 |
| `Base.Remove` | `pieceId: number` | integer; exists on this base; builder rights; machine, chest and stall pieces must be empty | 10 |
| `Base.Paint` | `pieceId: number, color, mat: number` | whole numbers in range; builder rights | 10 |
| `Base.Collect` | `pieceId: number` | a machine on this base; the caller is on the island and has builder rights | 2 |
| `Base.Upgrade` | `what: string, pieceId: number?` | `what` is `"Budget"` or `"Machine"`; Owner (Budget) or builder rights (Machine); next level exists; cost paid, all or none | 1 |
| `Base.Chest` | `action: string, itemId: string, count: number` | `"Put"` or `"Take"`; item known and tradable; integer 1-99; builder rights; the target side has room; the chest has at most 64 ids | 5 |
| `Base.Invite` | `target: Player` | Owner; target in this server; not in a shared base; below 4 owners; one invite per target; cooldown | 1 |
| `Base.Respond` | `accept: boolean` | answers a live invite only | 2 |
| `Base.Kick` | `userId: number` | Owner; the target is another owner of this base | 1 |
| `Base.LeaveShared` | none | caller is in a shared base they do not own alone | 1 |
| `Base.SetAccess` | `access: string` | Owner; `"Friends"` or `"Everyone"` | 1 |
| `Stall.Set` | `slot, itemId, count, price` | slot integer 1-8 on a stall piece the caller is within 12 studs of; they are the owner or builder; item rules above; they own `count`; price whole 1-1,000,000 | 3 |
| `Stall.Clear` | `slot: number` | the caller is the slot's seller and on the island | 3 |
| `Stall.Buy` | `slot, count, unitPrice: number` | all checks in the Buy rule above | 3 |
| `Stall.Collect` | none | caller is on the island they have earnings in; not in a trade | 1 |
| `Trade.Invite` | `target: Player` | the "Who can trade" rules; no live session | 1 |
| `Trade.Respond` | `accept: boolean` | answers a live invite from that player | 2 |
| `Trade.Offer` | `items: { { id: string, count: number } }, gold: number` | at most 8 entries; ids distinct and known; counts whole 1-99; gold whole 0-100,000; the caller owns it all; gear rules | 4 |
| `Trade.Confirm` | `step: number, version: number` | step 1 or 2; version equals the session's; step 2 only after the 3 s lock | 3 |
| `Trade.Cancel` | none | the caller has a session | 2 |

Server to client (the client sends nothing for these): `Base.State { baseId, level, budgetUsed, owners, access, pieces? }` (the island itself replicates as parts), `Base.Chest { items, log }`, `Base.Invited { from }`, `Stall.State { stalls, earnings }`, `Trade.Invited { from }`, `Trade.State { step, version, mine, theirs, confirmedMine, confirmedTheirs, lockEndsAt }`, `Trade.Closed { reason }`. Player attributes (read-only for clients): `BaseId` (the base the player stands on, or `""`), `InBase` (boolean).

### World tags

| Tag | Read by | Meaning |
|---|---|---|
| `BasePortal` | Bases | plaza gate to the islands |
| `BaseExit` | Bases | exit pad on every island plate (created by code) |
| `BaseSpawn` | Bases | arrival point of an island (created by code) |
| `Stall` | Bases | a stall piece in a base (created by code, never by hand) |
| `SafeZone` | WorldDirector, Combat | existing; the island plate carries it |

Only `BasePortal` is placed by hand (story or the map builder, in the plaza). Everything else is code-built.

### Sources and sinks

| | Gold | Materials |
|---|---|---|
| Sources | stall earnings (moved from a buyer, not created), trades (moved) | machines (at most 30% of active play), Garden and Mine output |
| Sinks | machines and tiers, budget levels, stall fee (5%) | machine and budget costs, stall fee does not touch items |

Trades and stalls only move gold, they never create it; the 5% fee removes some. The 200,000 a day limit bounds how much one account can pass on.

### Edge cases

- **Island loading while the player leaves:** the build job checks the player and the base are still there every batch and stops.
- **Owner leaves with visitors on the island:** visitors are returned to the plaza; the island is saved and ends (60 s grace only applies while an owner or visitors are present).
- **Piece id reuse:** ids only go up (`Next`), so a removed id is never reused and a late `Base.Remove` cannot hit a new piece.
- **Co-owners editing at once:** every edit is a server action in one thread against the same in-memory record, so there are no merge conflicts; last write wins per piece.
- **Item removed from `Items` later:** a saved item id that no longer exists is ignored when read, never an error; the count stays in the record.
- **Profile not loaded or base not loaded:** every remote is refused.
- **Stack limits:** the receiver's `maxStack` is checked before anything moves, in trades, stall buys, chest takes and machine collects.
- **Trade and stall sale at once:** impossible to dupe, because listed stock is in the base record, not in the bag the trade reads.

### How a cheater would try it, and the answer

- **Placing a piece outside the island or inside the spawn:** bounds and the reserved area are checked on the server from the integers, never from an instance the client sends.
- **Exceeding the budget with a burst:** every `Place` checks the count against `Level` at that moment, and `Next` and the record are changed in one step; the rate limit is 10 a second.
- **A huge or malformed save entry** (a hand-edited or old record): `Codec.decode` drops anything out of range; the record is capped at `MAX_BYTES` on every edit.
- **Using another player's island data or chest:** the base is derived from where the player stands and from the roles in the record, never from an argument id.
- **Machine output higher than the rate:** the output is `min(elapsed, 3600)` times the table rate on the server; `At` is server time; clients send only the machine id.
- **Faking the trade confirm after changing the offer:** a confirm for an old `version` is ignored and any offer change clears every confirm.
- **Leaving or disconnecting to keep both sides' goods:** nothing moves before the final swap; a leave cancels the trade.
- **Overfilling the receiver to make the swap partly fail:** room is checked for both sides before anything moves; one failure cancels all.
- **Selling the same item in a stall and a trade or the forge:** listed items are already out of the bag.
- **Changing the stall price just as someone buys:** `Stall.Buy` carries the price the buyer saw; a mismatch refuses it.
- **Stall self-buying to launder or move gold:** a seller cannot buy their own stall, the fee takes 5%, and the daily gold limit counts it.
- **Alt accounts funnelling gold or items to a main:** both sides need level 5 and a 7 day old account, and the 200,000 a day limit and the trade log make large moves visible.
- **Real-money trades:** nothing here accepts Robux; the log and limits only limit and show the damage (real-money trading is against the rules and is moderation, not code).
- **Co-owner griefing the chest:** every action is in `Log`; the Owner can kick.
- **Spamming invites and windows:** per-sender cooldowns, one pending invite per target, a `Net` rate limit on every remote.
- **Teleporting by entering an island from anywhere:** `Base.Enter` needs the plaza portal within 14 studs and the target base loaded on this server.

### Tests that must pass before the code is merged

- `Bases/Codec`: round trip of valid pieces; every out-of-range value is rejected; 1600 worst-case pieces stay under 150 KB.
- `Bases/Automation`: the 30% rule against `World/Nodes`; elapsed below 0 is 0; elapsed above 3600 is capped.
- `Trade/Session`: leave in every step; offer change after Accept 1; stale version ignored; final before the 3 s lock refused; edit between two confirms clears both.
- Studio, 2 clients: a full trade; a trade cancelled by a leave in each step; a trade where the receiver's stack is full; a stall buy while the seller is in a dungeon run; a stall price change racing a buy; two servers (a co-owner in the second server cannot open the base).

### Open forks for the user (nothing here is decided yet)

1. **A shared base is open in one server at a time.** Proposal: simple and safe (the second co-owner waits). Alternative: teleport co-owners into one reserved server for the base, which allows a base with several players at any time but is a larger piece of work and splits them from their friends' servers.
2. **Who can visit.** Proposal: friends by default, with the owner able to open the island to everyone so strangers can buy at stalls. Alternative: always friends only (stalls then sell to friends only).
3. **Trade limits.** Proposal: level 5 and 7 day old account, 100,000 gold per trade, 200,000 a day. Too strict, or too loose for the economy you want?
4. **Plain pieces are free; machines, stalls and budget cost gold and materials.** Alternative: every piece costs a few materials (more sink, less freedom).
5. **The base chest.** Proposal: every co-owner can take anything, with a log and kick. Alternative: Builders take only what they put in.
6. **Crash window on a trade.** A crash between two profile saves can split a trade. The log makes repair possible. Accept for v1, or hold items in escrow (a larger design with an escrow record per trade).
7. **Monster spawners and auto loot** (in the deck) are left out of v1 because they touch Combat and Enemies. Add them later as a separate issue?
8. **Food.** There is no food item (no hunger in the design). The Garden makes herbs for now. Should food (with a use) come, or is herbs enough?
