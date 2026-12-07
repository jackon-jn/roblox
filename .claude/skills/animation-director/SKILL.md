---
name: animation-director
description: Plans and checks this game's character and creature animation - clip lists, key poses, contact frames on the server's Active window, first-person viewmodel motion and camera kick budgets - and reviews clips from renders or Studio captures. Use when a fighter or monster needs clips, a clip feels stiff or mistimed, or the paw viewmodel needs motion. General timing and easing craft is animation-principles; Roblox playback API is roblox-animation-vfx.
---

# Animation director

Read `docs/production/CHARACTER_ANIMATION_SPEC.md` and `ART_BIBLE.md` section 9. Load `animation-principles` for craft.

## Rules

- The animation fits the data (`Windup`, `Active`, `Recovery`); never the reverse, never a second timing copy.
- First person stays first person (P6). Camera kick within budget, never touching aim. Reduced motion turns it off.
- Placeholder clips are never final. Approved models (fox v2c) are not redesigned.
- Clips play in game only after an upload: per-asset owner approval.

## Steps

1. Clip sheet: name, frames, contact frame, loop or not, from the data.
2. Author in Blender (`blender-artist`) and render key poses and a timing strip.
3. Review: contact frame within one frame of the Active start; anticipation and settle visible.
3b. Agents cannot see motion: sample walk, carry (incl. the slower Lantern carrier) and idle cycles at fixed steps (`execute_luau` reading Motor6D transforms, or a screenshot sequence) and fix until foot slide (studs), loop seam and key-frame poses pass. Never approve motion from one still.
4. After approval and upload, verify in Studio from first person and from outside (`visual-qa`).
