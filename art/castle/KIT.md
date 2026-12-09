# Fallen castle kit (offline Blender, not uploaded)

Regenerate: `blender -b --python art/castle/build_kit.py -- art/castle/out` then `... --python art/castle/render_kit.py -- art/castle/out`.
One shared atlas `out/atlas.png` (1024x1024, 4x4 cells, one cell = 16 studs, 16 px per stud on every piece). One material per mesh,
one UV set in 0..1. Units are studs, Z up, pivot at the base centre (z min = 0). Flat shading except CliffRock (smooth).
Dimensions are the full bounding box including rubble, windows and pilasters.

| File | Tris | Size X x Y x Z (studs) | Notes |
|---|---|---|---|
| Keep.glb | 2970 | 57.8 x 51.0 x 109.4 | Body 36x36x60 at the origin; spire (14 wide, top at 109) on the +X+Y corner outside the body, east wall broken away |
| GateHouse.glb | 1782 + 192 | 59.8 x 19.8 x 40.4 | Gate is its own mesh `GateHouse_Gate` (wood leaf, tintable); towers 18x18 flank 22-wide pointed arch; lintel 10 tall |
| TowerIntact.glb | 724 | 22.5 x 22.7 x 52.0 | radius about 10 |
| TowerBroken.glb | 850 | 30.9 x 32.1 x 42.7 | radius 11, low side about 30, high side 42, breach, 7 fallen blocks (ring included in size) |
| WallRun_Intact.glb | 234 | 24 x 8.8 x 18 | |
| WallRun_Broken.glb | 480 | 24 x 12.5 x 18 | rubble included in Y |
| WallRun_Collapsed.glb | 516 | 24 x 13.1 x 8.7 | stump 5-9 high |
| GatePosts.glb | 486 | 33.4 x 13.7 x 25.1 | opening 20 wide; posts 6x6, tall one 22 plus arch stub to 25 |
| RetainWall_Straight.glb | 120 | 16 x 8.5 x 16 | 16 long, 6 deep at base, 16 high; the brief's "14 wide" was read as wall 14.5 + coping |
| CliffRock_A/B/C.glb | 378 / 326 / 344 | 12x11.8x8.1, 18x17.3x10.7, 26x17x16.1 | dark cool atlas region (row 2) |
| HouseIntact.glb | 256 | 13.6 x 12.8 x 16.2 | walls 12x11x9, slate roof |
| HouseRuin.glb | 436 | 12.1 x 11.0 x 8.8 | |

Each piece also has a `.blend`. `out/asset_check.txt` is the asset_check output; no budget class fits castle pieces, so `hero_prop` was used.

## asset_check warnings not cleared
- Textures 1024 px on all 14 (hero_prop allows 512): the single shared atlas is 1024 by design.
- Height over 25 on Keep, GateHouse, TowerIntact, TowerBroken, GatePosts (25.07): architecture, by design.
- Everything else passes: tris, manifold, loose verts, applied transforms, one UV layer, UVs in 0..1, feet on z=0.

## Known defects
- Moss/ivy are in the atlas moss cells and are picked for the lowest cell of walls only, so they appear as a green strip at the base.
- Keep spire interior is plain pale stone, not sooted; only floor beams and a dirt floor are tagged separately.
- The first Keep review angles crop the spire top; see Lineup.png for the full silhouette.
- Windows are dark void panels standing 0.35 studs proud of the wall, not holes.
