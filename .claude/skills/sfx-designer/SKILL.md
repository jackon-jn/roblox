---
name: sfx-designer
description: Designs sound for an existing visual - an ability, VFX clip or cutscene in this game - by timing its events from data and video, interviewing the owner on mood, writing a brief, building original layers with ffmpeg synthesis or picking licensed Creator Store sounds, measuring them, and muxing the result onto a Studio capture for the owner to hear. Use for "design the sound for this effect/clip", syncing audio to VFX, or an audition video. Finding and verifying Creator Store ids is roblox-sfx.
---

# SFX designer

No audio-generation tool exists here (ART_PIPELINE.md section 1). Sources are (a) original layers synthesised with ffmpeg, (b) Creator Store ids found and verified through `roblox-sfx`. Recipes: `references/ffmpeg-recipes.md` - read before rendering.

## Steps

1. **Study:** ffprobe the capture; event sheet (t, event, size, distance) from the ability data and the frames.
2. **Interview:** 2-4 multiple-choice questions (AskUserQuestion): mood, layers, vocal or not, loudness relative to combat.
3. **Brief:** one line per event: layers, length, pitch range, loudness target.
4. **Build:** render each layer to `art/audio/<job>/`, align onsets to the sheet within one frame (1/30 s), mix, measure LUFS and true peak.
5. **Deliver:** mux onto the capture (`<job>_audition.mp4`) and give the owner the path.

## Boundaries

- Every sound stays **provisional** until the owner has listened. Never call one approved, final or high quality.
- The model cannot hear: shortlist by metadata and measurement (length, loudness, loop seam), the owner picks by ear. Never say a sound "fits" from its name or description.
- A custom file plays in game only after an upload: per-asset owner approval.
- Never use the reference's sounds or unlicensed audio. Do not suppress the Fox Fury cast sound.
