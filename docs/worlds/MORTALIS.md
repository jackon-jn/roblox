# Mortalis (World 1, the Earth world)

Medieval overworld where players start. Later worlds (heaven, hell and others) get their own names and places.
Built 2026-12-07 by `omivie` in `Test`, area `Workspace.Map.Mortalis` (Owner `omivie`).

## Layout (2048 x 2048 studs, X and Z from -1024 to 1024, north = -Z)

| Zone | Where | What |
|---|---|---|
| Havenrest (royal castle town, safe zone) | centre (-60, 380), walls at r = 150 and r = 232 | Castle on a hill (keep, great hall, curtain wall, 4 corner towers, gatehouse). Nobles' quarter inside the inner wall: 12 stone manors with gardens on a ring road. Commoners' ring: thatched huts, market by the east gate, tavern, blacksmith, well. Slum of shacks outside the west gate. |
| Golden fields | open meadows and hills | Tall golden grass (terrain Grass, GrassLength 1), lone oaks, bushes, boulders. |
| Thornwood (forest) | west and north-west | Green oak and pine forest (real tree meshes), 3 bandit camps (palisade, tents, campfire, watchtower, crates, red banner); each camp gate faces the nearest road. |
| Silverrun (river) | from the north mountains to the lake | Gorge in the mountains, 2 wooden bridges where roads cross. |
| Mirrormere (lake) | east (520, 190) | Sandy shore. |
| Greyspine Peaks | north edge | Snow on the tops; pines on the foothills. |
| Edge hills | all edges | Close the map; invisible `WorldBound` walls at +-1028 stop players who climb out. |

Players spawn in the commoners' gate square on the main street, with the castle straight ahead.

## Tags and attributes for gameplay code (find objects by tag, never by path)

| Tag | Instance | Attributes |
|---|---|---|
| `SafeZone` | invisible box over Havenrest (480 x 120 x 480); the zone is round: test distance to the centre | `ZoneName` = "Havenrest", `Radius` (240) |
| `BanditCamp` | invisible 4-stud part at each camp centre | `CampId` (1-3), `Radius` (50) |
| `PlayerSpawn` | the SpawnLocation | |
| `TrainingDummySpawn` (3), `BossDummySpawn` (1) | invisible markers in `Workspace.Map.Mortalis.TrainingGround`, a fenced dirt yard at (15, 31.5, 670) just south of the spawn gate | read by `Enemies` |
| `QuestBoard` | `Slice.QuestBoard.Board`, anchored 8.6 x 5.4 x 0.7 part at (-20, 33.2, 556), in the spawn square | stations: the server checks 12 studs (MVP-SPEC) |
| `Forge` | `Slice.Forge.ForgeBase`, anchored 9 x 4 x 6.4 part at (-99.1, 30, 556.3), west side of the spawn square | same |
| `DungeonEntrance` | `Slice.DungeonMouth.Entrance`, invisible 10 x 8 x 3 part (CanCollide off) in the cave mouth at (-130, 33.9, 669.5) | same; the cave is about 137 studs (roughly 30 s on foot) from the spawn, outside the SafeZone (centre distance about 318, radius 240). Decided by the user on 2026-12-10 (relayed by lead): it stays outside and the zone is not widened, so the walk from town to the cave is a short danger stretch |

`Workspace.Map.Mortalis` has `WorldName` = "Mortalis". `Lighting` has `AmbienceProfile` = "Mortalis" (turns on the client Ambience system).

Markers have CanTouch and CanQuery off: gameplay uses position maths against `Radius`, not Touched or spatial queries. Teleport code must wait for streaming (`Player:RequestStreamAroundAsync`) before moving a player: the terrain is a shell, so a player dropped into an unstreamed area falls through.

## Performance

First build (2026-12-07, part trees): about 12,900 parts; from the spawn 92k triangles, 61 draw calls; QA's worst view (forest, looking north) 420k triangles. Rebuild with real trees (2026-12-07): about 9,000 parts plus 1,475 tree models and 604 leaf bushes, 1.8M terrain voxels (shell 24 studs deep, as Roblox advises against thin terrain). Budget we aim for (from a Roblox staff DevForum post, not an official limit): under 500k triangles and 500 draw calls in view. Real-phone numbers are not measured yet.

Performance pass (2026-12-07, Studio playtest, character inside Thornwood): the first real-tree build drew 1.5-3.0M triangles (1.7M of them tree shadows). Fixes: tree shadows off, forest density cut to 779 trees (half pines, lighter than the oaks) and 372 leaf bushes, StreamingTargetRadius 320 (the haze hides anything further), castle and town-wall models ModelStreamingMode Persistent so the skyline stays. After: densest forest view 442k triangles / 170 draw calls, towards town 357k / 154, towards the mountains 298k / 141. RenderFidelity Performance on the tree meshes made no measurable difference. Real-phone numbers are still not measured.
- Workspace: StreamingEnabled, StreamOutBehavior Opportunistic, StreamingIntegrityMode PauseOutsideLoadedArea, target radius 320, min radius 64.
- Decoration (leaves, bushes, trim, banners) has CanCollide, CanTouch, CanQuery and CastShadow off.

## Lighting and day cycle

In play, the client system `src/client/Systems/Ambience` runs a slow cycle (20 minutes) from golden afternoon to warm dusk and back, computed from server time so every player sees the same sky. Values live in `src/shared/Ambience/Palette.luau` (tuned against the user's reference screenshots). Fireflies appear around the player at dusk (a local particle box parented to the camera).

The edit-time Lighting in `Test` is the golden-afternoon end of the palette, plus ColorShift_Top (255, 196, 128), a Clouds object under Terrain, Sky SunAngularSize 14, DepthOfField removed, LightingStyle Soft. Lighting is shared: tell the other dev before changing it.

Slice pass (2026-12-10, `map`, issue #64): Studio-side Lighting values that Ambience does not set, old to new: ShadowSoftness 0.25 to 0.35; EnvironmentDiffuseScale 0.5 to 0.6; EnvironmentSpecularScale 0.25 to 0.45; ColorShift_Top (255, 196, 128) to (255, 214, 170); Bloom Size 24 to 32; Bloom Threshold 1.2 to 1.0. SunRays Spread stays 0.6. `Technology` could not be read from script, so it was not changed.

## Slice: spawn square and castle front (2026-12-10)

Folder `Workspace.Map.Mortalis.Slice`, built by `tools/worldgen/mortalis_slice.luau` (`M.run()` then `M.cave()`; `cave()` only adds terrain and is not re-runnable): cobble plaza, QuestBoard, Forge (chimney smoke, furnace light), signpost with three boards, castle front (gatehouse plinths, string courses, corbels, arrow slits, pennants, jambs, lintel, banners, 8 braziers up the approach), the cave mouth (Rock/Slate terrain mound at about (-130, 30, 700) with a carved tunnel, `DungeonMouth` frame, violet glow) and `CaveDressing` (slate jambs, lintel, boulders, flagstone path to town). The `CaveDressing` folder was added by hand in Studio, not by the script.
New MaterialVariants in MaterialService (made with Studio generate_material, no upload by hand): LimestoneBrick (Limestone), WeatheredCobble (Cobblestone), SlateRoof (Slate), DarkOakPlank (WoodPlanks). Decoration has CanCollide, CanTouch, CanQuery off; QuestBoard and Forge bases are solid.
`Slice.Breakup` (also in the generator, `M.breakup`), second pass: the first version (plinth, two trim courses, new window holes over the old windows) read as noise and was replaced. Now on the two manors flanking the approach: the old window panes (SmoothPlastic, 4.4 high) get dark warm glass RGB 40,32,26 with Reflectance 0.12 plus shutters (old colour kept in attribute `OrigColor`, to revert); the side faces get the same windows; one cornice course on top. Changed old parts: the SmoothPlastic panes under `Workspace.Map.Mortalis.Town.Nobles.Manor` and the matching pane parts of the second manor (found by `M.breakup`). The big castle curtain wall, round towers and the manor boxes themselves are Limestone/Plastic parts WITHOUT a MaterialVariant, so the four variants show only on Slice parts (not applied to the old geometry yet; owner decision). Signpost boards sit 1 stud in front of the post so the text reads.
Not measured: triangles and draw calls (not readable from script). A 10 s frame-time A/B in Studio Play (Slice present vs `Slice.Parent = nil` on the client) gave 66.7 ms in both, twice: Studio here is capped at about 15 fps (probably the window is not focused), so it says nothing about the slice's cost.

Look pass (2026-12-10, `map`, issue #64). Shared-place changes: `Workspace.SpawnLocation` Orientation Y 0 to 4.9 (faces the keep; old value in attribute `OrigOrientationY`). Slice additions: `RoadLanterns` (4 posts at x -66/-54, z 574 and 600, SpotLights without shadows; the zone line is 8 studs past the south gate, so only 56 studs of road lie inside it), `CaveGlow` (one teal Neon pane and SurfaceLight in the cave mouth, outside the zone), `Threshold` (two pillars at (-75/-45, 622) on the 240 line; "The Wild" on the town side, "Havenrest" on the outside). Plaza loop: `Slice.QuestBoard` moved to (-38, 562) and `Slice.Forge` to (-86, 564), both turned to the plaza centre (the forge sits 4 studs further out than first proposed so the Commons lamp at (-74, 558) does not block its front); original pivots are in attribute `OrigPivot`; tags and attributes unchanged. Walls: LimestoneBrick on the 555 Limestone parts of `Town.Walls` and `Town.Castle` with per-segment value variation of up to 5%; originals in attributes `OrigMaterial`, `OrigVariant`, `OrigColor`; `M.revertWalls()` restores them. No MaterialService override. Silhouette: `Slice.TowerRoofs` (14 stepped dark Slate boxes, no collision, no shadow) on the two south gate towers (4 layers) and the two wall towers at z 529 (3 layers); `M.roofs()`. The generator now places QuestBoard at (-38.8, 562.8) and Forge at (-86.1, 564.5), both facing (-60, 570); the live model pivots are (-38, 562) and (-86, 564). Part count in Map.Mortalis 6349 to 6388, lights 37 to 42, shadow lights 0.

## Gate plaza (2026-12-10, `map`, issue #89)

Folder `Workspace.Map.Mortalis.Plaza`, built by `tools/worldgen/mortalis_plaza.luau`. Centre (-35, 0, 716), radius 78, paving top y 29.8; the old square keeps only its signpost, lanterns and stations. Layout (angles clockwise from +X, north = 270): amphitheatre steps 195-270 and 296-316; four exits Forest 318 (N), Desert 8 (E), Jungle 90 (S), Coast 175 (W); lamp posts around the kerb.
Tags and numbers: `WorldGate` marker part (Radius 36, PlazaRadius 78, Damaged false), 8 `RiftSpawn` markers at r24, 3 `RepairPoint` markers at r52 (angles 60/150/250), 8 `SpawnLocation`s `PlazaSpawn1-8` at r64 (angles 108+8i, facing the gate), second `SafeZone` "Gate Plaza" (Radius 85) next to the Havenrest zone; the cave entrance (-130, 670) stays outside both. The old `Workspace.SpawnLocation` was removed.
Hero meshes (Blender 5.3, `art/plaza/build_plaza.py`, glb uploaded to group 1084631941): `Mortalis_WorldGate` 77273601646737 (rift is the separate mesh `WorldGate_Rift`), `Mortalis_Tavern` 103066234045591, `Mortalis_Stage` 118455770023702. glb import loses colours, so colour and material are set per mesh name in Studio. Gate and Stage carry generate_texture PBR (Quality, keepExistingUv); the Tavern is flat (Quality failed twice, Fast was worse). Models have LevelOfDetail = SLIM (effect not verified) and RenderFidelity Automatic.
Terrain: backup region `ServerStorage.PlazaTerrainBackup_2026-12-10`; inside the plaza cylinder terrain is carved to Air above y 20 with a Rock base below it so no grass or rock shows through the paving.
`Plaza.MarketStalls`: 5 ProceduralModel stalls (Studio generate_procedural_model, ~193 parts each, no collision) at r50, angles 28/44/122/136/335. `Plaza.PlazaDamage`: 5 scorch discs, a toppled cart and a broken stall, all tagged `PlazaDamage`, all Transparency 1 in the file; each part's `ShownTransparency` attribute is the value the client sets when `WorldGate.Damaged` is true. `Slice.GateTowerRoofs` (8 wedge hip faces) replaces the stepped roof boxes on the two south gate towers; the old boxes are in `ServerStorage.TowerRoofsStepped_old`. The wall-tower stepped roofs at z 529 are unchanged. Signpost "Dungeon" boards now read "Gate Plaza" (old text in attribute `OrigText`).
Done by hand or MCP calls, not by `M.run()` (which only builds layout and clears `Plaza`, so never re-run it on the live plaza): terrain carve, hero mesh upload/insert/colours/PBR swaps, MarketStalls, PlazaDamage, GateTowerRoofs, signpost text.
Checks run in Test (Edit): all 8 spawns 64 studs from the gate (Radius 36) with facing dot 1.00; DungeonEntrance 105.8 from the GatePlaza zone centre (radius 85); tags WorldGate 1, RiftSpawn 8, RepairPoint 3, PlazaDamage 184 parts; SmoothPlastic and Grass parts in the new models 0 after fixing 20 (produce crates, moss meshes).
Plaza review fixes (2026-12-10, `map`, #106): `M.run()` now builds the floor rings 0.45 higher (InnerFloor TOP+0.6, band +0.75, inner +0.9, GateDais TOP+1.35 in colour (110,104,96)), the 56-block `InnerKerb` ring at r44.4, and the gate marker and RiftSpawns 0.45 higher. Hand steps mirrored here, not in the script: PlazaDamage parts within 44 studs of the centre raised 0.45; `MarketStalls.Stall3` and `Stall4` rotated about the plaza centre to angles 85 and 140 so no stall roof or post blocks the cone from the spawns to the gate. The 36 `Patch` slabs: a re-run places some on stairs, tavern or yard, so remove those whose ground is not 29-31. Gate v2 mesh (asset 124716151036705): chamfered stones, irregular moss blobs at tier steps, plinth feet and ring-foot corners, about 3200 tris; v1 is in `ServerStorage.WorldGateModel_v1_backup`.
Material pass (2026-12-10, `map`, #89): `M.run()` now makes FightRingBand and GateDais Limestone (128,118,104) and (150,140,124) (were dark slate bands). Hand steps, not in the script: gate v4 mesh (asset 119347881333508; lighter plinth tops, fewer and smaller moss blobs) with regenerated textures on Stone, StoneWorn, StoneDark and Moss, meshes cloned from the inserted model; `Plaza.DaisSeams` (72 thin Slate parts, (62,56,50)) cutting the dais tiers into flagstones; `MaterialService.WeatheredCobble.StudsPerTile` 5 to 3; `Tavern_Plaster` regenerated texture. A MeshPart's `Color` has no effect once `TextureContent` is set, so tint through the texture or the Blender mesh.
Fixed review cameras for the plaza (use exactly these; position -> look-at): spawn view (-35, 36, 774) -> (-35, 40, 716); gate close (-35, 38, 745) -> (-35, 45, 716); gate and tavern (-30, 50, 780) -> (-5, 36, 715).
New MaterialVariants (new only): `Mortalis_WornCobble`, `Mortalis_WeatheredSandstone`, `Mortalis_AgedOak`.

Mood pass (2026-12-10, `map`, #135), hand steps in Test: `MaterialService.WeatheredCobble.StudsPerTile` 3 to 2; the 27 `Plaza.Patch` colours pulled 65% toward `Paving.Color` (150,146,138). Code: `Palette.DUSK` exposure 0.35 to -0.15 and bloom 0.8 to 0.45 (the dusk blowout only happens in Play; Edit never showed it).

Polish pass (2026-12-10, `map`, issue #82; the spawn square it also touched is replaced by the World Gate plaza, #89). Live in Test: 17 Town lamps rebuilt (`M.lamps()`: plinth, taller posts, arms, caged lanterns), RoadLanterns moved to z 600/626, signpost larger with lettering and icons, `MaterialService.WeatheredCobble.StudsPerTile` 10 to 5, `Slice.PlazaDirt` plus 26 `PlazaPatch` parts. Bandit camps rebuilt by `tools/worldgen/mortalis_camps.luau` (re-runnable; clears only `BanditCamps`): rough outline, 7 to 11.5 stud logs with sharpened tops and some lean, a broken stretch with fallen logs, a gate toward the town (two posts, beam, banner, two torches), fire off-centre with seats and bedrolls, tents in one corner, stacked crates and barrels, weapon rack, watchtower; `Markers.BanditCamp1..3` (tag BanditCamp, CampId, Radius) untouched. Dungeon entrance: `M.cavePolish()` (apply after `M.cave()`): doorway 21 x 18 carved, limestone frame with lintel, keystone and teeth, two braziers with PointLights, a 41-patch mud path from the road at (-60, 618), a banner marker; `Entrance` (tag DungeonEntrance) only resized to 20 x 16 x 3, still outside the SafeZone. Counts in Map.Mortalis: parts 6388 to 6992, lights 42 to 49. Tags in Mortalis after the pass: BanditCamp 3, BossDummySpawn 1, DungeonEntrance 1, Forge 1, QuestBoard 1, SafeZone 1, TrainingDummySpawn 3. The console warning for `rbxassetid://203785492` was not found in any asset property of the 17,074 instances scanned in Edit (nor in scripts); it is probably created at runtime.

## Mesh plan: plaza buildings and the castle (2026-12-10, `map`, approved by lead)

Why: materials alone stayed at 5 to 6 out of 10 in blind reviews (flat tops, smeared ring cobble, baked-colour boxes); real meshes are the lever (#89).

Plaza order: (1) market stall, one mesh placed 5 times (5 x 193 parts now); (2) tavern; (3) dais, plinths and ring steps with the ring cobble baked; then re-run the 3-camera A/B (cameras above). Later: inner and outer kerb as curved segments, the 17 lamps, and the gate's baked orange and blue step props. New meshes go in new folders beside the old ones (`StallsV2`, `TavernV2`, `CastleV2`); old parts are hidden only after the A/B and deleted only on lead's OK.

Castle (`Town.Castle`: 202 plain parts, bbox x -132..12, y 45.8..117.8, z 335.9..424.1; about 336 studs due -z of the gate, which the spawns already face): the heartland landmark. Modular Blender kit on one shared trim sheet (1024 colour, 1024 normal, 512 roughness) plus one 512 tiling stone, as SurfaceAppearance on MeshParts: wall segment 12 studs (~350 tris), corner (~250), round tower in 3 heights (~500), conical slate roof (~300), keep with buttresses (~2500, hero), gatehouse arch (~1500), merlon strip, string course, pier, corbel (100 to 200 each), banner (~120). Target 25k to 30k tris for the whole castle on PC; unique geometry only on keep and gatehouse. Built headless like `art/plaza/build_plaza.py`, checked with `art/pipeline/asset_check.py`, uploaded to the group, placed by script from the old part positions into `CastleV2`. Keep visible at 330 studs with the SLIM or streaming option chosen after reading the current Roblox guidance. Review: fixed cameras, shuffled blind A/B against the old castle, tris and draw calls, frame time.

Result of the first mesh try (2026-12-10, `map`): the market stall as one Blender mesh lost the blind shuffled A/B twice against the part-built stall at the same camera (try 1, 904 tris: old 7/10, mesh 3/10; try 2, the old layout rebuilt, 1994 tris, `asset_check hero_prop` clean: old 6/10, mesh 4/10). The reviewers named the same flaws both times: the plank fronts, the rolled awning ends and the goods look fine in the Blender preview and flat in the Studio render, while the parts read as carpentry because of many small seams and the Wood material. The stalls stay as parts; the failed meshes are parked in ServerStorage (`StallsV2`, `StallsV2b`). The stall line is closed. The plaza mesh list above is on hold until the user decides.

Which plaza elements the reviews rated worst, and my read of parts job or mesh job (judgement from the reviews and both A/Bs, not tested):
- Flat tops of the dais, plinths and ring steps, and smeared ring cobble: a mesh job. A part cannot hold a baked cobble pattern or a chamfered top; materials alone stalled at 5 to 6 out of 10. Only try it again with real texture or normal detail, not a bare mesh, because the stall result shows a bare mesh loses to parts.
- Kerbs (inner 56 blocks, outer 160 parts): a parts job. Per-block colour and size variety read well; at most merge into curved segments for performance.
- Gate hero, baked orange and blue step props and reddish blocks: a mesh job, because the props are inside the mesh; the fix is regenerating `WorldGate` without them, not recolouring.
- Tavern plaster and timber: both. The plaster needs a texture (done as a generated texture), the frame and jetty are a mesh job only if the detail survives the Studio render.
- Market stalls, lamps, props, goods: a parts job (confirmed by two A/Bs). Performance is the only argument for meshes (965 parts to 40 MeshParts for the stalls), and it costs looks.

## Rebuild

Generators live in `tools/worldgen/` (not synced by Rojo). Trees come from two free Creator Store packs by Letaij (no scripts, checked 2026-12-07): `Realistic Oak Trees Pack Free` (114023396228594) and `Ponderosa Pine Tree Pack` (130515502281374), inserted into `ServerStorage.MortalisKit` (keep it there). In Studio, through MCP `execute_luau`:
1. Create `ServerStorage.MortalisWorldgen` and `ServerStorage.MortalisProps` (ModuleScripts) with the two files' source.
2. `local T = require(MortalisWorldgen)`; `workspace.Terrain:Clear()`; `T.build(0, 63)`; `T.paint()`.
3. Clear the folders in `Workspace.Map.Mortalis`; `local P = require(MortalisProps)(T)`; `P.town()`; `P.camps()`; `P.bridges()`; `for b = 0, 7 do P.nature(b) end`; `P.markers()`.
4. Delete the two ModuleScripts, save the place.

Layout numbers (town, lake, river, camps, roads) are at the top of `mortalis_terrain.luau`; props read them, so a change there moves both.
