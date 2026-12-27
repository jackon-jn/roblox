# Research log

Look here before researching again. Add one row per new piece of research. Date = last commit of the file.
Paths starting with `gameee` are in `jackon-jn/gameee`; `*` = only on its branch `feat/aevrathos-full-complete`.

| Date | Question | Found | Where | Applied |
|---|---|---|---|---|
| 2026-12-15 | What can the Windows PC run? | 4 GB GPU: local image-to-3D is not practical, headless Blender is | gameee `docs/research/01_WINDOWS_ENVIRONMENT_AUDIT.md` | Blender kit scripts, gameee `tools/blender_build_kit.py` |
| 2026-12-15 | Why did the models look primitive? | No surface maps, a box-only generator, flat shading | gameee `docs/research/02_EXISTING_PROJECT_AUDIT.md` | not checked |
| 2026-12-15 | How to automate Blender to Roblox? | Headless Blender with committed scripts, then Open Cloud upload | gameee `docs/research/03_MCP_AND_AUTOMATION_RESEARCH.md` | gameee `tools/blender_build_kit.py` |
| 2026-12-15 | Is AI 3D generation usable? | Primary path: written spec, parametric Blender Python, render check | gameee `docs/research/04_AI_3D_TECHNOLOGY_RESEARCH.md` | gameee `tools/blender_village_kit.py` |
| 2026-12-15 | Which free assets are safe? | CC0 sources: Poly Haven, ambientCG, Kenney, Quaternius, some KayKit | gameee `docs/research/05_FREE_ASSET_AND_LICENSE_RESEARCH.md` | not checked |
| 2026-12-15 | Mesh and material tools? | Blender plus the asset checks is enough; add tools only if a sample fails | gameee `docs/research/06_MESH_AND_MATERIAL_PIPELINE_RESEARCH.md` | not checked |
| 2026-12-15 | What defines the spawn look? | Light stone on dark timber, golden-hour key, tiered silhouettes | gameee `docs/research/07_REFERENCE_ANALYSIS.md` | not checked |
| 2026-12-15 | How many assets are needed? | About 209 meshes (estimate), mostly from parametric modules | gameee `docs/research/08_ASSET_INVENTORY_AND_PRODUCTION_MATRIX.md` | not checked |
| 2026-12-15 | Which tool stack? | Headless Blender plus CC0 textures plus Studio MCP | gameee `docs/research/09_TOOL_COMPARISON_AND_RECOMMENDATIONS.md` | gameee `tools/blender_build_kit.py` |
| 2026-12-22 | Golden-hour open world on Roblox? | No published numeric recipe; official outdoor values as a start | gameee `docs/research/10_STYLIZED_OPEN_WORLD_RESEARCH.md` | not checked |
| 2026-12-22 | Lighting, VFX, performance, kits? | `Lighting.Technology` is deprecated; under 1,000 draws and 1M triangles | gameee `docs/art-direction-research.md` | section 7, read back in a playtest |
| 2026-12-27 | Which store sounds fit? | Candidate ids per role, current picks starred | gameee `docs/research/audio-candidates.md` * | not checked |
| 2026-12-26 | UI numbers of fantasy RPGs? | 3% edge margin, 12 px smallest phone text, 44 px touch target | gameee `docs/research/ui-modern-rpg.md` * | not checked |
| 2026-12-07 | Roblox limits for 3D work? | Limits, budgets and 8 production stages | `docs/production/3D_MODELING_CONTEXT.md` | `CLAUDE.md`, 3D assets |
| 2026-12-07 | How does the Studio MCP behave? | Built into Studio; prefer the official plugin, never two entries | `.claude/skills/roblox-agent-studio/RESEARCH.md` | that skill's `SKILL.md` |
| 2026-12-07 | How should an agent build Roblox games? | Plan first; security and saved data are where AI code fails | `.claude/skills/roblox-agent-workflow/RESEARCH.md` | that skill's `SKILL.md` |
