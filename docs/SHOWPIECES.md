# Showpieces

Interactive anime moves with their own rules (user, 2026-12-09: "research insane anime abilities and create similar ones, put twists on them"). Generic archetypes only, with our own twists. No named characters, no copied techniques.

Research: `references/showpiece-research-2026-12-09.md` (sources cited there). Server: `src/server/Systems/Combat/Mechanics/Showpiece.luau`. Client: `src/client/Systems/Fx/Interact.luau` (Horizon*, Drag*, Time* handlers, pocket and frozen screens).

## Rules every showpiece follows
- **No cutscenes.** The camera only shakes, kicks, tilts or shows speed lines and vignettes (`Fx/Feel`).
- **Every hit asks `Core.hostileTo`.** A player is only affected in a duel or with the PvP test toggle.
- **The victim always has an answer.**
  - Dodge out of the pull or the lunge.
  - Hit the caster.
  - A dodge in the first 0.15 s breaks a grab.
  - Nobody is held more than 1.5 s (PvP 1.2 s) without a way out.
- **Players are never teleported across the map.** Swallowed bodies stay hidden at the orb; only their client shows the void.

## How a choreographed move is built (2026-12-09)
- **One press** plays a timed sequence. The server picks the geometry and sends `Combat.Fx` `{kind="Choreo", move, t0, ...}` once. Both sides rebuild the same paths from `src/shared/Abilities/Choreo.luau` (Catmull-Rom keys).
- The caster's client flies its own body along its path (`Fx/Choreo.drive`).
- The server drives an NPC victim kinematically; a player victim's own client drives itself.
- The move's camera is allowed because it is part of the move: caster only, eased in from the player's view and handed back exactly, and it never goes inside walls (`Fx/Choreo.shot`).
- The move script lives in `Fx/Showpieces/<Move>.luau`. It holds the props, the beats (`context.at`), the poses (Moves with `pop` / `whip` easings) and the sounds.

## Wire Reaper (`Metal.WireReaper`, mechanic Reaper), the reference move
Inspired by Levi vs the Beast Titan.

| Beat (s) | What happens |
|---|---|
| 0 | An iron wall tears up behind the caster. |
| 0.28 | The caster's feet plant on it; it dents and sparks. |
| 0.42 | The caster kicks off. |
| 0.5 | A steel cable snaps onto the target. |
| 0.58-0.78 | A spinning slash pass of three steel crescents, with hitstop on each. |
| 0.82 | The hook. |
| 0.86-1.86 | The drag through a spark trench of torn slabs and cracks. |
| 1.58 | A second wall erupts ahead (a real wall in the path is used instead). |
| 1.86 | The target is smashed through it: the wall shatters into chunks, with an impact frame. |
| 2.5 | Held end pose. |

## Batch 1 (built)

### Event Horizon (`Gravity.EventHorizon`, mechanic Horizon)
| Beat | What happens |
|---|---|
| 0.6 s | Wind-up. |
| 1.2 s pull | A black hole opens at the aim (black core, spinning violet disc, torn ground). Enemies within 15 studs are dragged in. Nearby screens get speed lines and a violet vignette. |
| swallow | Up to 3 bodies within 6.5 studs are swallowed: anchored and hidden at the orb, untargetable (`Swallowed` tag, `Core.damage` and `Hit.apply` skip them). A swallowed player sees "SWALLOWED BY THE VOID" with drifting stars on their own screen. |
| exit | The caster recasts within the window to tear a rift where they point (≤60 studs, open ground). Bodies are spat out there, hit and launched 95 studs/s up, and the chase can follow. Without a recast they fall back out where they went in after 3 s (players: 2 s). |

### Ground Drag (removed 2026-12-09; replaced by Wire Reaper, Beast has Apex Pounce back)
1. A 12-stud lunge. The first enemy within 5 studs is pinned face-down (a Hold).
2. A 1.5 s steered drag at 42 studs/s. The body carves a trench (cracks, slabs, rocks) and bowls over every other enemy it passes through.
3. Recast to fling it (launched, chase-able).
4. A wall ahead ends the drag in a wall slam (big hit, stagger, crater).
5. If neither happens, a weaker toss comes at the end.

### Zero Hour (`Time.ZeroHour`, mechanic TimeStop)
- After a 0.8 s wind-up, time stops in an 18-stud dome around the caster for 2.5 s (players: 2 s).
- Frozen bodies are anchored and turn into pale statues.
- Everyone inside sees the world in greyscale.
- Every hit the caster lands meanwhile is marked and held (`Core` time queue, at most 8 per body). When time resumes, all of them land 0.06 s apart, with an impact frame.

## Batch 2 (after the user's verdict on batch 1)
| Showpiece | Replaces | Idea |
|---|---|---|
| Shadow Swallow | `Shadow.UmbralSnare` | A shadow pool sinks enemies. The victim steers which side they surface on; fire bursts the pool. |
| Thunder Rend | `Lightning.Flashstep` | Marks up to 5 enemies, then zig-zags through them 0.08 s apart. Perfect-press on each blink. |
| Repel / Attract | `Force.Cataclysm` | A 20-stud ring. Left click pushes, right click pulls; bodies collide with each other. |
| Tidal Prison | `Water.Undertow` | A water sphere lifts a target. Five hits burst it; recast crushes it. |
| Rift Cuts | `Space.RiftCollapse` | Three drawn seams hang for 1 s, then cut together. Recast fires them early. |
