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
- At most 12 generated hero meshes (name, MeshId, triangles listed in the PR) plus about 10 cloned tree and rock variants from script-free packs.
