# Roblox game project

The game: **not chosen yet** (fresh start, 2026-12-07). Its scope goes in `docs/ONE-PAGER.md` and its server/client contract in `docs/MVP-SPEC.md`, written before the first gameplay code.

Architecture rules: the server owns every number; the client sends intent only. Content lives in code-free data tables checked by a `.spec`. `src/` is an empty skeleton (only the vendored `src/server/Packages/ProfileStore.luau`); `luau-lsp analyze` fails with "no files provided" until the first script lands (CI skips that step until then).

## Team: two developers, each with Claude Code

| GitHub login | Who | Dev place (name, place ID) |
|---|---|---|
| `jackon-jn` | repo and game owner | `jackson dev`, 90407164298886 |
| `omivie` | friend | `omivie dev`, 81973621804992 |

Find out who you are working with: `gh api user --jq .login`. The game is universe 10782016887; its start place **`Test` (119765752663302) is the shared place**. "The owner" in this file means the person you are working with. Decisions that change the game for both (concept, scope, monetization, publishing, game settings) need both people: ask your user to agree them with the other person.

### Start of every session

1. Read the session-start note (`.claude/hooks/session-start.sh`). If it says this machine is not set up, run the `team-setup` skill before anything else.
2. `git fetch`; start new work on a fresh branch from `origin/main`.
3. `gh issue list` shows who is on what. Work only on an issue assigned to your user (create and assign one if none fits). Don't edit a feature assigned to the other person without asking.
4. Before `rojo serve`, confirm through Studio MCP (`return game.PlaceId`) that Studio has your user's dev place open.

### Where things live

- **Git (merges line by line):** every script, data table and remote (the server creates remotes at startup in `ReplicatedStorage.Remotes`), and all UI (built in code from `src/client/Theme.luau`, never made by hand in StarterGui).
- **`Test` only (Team Create merges live edits):** the world: terrain, parts, models, lighting, atmosphere. Both people may build in `Test` at the same time.
- **Code finds world objects by CollectionService tag or attribute, never by path or name** (`workspace.Map.Coins.Coin3` breaks the first time someone moves it). Each tag is listed in MVP-SPEC with the feature that reads it.
- A feature that needs a world change says so in its PR (template section "Shared place changes"), and the change is made in `Test`. Edits in a dev place are lost at its next refresh.
- **DataStores:** all three places share the game's DataStores. When saving is built, key the data so a dev place never reads or writes real player data (for example, a scope per `game.PlaceId`).

### Places and Rojo

- Rojo serves only into the two dev places (`servePlaceIds` in `default.project.json`). Code runs and is tested in your user's dev place, from your branch.
- To get the newer map into a dev place: open `Test`, **File → Publish As** → the game → the dev place → **Overwrite**. Never select `Test` in that window while a dev place is open: that overwrites the shared map.
- `main` reaches `Test` only through the `release-to-test` skill, run by whoever merged, right after the merge. Only one Rojo session in `Test` at a time.

### Git and GitHub

- Branch `<github-login>/<topic>` from `origin/main`. Keep PRs small and merge within a day or two. Fill in the PR template: the issue, shared place changes, how it was tested.
- `main` is protected: changes land only by PR with green CI; force-push and deletion are blocked. Merge only when your user says so, then run `release-to-test`.
- Before two people build halves of one feature, write its contract in `docs/MVP-SPEC.md` (remotes and payloads, what the server validates, tags it reads, owner of each half) and merge that first, so both halves build against it.
- The repo is public: commits use the person's GitHub no-reply email, and secrets, API keys and `.ROBLOSECURITY` cookies never go in a file. Use `git revert`, not reset, for anything already pushed.

### Standards both follow

- **Evidence first:** every change is proven with Studio evidence (state reads, console output, screenshots or video), not claimed. Gameplay and usability problems come before more visual polish.
- The project art skills (art-director, animation-director, blender-artist, environment-artist, sfx-designer, ui-designer, vfx-designer, visual-qa) and `art/pipeline/*.py` were written for an earlier, abandoned game. Use their methods, but ignore their game-specific names, characters, colours and numbers until they are re-pointed at this game. Never bring back that game's design.

## Workflow

- Files in `src/` are the source of truth for all scripts. Rojo syncs them into Studio. Never edit a synced script inside Studio or through MCP `multi_edit`; edit the file.
- Studio MCP (`Roblox_Studio`, built into Studio) is for reading the DataModel, playtests, console output, screenshots, and building non-script instances (parts, terrain) in `Test`. Read back every MCP edit.
- Plan before code: for a new feature, first ask the user the open questions (AskUserQuestion): what the server validates, edge cases, how a cheater would abuse it. Write the answers into `docs/MVP-SPEC.md`, then build.
- 3D assets: before generating, editing or exporting any model, read `docs/production/3D_MODELING_CONTEXT.md` (Roblox limits, budgets, method per asset, the 8 stages; its art direction and the docs it links are the old game's, so ask for the new look) and run `art/pipeline/asset_check.py` on the result.
- UI: build from the tokens and helpers in one Theme module (`src/client/Theme.luau`, made with the first screen) and match an existing screen. Never fall back to default rounded "pill" buttons or the default font. Work one screen at a time from a reference (an existing screen, or a screenshot or mockup the user gives), and check it in the Device Simulator at phone size. AI-built UI from scratch is the most common failure (research 2026-11-23); it breaks on mobile.
- Playtests: call `get_studio_state` before every `start_stop_play`; if the state is unexpected, stop and restart instead of retrying. Verify with `execute_luau` state reads and the console, not screenshots alone (a character can cover what you are checking). Multiplayer behaviour needs **Server & Clients** with 2+ clients; playing together is Team Test in `Test` after a release. The `playtester` agent (`.claude/agents/playtester.md`) plays one persona (new phone player, tryhard, AFK/leaver, rules lawyer) and returns a bug report; run personas one after another, since Studio has one client.
- Skills: `team-setup` (new machine) and `release-to-test` (after a merge). `roblox-best-practices` for any Luau code or review. `roblox-agent-studio` for connecting to Studio and the playtest loop. `roblox-game-design` for picking the genre, core loop and economy. `roblox-agent-workflow` for the plan-before-code one-pager and playtest checklist. `roblox-blender-modelling` for 3D models (needs Blender and the official Roblox Blender add-on).

## Commands

Tools are pinned in `rokit.toml` (binaries in `~/.rokit/bin`).

```sh
rojo serve                      # then click Connect in Studio's Rojo plugin (dev place only)
rojo sourcemap -o sourcemap.json
rojo build -o Roblox.rbxlx      # place file (gitignored)
lune run test                   # headless specs (src/shared)
stylua src                      # format
selene src                      # lint (selene.toml: std = "roblox")
luau-lsp analyze --platform roblox --sourcemap sourcemap.json --defs @roblox=globalTypes.d.luau src   # type check
```

`globalTypes.d.luau` is gitignored. Re-download it when Roblox APIs change:
`curl -sSfL https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau -o globalTypes.d.luau`

Blender (only on the repo owner's Mac so far): 5.3 runs headless as `blender -b --python <script.py>`. `~/.local/bin/blender` is a wrapper script; a symlink breaks Blender's resource lookup. The official "Upload to Roblox" add-on is installed and enabled, with its dependencies.

The `luau-check` PostToolUse hook (`.claude/hooks/luau-check.sh`, set in `.claude/settings.json`) runs StyLua, Selene and luau-lsp on every edited `.luau` file and returns problems to Claude; fix them before moving on. It runs after every edit, but run `lune run test` before calling work done.

Done means: StyLua clean, Selene clean, luau-lsp analyze clean, `lune run test` green (CI runs all four on every PR: `.github/workflows/ci.yml`), and a Studio playtest in your dev place with no errors in `get_console_output`. A feature is not done until it has been reached from a cold join through the normal player flow (or the report names the gate that keeps it out of that flow), and the report separates "works in a harness" from "reachable and visible in normal play". After merge, `release-to-test` puts it in `Test`.
