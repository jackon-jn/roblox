# VFX meshes

Built by `art/vfx/meshes.py` (Blender 5.3, headless). Do not edit the FBX files by hand; change the script and run it again:

```sh
/Applications/Blender.app/Contents/MacOS/Blender -b --python art/vfx/meshes.py
```

The script re-imports every FBX and stops with an error if a mesh is over 1500 triangles, is not a closed surface, has UVs outside 0..1 or is not about 1 unit on its largest side. Previews are in `previews/` (`all.png` shows every mesh).

Use them as MeshParts (or SpecialMesh FileMesh) with Neon or ForceField material. Colour, size and transparency come from code. There are no textures and no vertex colours.

## Meshes

Sizes are measured on the re-imported FBX and given in Roblox axes (X, Y up, Z). All meshes have one UV map, U around (or across) and V along the height or length.

| name | triangles | size X, Y, Z | up (Roblox +Y) | forward | intended use |
|---|---|---|---|---|---|
| `shock_ring` | 512 | 1.010, 0.254, 1.010 | the flared edge | none (round) | shockwave wall that grows outward along the ground |
| `shock_ring_tilted` | 192 | 1.000, 0.044, 1.000 | the ring's axis | none (round) | flat halo ring around a mid-air impact; tilt it in code |
| `crescent` | 136 | 0.966, 0.096, 0.371 | the side the tips curl toward | the bulge points to -Z | slash crescent; lies flat, rotate it for vertical or diagonal slashes |
| `twister` | 696 | 0.319, 1.001, 0.305 | the wide end | none (spins round Y) | fire pillar, flame tornado; spin it round Y |
| `spike` | 48 | 0.413, 1.000, 0.358 | the tip | the tip leans to -X | ground eruption, rock or ice spike |
| `cone_blast` | 480 | 0.918, 0.874, 1.012 | none (round) | opens along +Z, apex at the file origin | cone sweep, flame breath burst |
| `dome` | 576 | 1.063, 0.597, 0.978 | the top of the dome | none (round) | impact dome, barrier flash |

## Notes for the code that uses them

- Axes follow `art/demon/build.py`: Roblox (x, y, z) = Blender (-x, z, y). This mapping is the one the Demon body used. It has not been checked in Studio for these files, so check one mesh after the first upload (`cone_blast` is the easy one to see).
- Roblox forward is -Z. `cone_blast` opens along +Z, so turn it 180 degrees round Y to make it open along a part's look direction.
- Every mesh is centred on its bounding box, except `cone_blast`, whose apex is at the file origin (its box centre is at Z = 0.496). A MeshPart's position is its bounding box centre, so the importer may not keep the apex as the pivot. If it does not, place the cone half its length in front of the caster.
- `dome` and `spike` are centred too, so their base is half their height below the part's position.
- One side of a face is drawn in Roblox. The thin shells (`shock_ring`, `twister`, `cone_blast`, `dome`) have a real wall about 0.01 thick, so they are visible from inside and outside. All seven meshes are closed surfaces.
- `twister` (696) and nothing else is over the 600 triangle target; the hard limit is 1500.
- `art/pipeline/asset_check.py --class prop` passes its mesh checks on all seven (no open edges, no loose vertices, UVs inside 0..1, scale applied). Its other rules are for standing props and characters and do not fit effects: 400 triangles, feet on z = 0, height 0.5 to 15 studs.
