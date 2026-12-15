# Learnings: roblox-agent-workflow

Procedural lessons for [SKILL.md](SKILL.md). Research findings live in [RESEARCH.md](RESEARCH.md); every change is logged in [CHANGELOG.md](CHANGELOG.md); test runs in [TESTS.md](TESTS.md); state in `evergreen.json`. Format and write-time gate: MAINTENANCE.md (LEARNINGS-FORMAT). Retired entries go to LEARNINGS-ARCHIVE.md with a reason.

Write an entry the moment a real signal happens: a user correction, the same error twice, a discovered workaround, an environment fact, a stated preference, a failed test or a failure in use. Check existing entries first, by meaning (`evergreen.py search "<the lesson>" --kinds learnings` finds near-duplicates in every registered unit): add / update / retire / none. Trigger and Hypothesis are required. Promote after three confirmations; retire when harmful > helpful.

## Active

### L-003 · 2026-10-23 · Headless evals of a branch load the user's own skill copies too, unless setting sources leave out "user"
- Trigger: the suite's skills are also linked into the user's skills folder from the main clone, so a headless `claude -p --plugin-dir <worktree>` run would offer both the branch copy and the main copy of each skill.
- Hypothesis: user-level skills load from the user setting source, independent of `--plugin-dir`.
- Rule: for branch evals run `claude -p ... --setting-sources project,local --plugin-dir <worktree>` from an empty folder, and check the `init` event lists only `roblox-agent:` skills; the baseline is the same command without `--plugin-dir`. On Windows, start `claude.exe` directly from a script (the npm `claude.cmd` shim is not found by Python's subprocess).
- Evidence: T-20261023-1 (init event: five roblox-agent skills, plugin source `roblox-agent@inline`)
- Scope: repo:roblox-agent
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-10-23

### L-002 · 2026-10-11 · Rebuilding terrain several times in one session can leave flat sky-coloured patches up close
- Trigger: after five Clear-and-WriteVoxels rebuilds in one Studio session, the user saw flat blue patches (sky colour) near the camera that vanished when zoomed out. Raycasts there hit solid Grass and no part covered the spot.
- Hypothesis: Studio kept stale near-LOD terrain meshes for some chunks after the rapid rewrites; the voxel data was correct.
- Rule: if terrain shows sky-coloured holes only up close, first raycast the spot (data or rendering?); if the data is solid, read and write back the same voxels over the area (ReadVoxels then WriteVoxels, 128-stud regions) to force a re-mesh, or save and reopen the place. Do not regenerate the data.
- Evidence: live session 2026-10-11, one re-mesh pass of 304 regions cleared it
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-10-11

### L-001 · 2026-10-11 · Smooth terrain draws its surface half a voxel above a linear occupancy; shift it, then carve only a little
- Trigger: a place generated with Lune (`@lune/roblox`, `serializePlace`) from map data: terrain voxels cannot be written there, so a builder module made the terrain with `WriteVoxels` in Studio, occupancy `(h - voxelBottom) / 4`. Paths, pads and a new asphalt street surface laid at the height-map height sat under the rendered ground; a 2-stud carve under the street still left terrain 0.1 stud above the asphalt. A calibration patch (full voxel, then occupancy o, then air, raycast the middle) measured the surface at voxel bottom + 2 + 4 * o, exactly linear, so every column drew 2 studs above its height.
- Hypothesis: Roblox treats occupancy as centred on the voxel, not filling it from the bottom.
- Rule: ship terrain as data plus a builder (bake once in Studio, and build at server start if missing), and write occupancy as `clamp((h - voxelBottom) / 4 - 0.5, 0, 1)` so the drawn surface lands on h. Then parts placed at the height-map height sit on the ground: carve only 0.4 to 0.8 studs under hard surfaces, about half a voxel past the edge, and hide the edge with a curb or border part. Check with a raycast against Terrain (part top minus terrain height) before looking at screenshots.
- Evidence: live session 2026-10-11 (before the fix: heightmap 10.06, drawn 12.12; after: drawn 11.28 under asphalt at 12.04); calibration 0.0 to 1.0 in steps of 0.1, every step +0.40 stud
- Scope: global
- Status: active · helpful 2 · harmful 0 · last_confirmed 2026-10-11

### L-004 · 2026-12-10 · A builder's tests against a stub of another system hid integration bugs
- Trigger: a system tested against a stub of another system passed all its checks, then broke against the real one.
- Hypothesis: a stub encodes the builder's assumption about the other system, so it cannot catch a wrong assumption.
- Rule: before review, run one Studio test against the real system once it is on main (rebase first if the stub was used).
- Evidence: parallel builder sessions 2026-12-10
- Scope: repo:roblox
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-10

### L-005 · 2026-12-16 · A moving platform jams on terrain that bulges past the carve; carve on the voxel grid
- Trigger: a 600-stud well elevator stuck at y -2 for 24 s, until its timeout snapped it to the end. The shaft had been carved with a FillBlock(Air) 22 wide, not on the 4-stud grid: the ring voxels kept partial occupancy, and their surface reached 0.2 to 1.1 studs into the 16-wide shaft (see L-001). Making the ring full did not help: full voxels next to air also reached 0.2 past their cell. At the bottom, the platform's end stop was 0.6 below the landing slab it rested on, so it never came within its 0.4 arrival tolerance.
- Hypothesis: a smooth-terrain surface is interpolated between voxel centres, so no voxel next to the clearance is safe; and an end stop is only reached if nothing solid sits above it.
- Rule: carve with `Terrain:FillRegion(region:ExpandToGrid(4), 4, Air)` out to one whole voxel beyond the moving part's clearance, and fill that ring with parts (here 4-stud walls). Prove it with a `Blockcast` the size of the moving part along the whole path, in a later call (studio L-034). Put each end stop on the real surface it rests on (raycast it), not on a height computed from the floor.
- Evidence: Gameeee 2026-12-16: after the fix the ride took 7.5 s each way, and the gate opened at 8.5 s (7.5 s of travel plus the 0.8 s settle)
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-16

### L-006 · 2026-12-16 · "Toward the centre" from a portal can run along its plane; step out of the face instead
- Trigger: players sent back to the hub landed on the portal's lintel at y 73. The landing spot was 14 studs from the portal "toward the hub centre", and that direction ran along the portal's own plane, so the downward ray from above hit the lintel.
- Hypothesis: a direction picked from world positions ignores which way the portal faces.
- Rule: land along the portal's face normal (flipped to the side that faces where players should go), and start the down ray below the lintel, at the portal's centre height. Read the landing's ground part back in a playtest.
- Evidence: Gameeee 2026-12-16: landing (307.5, 36.7, -24) on terrain at y 34
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-16

### L-001 · 2026-10-10 · One-line lesson in plain words
- Trigger: what happened, with dates or counts
- Hypothesis: why
- Rule: the shortest instruction that prevents the trigger
- Evidence: C-20261010-1, T-20261010-1, confirmed 2026-10-10
- Scope: skill | repo:<slug> | env:<name> | global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-10-10
-->
