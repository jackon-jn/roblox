# roblox-sfx local settings (this project)

- Studio MCP: the built-in Roblox Studio MCP (`mcp__Roblox_Studio__execute_luau`).
- Work folder: run the scripts from this skill folder with `--out` pointing at the session scratchpad, never into `src/`.
- Integration: do NOT ship the emitted `SoundBank.luau` / `Sfx.luau`. Our runtime is `src/client/Sounds.luau` with data in `src/client/SoundData.luau`; copy picked ids (with measured length and credit) into `SoundData.luau`. Use `install.lua` / `tour.lua` only in Studio edit mode for the owner to listen.
- Creator Store audio used by id is not an upload. Custom audio uploads still need the owner's per-asset approval.
