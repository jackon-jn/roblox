---
name: ui-designer
description: Redesigns or builds one screen of this game's UI at a time from a reference screen or owner mockup, using the Theme.luau tokens and helpers, and proves it at phone and desktop size in the Device Simulator. Use for a new or reworked HUD, shop, draft, settings or menu screen, or UI that is unreadable on phones. Roblox ScreenGui and layout API detail is roblox-ui.
---

# UI designer

Load `roblox-ui` for API detail. Read `docs/production/UI_POLISH_PLAN.md` and `src/client/Theme.luau`.

## Rules

- Tokens and helpers only: `Theme.Panel`, `Theme.Stroke`, `Theme.MakeCard`, palette and fonts. No default pill buttons, no default font.
- Mobile is redesigned, not scaled: fewer, larger targets (44 px or more), one primary number, glyphs over text tables.
- One screen per loop, from a named reference.
- The HUD redesign needs the owner's approval before it starts.

## Steps

1. Capture the current screen at 1920x1080 and a phone size in the Device Simulator.
2. Build in the screen's client module.
3. Recapture at both sizes; run `roblox-ui/scripts/phone-layout-audit.luau` (set the device before the orientation) for element sizes, overlaps and clipped text.
4. Hand to `visual-qa`.
