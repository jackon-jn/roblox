---
name: visual-qa
description: Produces the evidence for a visual change in this game - fixed-camera before/after Studio screenshots and videos, part and light counts, client frame time - and briefs a fresh reviewer agent with only that evidence. Use after any environment, VFX, UI or animation change and before telling the owner something looks better. Playing as a persona to find bugs is the playtester agent.
---

# Visual QA

## Capture

- `get_studio_state` before `start_stop_play`; Rojo syncs into Edit only, so restart the playtest after code changes.
- Fixed cameras: `screen_capture` with `camera_position` and `look_at_position`, the same coordinates before and after. Record them in the job's captures folder.
- Video (`video_capture`) only for motion: timing, flicker, smoothness.
- Copy every capture into `art/proto/<job>/captures/` with a before/after name.
- Set the hour and weather in the same call that places the camera and read the hour back: clocks run on, and some regions hold their own.

## Measure (Client, in the same session)

- Parts, lights, emitters, Beams under the map's model.
- Frame time: mean and 99th percentile `RunService.Heartbeat` delta over 5 s at the same camera, before and after. Desktop numbers do not prove phone performance; say so.
- UI changes: run `roblox-ui/scripts/phone-layout-audit.luau` on the Client at phone size (device first, then orientation; it aborts when the simulation did not take) and attach its findings and rect table.
- Console: no new errors.

## Review

- A fresh agent gets the captures, the brief and the gameee art docs, never the builder's conclusions. It marks each claim as seen or inferred and cites the capture id.
- The builder never grades its own work. The critic sees only screenshots (and the reference image if there is one), never code or reasoning, and returns numbered fixes with numbers (studs, %, colour values). Loop until only minor issues remain; that is the stop.
- Reference match: show the critic the screenshot and the reference unlabeled and ask which is the target; fix whatever gave the build away.
- Name the reviewer's model in the report. A visual review is not a Fable item; an Opus substitute is labelled as such.
- No quality claim without a capture.
