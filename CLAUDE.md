# Roblox game project

The game: **not chosen yet** (fresh start, 2026-12-07). Its scope goes in `docs/ONE-PAGER.md` and its server/client contract in `docs/MVP-SPEC.md`, written before the first gameplay code.

Architecture rules: the server owns every number; the client sends intent only. Content lives in code-free data tables checked by a `.spec`. `src/` holds the code layout below (two entry scripts, `Loader`, `Net`, `RateLimiter`) and the vendored `src/server/Packages/ProfileStore.luau`; no game features yet.

## Code layout

The game will have many separate parts (hub, PvP worlds, dungeon raids, homes with pets), built by two people at once. Keep every feature in its own box so the two of you never edit the same file.

```
src/shared/   -> ReplicatedStorage.Shared   pure modules both sides use (Loader, Net, RateLimiter, data tables)
src/server/Main.server.luau                 the ONLY server Script
src/server/Systems/<Feature>/init.luau      one folder per server feature (Pets, Combat, Dungeons...)
src/client/Main.client.luau                 the ONLY client LocalScript
src/client/Systems/<Feature>/init.luau      one folder per client feature, same name as its server half
src/server/Packages/                        vendored libraries; never edit
```

- A system returns a table with an optional `start()`. `Loader` requires every system, then runs each `start()` in its own thread, so one broken system never stops the others. Systems use each other with a normal `require`.
- No other Scripts or LocalScripts. No scripts inside Workspace or models: tag instances with CollectionService and let the system find them.
- A system's private helpers live inside its folder. Code two systems need goes to `src/shared/` (pure) in its own small PR.
- Names: systems and modules `PascalCase`, functions and variables `camelCase`, constants `UPPER_SNAKE`. Every file starts with `--!strict` and a comment saying what it does.
- Remotes: only through `src/shared/Net.luau`, named `Feature.Action` (`Pets.Equip`). `Net.on` refuses a listener without a `check` function (types, ranges, ownership) and rate-limits each player.
- Saved data (when added): one top-level key per system, named after it, written only by that system.
- Several places later (Hub, PvP, Dungeon, Homes in one game, sharing data): shared systems stay in `src/`; code for one place goes in `places/<Place>/` with its own project file. Set that up when the second place is built, not before.

### Ownership

Only the owner changes a system; anyone else opens a PR the owner reviews. Add a row when you create a system.

| System | Owner |
|---|---|
| `src/shared/` (Loader, Net, RateLimiter), entry scripts, project files | both: small PR, the other reviews |

## Team

Two developers share this game: the repo owner (jackon-jn) and a friend. Either of them may be running this session, so "the owner" below means the person you are working with. Setup and the daily loop are in `README.md`.

- **Ownership line:** git owns every script (`src/`). The shared Team Create place owns Workspace, Lighting, Terrain and UI built in Studio. RemoteEvents and other remotes are created by server code at startup, never placed by hand, so they live in git too.
- **One place per programmer:** Rojo serves only into the developer's own dev place, never the shared place. Two Rojo sessions in one place overwrite each other's scripts. Places in game (universe) 10782016887: `Test` 119765752663302 is the shared start place; `jackson dev` 90407164298886 and `omivie dev` 81973621804992 are the dev places. `servePlaceIds` in `default.project.json` makes Rojo refuse every other place, so a new dev place must be added there.
- **Git:** work on a short branch (`<name>/<topic>`), open a PR, merge when CI is green. Never push to `main` directly, never force-push a shared branch, and use `git revert` (not reset) for pushed commits. A PR that needs a change in the shared place (map, UI) says so in its description.

## Workflow

- Files in `src/` are the source of truth for all scripts. Rojo syncs them into Studio. Never edit a synced script inside Studio or through MCP `multi_edit`; edit the file.
- Studio MCP (`Roblox_Studio`, built into Studio) is for reading the DataModel, playtests, console output, screenshots, and building non-script instances (parts, UI, terrain). Read back every MCP edit.
- Plan before code: for a new feature, first ask the owner the open questions (AskUserQuestion): what the server validates, edge cases, how a cheater would abuse it. Write the answers into `docs/MVP-SPEC.md`, then build.
- 3D assets: before generating, editing or exporting any model, read `docs/production/3D_MODELING_CONTEXT.md` (Roblox limits, budgets, method per asset, the 8 stages; its art direction and the docs it links are the old game's, so ask the owner for the new look) and run `art/pipeline/asset_check.py` on the result.
- UI: build from the tokens and helpers in one Theme module (`src/client/Theme.luau`, made with the first screen) and match an existing screen. Never fall back to default rounded "pill" buttons or the default font. Work one screen at a time from a reference (an existing screen, or a screenshot/mockup the owner gives), and check it in the Device Simulator at phone size. AI-built UI from scratch is the most common failure in the research (2026-11-23; Reddit 5+ voices, YouTube 5 creators); it breaks on mobile.
- Playtests: call `get_studio_state` before every `start_stop_play`; if the state is unexpected, stop and restart instead of retrying. Verify with `execute_luau` state reads and the console, not screenshots alone (a character can cover what you are checking). `execute_luau` gets its own copy of every module (separate `require` cache), so it cannot see a running system's internal state; read what the game exposes instead (attributes, instances, console). The `playtester` agent (`.claude/agents/playtester.md`) plays one persona (new phone player, tryhard, AFK/leaver, rules lawyer) and returns a bug report; run personas one after another, since Studio has one client. Use it after a feature lands or before review; model choice follows the global rule.
- Skills: `roblox-best-practices` for any Luau code or review. `roblox-agent-studio` for connecting to Studio and the playtest loop. `roblox-game-design` for picking the genre, core loop and economy. `roblox-agent-workflow` for the plan-before-code one-pager and playtest checklist. `roblox-blender-modelling` for 3D models (needs Blender and the official Roblox Blender add-on).

## Commands

Tools are pinned in `rokit.toml` (binaries in `~/.rokit/bin`).

```sh
rojo serve                      # then click Connect in Studio's Rojo plugin
rojo sourcemap -o sourcemap.json
rojo build -o Roblox.rbxlx      # place file (gitignored)
lune run test                   # headless specs (src/shared)
stylua src                      # format
selene src                      # lint (selene.toml: std = "roblox")
luau-lsp analyze --platform roblox --sourcemap sourcemap.json --defs @roblox=globalTypes.d.luau src   # type check
```

Blender (only on the repo owner's Mac so far): 5.3 runs headless as `blender -b --python <script.py>`. `~/.local/bin/blender` is a wrapper script; a symlink breaks Blender's resource lookup. The official "Upload to Roblox" add-on is installed and enabled, with its dependencies.

`globalTypes.d.luau` is gitignored. Re-download it when Roblox APIs change:
`curl -sSfL https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau -o globalTypes.d.luau`

The `luau-check` PostToolUse hook (`.claude/hooks/luau-check.sh`, set in `.claude/settings.json`) runs StyLua, Selene and luau-lsp on every edited `.luau` file and returns problems to Claude; fix them before moving on. It runs after every edit, but run `lune run test` before calling work done.

Done means: StyLua clean, Selene clean, luau-lsp analyze clean, `lune run test` green (CI runs all four on every push: `.github/workflows/ci.yml`), and a Studio playtest with no errors in `get_console_output`. A feature is not done until it has been reached from a cold join through the normal player flow (or the report names the gate that keeps it out of that flow), and the report separates "works in a harness" from "reachable and visible in normal play".
