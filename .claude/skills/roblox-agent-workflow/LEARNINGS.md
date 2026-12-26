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

### L-005 · 2026-12-13 · jq on Windows writes CRLF, so a jq rewrite of a repo JSON file changes every line
- Trigger: adding the Stop hook to `.claude/settings.json` with `jq ... > tmp && mv tmp file` gave a 121-line diff for an 11-line change.
- Hypothesis: the Windows jq build writes `\r\n`; the repo stores LF and `core.autocrlf` is false, so every line differs.
- Rule: change a tracked JSON file with the Edit tool, not by rewriting it with jq. Run `git diff --stat` after any scripted rewrite.
- Evidence: `printf '{"a":1}' | jq .` printed `\r\n` line ends (od -c); `git diff --ignore-cr-at-eol --stat` showed only the 11 new lines.
- Scope: env:windows
- Status: active · helpful 0 · harmful 0 · last_confirmed 2026-12-13

### L-006 · 2026-12-14 · World QA: invisible greybox volumes are walls, and art meshes hide their colliders from raycasts
- Trigger: a world QA pass on the Gameeee map found 4 forgotten greybox volumes (Transparency 1, CanCollide true) blocking ridge and castle routes. The first grounding scan also called many props "floating": the art MeshParts had CanQuery false and sat over plain collider parts, so raycasts passed through the art. Samples on wedge ramps taken right at the edge missed the slope.
- Hypothesis: blockout volumes outlive the blockout once art covers them; artists turn CanQuery off on detail meshes so only the collider answers queries.
- Rule: scan for invisible collidable parts (skip parts named `...Collider` that sit inside visible art) and archive them, never delete. Ground props against the union of queryable hits and the bounding boxes of non-queryable art. Sample wedges on a grid inset about 5% from the edges.
- Evidence: Gameeee session 2026-12-14, tools/world/qa_scan.luau in jackon-jn/gameee (invisible 4 -> 0; grounding, clearance and roadside 0 after fixes; place version 113)
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-14

### L-007 · 2026-12-14 · Before "fixing" a NoPath or moving a landmark, read the design and the code that assumes the layout
- Trigger: pathfinding from spawn returned NoPath behind the west ridge, and an updraft was added to fix it; the route was a rune puzzle (a door that opens after 7 hidden runes), so the updraft let players skip it and was removed. Separately, moving the forge 340 studs east to its own quarter left the intro hint saying "the anvil ahead", hidden at 250 studs, so new players were sent the wrong way.
- Hypothesis: map edits are checked against geometry, not against the systems that read the map's layout.
- Rule: for each NoPath, first check the spec for a gate (doors, seals, puzzles) and test the gate opened. After moving a landmark, grep the code and spec for its old position, distance constants and words like "ahead", "below", "centre", and fix them in the same change.
- Evidence: Gameeee session 2026-12-14 (RuneDoor tested open at RunesFound 7; forge hint fixed in commit f9218b0)
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-14

### L-008 · 2026-12-14 · A worker's "skip when unchanged" check compared each tick with the last tick, so slow change never wrote
- Trigger: a Sonnet worker made the lighting loop skip property writes unless the clock or weather moved more than 0.001 since the last tick; the last value was saved every tick, written or not, so any change slower than 0.001 per tick was never applied. The worker also reported that a running day moves 0.002 per tick, so the skip saved nothing in play.
- Hypothesis: the optimisation was written from the audit item, not from measured cost.
- Rule: review every subagent optimisation for (1) the comparison base: compare with the last written value, never the last seen one, and (2) whether it removes work in normal play; revert it when it does not.
- Evidence: Gameeee session 2026-12-14, the Ambience hunk reverted before commit f9218b0
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-14

### L-009 · 2026-12-15 · World tool scripts: five engine facts that broke Gameeee map passes
- Trigger: Gameeee map tools (grounding, route checks, frontier seals, far-ridge impostors) gave wrong results in one session, one fact at a time.
- Hypothesis: each is engine behaviour that reads naturally the wrong way.
- Rule:
  - `workspace:IsA("Model")` is true: a "walk up to the nearest Model" loop must stop at workspace.
  - A Luau if-expression returns one value: `local a, b = if c then f() else g()` leaves `b` nil.
  - A ray that starts inside terrain hits nothing: start grounding rays above the highest possible surface.
  - A slanted buttress leaves a gap at its foot: close a pass with a solid fill and prove it with `PathfindingService:CreatePath():ComputeAsync` (it works in Edit; expect NoPath).
  - Sort flat impostor pieces by distance: frames in one BillboardGui share a plane, so a ZIndex per kind (all snow caps over all rocks) drew far caps over near peaks.
- Evidence: Gameeee session 2026-12-14 to 2026-12-15 (tools/world in jackon-jn/gameee; the PassN_EndRock fill turned the pass check to NoPath; the 44 ridge billboards now carry one ZIndex per peak)
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-15

### L-010 · 2026-12-15 · UIGradient.Rotation turns in screen pixels about the frame's centre, not corner to corner
- Trigger: cutting a mountain flank (a triangle) out of a non-square Frame with a hard-step UIGradient: a Studio test showed the cut line turns in pixel space about the frame's centre, so an angle picked as if the frame were square misses its corners.
- Hypothesis: the gradient axis is rotated in pixel space, so 45 degrees only meets the corners of a square frame.
- Rule: for a diagonal cut through the centre of a W x H frame, use Rotation = `math.deg(math.atan2(W, H))` for one diagonal and 180 minus that for the other, with Transparency 1 up to 0.5 and 0 from 0.501.
- Evidence: Gameeee Skyline.luau 2026-12-15: flank rotations 54.5 / 125.5 degrees on 1.4 : 1 flanks, peaks drawn as clean triangles in capture C1_Q1_peaks_try5
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-15

### L-011 · 2026-12-15 · Grounding a kit swap: one unit per model, terrain-only rays for burial, footings on slopes, re-run must move nothing
- Trigger: after swapping the Gameeee hub greybox for kit meshes, props sat 1.6-1.95 studs inside terrain raised since the blockout. On slopes, waystones and pylons could not touch the ground everywhere. The first footing run drifted +-0.05 on a re-run. Raised pylons cut into the lintel and the decor that sat on or beside them.
- Hypothesis: the greybox was grounded against old terrain. A ray that can hit parts reads the prop's own footing as ground. A threshold with no tolerance flips on float noise.
- Rule:
  - Ground per unit: each kit model with its own sibling parts, and each fence post on its own, with each rail following its nearest post. Exclude rails, invisible or non-collidable parts and anything that moves from the rays.
  - Take the lowest gap from a normal ray and the burial depth from a terrain-only ray (`FilterType Include`, `{workspace.Terrain}`).
  - Where burial exceeds the allowed sink, lift the prop and fill under it with a stone Part in the kit's own material. Terrain `FillBlock` is 4-stud voxels, too coarse for this.
  - Give the threshold a tolerance (0.05). Prove the pass by running it twice: the second run must move nothing.
  - After raising a support, re-seat what rests on it and push nearby decor out radially, keeping each piece's depth below terrain. Then rescan the clashes.
  - A Cylinder turned on its side has its height in `Size.X`.
- Evidence: Gameeee tools/world/ground_hub.luau (jackon-jn/gameee 679f2b0): market +1.70, yard +1.70 to +1.95, 11 footings, re-run "non-zero moves: none"; theme/pylon clashes 10 -> 0; Pass_N lintel +7.7
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-15

### L-012 · 2026-12-15 · Scatter on steep ground: fit a plane to the samples and lean pieces with it; flat-ground rules skip a whole pass
- Trigger: the Gameeee B4 dressing placed 0 rocks on the Pass_N approach. Every spot was skipped as "steep" because the pass floor climbs about 41% and the rule compared the highest and lowest ground samples against a flat base.
- Hypothesis: a flat tolerance measures the slope, not the bumps. On a steady grade every spot looks rough even when the ground is smooth.
- Rule:
  - Sample a 3 x 3 grid under the piece. Fit a plane: the mean height plus x and z slopes from the outer rows.
  - Judge roughness by the residuals from that plane, not by max minus min.
  - Lean rocks and grass with the plane, up to a cap (35 degrees). Keep built props level.
  - Sink the piece to the lowest residual, and skip it when that would bury more than 60% of its height.
  - Test overlap with `GetPartsInPart` on the placed meshes. `GetPartBoundsInBox` uses axis-aligned boxes, so it reports touches that are not there.
- Evidence: jackon-jn/gameee tools/world/dress_b4.luau (afb007a): Pass_N went from 0 to 17 pieces; 139 pieces in total; Qa.grounding found all 120 measurable pieces ok; GetPartsInPart found 0 touches
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-15

### L-013 · 2026-12-15 · Pathfinding checks: aim at open ground beside a target, and read a path past a barrier as a design question
- Trigger: the first route check from spawn aimed at each Waystone's and seal's centre and returned NoPath for targets that were fine, because the goal point sat inside the part. With ground points 6 studs out in 8 directions, all 9 waystones and 8 seals were reachable. The same check also found walkable routes round 6 of the 7 pass seals over the mountain flanks.
- Hypothesis: `ComputeAsync` fails when the goal is inside collision geometry. A seal wall only blocks its own gap; the real barrier is the server region check.
- Rule:
  - For each target, raycast the ground at 8 points about 6 studs around it, and count it reachable if any path succeeds.
  - When a path goes past a barrier, do not plug the terrain at once. Check what actually enforces the barrier (here, the server region check pulls a player back to their last good spot), test that by placing a character past the barrier, and report the route as a design question.
  - Ground the test character first. A pivot into terrain sets "last good" underground.
- Evidence: Gameeee Play solo 2026-12-15: teleports to N+25 and NE+25 were pulled back to (72,175,-1200) within 2 s; the route checks are recorded in jackon-jn/gameee docs/MVP-SPEC.md World QA at v160
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-15

### L-014 · 2026-12-15 · World QA after a kit swap: scan the whole map root, read copied looks back, and watch hidden colliders
- Trigger: four problems in one Wilds swap.
  - A grounding run on a sub-folder flagged trees elsewhere: its nature filter covers only the root it is given.
  - Footings meant to copy their kit's stone stayed Plastic: the lookup matched `_Cobble`, but the kit parts were named plainly `Cobble`.
  - fixGrounding lifted a small boulder onto a hidden greybox collider that sat under the new boulder mesh.
  - New QA kinds raised 17 new flags at once: yard pieces placed on paving on purpose, long walls judged as circles, and props over the hidden colliders of gameplay models.
- Hypothesis: a swap leaves old invisible parts and new naming behind. A QA tool only knows the kinds and roots it is given.
- Rule:
  - Run grounding and clearance on the whole map root.
  - After copying a material or colour, read it back and count the Plastic ones.
  - When a mesh now collides, archive the hidden collider under it. Measure props on the ground under any hidden collider they skin.
  - When a new kind is added, triage each new flag before fixing it. Mark intended cases with an attribute (`OnPaving`) or a report-only kind; never loosen a check to hide them.
- Evidence: Gameeee session 2026-12-15, place version 164: Plastic footings went from 15 to 0, roadside from 8 to 0, and clearance from 9 to 1 (the accepted hidden chest)
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-15

### L-015 · 2026-12-15 · StyLua re-wraps lines, so exact-text patches written before it stop matching
- Trigger: Gameee build 2026-12-15: a Python find-and-replace patch failed its exactly-once check because the hook's StyLua run had wrapped the target line after the previous edit.
- Hypothesis: the PostToolUse hook formats the file after each edit, so the text on disk differs from the text written.
- Rule: build patch targets from a fresh read of the file after the last format, and keep each target to one statement; assert the match count before writing.
- Evidence: unwritten_dress.luau pass 4, 2026-12-15
- Scope: skill
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-15

### L-016 · 2026-12-16 · A moving platform jams on terrain that bulges past the carve; carve on the voxel grid
- Trigger: a 600-stud well elevator stuck at y -2 for 24 s, until its timeout snapped it to the end. The shaft had been carved with a FillBlock(Air) 22 wide, not on the 4-stud grid: the ring voxels kept partial occupancy, and their surface reached 0.2 to 1.1 studs into the 16-wide shaft (see L-001). Making the ring full did not help: full voxels next to air also reached 0.2 past their cell. At the bottom, the platform's end stop was 0.6 below the landing slab it rested on, so it never came within its 0.4 arrival tolerance.
- Hypothesis: a smooth-terrain surface is interpolated between voxel centres, so no voxel next to the clearance is safe; and an end stop is only reached if nothing solid sits above it.
- Rule: carve with `Terrain:FillRegion(region:ExpandToGrid(4), 4, Air)` out to one whole voxel beyond the moving part's clearance, and fill that ring with parts (here 4-stud walls). Prove it with a `Blockcast` the size of the moving part along the whole path, in a later call (roblox-agent-studio L-049). Put each end stop on the real surface it rests on (raycast it), not on a height computed from the floor.
- Evidence: Gameeee 2026-12-16: after the fix the ride took 7.5 s each way, and the gate opened at 8.5 s (7.5 s of travel plus the 0.8 s settle)
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-16

### L-017 · 2026-12-16 · "Toward the centre" from a portal can run along its plane; step out of the face instead
- Trigger: players sent back to the hub landed on the portal's lintel at y 73. The landing spot was 14 studs from the portal "toward the hub centre", and that direction ran along the portal's own plane, so the downward ray from above hit the lintel.
- Hypothesis: a direction picked from world positions ignores which way the portal faces.
- Rule: land along the portal's face normal (flipped to the side that faces where players should go), and start the down ray below the lintel, at the portal's centre height. Read the landing's ground part back in a playtest.
- Evidence: Gameeee 2026-12-16: landing (307.5, 36.7, -24) on terrain at y 34
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-16

### L-018 · 2026-12-21 · Run a repo's checks from that repo's root, never from the session folder
- Trigger: `stylua --check C:/dev/gameee/src` run from C:\dev\roblox reported a diff and `selene` 8 warnings, all in the vendored `src/server/Packages/ProfileStore.luau`. From C:\dev\gameee the same tools passed clean.
- Hypothesis: `.styluaignore`, `selene.toml` excludes and Rokit's version pins are read from the current folder, not from the path being checked.
- Rule: `cd` into the target repo (or its worktree) before stylua, selene, luau-lsp, rojo or lune; a session that starts in one repo and works in another must do this for every check.
- Evidence: setup audit 2026-12-21, StyLua 2.7.0 / selene 0.33.0 on gameee src
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-21

### L-019 · 2026-12-26 · Check every sentence of a report against the raw log before you send it
- Trigger: a report to the lead said that no boss had come near the 4-stud limit. The raw log had 3.9 and 3.8 studs in two of its six measurements. The numbers in the PR text were right; the sentence was written from memory, and a second message had to correct it.
- Hypothesis: "never", "none" and "all" get added while summing up, after the last look at the values.
- Rule: write the report with the log open. For every "none", "never", "all" or "at most", find the smallest and largest value in the log first. Correct a wrong sentence with whoever got it as soon as you see it.
- Evidence: gameee PR #283, two-client run of 2026-12-26.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-020 · 2026-12-26 · GitHub refuses criss-cross merges that git merges cleanly
- Trigger: two pull requests showed conflicts on the site and none on the PC.
- Hypothesis: the branches had merged each other's parents, so there is more than one merge base.
- Rule: merge on the PC, run every check on the result, and push the shared branch as a fast-forward.
- Evidence: gameee PR #231 and PR #256.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-021 · 2026-12-26 · Compare the user's checklist with the briefs before the builders start
- Trigger: four checklist items had no owner for hours.
- Hypothesis: the briefs were written per area, and the list was not.
- Rule: make one table, checklist line to brief to pull request; an empty cell is a task.
- Evidence: Gameeee 2026-12-26: far-player maths, sleeping bosses, lantern in hand, catch finish.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-022 · 2026-12-26 · An unattended session that hits a permission prompt looks like it is working
- Trigger: four builders waited on a prompt nobody could answer. Twice a command only held the text `rm -rf` (once in a failure branch, once as a search word), and the repo's ask list matched it, so none of the command ran.
- Hypothesis: the rules match the whole command text, and the session list says only that the session is waiting. An idle notice can also come late or be about an older turn.
- Rule: in unattended runs keep that text and every other ask-list command out of command lines, push alone in one call, and write files that quote such text with the edit tool. Read each builder's state directly a few minutes after its first push. Never answer a prompt for the user: stop the process you started and resume it with a brief that avoids the command.
- Evidence: Gameeee 2026-12-26: all of them went on after a resume.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-023 · 2026-12-26 · Read the code before you decide around a dependency somebody states
- Trigger: a comment and a report both said a hill's shape depends on the camera's tilt, which would have ruled out the better shot.
- Hypothesis: the comment was true for two of the three numbers.
- Rule: open the function that is said to depend on it and look which fields it reads.
- Evidence: gameee PR #247: `ArrivalTerrain` reads `REVEAL.up` and `REVEAL.back`, never the tilt.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-024 · 2026-12-26 · The repo checks and CI look only at `src/`
- Trigger: changed files under `tools/` went through green checks without being linted or type-checked.
- Hypothesis: every check command names `src/`.
- Rule: run `luau-lsp analyze` and `selene` on changed `tools/` files by hand and report them separately.
- Evidence: Gameeee full run, 2026-12-26.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-025 · 2026-12-26 · A builder's read-back must test every place the design needs
- Trigger: a pond with no water passed the check written for it.
- Hypothesis: the check looked at what the builder had made, not at what the design asks for.
- Rule: list the design's places and test each one. Check a crossing's ends against the water shape by arithmetic, and a surf line for water, not only for its parts.
- Evidence: Gameeee full run, 2026-12-26.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-026 · 2026-12-26 · A server rule must not rest on an attribute that only the client's signal sets
- Trigger: hazard rules skipped a player until `IntroDone`, which is set when the client says so.
- Hypothesis: a flag made for comfort was reused as a condition of a penalty, and a client that never sends it is never touched.
- Rule: for each gate on such a flag, ask what a client gains by never sending it, and add a server-side condition or time limit where it gains.
- Evidence: gameee PR #311 (server review): the arrest rule was changed; one swim rule was found and left by the lead's decision.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-027 · 2026-12-26 · Long-lived server loops need a `pcall` per step and per paid player
- Trigger: a review found server loops where one error would end the loop, or stop the pay-out for every player after the failing one.
- Hypothesis: an error ends the whole thread, not only the step.
- Rule: wrap each step of a long-lived loop, and each player's reward, in `pcall` and warn with the reason; clean up what the step made.
- Evidence: gameee PR #311; found by reading, no error was forced at run time.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-028 · 2026-12-26 · Check a new sound id against the sound bank
- Trigger: two bank entries pointed at one asset id.
- Hypothesis: ids are chosen by name and search result, and nobody compares the numbers.
- Rule: search the bank for the id before adding it.
- Evidence: Gameeee full run, 2026-12-26.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-029 · 2026-12-26 · A long-running integration branch takes in `main` regularly
- Trigger: a shared branch drifted from `main`, and UI counts taken with different tool versions did not match.
- Hypothesis: the longer two branches run apart, the more differs that is not the change under test.
- Rule: merge `main` into it at set points and run the checks then. Compare counts only with the same tool version.
- Evidence: Gameeee full run, 2026-12-26.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-030 · 2026-12-26 · One shared switch with several writers needs one owner or a set of reasons
- Trigger: one writer turned a shared HUD flag back on while another still needed it off. Two systems that each saved and restored `ProximityPromptService.Enabled` broke it when they nested.
- Hypothesis: a boolean cannot remember who asked.
- Rule: keep a set of reasons and derive the switch from it, or let one system own it and the others ask.
- Evidence: Gameeee full run, 2026-12-26: the HUD fade used a set of reasons; the card-hiding flag did not.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-031 · 2026-12-26 · Code that writes the camera checks `CameraType` before each write
- Trigger: a camera shake wrote over the camera of a held map.
- Hypothesis: another system had taken the camera after the shake began.
- Rule: check `CameraType` (or the owner's flag) before every write, not only when the effect starts.
- Evidence: Gameeee full run, 2026-12-26.
- Scope: global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

### L-032 · 2026-12-26 · `studio-lock.sh release` in one session can free another session's locks
- Trigger: a release run by a builder also freed the locks held by the lead.
- Hypothesis: the script did not tell the two sessions apart.
- Rule: after a release, run `studio-lock.sh status`; if a lock that is not yours is gone, tell its holder.
- Evidence: Gameeee full run, 2026-12-26.
- Scope: repo:jackon-jn/roblox
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-12-26

<!-- Example (delete once you have a real entry):
### L-001 · 2026-10-10 · One-line lesson in plain words
- Trigger: what happened, with dates or counts
- Hypothesis: why
- Rule: the shortest instruction that prevents the trigger
- Evidence: C-20261010-1, T-20261010-1, confirmed 2026-10-10
- Scope: skill | repo:<slug> | env:<name> | global
- Status: active · helpful 1 · harmful 0 · last_confirmed 2026-10-10
-->
