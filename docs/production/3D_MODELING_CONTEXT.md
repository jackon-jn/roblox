# 3D modeling context (read before making any 3D asset)

Date 2026-11-24. **Every agent reads this before generating, editing or exporting a 3D asset** (`CLAUDE.md` says so). It plays the role of the reference video's `CONTEXTO.md`: the model only does good work when it knows Roblox's limits, our budgets and our look before it starts.

Where else things live (this doc does not repeat them): the look in `ART_BIBLE.md`; the 13 pipeline steps, folders, naming and the upload packet in `BLENDER_ASSET_PIPELINE.md`; the skeleton and clips in `CHARACTER_ANIMATION_SPEC.md` and `art/pipeline/skeleton.py`; budgets as numbers in `art/pipeline/budgets.py` (`python3 art/pipeline/budgets.py` prints them).

Art direction (owner, 2026-11-24): **B, "Painted premium"**. Toy proportions and the approved faces stay. Every model gets a hand-painted colour map with baked shading. Fighters get no PBR. The boss, creatures and props may use PBR (SurfaceAppearance).

## 1. Roblox import facts (checked 2026-11-24 on create.roblox.com)

| Fact | Value | URL |
|---|---|---|
| 3D Importer formats | `.fbx`, `.gltf` (and `.glb`), `.obj`. Only FBX and glTF carry multiple meshes, hierarchies, PBR textures, rigs, animation, vertex colours | https://create.roblox.com/docs/studio/importer |
| Importer rig options | Rig Type R15 / Custom / No Rig; Scale Unit default Studs; "Keep Zero Influence Bones" off by default (drops unweighted bones) | same |
| Mesh triangles | max 20,000 triangles per mesh | https://create.roblox.com/docs/art/modeling/specifications |
| Skinning | at most 4 bone influences per vertex; root bone unweighted and at 0,0,0; bones frozen (scale 1, rotation 0); only one animation track per FBX export | same |
| Bone count limit | none stated in the docs for custom rigs (a DevForum remark only, UNVERIFIED) | same |
| Blender FBX export | Path Mode Copy, Embed Textures, Apply Scalings = FBX Unit Scale, Add Leaf Bones off, Bake Animation off unless carrying animation | https://create.roblox.com/docs/art/modeling/export-requirements |
| Texture size | general textures up to 4096 x 4096; the guide gives 256 for a 5-stud object, 512 for 10, 1024 for 20. Formats PNG, JPG, TGA, BMP. Albedo RGB 24-bit; normal RGB, OpenGL tangent space only; roughness, metalness and emissive mask single-channel 8-bit greyscale | https://create.roblox.com/docs/art/modeling/texture-specifications |
| SurfaceAppearance | maps: ColorMap, NormalMap, RoughnessMap, MetalnessMap, emissive mask. Alpha modes Opaque (beta), Overlay (default), Transparency, TintMask. One ColorMap can be reused with different `Color` tints. Properties generally cannot be changed by script at runtime | https://create.roblox.com/docs/art/modeling/surface-appearance |
| Animation editor | default 30 fps; to publish: right-click a keyframe, publish to Roblox, choose the group as Creator if the game is group-owned. The page says nothing on FBX import or markers | https://create.roblox.com/docs/animation/editor |
| FBX animation import (Studio) | Animation Clip Editor, with Rig Scale and Rest Pose Source settings added 2026-08-04 (DevForum announcement, read 2026-11-23 in BLENDER-ROBLOX-PIPELINE) | https://devforum.roblox.com/t/animation-import-improvements/4775593 |
| Open Cloud upload | Model: `.fbx .gltf .glb .rbxm .rbxmx` (imports MeshParts, uploaded as a package). Animation: `.rbxm .rbxmx`; files edited outside Studio might not upload. Audio: `.mp3 .ogg .wav .flac`, up to 7 minutes; 100 uploads per month if ID-verified, 10 if not. Image: `.png .jpeg .bmp .tga`, under 8000 x 8000. 20 MB per call, one asset per call. Only FBX content can be updated; images, audio and meshes cannot. The response carries `moderationResult`. The API key needs asset write permission; group assets need group permission | https://create.roblox.com/docs/cloud/guides/usage-assets |

Not found in the docs today: a bone-count cap, a per-mesh material-count limit, a power-of-two requirement, mobile memory budgets. All are UNVERIFIED; the phone test decides.

**Importing into Studio creates Roblox assets.** Treat a Studio import test exactly like an upload: it needs the owner's per-asset approval and a packet (`BLENDER_ASSET_PIPELINE.md` section 6). Until then, review happens on Blender renders.

## 2. Scale, axes, proportions

- 1 Blender unit = 1 stud. Feet on z = 0. The model faces -Y. Object scale and rotation are applied before export.
- Target heights live in `budgets.py` (fighter about 5 to 7.5 studs including ears; critter 2 to 4.5; elite, Old Grumpy, 9 to 12; boss, Rootcrown, 18 to 22). Tier is read by size first (`ART_BIBLE.md` section 4).
- Fighters share the fox v2c ratios: a large head (about 1/3 of the height without ears), a short torso, a big tail, chunky paws. Every new fighter is checked side by side with the fox in one render.
- Silhouette test: each asset must be recognisable in solid black at 64 px tall (`preview.py --silhouette --lineup`).

## 3. Topology

- Build organic forms as **one continuous skin** where the surface is continuous: union the blockout, voxel-remesh it, then decimate or retopo. Separate primitives with ball joints read as a mannequin in a suit (the fox v2c's main weakness).
- Separate meshes only for parts that move on their own or need a different material (eyes, claws, accessories). See the motion-group rule in the `roblox-blender-modelling` skill.
- Put edge loops where the mesh bends: 3 loops at the elbows, knees, wrists and tail joints. Keep large flat areas sparse; spend triangles on the silhouette (ears, tail outline, snout).
- Triangles only at export. No non-manifold edges, no loose vertices, no hidden interior faces. `asset_check.py` reports all three.

## 4. UV mapping

- One UV set, inside 0..1, no overlap except deliberately mirrored halves (record which).
- Texel density: equal over the body, with priority regions. On fighters, the **forearms and paws get 1.5x density**, because in first person they are what the player looks at all match; the face is second.
- Seams go on hidden lines (inside the arms and legs, under the tail, at the back of the head).
- Islands get at least 4 px of padding at 512 px (8 at 1024), plus dilation in the painted map.
- Check with the skill's `uv_metrics.py` for density and stretch, and look at a checker render; the numbers do not prove overlap or seam quality.

## 5. Materials and textures

| Asset class | Surface | Maps | Size |
|---|---|---|---|
| Fighter | A MeshPart `TextureID` with a painted colour map: fur strokes following the form, baked soft AO, a cream belly blend, darker back stripe, a 2-tone rim baked in. No PBR | Colour only | 512 |
| Critter | The same painted look | Colour only | 256 |
| Elite (Old Grumpy) | Painted body; SurfaceAppearance only on the stone slab and moss if approved | Colour, plus Normal and Roughness on the slab | 512 |
| Boss (Rootcrown) | SurfaceAppearance PBR, toned so it matches the painted look: bigger shapes, less micro-noise | Colour, Normal, Roughness, emissive mask for veins and runes | 1024 |
| Prop | Roblox built-in Materials on parts or MeshParts; no custom map | none | none |
| Hero prop | SurfaceAppearance PBR | as needed | 512 |

- Palette: only colours from `ART_BIBLE.md` section 3. Material presets (stone, mossy stone, dark bark, ornate gold, violet crystal, blossom) come from `art/pipeline/materials.py`.
- Glow is an emissive mask or a separate Neon part, never a whole bright body. Danger red is never on a body.
- Fighter colour maps must still read in greyscale (value contrast between fur, cream and dark parts).

## 6. Rigging and animation

- Fighters use the shared 26-bone skeleton (`skeleton.py`); don't add or rename bones, or the 18 fox clips and 15 dog clips break.
- Under direction B, weights become **smooth: up to 4 influences**, blended over the joint loops (wrists, elbows, knees, ankles, tail base and each tail bone, neck). Accessories that don't bend stay rigid (one bone).
- The root bone is unweighted at the origin; bones are frozen.
- Clip timing comes from data through `timing.py`; never type a duration into a clip.
- VFX attachment points are **not** bones. They are a data table (name, bone, offset) that the client turns into Attachments at runtime. Whether the importer keeps Blender empties as Attachments is UNVERIFIED, so we don't rely on it.
- Creatures: see `CHARACTER_ANIMATION_SPEC.md` section 5.

## 7. Collision

- Visual meshes never decide hits. Combat uses server hitboxes (`Combat.luau`); a mesh change must not change gameplay.
- Character and creature meshes: `CanCollide`, `CanQuery` and `CanTouch` off, `CollisionFidelity = Box` (cheapest), Massless. The existing root part keeps the physics.
- Map props: replacing a part keeps its size and its collision box. Use `Hull` for closed props, `Box` for blocks; use `PreciseConvexDecomposition` only where a real opening matters, and check it in Studio. No collision-only meshes.
- Map collision, routes and objective geometry don't change without the owner's approval.

## 8. Level of detail

- Roblox builds mesh LODs automatically (`MeshPart.RenderFidelity = Automatic`); we don't author LOD meshes. Use `Performance` on far background props.
- Our job is the silhouette at distance: no thin details under 0.2 studs on anything seen beyond 30 studs.
- Repeated props share one MeshId (upload once, then clone).

## 9. Import and export

- FBX for anything rigged; glTF/GLB is fine for static props. Settings are in section 1.
- One animation per FBX; the clips go through `make_kfs.py` after the rig is in Studio.
- Every export is reopened in a fresh Blender run and checked again (`asset_check.py`) before an approval packet is written.
- Hashes of the FBX and textures go in the packet. **Uploads are final**: meshes and images cannot be updated, so a bad upload means a new ID and a code change.

## 10. Performance

- Up to 6 fighters, a boss, an elite and about 12 critters on screen. The proposed worst case is about 60k fighter triangles plus 30k boss plus 6k elite plus 36k critters, roughly 130k skinned triangles, which is UNVERIFIED on a phone.
- Texture memory: a 512 px map costs about 1.3 MB with mips, and 1024 px about 5.3 MB. Keep each fighter to one map.
- Prefer fewer MeshParts per model: one skinned body plus at most 3 accessory meshes.
- Measure on the phone (MicroProfiler, `rbx-perf-profiling`) before a budget is called final.

## 11. Which method for which asset

| Asset | Method | Why |
|---|---|---|
| Fox, dog, owl | Blender: blockout with `basemesh.py`, remesh into one skin, retopo, painted texture, smooth weights | Organic, rigged, the most seen. Needs the shared skeleton |
| Nibbler, Gloop, Prickles | Blender, the same flow, smaller budget | Organic, rigged, reused many times |
| Old Grumpy (elite) | Blender, the same flow; a stone slab as a separate rigid mesh | Hero creature, distinct silhouette |
| Rootcrown (boss) | Blender: the existing v2 SDF build and bake (`art/rootcrown/v2/scripts/`) plus a fix pass | Already built that way |
| Relics (icons and any 3D relic) | Blender model, then a rendered icon; 3D relic meshes only if a design needs one in the world | Icons are images; a render keeps them consistent |
| Map props: blocks, pillars, arches, braziers | Roblox parts and built-in Materials, built through Studio MCP; Blender only for a hero piece (a broken arch, an altar) | Cheap, no upload, easy to keep collision exact |
| VFX meshes (rings, crescents, shards) | Blender, one tiny mesh each, or parts | Reused across effects |

**Studio's AI tools** (`generate_mesh`, `generate_procedural_model`, `generate_texture`, `segment_mesh`, `auto_setup_avatar`) are available through the Studio MCP. They have not been run in this project, and their cost and whether they create assets are unverified. They also tend to produce the generic shapes the art bible rules out. Allowed use, after asking: throwaway blockouts for scale checks in Studio, deleted afterwards. Never as a final asset.

## 12. The 8 stages (maps onto the 13 steps in `BLENDER_ASSET_PIPELINE.md`)

| Stage | Steps | Tool | Gate |
|---|---|---|---|
| 1. Concept | 1 | reference, sketches, a concept render | owner picks a direction |
| 2. Modeling spec | 1 | a spec section (like `FOX_IMPROVEMENT_SPEC.md`): dimensions, budget class, what stays, what changes | spec written |
| 3. Blender prototype | 2 to 8 | `basemesh.py`, `materials.py`, the asset's `build.py` | `asset_check.py` runs |
| 4. Visual inspection | 13 (offline) | `preview.py`: turnaround, silhouette, 64 px lineup, before/after at matched cameras | **looked at**, and issues listed |
| 5. Optimization | 4, 5, 10 | decimate or retopo, UV and texture checks | `asset_check.py` PASS for its class |
| 6. Roblox import test | 11 | the approval packet, then a Studio import | **owner approves the upload**; Studio screenshot plus a read-back of size and bones |
| 7. Approval | 13 | Studio screenshots in the game's lighting, at phone size | owner OK |
| 8. Final integration | 11, 12 | Rojo data, `Fx` attachment table, the phone profile | checks clean, a clean playtest console, profile recorded |

A procedural or scripted model is a starting point. Craft comes from looking at renders and fixing what's wrong, one pass at a time.

## 13. Creature and boss modeling order

Each row goes through the 8 stages; nothing starts before the owner has reviewed this workflow.

| Order | Asset | Class | Today | Next step | Blocked on |
|---|---|---|---|---|---|
| 1 | Fox v3 | fighter | v2c approved, 14,006 tris, rigid | `FOX_IMPROVEMENT_SPEC.md` | owner review of the spec; decision 3 (costume) |
| 2 | Rootcrown v2 fix pass | boss | 24,298 tris over 6 meshes (fits 30,000); feet 0.078 below z = 0; non-manifold edges on the body, antlers and eyes | runes, bark plates, thicker veins, fewer UV islands, close the body mesh, put the feet on z = 0 | nothing (owner approved the fix pass) |
| 3 | Dog v3 | fighter | approved design in `art/warrior_dog/` | the same treatment as the fox, after the fox passes | fox v3 approval |
| 4 | Prickles | critter | part-built in Studio | stays part-built for the slice; a Blender model only after the slice | slice QA |
| 5 | Nibbler, Gloop | critter | part-built | Blender after the slice | slice QA |
| 6 | Old Grumpy | elite | part-built, about 10.6 studs | badger concept (`REDESIGN_CONCEPTS.md` section 4), then Blender | decision 4 (concept) |
| 7 | Relic icons | images | placeholder gradients | Blender renders at 512 and 256 px | UI pass |

## 14. Progress log

Newest first. One line per session that changes a 3D asset or this pipeline (the reference video's `RELATORIO.md`).

- 2026-11-24: this doc written. `art/pipeline/` gains `budgets.py`, `asset_check.py` (checks the `Export` collection if there is one), `preview.py` (views, silhouettes, 64 px lineup), `materials.py`, `basemesh.py` (blockout, then voxel remesh into one skin). Fox v2c check: 14 PASS, 2 FAIL (14,006 tris over 10,000). Rootcrown v2: 45 PASS, 6 FAIL (non-manifold edges, feet). Demo critter: 11 PASS. The v2c silhouette and 64 px lineup were looked at and read as a fox.
