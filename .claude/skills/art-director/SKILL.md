---
name: art-director
description: Runs a visual production job for this Roblox game end to end - turns an art request into a brief, picks which production skill builds it (environment-artist, blender-artist, vfx-designer, sfx-designer, ui-designer, animation-director), holds it to the gameee art docs, decides on the visual-qa critique, and writes the owner approval packet for any upload. Use when a request spans more than one art discipline, asks to raise the game's visual or audio quality, or names a reference video or mood board as the target. Not for a single-discipline task the named skill can take directly.
---

# Art director

The look comes from gameee `docs/art-direction-research.md`, `docs/ROBLOX_VISUAL_AND_FPS_SPEC.md` and `docs/modeling-asset-spec.md` (`git -C <gameee> show origin/main:<file>`).

## Steps

1. **Brief** (5 lines): target area or asset, reference (what to take: process and layering, never shapes, assets or sounds), budget (parts, lights, tris, texture size from the bible), gameplay contract (what must not move: collision, sightlines, objectives, timings), and the capture that will prove it.
   Lock the style with several owner-approved example images before building. For a new asset or scene, make or take ONE target image first and build to match it; revision feedback names only what is off.
2. **Route** to one production skill per discipline. Never two skills on one file at once.
3. **Gate:** after the build, run `visual-qa`. Act on the largest visible defect first; one fix per loop.
4. **Packet** for anything that needs the owner: what it is, before/after captures, cost (parts, lights, tris), what an upload would create, and the exact question. Uploads, publishing, purchases and replacing approved assets wait for the owner's explicit, per-asset yes.

## Quality bar

- Reads at phone size and at play distance, in first person.
- One motif, layered depth (foreground detail, mid architecture, fogged silhouettes), calm floors.
- Every claim has a capture id. No "high quality", "final" or "approved" without the owner.
