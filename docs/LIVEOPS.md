# Live operations sheet

How to tune the game while it runs, with no code change and no restart. Built on `ConfigService`; the keys and ranges are in `src/shared/LiveConfig/Keys.luau`, the design in `docs/MVP-SPEC.md` ("LiveConfig").

**Publishing a config changes the live game for every player. It needs the owner's yes, every time.** Claude never publishes one on its own.

## How it behaves

- Nothing is published today, so every key sits at its default (multiplier 1, flags on) and the game plays as written.
- The server reads a value at the moment of use. A change reaches running servers through `UpdateAvailable` (ConfigService sets the delay; not measured here), applies to the next surge, kill or roll, and never rewrites a wave already in progress.
- Every value is clamped to its range below. A typo, a wrong type or a missing key falls back to the default, so a bad publish cannot pay out 1e9.
- One config is shared by the dev places, `Test` and the live game (it belongs to the universe).
- `Enemies.healthMult` and `Enemies.damageMult` exist in the key list but nothing reads them yet. Publishing them does nothing.

## The 8 wired keys

| Key | Default | Safe range | What it does |
|---|---|---|---|
| `GateSurge.enabled` | on | on/off | Off: no new Gate Surge starts (the server checks again after 60 s). A surge already running finishes. |
| `Dungeon.enabled` | on | on/off | Off: nobody can enter a dungeon. A run in progress continues. |
| `GateSurge.intervalMult` | 1 | 0.25 to 4 | Multiplies the wait between surges. 0.5 = twice as often, 2 = half as often. |
| `GateSurge.enemyCountMult` | 1 | 0.5 to 2 | Multiplies enemies per wave (rounded, at least 1). At 2 a wave can pass its normal cap. |
| `GateSurge.rewardMult` | 1 | 0 to 3 | Multiplies the XP and gold a surge pays out. |
| `Rewards.xpMult` | 1 | 0 to 3 | Multiplies all XP the server grants: kills, quests, surges, forge helpers. |
| `Rewards.goldMult` | 1 | 0 to 3 | Multiplies all gold the server grants (kills, quests, surges, dungeon). Spending is not scaled. |
| `Loot.chanceMult` | 1 | 0 to 3 | Multiplies every drop chance. A single chance is capped at 100%. 0 = no drops. |

Things to know before you set one:

- `GateSurge.rewardMult` and `Rewards.xpMult`/`goldMult` stack on surge pay: 2 and 2 give 4x. Change one at a time.
- `Rewards.*` also scales quest and dungeon income, not only kills.
- Forge odds are not a key. They are published odds and change only with code.

## Examples

| Goal | Keys to publish |
|---|---|
| Weekend 2x XP | `Rewards.xpMult` = 2 |
| Double gold and XP event | `Rewards.xpMult` = 2, `Rewards.goldMult` = 2 |
| More surges, harder, better pay | `GateSurge.intervalMult` = 0.5, `GateSurge.enemyCountMult` = 1.5, `GateSurge.rewardMult` = 1.5 |
| Lucky hour | `Loot.chanceMult` = 2 |
| Emergency: a surge or dungeon bug | `GateSurge.enabled` = off, or `Dungeon.enabled` = off |

To end an event, set the key back to its default (or remove it).

## Publishing a config

1. Ask the owner and wait for a yes. Say the key, the new value, and when it should end.
2. Set the value in the experience's Configs page on Creator Hub (the ConfigService editor). Check the page for the exact wording; it can change.
3. Draft values show only in Studio Play. Test there first: `LiveConfig.number("Rewards.xpMult")` on the server should return the new value.
4. Publish. Running servers pick it up through `UpdateAvailable`; the delay is not measured. Watch one server for a few minutes.
5. To roll back, publish the default again.

Not yet verified: the Creator Hub steps above were not run (no config has been published), and non-default values have not been played in Studio.
