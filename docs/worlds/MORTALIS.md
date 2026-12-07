# Mortalis (World 1, the Earth world)

Medieval overworld where players start. Later worlds (heaven, hell and others) get their own names and places.
Built 2026-12-07 by `omivie` in `Test`, area `Workspace.Map.Mortalis` (Owner `omivie`).

## Layout (2048 x 2048 studs, X and Z from -1024 to 1024, north = -Z)

| Zone | Where | What |
|---|---|---|
| Havenrest (royal castle town, safe zone) | centre (-60, 380), walls at r = 150 and r = 232 | Castle on a hill (keep, great hall, curtain wall, 4 corner towers, gatehouse). Nobles' quarter inside the inner wall: 12 stone manors with gardens on a ring road. Commoners' ring: thatched huts, market by the east gate, tavern, blacksmith, well. Slum of shacks outside the west gate. |
| Thornwood (forest) | west and north-west | Dense oak and pine forest, 3 bandit camps (palisade, tents, campfire, watchtower, crates, red banner). |
| Silverrun (river) | from the north mountains to the lake | Gorge in the mountains, 2 wooden bridges where roads cross. |
| Mirrormere (lake) | east (520, 190) | Sandy shore. |
| Greyspine Peaks | north edge | Snow on the tops; pines on the foothills. |
| Edge hills | all edges | Close the map; invisible `WorldBound` walls at +-1028 stop players who climb out. |

Players spawn in the commoners' gate square on the main street, with the castle straight ahead.

## Tags and attributes for gameplay code (find objects by tag, never by path)

| Tag | Instance | Attributes |
|---|---|---|
| `SafeZone` | invisible box over Havenrest (480 x 120 x 480) | `ZoneName` = "Havenrest" |
| `BanditCamp` | invisible 4-stud part at each camp centre | `CampId` (1-3), `Radius` (50) |
| `PlayerSpawn` | the SpawnLocation | |

`Workspace.Map.Mortalis` has `WorldName` = "Mortalis".

## Performance (measured 2026-12-07, Studio playtest, from the spawn)

- About 12,900 parts (all plain Parts, no uploaded meshes), 21 PointLights (shadows off), 867k terrain voxels, hollow terrain (thin shell under the surface).
- In view from spawn: 92k triangles, 61 draw calls (phone budget: 500k and 500).
- Workspace: StreamingEnabled, StreamOutBehavior Opportunistic, StreamingIntegrityMode PauseOutsideLoadedArea, target radius 1024.
- Decoration (leaves, bushes, trim, banners) has CanCollide, CanTouch, CanQuery and CastShadow off.

## Lighting (set by hand in `Test`; shared, tell the other dev before changing)

ClockTime 15.2, Brightness 2.6, Ambient (90, 96, 112), OutdoorAmbient (140, 140, 150), Atmosphere density 0.24 / offset 0.12 / haze 1.2, Bloom 0.35, SunRays 0.06, ColorCorrection saturation 0.15 / contrast 0.08. DepthOfField removed (cost on phones). LightingStyle Soft.

## Rebuild

Generators live in `tools/worldgen/` (not synced by Rojo). In Studio, through MCP `execute_luau`:
1. Create `ServerStorage.MortalisWorldgen` and `ServerStorage.MortalisProps` (ModuleScripts) with the two files' source.
2. `local T = require(MortalisWorldgen)`; `workspace.Terrain:Clear()`; `T.build(0, 63)`; `T.paint()`.
3. Clear the folders in `Workspace.Map.Mortalis`; `local P = require(MortalisProps)(T)`; `P.town()`; `P.camps()`; `P.bridges()`; `for b = 0, 7 do P.nature(b) end`; `P.markers()`.
4. Delete the two ModuleScripts, save the place.

Layout numbers (town, lake, river, camps, roads) are at the top of `mortalis_terrain.luau`; props read them, so a change there moves both.
