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
