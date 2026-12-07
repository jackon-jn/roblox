---
name: release-to-test
description: Syncs the latest main into the shared place Test (119765752663302), so Test always runs the current game with the current map - for Team Test and the next publish. Use right after a pull request merges, or when the user asks to update Test, release, or play the latest build together. Never publishes to players.
---

# Release main to Test

Rojo is locked to the dev places, so this is the only way scripts reach `Test`. It changes only the script folders Rojo manages (`ServerScriptService.Server`, `ReplicatedStorage.Shared`, `StarterPlayerScripts.Client`); the map is untouched. A script someone made inside Studio in those folders is deleted, which is intended: scripts live in git.

1. **Main is green.** Working tree clean, then `git switch main && git pull --ff-only`. `gh run list --branch main --limit 1` must show `success`; never release a red main.
2. **One release at a time.** Ask the user to tell the other person a release is starting (two Rojo sessions in `Test` overwrite each other).
3. **Right place.** The user opens `Test` in Studio. Confirm with Studio MCP `execute_luau` (Edit): `return game.PlaceId` is `119765752663302`.
4. **Serve with a Test-only project:**
   `jq '.servePlaceIds = [119765752663302]' default.project.json > release.project.json` (gitignored), then run `rojo serve release.project.json` in the background.
5. The user clicks **Connect** in the Rojo plugin and accepts the changes it lists.
6. **Verify** with `execute_luau`: the children of the three managed folders match `src/server`, `src/shared` and `src/client` (ignore `Packages`). Stamp the build so anyone can see what `Test` runs: `workspace:SetAttribute("BuildCommit", "<short sha of origin/main>")`, then read it back. Check `get_console_output` for errors.
7. **Close:** the user clicks **Disconnect** in the Rojo plugin; stop the `rojo serve` process and delete `release.project.json`.

Team Create saves `Test` on its own. Nothing reaches players until someone uses **File → Publish**, which needs both people's agreement; never publish as part of this skill. Report the commit `Test` now runs and anything that failed.
