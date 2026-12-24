---
name: blender-artist
description: Produces Blender source assets for this game - environment kit pieces, props, creature and fighter meshes - headless with project scripts, renders turntables for review, exports and runs asset_check.py, and prepares the per-asset upload approval packet. Use when an asset must be modelled, edited, rendered or exported in Blender for this project. The modelling method itself is roblox-blender-modelling; read it too.
---

# Blender artist

Before touching a model: read `docs/production/3D_MODELING_CONTEXT.md` and gameee `docs/modeling-asset-spec.md`, then load `roblox-blender-modelling` for method.

## Tools

- `blender -b --python <script.py>` (the `~/.local/bin/blender` wrapper on the Mac, a symlink breaks it; on the Windows PC `C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`).
- `art/pipeline/`: scaffold, basemesh, skeleton, materials, preview, export, validate, asset_check, budgets.

## Steps

1. New version, new file: never overwrite an existing `.blend` or an approved asset (e.g. `art/fox/` v2c). Name it `<asset>_v<N>`.
2. Block out against the brief's real dimensions in studs, then shape, UV, then material.
3. Render previews (front, side, 3/4, and the in-game camera distance) to `art/<asset>/renders/`.
   Also one close-up, and look at it before any upload: a worker's PASS on bbox, tris and export checks said nothing about torn flat shards that only the close-up showed (canopy v2, 2026-12-17).
4. Export and run `python3 art/pipeline/asset_check.py <file>`; record tris, materials and size.
5. Approval packet: renders, numbers, what the upload creates. The Roblox add-on upload runs only after the owner's yes for that asset.

## Never

Upload, overwrite approved assets, or call a render "approved".
