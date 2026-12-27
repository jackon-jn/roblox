# Roblox game project

The current game is **Gameeee** (fresh start, 2026-12-13): universe 10786522329, shared place **Gameeee** (92802777016008). Its code, specs and rules live in the repo **`jackon-jn/gameee`** (on the owner's PC `C:\dev\gameee`, next to this repo). Its design lives in a private Google Doc (summary outside the repo).

This repo, `jackon-jn/roblox`, holds two things:

- **The shared Claude tooling** both people use: project skills (`.claude/skills/`), agents (`playtester`, `reviewer`), hooks and settings. Claude sessions start in this folder, so this file and these skills load for Gameeee work too.
- **The legacy game** (Mortalis world, Affinity and Abilities, built 2026-12-07 to 2026-12-10) in `src/` and `docs/`. Kept for reference: Gameeee code goes in the gameee repo, and the legacy design is never copied into Gameeee. See [Legacy game](#legacy-game).

## Which repo for what

| Task | Repo | Read first |
|---|---|---|
| Gameeee code, data tables, specs, world builder scripts (`tools/world`) | `jackon-jn/gameee` | its `CLAUDE.md`, the matching `docs/MVP-SPEC.md` section, `docs/spec/` |
| Skills, agents, hooks, LEARNINGS, this file | this repo | the skill's `SKILL.md` (and its `MAINTENANCE.md`, where it has one) |
| Legacy game | this repo | only when your user names it |

The gameee `CLAUDE.md` does not load by itself, because sessions start here: read it before any Gameeee work and follow it. Where it is more specific than this file, it wins.

## Start of every session

1. Read the session-start note (`.claude/hooks/session-start.sh`). It fetches GitHub and, on a clean `main`, pulls. If it says the team rules changed, read the new version with `git show origin/main:CLAUDE.md` before any work. If it says this machine is not set up, run the `team-setup` skill before anything else.
2. Pick the repo from the table above and start new work on a fresh branch from its `origin/main`. `team-setup` sets up only this repo: if the gameee repo is missing, clone it next to this one (`git clone -c core.autocrlf=false https://github.com/jackon-jn/gameee.git`), run `rokit install --no-trust-check` in it, and have the owner give the person Edit access to Gameeee (Studio, Collaborate). For Gameeee, use a worktree next to that checkout (`<gameee>`): `git -C <gameee> worktree add ../gameee-<topic> -b <github-login>/<topic> origin/main` (on Windows, `git config core.autocrlf false` in it: files stay LF). Never work in another session's checkout or worktree.
3. `gh issue list -R jackon-jn/gameee` (or this repo) shows who is on what. Work only on an issue assigned to your user (create and assign one if none fits). Don't edit a feature assigned to the other person without asking.
4. Before `rojo serve` or any Studio write, confirm through Studio MCP (`return game.PlaceId`) which place that Studio window has open.

## Gameeee: places and releases

- Gameeee is the only place so far: each person's dev place is "not made yet" (gameee `CLAUDE.md`, Team). Until both exist, Rojo serves into the shared place, where the other person's live, unmerged work can be. **Never run a plain `rojo serve` of gameee `default.project.json` into Gameeee**, since it deletes every script that is not on your branch. Every sync into Gameeee goes like this:
  1. **Fingerprint first.** In `execute_luau`, read every script under the Rojo-managed folders (name, length and a hash of `Source`) and compare them with your branch (or `origin/main` for a release). A script that is in no commit, or only on someone else's unmerged branch, is never overwritten.
  2. **Sync only your files.** Serve, from your gameee worktree, a temporary project file that maps only the files your PR changes (before the merge, to playtest) or the merged PR's files (after it), with `$ignoreUnknownInstances: true` on every parent. `rojo serve` reads its project file once: restart it after editing that file. For a single-client test that leaves the place alone, build the branch with `rojo build`, swap its code folders into a downloaded copy of the place, and open that file instead.
  3. Read the synced scripts back, playtest, save the place (`save_place`, the same as File → Save; never Publish, which goes live to players and needs both people), and write the place version in the PR.
- The world is built in Gameeee, each person in their own `Workspace.Map.<Area>` folder with an `Owner` attribute (gameee `CLAUDE.md`, Places and the world). Build, move or delete only inside areas whose `Owner` is your user: read it before any Studio MCP edit, and if it isn't your user, stop and ask. If two people (or two Claudes) change the same object at once, one edit is lost and Team Create gives no warning. A new area: agree its name with the other person, then create the folder and set `Owner` before building in it. Terrain, Lighting, Atmosphere, Sky and SpawnLocation are shared: change them only after telling the other person.

## Code layout

The same in both repos:

```
src/shared/   -> ReplicatedStorage.Shared   pure modules both sides use (Loader, Net, RateLimiter, data tables)
src/server/Main.server.luau                 the ONLY server Script
src/server/Systems/<Feature>/init.luau      one folder per server feature
src/client/Main.client.luau                 the ONLY client LocalScript
src/client/Systems/<Feature>/init.luau      one folder per client feature, same name as its server half
src/client/Theme.luau                       UI tokens and helpers; every screen is built from it
src/server/Packages/                        vendored libraries (ProfileStore); never edit
```

- The server owns every number; the client sends intent only. Content lives in code-free data tables checked by a `.spec`.
- A system returns a table with an optional `start()`. `Loader` requires every system, then runs each `start()` in its own thread, so one broken system never stops the others. Systems use each other with a normal `require`; never rely on another system's `start()` having run. A system's private helpers live inside its folder; code two systems need goes to `src/shared/` (pure) in its own small PR.
- No other Scripts or LocalScripts, and none inside Workspace or models: code finds world objects by CollectionService tag or attribute, never by path or name. Every tag is listed in `docs/MVP-SPEC.md`.
- Every file starts with `--!strict` and a comment saying what it does. Systems and modules `PascalCase`, functions and variables `camelCase`, constants `UPPER_SNAKE`.
- Remotes only through `src/shared/Net.luau`, named `Feature.Action`. `Net.on` refuses a listener without a `check` (types, ranges, ownership) and rate-limits each player.
- Saved data: one top-level key per system, named after it and written only by that system; a dev place never reads or writes real player data.
- Only the owner changes a system (the ownership table in each repo's `CLAUDE.md`); anyone else asks first or opens a PR the owner reviews.

## Team

| GitHub login | Who |
|---|---|
| `jackon-jn` | repo and game owner |
| `omivie` | friend; builds skills and combat |

Find out who you are working with: `gh api user --jq .login`. "The owner" in this file means the person you are working with. Decisions that change the game for both (concept, scope, monetization, publishing, game settings) need both people: ask your user to agree them with the other person. Before changing `src/shared/`, project files or a `CLAUDE.md`, have your user tell the other person.

### Git and GitHub

- Branch `<github-login>/<topic>` from `origin/main`. Keep PRs small and merge within a day or two. Fill in the PR template: the issue, shared place changes, how it was tested.
- `main` is protected in both repos: changes land only by PR with green CI; force-push and deletion are blocked. No approval is needed (repo owner's decision, 2026-12-07): either person merges their own PR once CI is green; CODEOWNERS only asks the other person to look. Merge only when your user says so.
- Before two people build halves of one feature, write its contract in that repo's `docs/MVP-SPEC.md` (remotes and payloads, what the server validates, tags it reads, owner of each half) and merge that first. A caller uses a stub until the owner's half merges.
- The repos are public: commits use the person's GitHub no-reply email, and secrets, API keys, `.ROBLOSECURITY` cookies and private design files never go in a file. Use `git revert`, not reset, for anything already pushed.

## Workflow

- Files in `src/` are the source of truth for all scripts; Rojo syncs them into Studio. Never edit a synced script inside Studio or through MCP `multi_edit`; edit the file.
- Studio MCP (`Roblox_Studio`, built into Studio) is for reading the DataModel, playtests, console output, screenshots, and building non-script instances in your user's area. Read back every MCP edit.
- Plan before code: for a new feature, first ask the user the open questions (AskUserQuestion): what the server validates, edge cases, how a cheater would abuse it. Write the answers into that repo's `docs/MVP-SPEC.md`, then build.
- UI is built in code (never by hand in StarterGui) from the repo's `src/client/Theme.luau`, matching an existing screen, one screen at a time from a reference. Never default rounded "pill" buttons or the default font. Check it in the Device Simulator at phone size.
- Playtests: `get_studio_state` before every `start_stop_play`; if the state is unexpected, stop and restart instead of retrying. Verify with `execute_luau` state reads and `get_console_output`, not screenshots alone. `execute_luau` gets its own copy of every module (separate `require` cache): read what the game exposes (attributes, instances, console). Multiplayer needs **Server & Clients** with 2+ clients.
- Agents: `playtester` plays one persona (new phone player, tryhard, AFK/leaver, rules lawyer) and returns a bug report; run personas one after another. `reviewer` reviews a saved diff against the spec. Name in each brief the repo the game or diff belongs to: they read that repo's `CLAUDE.md` and `docs/MVP-SPEC.md`.
- 3D assets: for Gameeee, read gameee `docs/modeling-asset-spec.md` and the standards it links. Roblox limits, budgets and the 8 stages are in this repo's `docs/production/3D_MODELING_CONTEXT.md` (its art direction is the legacy game's). Run `art/pipeline/asset_check.py` on the result.
- The art skills (art-director, animation-director, blender-artist, environment-artist, sfx-designer, ui-designer, vfx-designer, visual-qa) and `art/pipeline/*.py` were written for an earlier game: use their methods, not their names, colours or numbers. Gameeee's look comes from its design doc and gameee `docs/art-direction-research.md` and `docs/ROBLOX_VISUAL_AND_FPS_SPEC.md`.
- Skills: `roblox-best-practices` for any Luau code or review, `roblox-agent-studio` for Studio and the playtest loop, `roblox-agent-workflow` for plan-before-code, `roblox-game-design` for loops and economy, `roblox-blender-modelling` for 3D models, `team-setup` for a new machine, `release-to-test` for the legacy game only. A lesson learned goes in `LEARNINGS.md` of `roblox-agent-studio` or `roblox-agent-workflow` (following its `MAINTENANCE.md`); for any other skill, fix its `SKILL.md`.
- **Evidence first:** every change is proven with Studio evidence (state reads, console output, screenshots or video), not claimed. Gameplay and usability problems come before more visual polish.

## Learning and token use

- After each task, and at once on an error or a correction, add one line to `.claude/learnings.md` (mistake, gap or win). Seen twice, it becomes a rule without asking: in the matching `SKILL.md`, or in this file if it holds for every task. Both go in by PR. End the report with one line: `[학습 기록: what was recorded]`.
- Before reading code: if `graphify-out/` exists, ask the graph first, then read only the 2 or 3 files that matter. Load only the skill the domain needs.
- No hand-typed coordinates for many or organic pieces: a Blender Python script or a short Luau scatter script places them. Uploads and third-party tools still need the owner's OK.
- For a better look, try lighting, atmosphere, post effects, neon accents and particles (start from the presets in `.claude/learnings.md`) before long modelling code. Shared lighting still follows the Gameeee rule above.
- Build in three passes: silhouette; then structure, curves, bevels and edge cases; then detail, lighting and optimisation.
- After every task run `bash .claude/verify.sh [repo]` and get 0 errors. Check `docs/research_log.md` before new research and add a row after it.

## Commands

Tools are pinned per repo in `rokit.toml` (binaries in `~/.rokit/bin`). Rokit picks the version from the folder you run in, and `.styluaignore` and `selene.toml` are read from it too: **run every check from the root of the repo (or worktree) you are checking.**

```sh
rojo serve                      # then Connect in Studio's Rojo plugin
rojo sourcemap -o sourcemap.json
rojo build -o Roblox.rbxlx      # place file, for testing without serving
lune run test                   # headless specs (src/shared)
lune run tools/check_contract   # gameee only: remotes and save keys match src/shared/CombatAndStoryContract.luau
stylua src                      # format
selene src                      # lint
luau-lsp analyze --platform roblox --sourcemap sourcemap.json --defs @roblox=globalTypes.d.luau --ignore "src/server/Packages/**" src   # type check (vendored code skipped, as in CI)
```

`globalTypes.d.luau` is gitignored. Download it from the luau-lsp tag that matches that repo's `rokit.toml` (both are 1.70.1), as both CIs do, not from `main`, which moves ahead of the pinned luau-lsp:
`curl -sSfL https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/1.70.1/scripts/globalTypes.d.luau -o globalTypes.d.luau`

The `luau-check` PostToolUse hook (`.claude/hooks/luau-check.sh`) runs StyLua, Selene and luau-lsp on every edited `.luau` file, in the repo that file belongs to, and returns problems to Claude; fix them before moving on.

Done means: StyLua, Selene and luau-lsp clean, `lune run test` green (and `check_contract` in gameee; CI runs them all on every PR), a Studio playtest with no errors in `get_console_output`, and the feature reached from a cold join through the normal player flow (or the report names the gate that keeps it out). The report keeps "works in a harness" apart from "reachable and visible in normal play".

Blender 5.3 runs headless as `blender -b --python <script.py>`. On the owner's Mac the official "Upload to Roblox" add-on is installed, and `~/.local/bin/blender` is a wrapper script (a symlink breaks Blender's resource lookup). On the Windows PC Blender is not on `PATH`: call `C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`.

## Legacy game

- Universe 10782016887. Start place **`Test`** (119765752663302) is its shared place; dev places `jackson dev` (90407164298886) and `jackson dev 2` (138182319051292, so two builders can playtest at once) for `jackon-jn`, and `omivie dev` (81973621804992) for `omivie`. `default.project.json` serves only into these three.
- `release-to-test` syncs this repo's `main` into `Test` under the `ReleaseLock`. Run it after merging a PR that changed the legacy game (`src/` or project files); PRs that touch only `.claude/`, docs or CI need no release.
- Its map lives in `Test`, in `Workspace.Map.<Area>` folders with an `Owner` attribute. To refresh a dev place from `Test`: open `Test`, **File → Publish As** → the game → the dev place → **Overwrite**; never select `Test` in that window while a dev place is open.
- A second place gets its own `places/<Place>/` folder and project file when it is built, not before.
- Its docs: `docs/MVP-SPEC.md`, `docs/worlds/MORTALIS.md`, `docs/ABILITY-REDESIGN.md`, `docs/SHOWPIECES.md`.

| Legacy system | Owner |
|---|---|
| `src/shared/` (Loader, Net, RateLimiter), entry scripts, project files | both: small PR, the other reviews |
| `PlayerData`, `Avatar`, `Combat`, `Affinity`, `Enemies` (server), `Avatar`, `TestPanel`, `Hud`, `Fx`, `Combos` (client), `src/shared/Abilities`, `src/shared/Affinity`, `src/client/Theme.luau` | omivie (#11) |
