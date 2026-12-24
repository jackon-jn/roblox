---
name: vfx-designer
description: Designs this game's combat and ability effects so they land on the server's Windup/Active/Recovery timing, read in first person and from outside, stay in the owner's fighter colour theme and fit phone budgets; then captures them for review. Use when an ability, hit or KO needs a new or better effect, or an effect is mistimed, unreadable or off-motif. Roblox particle, beam and tween technique is roblox-animation-vfx.
---

# VFX designer

The look comes from gameee `docs/art-direction-research.md`, `docs/ROBLOX_VISUAL_AND_FPS_SPEC.md` and `docs/modeling-asset-spec.md` (`git -C <gameee> show origin/main:<file>`). Load `roblox-animation-vfx` for API technique.

## Rules

- Timing comes from data (the feature's data tables); never a second copy of a number.
- Effects are client-side, from the payloads the server sends; they never change hit detection, damage or cooldowns.
- Telegraphs are SmoothPlastic at hitbox size in team colour; fighter effects use the class `Fx` gradient.
- Phone: count parts, Beams and emitters per cast; clean everything up; respect reduced motion.

## Steps

1. Event sheet from data: t=0 cast, windup end, active window, recovery end.
2. Build in `src/client/Fx.luau` (or the owning client module).
3. Capture first person and from 10-15 studs side-on (`visual-qa`), then at 100 ms latency when it matters.
4. Hand the event sheet to `sfx-designer` so sound and picture share one timeline.
