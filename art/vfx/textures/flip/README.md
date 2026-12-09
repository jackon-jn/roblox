# VFX flipbooks (anime cel style)

Animated particle sheets rendered by `art/vfx/flipbooks.py` (headless Blender, our own shader maths). Do not edit the PNGs by hand: change the script and run it again from the repo root (about 15 s; the output is the same every run).

```sh
/Applications/Blender.app/Contents/MacOS/Blender -b --python art/vfx/flipbooks.py
```

All sheets are white and grey on transparent, so the colour comes from the emitter's `Color`: the white core takes the full colour and the grey bands come out darker, which gives the cel look. Edges are hard and the effects are eaten away by noise instead of fading, so keep the emitter's `Transparency` at 0 for most of the life. Frames play left to right, top to bottom. Every frame has at least 6 px of empty border (the script checks this).

| File | Sheet | Grid (cols x rows) | Frame | Frames | What it is |
|---|---|---|---|---|---|
| `fire_burst.png` | 2048x2048 | 8x8 | 256x256 | 64 | Explosion: white-hot core blooms into 4 cel bands with flame tongues, cools, hollows out and breaks into bits. |
| `flame_loop.png` | 2048x2048 | 8x8 | 256x256 | 64 | One rising flame tongue, 4 bands, swaying tip, licks running up the sides. Seamless loop. |
| `smoke_toon.png` | 2048x2048 | 8x8 | 256x256 | 64 | Puffy smoke that billows out, then holes eat it into wisps. White lit side, grey shade, dark rim. |
| `shockwave.png` | 2048x2048 | 8x8 | 256x256 | 64 | Flat ring that grows from the centre, thins and breaks into arcs. A faint echo ring follows it. |
| `slash_arc.png` | 2048x2048 | 8x8 | 256x256 | 64 | Crescent smear that sweeps 160 degrees left to right in the first 40% of the frames, then tears into shards. |
| `spark_burst.png` | 2048x2048 | 8x8 | 256x256 | 64 | Spiky core flash, then needle sparks shoot out, stretch and shrink away. |
| `ember.png` | 512x512 | 4x4 | 128x128 | 16 | Small glowing ember that flickers. Seamless loop. |
| `fire_column_loop.png` | 2048x2048 | 8x4 | 256x512 | 32 | Tall flame for pillars (twice as high as wide). Seamless loop. |
| `contact.png` | 2056x4152 | - | - | - | Review sheet only, rows in the order above: the sheet, then 6 frames on dark and on orange. Not a game texture; do not upload. |

Loops are made so that the frame after the last one is the first one again (the last frame is one step before the first, not a copy of it).

## Suggested ParticleEmitter settings

Starting points, not tested in Studio yet. With `FlipbookMode = OneShot` the sheet plays exactly once over the particle's `Lifetime` and `FlipbookFramerate` is ignored. With `Loop` the framerate sets the speed (Roblox caps it at 30).

| File | FlipbookLayout | FlipbookMode | FlipbookFramerate | Lifetime (s) | Notes |
|---|---|---|---|---|---|
| `fire_burst.png` | `Grid8x8` | `OneShot` | - | 0.7 to 1.0 | One particle per burst; `Size` constant or slightly growing. |
| `flame_loop.png` | `Grid8x8` | `Loop` | 24 | 1.0 to 2.5 | `FlipbookStartRandom = true` so flames are out of step. One loop is 64 / 24 = 2.7 s. |
| `smoke_toon.png` | `Grid8x8` | `OneShot` | - | 1.2 to 2.0 | Tint dark; `LightEmission = 0`. |
| `shockwave.png` | `Grid8x8` | `OneShot` | - | 0.4 to 0.6 | The ring grows inside the sheet; `Orientation = VelocityPerpendicular` to lay it flat. |
| `slash_arc.png` | `Grid8x8` | `OneShot` | - | 0.35 to 0.5 | One particle, `Speed = 0`; rotate the emitter to aim the cut. |
| `spark_burst.png` | `Grid8x8` | `OneShot` | - | 0.4 to 0.7 | One particle per hit; `LightEmission = 1`. |
| `ember.png` | `Grid4x4` | `Loop` | 12 | 1 to 3 | `FlipbookStartRandom = true`; many small particles. |
| `fire_column_loop.png` | `Custom`, `FlipbookSizeX = 8`, `FlipbookSizeY = 4` | `Loop` | 16 to 20 | 1.0 to 2.0 | Non-square frames: check in Studio that the particle is drawn 1:2, or use it on a Beam/billboard driven by code. One loop is 32 / 16 = 2 s. |
