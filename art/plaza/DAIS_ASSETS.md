# Plaza dais meshes and textures (issue #135)

Built by `build_dais.py` (meshes) + `dais_atlas.py` (procedural stone atlas); previews by `render_dais.py`.
Uploaded 2026-12-10 to group 1084631941, all Approved. Regenerate: `blender -b --python art/plaza/build_dais.py -- art/plaza/out`.

| Asset | Type | Id |
|---|---|---|
| DaisTop_Slabs | Model (glb) | 124759442935647 |
| DaisTop_Joints | Model (glb) | 112217625667104 |
| DaisFloor_Slabs | Model (glb) | 90559795390681 |
| DaisFloor_Joints | Model (glb) | 91519609108405 |
| DaisOuter_Slabs | Model (glb) | 115598334750438 |
| DaisOuter_Joints | Model (glb) | 102554618216545 |
| DaisColorMap | Image 1024 | 140357221139708 |
| DaisNormal | Image 1024 | 87402642826232 |
| DaisRoughness | Image 1024 | 112670219649854 |

Origin = plaza centre on the paving top (Test y 29.8). One shared atlas for all meshes: 4x4 cells, rows 0-2 flagstone tops
(variants 8-11 mossy), row 3 cols 0-2 risers, row 3 col 3 joint dirt. Apply as one SurfaceAppearance per MeshPart.

Accepted `asset_check` (hero_prop) exceptions, agreed with lead: 8024 tris total, at most 2300 per mesh (replaces about 270
Parts and the 72 DaisSeams), and 1024 px textures (budget says 512).
