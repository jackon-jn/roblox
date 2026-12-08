# VFX textures

Toon particle textures and flipbooks, drawn by `tools/vfx/maketex.py` (our own code). Do not edit the PNGs by hand: change the script and run it again from the repo root.

```sh
uv run --with numpy --with pillow python tools/vfx/maketex.py
```

All textures are white and grey on transparent, so the colour comes from the emitter's `Color` (the grey bands stay darker after tinting, which gives the cel look). The one exception is `scorch.png`, a dark decal. Every frame has at least 4 px of transparent border, except along an edge that tiles. `contact_sheet.png` shows every texture on dark grey and on an orange checker, large and at 64 px.

Flipbook frames play left to right, top to bottom. In Roblox set `FlipbookLayout` to `Grid4x4`.

| File | Size | Grid | What it is for |
|---|---|---|---|
| `fire_burst_4x4.png` | 1024x1024 | 4 rows x 4 cols, 256 px frames | Toon explosion, played once: star flash, lobed flame ball with a white core, the ball burns away, curling licks thin out to nothing. |
| `flame_loop_4x4.png` | 512x512 | 4 rows x 4 cols, 128 px frames | One upward flame tongue that flickers. Seamless loop (frame 16 flows into frame 1). |
| `smoke_toon_4x4.png` | 512x512 | 4 rows x 4 cols, 128 px frames | Cel cloud puff that billows out, then holes eat through it. Meant as a dark layer (tint near black). |
| `impact_star.png` | 512x512 | single | Hit flash: 12 thin spikes of uneven length from a bright disc, with small flying shards. |
| `shock_ring.png` | 512x512 | single | Thin ring (6% of the width) with 8 slanted breaks and a faint inner glow. Lay flat on the ground and grow it. |
| `speed_lines.png` | 512x512 | single | 56 tapered streaks pointing at the centre; the middle 30% is empty. |
| `ground_crack.png` | 512x512 | single | 8 jagged branching cracks from a centre crater, with loose chips. Ground decal that glows when tinted. |
| `scorch.png` | 512x512 | single | Burn mark: dark blotch, lighter ash rim, splatter dots, soft edge. Dark decal: leave the colour white. |
| `swoosh.png` | 1024x256 | single | Slash crescent: white leading edge (top), grey body, 5 speed streaks behind the back edge. |
| `flame_strip.png` | 256x1024 | single, tiles top to bottom | Column of flame tongues pointing up, for a Beam that scrolls upward (fire pillar). |
| `heat_trail.png` | 512x128 | single, tiles left to right | Ribbon for a Trail or Beam: bright core line, flame licks on both edges pointing left, fainter outer band. |
| `ember_streak.png` | 128x512 | single | One spark: bright head with a glint at the top, long thin tail. For particles that face their velocity. |
| `rune_seal_fire.png` | 512x512 | single | Fire sigil in clean lines: double outer ring, six flames, triangle centre. Original design. |
| `contact_sheet.png` | 2136x1750 | - | Review sheet only. Not a game texture; do not upload. |
