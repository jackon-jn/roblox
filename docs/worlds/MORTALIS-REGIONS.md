# Mortalis regions: open-world layout plan (issue #90)

Mortalis grows from 2048 to 4096 studs square (x and z from -2048 to 2048; north is -Z). Status: PHASE A, revision 2, layout plan for review (2026-12-10); terrain not built yet. Top-down plan image (not in the repo): `C:\dev\references\mortalis-layout-2026-12-10-v3.png`, rendered headless by `tools/worldgen/layout_render.luau`. It is tinted by biome, shows water and sea, every POI tier, and the four exit sightlines (green = clear, red = blocked).

We take design principles from open-world games, never their shapes, landmarks or names. Six principles drive the layout:

1. **Landmark pull.** From the Gate Plaza each of the four exits looks at one landmark that stays in sight along the way.
2. **Hide and reveal.** A road follows a valley, climbs a crest or squeezes through a cut, then opens onto a basin or the landmark. Triangle rule: landmark, occluder, road.
3. **Density tiers at walking speed.** `Core.BASE_SPEED` is 16 studs/s, so something to see every about 160 studs (10 s), something to do every about 400 studs (25 s), a place worth a trip every about 900 studs (55 s).
4. **Guide with paths, light and landmarks.** Roads follow valleys and bend toward vistas; waystones sit on high points; the lighthouse beam and the Sunspire glow pull at night; no arrows.
5. **Organic biome blends.** Region masks come from distance to real landforms; a 140-stud noise warp makes the borders wobble, and the blends are 150-250 studs wide.
6. **Difficulty rings (PROPOSAL, not decided).** Tougher enemies the further from the plaza; see below.

## Keep exactly as is

Inside the SafeZone plus 20 (centre (-60, 380), radius 260); the DungeonMouth (-130, 33.9, 669.5) and its path; the 3 BanditCamp markers (-600,-170), (-440,330), (-320,-560), radius 50; the temple (150, 1650) and its flat pad (r40 level, slopes out to r95); the plaza (centre (-35, 716), radius 78) and its four exits, which belong to PR #106 (`mortalis_plaza.luau`): Forest 318, Desert 8, Jungle 90, Coast 175 degrees. The heartland (|x|,|z| <= 760) is never rewritten. Read the live positions from the tags before the blockout.

## No ring: the borders are landforms

The old square edge hill is subtracted outside the heartland (fading in over 760..860), and so are the old straight noise mountains. Nothing replaces it as a ring. Each border is a different landform, so the edge of the map never reads as a bowl:

| Region | Landforms (all additive, none is a wall) |
|---|---|
| Peaks (N) | The Greyspine: a ridged range along a bent line (-2048,-1250) to (2048,-1350) via the Crown, about 250 high, four named peaks (Crown, Greyfang, Hollowhorn, Stormtooth). Six spurs run south into the foothills; the roads use the valleys between them (the Silverrun valley carries the north road and a stream). NW fjord inlet with the ice cave. |
| Desert (E) | A diagonal escarpment (NNW to SSE, never axis aligned) with a +58 plateau step behind it; dunes and a mesa field on the plateau; five buttes on the green side; the oasis basin hides behind the step; a half-buried statue on a rise. Roads become canyon cuts. |
| Jungle (S) | The river runs from the heartland spring to a southern bay (the jungle's border with the sea); karst limestone towers on a jittered 240 grid, kept out of the temple, settlement and river corridors; wet flats in the south-west (mangrove); savanna kopjes in the south-east. |
| Coast (W) | An irregular shoreline (bays, a headland at the lighthouse), a beach strip, a bluff parallel to the shore about 330 studs inland, rolling downs further in, three islands, the harbour on a flat shelf. Seabed is capped (below). |

Barrier features are multiplied by a **road corridor mask** (35% height on the road, full height 110 studs away), so roads sit in valleys and passes, and by a **vista mask** (85% flattening within 70-200 studs of the four plaza-to-landmark lines) so the four views have saddles. The vista mask fades out within 600 studs of the landmark, so the Crown keeps its full spine; it is now the tallest point of the map (y 754, +430 bump at (396,-1716), the summit the sightline aims at).

## Landmarks (numbers match the image)

Terrain-only sightline from the plaza eye (paving top 29.8 + 5.2), no haze, from `layout_render`. All four clear, so the sightlines survive without a ring. The real test is a raycast in the blockout under the live "Mortalis" Ambience haze.

| N | Landmark | Position (x, z) | Distance from plaza | Elevation angle | Terrain-only |
|---|---|---|---|---|---|
| 1 | Crown (Peaks) | (396, -1716) | 2469 | 16.9 deg | clear |
| 2 | Sunspire (Desert) | (1280, 880) | 1325 | 6.3 deg | clear |
| 3 | Temple (Jungle) | (150, 1650) | 952 | 4.8 deg | clear |
| 4 | Lighthouse (Coast) | (-1800, 640) | 1766 | 3.5 deg | clear |

## Roads and reveal layers

All main roads start at the end of an existing heartland road. Every road gets low rises (crests) beside its valley every 200-270 studs, so the view ahead opens and closes. Each crest is a spur (130-240 studs across, 55-100 along), shifted 50-120 studs to one side of the road, and one third as high when it faces a landmark within 60 degrees, so that landmark can show over it. A reveal layer is one blocked-to-open change of the view 140 studs ahead (eye +5), counted along the road by `layout_render`.

| Road | Waypoints (x, z) | Length | Reveal layers |
|---|---|---|---|
| East | (620,-260) (1024,-210) (1160,-170) (1290,-90) (1400,-40) (1470,40) oasis (1500,100) | 995 | 4 |
| South | (-20,760) (40,950) (110,1100) (210,1250) (190,1400) settlement (160,1450) | 754 | 3 |
| West | (-390,340) (-1024,220) (-1200,260) (-1330,200) harbour (-1500,120) | 1156 | 4 |
| North | (320,-690) (260,-1024) (210,-1250) (260,-1450) cirque (260,-1650) | 976 | 3 |
| East spur (oasis to Sunspire foot) | (1500,100) (1400,420) (1330,640) (1290,760) | 692 | 2 |
| Coast spur (harbour to lighthouse) | (-1500,120) (-1580,350) (-1620,520) (-1640,600) | 500 | 2 |
| Statue spur | (1500,100) (1700,-100) (1830,-210) | 453 | 1 |
| Temple spur | (160,1450) (150,1560) | 110 | 0 |

The four main roads have 3 or more; the short spurs have fewer and say so honestly.

## Waystones

Existing: Havenrest. New (9): desert ridge (1400,-40), oasis (1500,100), settlement (160,1450), harbour (-1500,120), cirque (260,-1650), lighthouse foot (-1640,600), statue (1830,-210), spine foot (-300,-1100), jungle ford (-600,1500).

## Points of interest (density tiers)

`R.pois()` generates them so the doc and the image count the same ones: medium about every 400 studs along a road and 60-150 off it; minor about every 160 and 30-80 off; none inside the keep-out areas or under water. Majors and waystones are fixed (`R.MAJOR`, `R.WAYSTONES`).

| Region | Waystone | Major | Medium | Minor |
|---|---|---|---|---|
| Heartland edge (roads' first stretch) | 0 | 0 | 5 | 11 |
| Desert | 3 | 2 | 3 | 8 |
| Jungle | 2 | 2 | 3 | 6 |
| Coast | 2 | 1 | 3 | 7 |
| Peaks | 2 | 1 | 3 | 6 |

Peaks and Jungle were thin (the jungle road is only 754 long), so they have off-road extras (`R.EXTRA_POIS`: 2 medium and 4 minor in Peaks, 3 medium and 3 minor in Jungle, minus any that land on water or in a keep-out) and one more waystone each. Both now match Coast's density. The corner POIs have no road: a faint game trail shows from the nearest reveal point.

## Difficulty rings (PROPOSAL)

By straight distance d from the plaza (-35,716), `R.ring(x,z)`: R1 d < 700 (tier 1 enemies); R2 d 700-1300 (tier 2); R3 d 1300-1900 (tier 3); R4 beyond 1900 (tier 4, elites). It applies outside the heartland; the heartland keeps its own tiers. So the Temple (952 away) and the settlement (760) are R2, the Sunspire (1325) and the Lighthouse (1766) are R3, and the Crown (2469) is R4. This replaces the first version, which measured e = max(|x|,|z|) from the map centre and put the nearest landmark, the Temple, in tier 3. A ring is a number on the enemy spawns, not a wall. Needs the enemy owner's table before it is built.

## Biome blends and lighting

Terrain regions use masks from signed distance to the landforms (escarpment, shoreline, spine, jungle line), warped by 140 studs of noise, with 150-250 stud blends. The Biome marker boxes below are rectangles: the Ambience client now fades the old biome out and the new one in over `BIOME_FADE_SECONDS = 6` each way (about 12 s, about 190 studs at 16 studs/s; was 3), set in `src/client/Systems/Ambience/init.luau` in its own commit.

`Palette.biomes` is a modifier on top of the day cycle (never a replacement). `Palette.blend(base, biome, alpha)` returns the base exactly at alpha 0. The Ambience client sets the client-only player attribute `Biome` to the resolved name. The sightline raycast uses the live "Mortalis" AmbienceProfile haze (`atmoDensity` 0.4, `atmoOffset` 0.15-0.22, `atmoHaze` 1.5-2.1).

## Tags

- `Biome` parts (Biome = Heartland, Desert, Jungle, Coast, Peaks; CanQuery and CanTouch off) all live in one Model with `ModelStreamingMode = Persistent`.
- `Waystone` markers: the nine new ones above.
- `WorldBound` walls move to +-2052.

## Far landmarks: LOD and streaming

Per `get_best_practices` ("SLIM distant models", BETA): static landmark buildings (Temple, Lighthouse, statue) are Models of anchored static parts (Models, not Folders) with `LevelOfDetail = SLIM`; anything that changes at runtime (beam light, doors) goes in its own Model added or removed whole. It needs StreamingEnabled and a published place with Team Create on, which only the user can do; if it has no effect in a playtest we say the beta is off instead of faking it. We do not raise `StreamingTargetRadius` and do not write our own LOD swaps. Crown and Sunspire are terrain, so the blockout measures whether terrain beyond the stream radius still draws at 2500 studs and reports it.

## Budgets

Terrain voxels (non-air, 4-stud voxels, headless `regions_dryrun`, 220 chunks, 2026-12-10), by skin thickness under the surface (air below), seabed capped at 32 studs under the water level:

| Skin | Voxels |
|---|---|
| 16 | 5.43M (after the Phase B fixes; 5.48M before) |
| 24 | 7.28M |
| 32 | 9.08M |

The 32-stud skin asked for and the 5M target cannot both hold: 4-stud voxels need at least 8 per column for 32 studs. The chosen skin is 16 (5.43M, accepted by lead; no 8-stud sampling now, revisit only if the Studio measurements are clearly over budget). The heartland keeps its own 24 skin. Heartland today about 1.8M. Measure on the server and on one client at the harbour and in the jungle.

- Densest jungle view: at most about 700 trees in the 320 stream radius; under 500k triangles and 500 draw calls.
- Hero pieces are modelled in Blender 5.3 with the roblox-blender-modelling and blender-artist skills, checked with `art/pipeline/asset_check.py`, uploaded once. The PR lists each one: name, MeshId, triangles. Repeated pieces (fences, steps, stones) use ProceduralModel.
- Phones scale down through the engine (owner's rule); the PC look is not capped.

## Biome boxes (they tile the whole square; corners join a neighbour)

A Part is at most 2048 studs on a side, so `R.makeBiomes` builds each 3072-long box as two halves (`Desert1`, `Desert2`, ...) with the same `Biome` attribute.

| Biome | Centre (x, z) | Size (x, z) | Covers |
|---|---|---|---|
| Heartland | (0, 0) | 2048 x 2048 | the original map |
| Desert | (1536, -512) | 1024 x 3072 | east strip, incl. the NE badlands |
| Jungle | (512, 1536) | 3072 x 1024 | south strip, incl. the SE savanna |
| Coast | (-1536, 512) | 1024 x 3072 | west strip, incl. the SW mangrove |
| Peaks | (-512, -1536) | 3072 x 1024 | north strip, incl. the NW fjord |

## Generator and checks

`tools/worldgen/mortalis_regions.luau` holds the landform data, roads, crests, `R.height`, `R.pois` and the chunk builder; run it in Studio like `mortalis_terrain.luau` (`R.chunks()` lists 220 chunks of 256 x 256 studs, `R.build(first, last)`, `R.makeBiomes(parent)`). Headless, from `tools/worldgen`: `lune run regions_dryrun [first] [last] [shell]` counts voxels; `lune run layout_render <out.png> [pixels]` draws the plan image and prints the sightline table, reveal layers per road and POIs per region.

## Known issues in this revision

Fixed in Phase B (2026-12-10):

- Crown now the tallest (754, spine peaks at most about 620). The vista saddle fades near the landmark.
- The -255 low point was at (180,-908): the old Silverrun carve already lowered the height there and the removal of the old edge hill and mountains subtracted on top of it. The height is now floored at the original carve (at most 20), so the lowest point is -12 (southern bay seabed, cap -14). Nothing walkable is below the seabed cap.
- Straight lines in the plan image: the NW fjord was a straight capsule (now a five-point zigzag with noise on the banks); the west shoreline had long straight segments (second tighter warp); the rolling downs and the Coast tint mask started on a hard line at x = -900 (now faded in over 200 studs; the mask starts at -600). Still straight on purpose or not mine: the north river (the old Silverrun carve in the heartland-side code, never rewritten) and the short ridges in the heartland (old heartland terrain, not touched); the faint hairline on the desert edge is probably the escarpment's plateau-step contour (not confirmed).

Open: the Phase B measurements (terrain memory, frame time) below.

## Phase B (after review): grey-box blockout in `jackson dev 2`

Macro terrain, roads, landmarks as grey blocks at true size. Evidence: top-down shot, 4 exit views from the plaza, 4 pass-reveal shots, sightline raycast table under the real haze, voxels, client memory and FPS at 2 spots, a fresh reviewer given the shots and the six principles. The blockout went into `Test` on 2026-12-10 (terrain only, 220 chunks, 5,425,582 voxels; backup of the old terrain in ServerStorage.MapBackup until the map is accepted). `R.buildChunk` clears the whole column (y -64..448) before writing, because older ring terrain left floating slabs under the new skin (shot: art/mortalis/regions_test_shots). Seam steps over 8 studs at the heartland edge: W 6.8, E 1.3, N 14.3, S 9.1.

### Measured so far (jackson dev 2, Edit mode, 2026-12-10)

- Built: 36 heartland chunks (old builder) plus 220 region chunks; the region voxels written were 5,430,818, equal to the dry run. Studio total memory read 1714 MB (whole editor; the terrain share is not exposed to a script).
- Plaza (eye y 38) to landmark rays in the editor, grey blocks excluded: Temple and Lighthouse clear; Crown and Sunspire end on their own slopes (6 and 35 studs short of the aim point), so the saddles are open.
- Plaza shots toward the Crown show the Greyspine as haze silhouettes behind a heartland ridge.
- Read from the heights: Shipwreck (-1650,-100) stands in 20 studs of shallows, SW mangrove village (-1000,1500) h 17.5 (at the waterline, fine for stilts), and the NE badlands arch was 367 studs up the Hollowhorn flank, so it moved to (1150,-1100).
- Moved after reading: Shipwreck to (-1610,-100), h about 24, dry beach edge (reachable on foot); the Oasis town block to the pond rim (1560,100), h 27.8 (it sat on the pond floor, h 12).
- Play client (same place, Play mode): every sample, including a sky-only control with the camera pointed straight up, reads exactly 15.0 fps (worst frame 70-81 ms). The cap is the environment, not the terrain, so frame time is NOT measured. Client memory read 2172 MB at the plaza and 2116 MB at the far east road (whole Studio process, includes the editor).
- Console in Play: no worldgen errors; only place-level lines from other systems (DataStore Studio access, missing CharacterKit, one ContentId asset-type warning).
- Shots taken at ground level (eye 34-41) show the grass `Decoration` hiding the far view in the Desert and South shots; the Forest exit shows the Crown/Greyspine haze silhouettes and a mesa, the West and East crests read as clean skyline breaks. These are screenshots only; no reviewer verdict yet.
- Fresh reviewer (Opus, doc plus 5 shots only, 2026-12-10): landmark pull WEAK (Crown 38 deg off the Forest exit and no taller than nearby spine peaks; Lighthouse lost in sun glare); hide and reveal WEAK (crests are full-width smooth banks, no landmark tip above them, no past-crest frame); density WEAK off the roads, POIs not placed in the blockout so not judgeable; guiding paths FAIL on shots (roads are only a height mask, waystones mostly low); blends WEAK (Ambience triggers on straight lines at 1024); difficulty rings FAIL as written (`max(|x|,|z|)` is from map centre, not the plaza, so the Temple, the nearest landmark, is tier 3). Top fixes: cut saddles on crest-to-landmark lines and vary crest shape; measure rings from the plaza; paint roads and place POI blocks, reshoot with grass off.
- Doc errors found by the reviewer to fix: "seven new" waystones vs nine listed; warp size 140 vs blend width 150-250 mixed up.
- Not measured yet: frame time on a real client (needs a non-throttled machine), past-crest reveal shots, night shots.

### Fix round 1 (2026-12-10)

Changed after the first review: crests reshaped (see Roads); `R.ring` measures the rings from the plaza; region roads have a cobblestone core (4 studs) with dirt shoulders in the terrain paint; grey marker blocks stand at every generated POI (39 minor orange-yellow 5-stud, 17 medium 10-stud, 6 major 40-stud tall, 9 waystones 14-stud cyan); the waystone count and the warp/blend wording are fixed. Rebuilt in jackson dev 2: 5,425,582 voxels. A raycast from 110 studs before each landmark-facing crest (eye +5) to its landmark (aim 30 studs over its ground): 12 of 18 clear, 6 blocked (crests 3 and 4 on the Crown's own slopes, 13 and 14 toward the Lighthouse, 15 and 17 toward the Temple from the east spur, where other landforms stand in the line).
Reshot with `Terrain.Decoration` off: 4 exits and 4 road crests (North, East, South, West) from the same cameras as before. Biome blends at the 1024 lines are not changed (follow-up).

Seam cap (2026-12-10): `R.height` limits how far the terrain may rise above the heartland edge height outside |768| (5/8 stud per stud over 60 studs, released over the next 120), so the old edge hill no longer adds a second climb. Rebuilt in Test: chunks 69, 85, 95, 105, 115, 125, 135, 145, 146. Largest 8-stud step in the 768..800 band, read by ray in Test: E 7.5, W 8.2, S 3.9, N 13.8. The N figure is a natural valley drop at x 112..128 (z -784..-816), not the edge hill; the heartland edge itself is untouched.

Edge blend (2026-12-10): the built heartland edge never matches `T.height` at |768| (S road: ground 21 at z 764, 28 expected), which left 7-10 stud walls at the crossing. `tools/worldgen/edge_heights.luau` holds the built edge height every 4 studs on all four sides (read by Terrain-only ray in Test); `R.height` blends from it to its own height over the first 40 studs outside |768| (smoothstep), before the seam cap. Rebuilt the 28 chunks that touch the heartland square. Step over 768 to 776 (every 8 studs along each edge, by ray): max N 4.4 (4 points over 4), S 2.6, W 1.9, E 2.8. The remaining steps over 760 to 768 are inside the heartland and untouched: N is the heartland's own Greyspine foot (up to 16), S 7.4 at x -96, W 5.9, E 6.0. Walked on foot (Play, Server) from z 730 to z 798 at x 0 and x -20: reached, state Running, largest height change 2.1 in 0.25 s. After a heartland terrain change, re-sample `edge_heights.luau`.

Inner band (2026-12-10): on edge segments whose 744..776 step was above 6 per 8, the last cells inside the heartland edge (r 744..768) were smoothed toward a line to the r=776 height (`tools/worldgen/inner_band.luau`, run in Studio, tapered 16 studs along the edge). Result per 8 studs over 752..776: E and W 6.0 or less, S 7.4 at one point (x=-96, beside the Plaza, skipped), N outside 768..776 4.3 but inside still 10 to 13: the Greyspine foot is a real slope of 30+ studs that a 24-stud band cannot absorb. Smoothing it needs a wider band into the heartland.

Known items after the Opus review of #176 (2026-12-10):
- The inner-band pass is an exception to "the heartland is never rewritten and untouched" above: it rewrote r 744..768 on N (many segments) and E (s=-760). `R.build` cannot restore those cells (only `ServerStorage.MapBackup` can), so `edge_heights.luau` was re-sampled after it (2026-12-10, `IgnoreWater = true`, whole table). The 27 edge chunks other than 132 were built from the earlier table and have not been rebuilt.
- Studio setup: put `edge_heights.luau` into `ServerStorage.MortalisEdge` (a ModuleScript) next to the other temporary generator modules, or `require(MortalisRegions)` errors.
- Done in Test (2026-12-10): the N table around x 164..204 held the Silverrun surface (18.0) instead of its bed, which dammed the stream. Re-sampled with `IgnoreWater = true` (bed 12.5..13.8, banks 21.5 / 20.6) and rebuilt N chunk 132 (x 0..256): water voxels in x 160..212, z -800..-760 went 144 to 185; bed steps per 8 studs along z -744..-808 are at most 1.0 in the channel (x 176..192) and 3.4 / 4.1 on the banks (x 164 / 204). The whole table was then re-sampled (all four sides). A headless `R.height` from it differs from Test by 1.2 to 2.3 studs at 9 of 10 random points just outside |768| (Test higher), 0.1 at the tenth. This is the voxel surface against `R.height` (accepted, step sizes unaffected). A rebuild from a table sampled off Test raises that chunk by about 1.9 studs, so subtract the offset before reusing the table.
- Open, needs Test: (2) Terrain boulders show up as spikes in the table (N x -668/-664 and -648/-644); a 3-tap median on the table would remove them. (3) A 1.8-stud crease on the NW corner diagonal where the N and W samples differ. (4) The N inside band (744..768) is still 10 to 13 per 8; widening it into the heartland is a later decision.
- The edge blend limits height above the edge, not slope: the smoothstep leaves some outward 8-stud steps of 8.0 to 8.9 on N and W.
