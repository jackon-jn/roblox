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

### L-005 · 2026-12-14 · World QA: invisible greybox volumes are walls, and art meshes hide their colliders from raycasts
- Trigger: a world QA pass on the Gameeee map found 4 forgotten greybox volumes (Transparency 1, CanCollide true) blocking ridge and castle routes. The first grounding scan also called many props "floating": the art MeshParts had CanQuery false and sat over plain collider parts, so raycasts passed through the art. Samples on wedge ramps taken right at the edge missed the slope.
- Hypothesis: blockout volumes outlive the blockout once art covers them; artists turn CanQuery off on detail meshes so only the collider answers queries.
- Rule: scan for invisible collidable parts (skip parts named `...Collider` that sit inside visible art) and archive them, never delete. Ground props against the union of queryable hits and the bounding boxes of non-queryable art. Sample wedges on a grid inset about 5% from the edges.
- Evidence: Gameeee session 2026-12-14, tools/world/qa_scan.luau in jackon-jn/gameee (invisible 4 → 0; grounding, clearance and roadside 0 after fixes; place version 113)
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-14

### L-006 · 2026-12-14 · Before "fixing" a NoPath or moving a landmark, read the design and the code that assumes the layout
- Trigger: pathfinding from spawn returned NoPath behind the west ridge, and an updraft was added to fix it; the route was a rune puzzle (a door that opens after 7 hidden runes), so the updraft let players skip it and was removed. Separately, moving the forge 340 studs east to its own quarter left the intro hint saying "the anvil ahead", hidden at 250 studs, so new players were sent the wrong way.
- Hypothesis: map edits are checked against geometry, not against the systems that read the map's layout.
- Rule: for each NoPath, first check the spec for a gate (doors, seals, puzzles) and test the gate opened. After moving a landmark, grep the code and spec for its old position, distance constants and words like "ahead", "below", "centre", and fix them in the same change.
- Evidence: Gameeee session 2026-12-14 (RuneDoor tested open at RunesFound 7; forge hint fixed in commit f9218b0)
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-14

### L-007 · 2026-12-14 · A worker's "skip when unchanged" check compared each tick with the last tick, so slow change never wrote
- Trigger: a Sonnet worker made the lighting loop skip property writes unless the clock or weather moved more than 0.001 since the last tick; the last value was saved every tick, written or not, so any change slower than 0.001 per tick was never applied. The worker also reported that a running day moves 0.002 per tick, so the skip saved nothing in play.
- Hypothesis: the optimisation was written from the audit item, not from measured cost.
- Rule: review every subagent optimisation for (1) the comparison base: compare with the last written value, never the last seen one, and (2) whether it removes work in normal play; revert it when it does not.
- Evidence: Gameeee session 2026-12-14, the Ambience hunk reverted before commit f9218b0
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-14

### L-001 · 2026-10-10 · One-line lesson in plain words
- Trigger: what happened, with dates or counts
- Hypothesis: why
- Rule: the shortest instruction that prevents the trigger
- Evidence: C-20261010-1, T-20261010-1, confirmed 2026-10-10
- Scope: skill | repo:<slug> | env:<name> | global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-10-10
-->
