---
name: roblox-lighting
description: "Use when setting up or changing Roblox lighting, atmosphere, day/night cycles, or post-processing effects."
when_to_use: "Also when a scene looks flat, too dark or washed out, shadows are wrong, or lighting hurts mobile performance."
last_reviewed: 2026-07-26
sources:
  - https://raw.githubusercontent.com/Roblox/creator-docs/main/content/en-us/environment/lighting.md
  - https://raw.githubusercontent.com/Roblox/creator-docs/main/content/en-us/environment/atmosphere.md
  - https://raw.githubusercontent.com/Roblox/creator-docs/main/content/en-us/environment/post-processing-effects.md
---

# Roblox Lighting & Atmosphere

## When to Load

Load for Roblox lighting, atmosphere, day/night, or post-processing (Bloom, ColorCorrection, DepthOfField).

## Quick Reference

### Lighting Service
```luau
Lighting.ClockTime = 14            -- 0-24 numeric
Lighting.Brightness = 2            -- 0-10, default 2
Lighting.Ambient = Color3.fromRGB(70, 70, 70)        -- shadow fill
Lighting.OutdoorAmbient = Color3.fromRGB(128, 128, 128)
Lighting.GlobalShadows = true
Lighting.ShadowSoftness = 0.2      -- 0=sharp, 1=soft
-- Technology is deprecated and not script-writable; set LightingStyle and PrioritizeLightingQuality in Studio or from execute_luau in Edit.
-- Verify enum values and device behavior against current Creator Hub docs before setting them.
```

### Atmosphere
```luau
local atmo = Instance.new("Atmosphere")
atmo.Density = 0.3    -- 0=clear, 1=opaque (keep <0.5)
atmo.Offset = 0.25    -- 0=ground, 1=sky
atmo.Color = Color3.fromRGB(199, 199, 199)   -- near fog
atmo.Decay = Color3.fromRGB(92, 92, 92)      -- far/horizon
atmo.Glare = 0        -- 0-10
atmo.Haze = 0         -- 0-10
atmo.Parent = Lighting
```

### Post-Processing (all parented to Lighting)
| Effect | Key Properties |
|--------|---------------|
| `BloomEffect` | Intensity (0-1), Size (px), Threshold (>0.7 recommended) |
| `ColorCorrectionEffect` | Brightness, Contrast, Saturation (-1 to 1), TintColor |
| `DepthOfFieldEffect` | FarIntensity, FocusDistance, InFocusRadius, NearIntensity |
| `SunRaysEffect` | Intensity (0-1), Spread (0-1) |

### Day/Night Cycle
```luau
local CYCLE_SPEED = 1  -- minutes per full day
task.spawn(function()
    while true do
        Lighting.ClockTime += (task.wait() / 60) * (24 / CYCLE_SPEED)
        if Lighting.ClockTime >= 24 then Lighting.ClockTime -= 24 end
    end
end)
```

### Local Lights
| Light | Use | Key Props |
|-------|-----|-----------|
| `PointLight` | Lamps, torches | Range, Brightness, Color |
| `SpotLight` | Flashlights | Range, Angle, Face |
| `SurfaceLight` | Screens, panels | Range, Angle, Face |

**Perf:** Limit shadow-casting lights to 4-6 visible. Use `Shadows=false` on most. Neon material = cheap glow.

**MCP:** Inspect, change minimally, capture, check performance.

### Swapping lighting per mode
- An `Atmosphere` in Lighting makes `FogStart`/`FogEnd` do nothing. To use classic fog, remove the Atmosphere.
- Classic fog distance is measured from the camera, not the player. With a third-person camera, add the camera-to-subject distance or the fog swallows the player.
- Snapshot the base values before the first override write, and gate every per-frame writer on "snapshot taken", not on the mode attribute: attribute-changed signals are deferred, so a writer can run before the handler that snapshots.
- Verify the restore on the real end-of-mode path, not only on a manual reset.

### Common Pitfalls
- Brightness >3 washes out. Density >0.5 = soup. Max 2-3 post effects.
- Neon on a big landmark reads as a flat, unshaded blob up close; switch it to Neon only beyond a camera distance (client) so it glows through fog from afar and keeps its material near.
- Avoid black Ambient. Technology is deprecated and not script-writable; its replacements `LightingStyle` and `PrioritizeLightingQuality` can be read and set from `execute_luau` in Edit. A brief that asks for "Future" lighting means `LightingStyle = Realistic`; `Soft` is the flat look. Read it back before calling lighting done, since an older place can load as Soft.

### References
- Mood presets (Day, Golden Hour, Night, Horror, Underwater, Sci-Fi), zone tweens, full examples: `references/full.md`
