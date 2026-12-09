# Mortalis regions: open-world layout plan (issue #90)

Mortalis grows from 2048 to 4096 studs square (x and z from -2048 to 2048; north is -Z). Status: PHASE A, layout plan for review (2026-12-10); terrain not built yet. Top-down plan image (not in the repo): `C:\dev\references\mortalis-layout-2026-12-10.png`, rendered headless by `tools/worldgen/layout_render.luau`; the numbers on the map are the numbers in the tables below.

We take design principles from open-world games, never their shapes, landmarks or names. Six principles drive the layout:

1. **Landmark pull.** From the Gate Plaza each of the four exits looks at one landmark that stays in sight along the way.
2. **Hide and reveal.** A road climbs a ridge or squeezes through a cut, then opens onto a basin or the landmark. Triangle rule: three things (landmark, ridge, road) so the eye always has a next place.
3. **Density tiers at walking speed.** `Core.BASE_SPEED` is 16 studs/s, so something to see every about 160 studs (10 s), something to do every about 400 studs (25 s), a place worth a trip every about 900 studs (55 s).
4. **Guide with paths, light and landmarks.** Roads bend toward vistas; waystones sit on high points; the lighthouse beam and the Sunspire glow pull at night; no arrows.
5. **Organic biome blends.** Borders wobble 150-250 studs wide instead of ruled lines.
6. **Difficulty rings (PROPOSAL, not decided).** Tougher enemies the further from the plaza; see the rings table.

## Keep exactly as is

Inside the SafeZone plus 20 (centre (-60, 380), radius 260); the DungeonMouth (-130, 33.9, 669.5) and its path; the 3 BanditCamp markers (-600,-170), (-440,330), (-320,-560), radius 50; the temple (150, 1650) and its flat pad (r40 level, slopes out to r95); the plaza (centre (-35, 716), radius 78) and its four exits, which belong to PR #106 (`mortalis_plaza.luau`): Forest 318, Desert 8, Jungle 90, Coast 175 degrees (clockwise from +X, r about 76). The heartland (|x|,|z| <= 760) is never rewritten. Read the live positions from the tags before the blockout.

## Region shapes

| Region | Shape | Pull |
|---|---|---|
| Peaks (N) | One massif around the Crown, the Greyspine falls away from it (up to half its height beyond r 450); one pass (the Silverrun road) climbs to the cirque below it | Crown, summit about y 630 |
| Desert (E) | Dune plateau and dry canyon; the oasis basin hides behind a ridge; the Sunspire needle stands south of it | Sunspire, top about y 180 |
| Jungle (S) | Low green basin, river, canopy; the temple hill is the only high ground | Temple, top about y 112 (ground 54 + building 60, measure the model) |
| Coast (W) | Land, beach, sea; a headland carries the lighthouse, islands and a wreck in the sea | Lighthouse, top about y 140 |
| Corners | NE badlands, SE savanna, SW mangrove, NW fjord: one major POI each (18-21) | none, found by exploring |

The heartland rim (T.rawHeight's straight 120-170 stud wall at |x|,|z| 800..1000) hid every landmark: with it, all four terrain-only sightlines from the plaza were blocked. Outside |x|,|z| 760 it is replaced by a rounded rolling ridge (40-220 studs, wobbling edge, peak about 930, gone by 1160) with a saddle about 300 studs wide on the plaza lines to the Sunspire, the Temple and the Lighthouse (the roads cut passes as before). The Crown is seen over the Greyspine. The plan image still shows the rim as a ring of hills around the basin; the blockout shots decide whether it reads organic enough.

## Landmarks (numbers match the image)

Terrain-only sightline from the plaza eye (paving top 29.8 + 5.2), no haze, from `layout_render`. All four clear. The real test is a raycast in the blockout under the live "Mortalis" Ambience haze.

| N | Landmark | Position (x, z) | Distance from plaza | Elevation angle | Terrain-only |
|---|---|---|---|---|---|
| 1 | Crown (Peaks) | (360, -1800) | 2546 | 13.8 deg | clear |
| 2 | Sunspire (Desert) | (1280, 880) | 1325 | 6.4 deg | clear |
| 3 | Temple (Jungle) | (150, 1650) | 952 | 4.8 deg | clear |
| 4 | Lighthouse (Coast) | (-1800, 640) | 1766 | 3.5 deg | clear |

The lighthouse moved from (-1900, -300) so it stands on the plaza's west line. The three islands and the shipwreck moved off it.

## Roads and reveal points

All main roads start at the end of an existing heartland road (so the heartland is not touched). Bends hide the next view.

| Road | Waypoints (x, z) | Reveal |
|---|---|---|
| East | (620,-260) (1024,-210) (1160,-170) (1290,-90) (1400,-40) (1470,40) oasis (1500,100) | 5: the cut (1160,-170) hides everything, the ridge (1400,-40) opens the oasis basin, the statue road and the Sunspire to the south |
| East spurs | oasis to Sunspire foot (1290,760); oasis to statue (1830,-210) | |
| South | (-20,760) (40,950) (110,1100) (210,1250) (190,1400) settlement (160,1450); spur to the temple (150,1560) | 6: the dog-leg at (210,1250) turns the road away from the temple and the jungle swallows it, the settlement gate shows it again |
| West | (-390,340) (-1024,220) (-1200,260) (-1330,200) harbour (-1500,120) | 7: the bluff at (-1330,200) opens the harbour bay and the sea |
| Coast spur | harbour to lighthouse foot (-1640,600) | |
| North | (320,-690) (260,-1024) (210,-1250) (260,-1450) cirque (260,-1650) | 8: the shoulder at (260,-1450) shows the Crown filling the sky; the cirque lodge is the end |

## Waystones (on high points or at a settlement)

Existing: Havenrest. New: 9 desert ridge (1400,-40), 10 oasis (1500,100), 11 jungle settlement (160,1450), 12 harbour (-1500,120), 13 cirque (260,-1650), 14 lighthouse foot (-1640,600), 15 statue (1830,-210). Seven new; the tag is `Waystone` as before.

## Points of interest (density tiers)

| Tier | Spacing | Count rule | Content |
|---|---|---|---|
| Major (place worth a trip) | about 900 studs | the 4 landmarks, settlement, oasis town, harbour, plus 16 statue (1900,-250), 17 shipwreck (-1650,-100), 18 NE badlands arch (1050,-1500), 19 SE baobab grove (1000,1500), 20 SW stilt village (-1000,1500), 21 NW ice cave (-900,-1500) | hero model, waystone or loot, one story hook |
| Medium (something to do) | about 400 studs (25 s) | 2 or 3 per road, set off the road 60-150 studs so the road shows it | camp, ruin, enemy nest, chest, mining node |
| Minor (something to see) | about 160 studs (10 s) | about 7 per road | cairn, shrine, wreck, lone tree, bone pile, a glint on a ridge |

The corner POIs have no road: a faint game trail shows from the nearest reveal point.

## Difficulty rings (PROPOSAL)

By e = max(|x|,|z|): R1 heartland e < 1000 (tier 1 enemies); R2 e 1000-1500 region starts and passes (tier 2); R3 e 1500-1850 region cores (tier 3); R4 beyond 1850, the four corners, the Crown and lighthouse spurs (tier 4, elites). A ring is a number on the enemy spawns, not a wall: the blends hide the edge. Needs the enemy owner's table before it is built.

## Biome blends

Terrain: region weights use a 4th-power axis falloff with a warp of 120 studs (`weights` in `mortalis_regions.luau`), so the corners mix over about 150-250 studs; heartland to region blends over 1000..1160 (160). The Biome marker boxes below are still rectangles: the Ambience client fades them in 3 s (about 48 studs), too short for a 200-stud blend. Blockout item: lengthen the fade to about 12 s (200 studs at 16 studs/s) or feather the boxes; Ambience is another owner's, so ask first.

## Lighting

`Palette.biomes` is a modifier on top of the day cycle (never a replacement). `Palette.blend(base, biome, alpha)` returns the base exactly at alpha 0. The Ambience client sets the client-only player attribute `Biome` to the resolved name, for playtest reads. The sightline raycast uses the live "Mortalis" AmbienceProfile haze (read in Studio; the palette keys are `atmoDensity` 0.4, `atmoOffset` 0.15-0.22, `atmoHaze` 1.5-2.1).

## Tags

- `Biome` parts (Biome = Heartland, Desert, Jungle, Coast, Peaks; CanQuery and CanTouch off) all live in one Model with `ModelStreamingMode = Persistent`.
- `Waystone` markers: the seven new ones above.
- `WorldBound` walls move to +-2052.

## Far landmarks: LOD and streaming

Per `get_best_practices` ("SLIM distant models", BETA): static landmark buildings (Temple, Lighthouse, statue, Crown spire) are Models of anchored static parts (Models, not Folders) with `LevelOfDetail = SLIM`; anything that changes at runtime (beam light, doors) goes in its own Model added or removed whole. It needs StreamingEnabled and a published place with Team Create on, which only the user can do; if it has no effect in a playtest we say the beta is off instead of faking it. We do not raise `StreamingTargetRadius` and do not write our own LOD swaps. Crown and Sunspire are terrain, so the blockout measures whether terrain beyond the stream radius still draws at 2500 studs and reports it.

## Budgets

- Terrain voxels today about 1.8M in the heartland. The ring (220 chunks, headless `regions_dryrun`): this layout counts 6.66M non-air voxels (headless, 2026-12-10; the old estimate was 4-5M, the Crown massif and the deeper sea add the difference). Measure before and after on the server and on one client at the harbour and in the jungle. If too heavy: 8-stud sampling beyond |x| > 1400 and a flat seabed (lead decides).
- Densest jungle view: at most about 700 trees in the 320 stream radius; under 500k triangles and 500 draw calls.
- Hero pieces are modelled in Blender 5.3 (`C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`) with the roblox-blender-modelling and blender-artist skills, checked with `art/pipeline/asset_check.py`, uploaded once (owner approved uploading our own meshes). The PR lists each one: name, MeshId, triangles. Smaller props: about 10 cloned tree and rock variants from script-free packs, or Studio generate_mesh where Blender is not worth it. Repeated pieces (fences, steps, stones) use ProceduralModel.
- Phones scale down through the engine (owner's rule); the PC look is not capped.

## Biome boxes (they tile the whole square; corners join a neighbour)

| Biome | Centre (x, z) | Size (x, z) | Covers |
|---|---|---|---|
| Heartland | (0, 0) | 2048 x 2048 | the original map |
| Desert | (1536, -512) | 1024 x 3072 | east strip, incl. the NE badlands |
| Jungle | (512, 1536) | 3072 x 1024 | south strip, incl. the SE savanna |
| Coast | (-1536, 512) | 1024 x 3072 | west strip, incl. the SW mangrove |
| Peaks | (-512, -1536) | 3072 x 1024 | north strip, incl. the NW fjord |

## Generator and checks

`tools/worldgen/mortalis_regions.luau` holds `R.ROADS`, `R.LANDMARKS` (Crown and Sunspire hills), `R.VISTAS` and `edgeRim` (the rim and its saddles); run it in Studio like `mortalis_terrain.luau` (`R.chunks()` lists 220 chunks of 256 x 256 studs, `R.build(first, last)`, `R.makeBiomes(parent)`). Headless: `cd tools/worldgen && lune run regions_dryrun [first] [last]` counts voxels; `lune run layout_render <out.png> [pixels]` draws the plan image and prints the terrain-only sightline table.

## Phase B (after review): grey-box blockout in `jackson dev 2`

Macro terrain, roads, landmarks as grey blocks at true size. Evidence: top-down shot, 4 exit views from the plaza, 4 pass-reveal shots, sightline raycast table under the real haze, voxels, client memory and FPS at 2 spots, a fresh reviewer given the shots and the six principles. Nothing goes in `Test` until the blockout is accepted.
