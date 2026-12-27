# Learning log
What: short lessons from every task: mistakes, gaps against the goal, wins.
When: after each task, and at once on an error or a user correction.
Format: `- YYYY-MM-DD ×N short lesson -> what to do (rule: where, or evidence)`; date = last seen (or first logged), N = times seen.
Promote: at ×2 it becomes a rule, without asking, in the matching SKILL.md or (if it holds for every task) in CLAUDE.md, by PR. The entry here shrinks to a pointer.
Long form goes in the `LEARNINGS.md` of roblox-agent-studio or roblox-agent-workflow. L-170 and up are still in open PRs #247 to #250.

## Mistakes
- 2026-12-27 ×3 Captures plain white with Studio minimised (rule: `.claude/skills/roblox-agent-studio/SKILL.md`; L-008, L-127, L-209)
- 2026-12-26 ×3 Terrain fills stand higher than asked (rule: `.claude/skills/environment-artist/SKILL.md`; L-048, L-051, L-196)
- 2026-12-27 ×3 Pictures taken at the wrong hour (rule: `.claude/skills/visual-qa/SKILL.md`; L-146, L-215, village run 2026-12-26)
- 2026-12-27 ×2 Two clients plus the full map do not fit in 16 GB (rule: `.claude/skills/roblox-agent-studio/SKILL.md`; L-116, L-216)
- 2026-12-28 ×1 A thin solid rail about 3 studs over a deck can be climbed about 1 time in 25 -> solid unseen board down to the floor, test every rail
- 2026-12-28 ×1 A barrier that passed every walking test let a body at dash speed past it -> test barriers at the game's real dash speed too
- 2026-12-28 ×1 An Edit window's Luau heap dies near 4 GB -> save and reopen between rebuild groups
- 2026-12-28 ×1 Mossy or rocky shapes made from pairs of boxes read as default Parts -> model them in Blender or use terrain
- 2026-12-27 ×1 A ground ray counted a bush or the river as ground -> RespectCanCollide and IgnoreWater, keep a safe fallback (L-214)
- 2026-12-26 ×1 A test script opened the old map by default, so the measurement was void -> read a folder only the new map has (L-199)
- 2026-12-15 ×1 StyLua re-wraps lines, so exact-text patches stop matching -> re-read before patching (workflow L-015)

## Gaps
- 2026-12-24 ×2 MCP cannot press gamepad buttons -> report gamepad input as untested (rule: `.claude/skills/roblox-agent-studio/SKILL.md`; L-118, L-136)
- 2026-12-27 ×2 A report claimed more than was checked -> check each sentence against the raw log (rule: `CLAUDE.md`, Evidence first; workflow L-019, L-034)
- 2026-12-26 ×1 The checks and CI look only at `src/` -> run selene and luau-lsp on changed tool files by hand (workflow L-024)
- 2026-12-27 ×1 Green checks missed a repaint fighting another writer; a review found it -> grep every writer of a property first (L-212)
- 2026-12-27 ×1 Meshes replicate after their tagged model -> never cache at tag time, prove it from a cold join (L-211)
- 2026-12-26 ×1 Hidden cutting geometry passed one view -> also look from where players walk (L-195)
- 2026-12-26 ×1 A distance cull by part size made models of small parts vanish -> look at them from far on a phone (L-194)
- 2026-12-25 ×1 At phone size a panel needs open, close, open again before it passes (L-157)
- 2026-12-26 ×1 Below about 15 FPS a movement measurement is about the PC -> write the frame rate beside the number (L-166)

## Wins
- 2026-12-28 ×1 A 50-step map rebuild as numbered ModuleScripts with one runner that stops at the first FAIL: each fix reran one step, not the map
- 2026-12-28 ×1 A strict reviewer in a loop found what the lead's own look missed
- 2026-12-26 ×1 Build the map once, save it, open that file in later windows (L-192)
- 2026-12-27 ×1 Lune `deserializePlace` reads a 37 MB place in about 2.5 s with no Studio window (L-213)
- 2026-12-26 ×1 A small waterfall reads as water from streaks and foam, not strips or see-through sheets (L-198)

Lighting presets to start from. File: gameee `src/shared/LightingPresetConfig.luau`, branch `feat/aevrathos-full-complete`.
- Golden hour (`GOLDEN`, ClockTime 16.5): density 0.28 (0.22 on gameee main), haze 2, glare 0.3, brightness 2.8, exposure 0.1, contrast 0.1, saturation 0.28, sun rays 0.2
- Town noon (`CAPITAL.day`): brightness 2.8, exposure 0.05, density 0.2, haze 1, saturation 0.24, cloud cover 0.5
- Town night (`CAPITAL.night`): brightness 0.9, exposure 0.3, density 0.34, haze 2, saturation -0.05, lanterns stand out
