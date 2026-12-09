# Mortalis regions (issue #90)

Mortalis grows from 2048 to 4096 studs square (x and z from -2048 to 2048; north is -Z). The heartland (|x|,|z| <= 1024) is unchanged; four regions wrap it. Status: plan approved by lead 2026-12-10; terrain not built yet.

## Road ends (one constant table in the generator)

Each region road starts at the end of the existing road nearest the matching #89 plaza exit. If `map` picks other exits, retune these.

| Exit | Road end (x, z) | Region |
|---|---|---|
| North | Silverrun valley, x about 200 | Peaks (snow mountains, one pass) |
| East | (620, -260) | Desert |
| South | (-20, 760) | Jungle |
| West | (-390, 340) | Coast and sea |

## Regions

| Region | Box | Road and landmarks |
|---|---|---|
| Desert | x 1024..2048, z -1024..1024 | pass (1024,-200), dry canyon (1300,-120), oasis caravan town (1500,100), half-buried statue (1900,-250) |
| Jungle | z 1024..2048, x -1024..1024 | pass (60,1024), (140,1250), settlement (160,1450), temple above the canopy (150,1650) |
| Coast | x -2048..-1024, z -1024..1024 | pass (-1024,220), (-1300,180), harbour village (-1500,120), lighthouse (-1900,-300), 3 islands, shipwreck (-1650,650); the sea fades into haze past x -1750 |
| Peaks | z -2048..-1024 | Greyspine as high snow mountains (about 420 studs), cirque at the end of the Silverrun pass |

Corners: NE badlands, SE savanna, SW mangrove, NW fjord.

## Tags

- `Biome` parts (Biome = Heartland, Desert, Jungle, Coast, Peaks; CanQuery and CanTouch off) all live in one Model with `ModelStreamingMode = Persistent`, so the client always finds them. The client picks the box that holds the player.
- `Waystone` markers: oasis, harbour, jungle settlement.
- `WorldBound` walls move to +-2052.

## Lighting

`Palette.biomes` is a modifier on top of the day cycle (never a replacement). `Palette.blend(base, biome, alpha)` returns the base exactly at alpha 0. The Ambience client fades a biome in or out over 3 s. It sets the client-only player attribute `Biome` to the resolved name, for playtest reads.

## Budgets

- Terrain voxels today about 1.8M; the ring adds an estimated 4-5M. Measure before and after on the server and on one client at the harbour and in the jungle. If too heavy: 8-stud sampling beyond |x| > 1400 and a flat seabed (lead decides).
- Densest jungle view: at most about 700 trees in the 320 stream radius; under 500k triangles and 500 draw calls.
- Hero pieces (temple, lighthouse, half-buried statue, oasis town core, shipwreck) are modelled in Blender 5.3 (`C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`) with the roblox-blender-modelling and blender-artist skills, checked with `art/pipeline/asset_check.py`, and uploaded once (owner approved uploading our own meshes). The PR lists each one: name, MeshId, triangles. Smaller props: about 10 cloned tree and rock variants from script-free packs, or Studio generate_mesh where Blender is not worth it.

## Biome boxes (they tile the whole square; corners join a neighbour)

| Biome | Centre (x, z) | Size (x, z) | Covers |
|---|---|---|---|
| Heartland | (0, 0) | 2048 x 2048 | the original map |
| Desert | (1536, -512) | 1024 x 3072 | east strip, incl. the NE badlands |
| Jungle | (512, 1536) | 3072 x 1024 | south strip, incl. the SE savanna |
| Coast | (-1536, 512) | 1024 x 3072 | west strip, incl. the SW mangrove |
| Peaks | (-512, -1536) | 3072 x 1024 | north strip, incl. the NW fjord |

## Generator

`tools/worldgen/mortalis_regions.luau` (run in Studio like `mortalis_terrain.luau`; `R.chunks()` lists 220 chunks of 256 x 256 studs, `R.build(first, last)` builds some, `R.makeBiomes(parent)` makes the Persistent Biome model). The heartland (|x|,|z| < 768) is never rewritten; the edge hill is cut by the four passes. `tools/worldgen/regions_dryrun.luau` counts voxels headless: `cd tools/worldgen && lune run regions_dryrun [first] [last]`.
