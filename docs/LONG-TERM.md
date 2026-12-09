# Long-term play: story, endgame, clans, variety

Owner: jackon-jn. Decided with the owner on 2026-12-10. This file is the design; the server/client contracts are in `docs/MVP-SPEC.md` ("Story, variety and clans"). Numbers are starting proposals.

## The arc

1. **Story.** Each world has a personal story chapter. It teaches one or two systems per step and ends at that world's boss dungeon. For now the plot is a short placeholder; the real story replaces the text later without code changes.
2. **Per-world endgame (Ascension).** Beating a world's boss dungeon unlocks that world's Ascension tier 1. Each tier re-runs the same world's instanced content with stronger enemies, more modifiers and better materials. Each world's materials stay unique, so old worlds stay useful after new ones ship. A new world never requires the previous world's Ascension.
3. **Clan endgame (PvE competition).** Clans compete without fighting each other:
   - a weekly clan boss raid scored by damage
   - a PvE territory race (clans earn standing in named regions by clearing content there)
   - a seasonal clan ladder that both feed

   Every playstyle adds to the clan. Clan-vs-clan PvP (small, rating-matched teams on reserved servers) is a later decision. There are no scheduled sieges.

Story gates only the story chapters and each world's first boss clear. Quests, the dungeon, duels and clans are open from the start. When a chapter ends, the player gets a "what next" card with three goals: the next Ascension tier, a clan, and the endless dungeon. That way the story never ends on a cliff.

Ascension applies to instanced content only: dungeon runs, hunt contracts spawned for the player or party, and clan raids. The shared open world stays at its base level, so players of every tier can share a server.

## Open world and dungeon: one loop

The open world is where players **prepare**: shared servers, death costs nothing, hunting, gathering, quests, events, meeting people. The dungeon is where players **risk**: the run bag can be lost, survival needs apply only there (#67), and deeper floors pay more. Each side feeds the other, so neither turns into a side mode:

hunt in the world → drops and sigils → supplies and gear in town → a run with a chosen sigil → deep materials banked → the Forge in town → harder sigils and Ascension.

| # | Bridge | Direction | What the player does | Built in |
|---|---|---|---|---|
| 1 | **Sigils** | world → dungeon | Elites, Tempered variants, events and bounties drop sigils. A sigil used at the entrance starts a run with its listed modifiers and their reward multiplier, and runs without one stay plain. Harder world content drops harder sigils. | Items (slot `Sigil`), Dungeon follow-up, `Variety/Modifiers` |
| 2 | **Deep materials** | dungeon → world | Floors drop materials the open world never drops. The Forge needs them for the top upgrade levels, so every run ends back in town. | data: `Dungeon/Floors`, `Items/Items` |
| 3 | **Breach** | dungeon → world | A world event: dungeon enemies spill out around the cave mouth (outside the safe zone) for a few minutes. Anyone on the server can fight them, and they drop sigils. | World director (#65) |
| 4 | **Rifts** | world → dungeon | A world event opens a temporary entrance somewhere in the wild for about 10 minutes. It leads to a short 3-5 floor run themed on this week's featured family. The slides call these "hidden dungeons". | World director (#65), Dungeon follow-up |
| 5 | **Delve contracts** | world → dungeon | Board contracts such as "reach floor 10 in one run". The story's last step of each chapter also leads into a dungeon. | Quests follow-up, Story |
| 6 | **Supplies** | world → dungeon | Cave survival (hunger, thirst, injuries) needs rations, water and splints, made in town from open-world materials. This gives farming a purpose. | #67 cave survival, Inventory |
| 7 | **Party at the entrance** | world → dungeon | Players who meet in the world enter together from the entrance. | Co-op (#66) |
| 8 | **Shown in town** | dungeon → world | The best floor appears as a title and on a plaza board, and dungeon kills fill the Bestiary and clan points. | Story/Bestiary/Clans, map |

Rules:
- The open world alone is enough for the story and base gear. The dungeon adds the top upgrade levels and the best loot (sidegrades and materials, never a required gate for the story beyond its own boss).
- Leaving a run always returns the player to the entrance they used, so the walk back through the wild is part of the trip.

## Keeping hunting, farming and grinding fresh

Ranked by value for build cost. Each line names where it is built.

| # | Mechanic | What the player sees | Built in |
|---|---|---|---|
| 1 | **Modifiers** | Every hunt contract and dungeon run shows 0-2 modifiers before you accept: warnings make it harder and raise the reward, boons help with no bonus. Each list always offers one plain option. | shared `Variety/Modifiers` table; Quests, Dungeon (#67), World director (#65) |
| 2 | **Weekly featured** | Each week one enemy family, one material and one element are featured, with more drops and a bonus. They are chosen by week number from a table, so every server agrees and no server-to-server sync is needed. | shared `Variety/Weekly`; World director (#65) |
| 3 | **Monster variants** | A rare "Tempered" version of any enemy: a visual tell, harder hits, an extra drop table. More common at higher Ascension tiers. | Enemies hook, roster issue (#68) |
| 4 | **Bestiary** | A journal page fills per enemy: first kill, kill milestones (10/50/200), variants seen. Each page and milestone gives a small reward. Collection is a goal on its own. | `Bestiary` system (new) |
| 5 | **Living world** | Raids, ambushes, a wandering boss, camps that grow if ignored, night or storm enemies; the server rotates them. | World director (#65) |
| 6 | **Bad-luck protection** | A hidden per-player counter makes the best drop of each boss certain after N misses. The server owns it. | Inventory (#53 follow-up) |
| 7 | **Build variety** | 64 affinities and combo reactions already give build choice. Later, gear affixes that change how a combo triggers, not only numbers. | later; touches combat design |
| 8 | **Social goals** | A clan weekly bar that any XP fills; everyone who added to it gets the reward. | `Clans` phase 1 |

## Rules that keep it from turning into a chore

- No required dailies. Rotations are weekly, rewards are capped, and skipping a week costs little.
- No rewards that are lost forever: seasonal rewards are cosmetic and return later or can be earned another way.
- Clan content is optional. A solo player has an equal path to power; clans add cosmetics, social goals and ladder standing.
- Clan score is per active member, with a weekly cap per member, so small clans can place and large or paying clans cannot snowball.
- Nothing sold ever raises clan score or combat power. Clan monetization is cosmetic only and needs both owners' agreement before it is built.
- New tiers add modifiers, sidegrades and materials; level caps rise rarely.

## Build order

1. **Now:**
   - Story chapter 1 with a placeholder plot (new issue).
   - Bestiary (new issue).
   - HUD readability pass (new issue).
   - Clans phase 1 once this file and its contract merge.
   - The world look pass continues in #64.
2. **After the in-flight PRs (#62, #69, #70, the dungeon PR) merge:**
   - modifiers on hunt contracts (Quests follow-up)
   - pity counter (Inventory follow-up)
   - dungeon variety (#67), world director with weekly featured (#65), roster and variants (#68)
   - dungeon and world bridges: sigils, the floor hook, deep materials (new issue), then Breach and Rifts with the world director (#65)
3. **When Mortalis has a boss dungeon:** Ascension tiers for Mortalis.
4. **Then:** clan phase 2: weekly clan boss raid, PvE territory race, seasonal ladder.
5. **Later decisions:** clan PvP skirmishes, clan monetization (cosmetic), gear affixes.
