# Lessons: Roblox

Machine-harvested prevention rules from git history (lesson_harvester.py). One line each.
Hand-written lessons live in: .claude/skills/roblox-agent-studio/LEARNINGS.md, .claude/skills/roblox-agent-workflow/LEARNINGS.md.

## Harvested
- "Gate Surge banner: sit below the top bar and follow TopbarInset (#91)" was reverted (3020f5b, 2026-12-10): read why before reapplying it. <!-- key:revert:3020f5b -->
- "Mortalis temple overgrowth: Bezier-curve roots and vines generator (1800 tris, asset 87216046988618)" was reverted (07d0d1e, 2026-12-10): read why before reapplying it. <!-- key:revert:07d0d1e -->
- Recurring fix theme "only" (4 fixes, e.g. 178c7f9 "Gate mesh: wedge stones meet without gaps, moss only in crevices (revi"): check only handling first. <!-- key:theme:only -->
- Recurring fix theme "charge" (4 fixes, e.g. a13411f "Power fixes (user): no player trip/ragdoll; tap-to-charge with click /"): check charge handling first. <!-- key:theme:charge -->
- Recurring fix theme "audit" (4 fixes, e.g. 3c68a03 "Server audit fixes: one shared 60% mitigation budget, bonus clamps for"): check audit handling first. <!-- key:theme:audit -->
- Recurring fix theme "mortalis" (6 fixes, e.g. 32795e4 "Mortalis regions: re-sample the whole edge table (IgnoreWater, after i"): check mortalis handling first. <!-- key:theme:mortalis -->
- Recurring fix theme "review" (8 fixes, e.g. 6403fe3 "Plaza: record the three fixed review cameras"): check review handling first. <!-- key:theme:review -->
- `src/shared/Abilities/Mechanics.luau` needed 3 fixes since 2026-12-08 (latest: "WIP power fixes"): read its callers and tests before editing it. <!-- key:hotspot:src/shared/Abilities/Mechanics.luau -->
- `src/server/Systems/Combat/Mechanics/Ranged.luau` needed 3 fixes since 2026-12-08 (latest: "WIP power fixes"): read its callers and tests before editing it. <!-- key:hotspot:src/server/Systems/Combat/Mechanics/Ranged.luau -->
- `src/shared/Abilities/Techniques.luau` needed 4 fixes since 2026-12-08 (latest: "WIP power fixes"): read its callers and tests before editing it. <!-- key:hotspot:src/shared/Abilities/Techniques.luau -->
- `src/client/Systems/Fx/Signatures/Fire.luau` needed 4 fixes since 2026-12-08 (latest: "WIP power fixes"): read its callers and tests before editing it. <!-- key:hotspot:src/client/Systems/Fx/Signatures/Fire.luau -->
- `src/server/Systems/Combat/Mechanics/Area.luau` needed 4 fixes since 2026-12-08 (latest: "WIP power fixes"): read its callers and tests before editing it. <!-- key:hotspot:src/server/Systems/Combat/Mechanics/Area.luau -->
- `src/client/Systems/Hud/init.luau` needed 4 fixes since 2026-12-08 (latest: "WIP power fixes"): read its callers and tests before editing it. <!-- key:hotspot:src/client/Systems/Hud/init.luau -->
- `src/server/Systems/Combat/Mechanics/Movement.luau` needed 6 fixes since 2026-12-08 (latest: "WIP power fixes"): read its callers and tests before editing it. <!-- key:hotspot:src/server/Systems/Combat/Mechanics/Movement.luau -->
- `src/server/Systems/Combat/init.luau` needed 7 fixes since 2026-12-08 (latest: "WIP power fixes"): read its callers and tests before editing it. <!-- key:hotspot:src/server/Systems/Combat/init.luau -->
- Ensure all reviewer feedback is fully addressed before committing documentation changes. (from 0de8c51) <!-- key:llm:0de8c51 -->
- Ensure review cameras are defined in documentation before implementation. (from 6403fe3) <!-- key:llm:6403fe3 -->
- Ensure `IgnoreWater = true` when resampling stream beds to avoid water surface values interfering with bed elevation calculations. (from 1b5cba3) <!-- key:llm:1b5cba3 -->
